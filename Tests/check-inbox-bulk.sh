#!/usr/bin/env bash
# 2026-12-23 (owner, ВО1): several events of «Вхідні операції» get one category or are put away together.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () throws -> Bool, _ label: String) rethrows { if try !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
func fails(_ command: FinamiCommand, _ d: Database) -> Bool { var copy = d; do { try command.apply(to: &copy); return false } catch { return true } }
func after(_ command: FinamiCommand, _ d: Database) throws -> Database { var copy = d; try command.apply(to: &copy); return copy }
// Every sum, shop and message is invented.
let day = Date(timeIntervalSince1970: 1_796_000_000)
func event(_ n: Int, _ minor: Int64, incoming: Bool = false, account: String = "card", merchant: String = "Кав’ярня", hours: Double = 0) -> CapturedPayment {
    var e = CapturedPayment(id: String(format: "00000000-0000-4000-8000-%012d", n), date: day.addingTimeInterval(hours * 3600), account: account, currency: "UAH", minor: minor,
                            merchant: merchant, source: "Bank message", incoming: incoming, clearPurchase: !incoming)
    e.messageFingerprint = String(repeating: String(n % 10), count: 64); e.templateKey = String(repeating: incoming ? "a" : "b", count: 64)
    return e
}
var d = Database(); d.accounts = [Account(id: "card", name: "Картка")]
d.incomeCategories = ["Зарплата"]; d.captureHandled = ["old"]; d.captureMessageFingerprints = ["old"]
let cafe = FinamiIncomingChoice(kind: .expense, category: "Кафе"), salary = FinamiIncomingChoice(kind: .income, category: "Зарплата")
let first = event(1, 8_500), second = event(2, 8_000, hours: 1), third = event(3, 9_500, hours: 2), money = event(4, 100_000, incoming: true, merchant: "Зарахування")
let plan = FinamiInboxPlan(cafe, events: [first, second, third], saved: [], in: d, rate: nil)
let done = try after(plan.command!, d)
check(done.operations.map(\.id) == [first, second, third].map(\.id) && done.operations.allSatisfy { $0.kind == .expense && $0.category == "Кафе" } && plan.skipped == 0, "three events, one category, one save")
check(done.captureHandled == ["old", first.id, second.id, third.id], "answered events do not come back")
let paid = FinamiInboxPlan(salary, events: [money], saved: [], in: d, rate: nil)
let income = try after(paid.command!, d)
check(income.operations.first.map { $0.kind == .income && $0.incomeValue == 100_000 && $0.category == "Зарплата" && !$0.requiresReview } == true, "a credit answered as salary is income in the reports")
let next = event(5, 120_000, incoming: true, merchant: "Зарахування", hours: 700)
check(FinamiCaptureBatch.suggested(next, in: income, rate: nil, category: { _, _ in "Без категорії" })?.operation.category == "Зарплата", "the next such credit is offered as the same income")
check(income.captureLessons?.items.isEmpty == false, "the answer is remembered")

let mixed = FinamiInboxPlan(cafe, events: [first, money], saved: [], in: d, rate: nil)
check(mixed.answers.map(\.event.id) == [first.id] && mixed.skipped == 1, "a credit never becomes spending")
var noSum = event(6, 0); noSum.amountMissing = true; noSum.clearPurchase = false
let noAccount = event(7, 500, account: ""); var card = event(8, 700); card.ambiguousCard = true; var money2 = event(9, 900); money2.currencyAssumed = true
let open = FinamiInboxPlan(cafe, events: [noSum, noAccount, card, money2], saved: [], in: d, rate: nil)
check(open.command == nil && open.skipped == 4, "without a sum, an account, a card or a currency an event waits for its own window")
var twin = event(10, 8_500); twin.date = first.date.addingTimeInterval(60)
let twins = FinamiInboxPlan(cafe, events: [first, twin], saved: [], in: d, rate: nil)
check(twins.answers.count == 1 && twins.skipped == 1, "the same purchase twice in one choice is written once")
var unknown = event(11, 3_000); unknown.directionUnknown = true; unknown.clearPurchase = false
check(FinamiInboxPlan(salary, events: [unknown], saved: [], in: d, rate: nil).answers.first?.operation?.kind == .income, "the answer also gives an unread direction")
let receipt = FinamiIncomingChoice(kind: .receipt, category: "Подарунок")
check(FinamiInboxPlan(receipt, events: [money], saved: [], in: d, rate: nil).answers.first?.operation?.receiptTreatment == FinamiReceiptTreatment.suggestion("Подарунок"), "a receipt is treated as in its own window")
check(fails(plan.command!, done), "the same answer is not saved twice")

// Saved records that still need an answer.
var saved = d
saved.operations = [Operation(id: "in", kind: .unclassifiedCredit, amount: 5_000, date: day, category: "Без категорії", note: "Переказ", account: "card"),
                    Operation(id: "out", kind: .unclassifiedDebit, amount: 700, date: day, category: "Без категорії", note: "Переказ", account: "card")]
let both = FinamiInboxPlan(salary, events: [money], saved: saved.operations, in: saved, rate: nil)
let answered = try after(both.command!, saved)
check(answered.operations[0].kind == .income && answered.operations[0].category == "Зарплата" && answered.operations[0].classificationReviewed == true && answered.operations[1] == saved.operations[1] && answered.operations.count == 3 && both.skipped == 1, "a saved unclear credit becomes income together with the event")
check(answered.operations[0].amount == 5_000 && answered.operations[0].account == "card", "its sum and account stay")
let own = FinamiInboxPlan(FinamiIncomingChoice(kind: .movementIn), events: [], saved: saved.operations, in: saved, rate: nil)
try check(after(own.command!, saved).operations[0].kind == .movementIn, "money from an own account is not income")
var changed = saved; changed.operations[0].amount = 1
check(fails(both.command!, changed), "one changed record stops the whole action")

// Put away and returned.
let away = try after(finamiDismissInbox([first, second], saved: [saved.operations[1]])!, saved)
check(away.captureHandled == ["old", first.id, second.id] && away.operations.map(\.id) == ["in"], "put away together, balances change only by the saved record")
let back = FinamiReturnedInbox(events: [first, second], saved: [FinamiRemovedOperation(operation: saved.operations[1], place: 1)], in: saved)
let returned = try after(.returnInbox(back), away)
check(returned.captureHandled == ["old"] && returned.captureMessageFingerprints == ["old"] && returned.operations == saved.operations, "returned exactly as they were")
var seen = saved; seen.captureMessageFingerprints = ["old", first.messageFingerprint!]
let again = try after(.returnInbox(FinamiReturnedInbox(events: [first], saved: [], in: seen)), try after(finamiDismissInbox([first], saved: [])!, seen))
check(again.captureMessageFingerprints == seen.captureMessageFingerprints, "a text that was handled before stays handled")
check(finamiDismissInbox([], saved: []) == nil && fails(.group([]), d), "an empty choice does nothing")
check(fails(.returnInbox(back), returned), "but not twice")
// ЧС1: «Це різні операції» about two similar records.
var alike = Database(); alike.accounts = d.accounts
alike.operations = ["x", "y"].map { Operation(id: $0, kind: .expense, amount: 700, date: Date(timeIntervalSince1970: 1_796_000_000), category: "Кафе", note: "Кав'ярня", account: "card") }
let alikePairs = finamiReviewPairs(alike.operations)
check(alikePairs.count == 1, "two equal purchases are asked about")
let apart = try after(.separatePairs(alikePairs, different: true), alike)
check(finamiReviewPairs(apart.operations, separate: Set(apart.separatePairs ?? [])).isEmpty && apart.operations == alike.operations, "the answer hides the question and changes no record")
try check(JSONDecoder().decode(Database.self, from: JSONEncoder().encode(apart)).separatePairs == apart.separatePairs, "it is kept on the disk")
try check(after(.separatePairs(alikePairs, different: false), apart).separatePairs == nil, "and can be returned")
var gone = alike; gone.operations.removeLast()
check(fails(.separatePairs(alikePairs, different: true), gone), "a deleted record needs no answer")
// Review 25.12, No. 3: many events do not index the whole journal again for each of them, and the result is the same.
var long = d
long.operations = (0..<12_000).map { Operation(id: "old\($0)", kind: .expense, amount: Int64(100 + $0), date: day.addingTimeInterval(Double(-$0) * 7_200), category: "Кафе", note: "Кав’ярня", account: "card") }
let many = (0..<60).map { event(100 + $0, Int64(2_000_000 + $0 / 2), merchant: "Крамниця \($0 / 2)", hours: Double($0) * 0.01) }
func seconds(_ work: () throws -> Void) rethrows -> Double { let start = Date(); try work(); return Date().timeIntervalSince(start) }
let index = (0..<3).map { _ in seconds { _ = FinamiCaptureBatch.index(long) } }.min()!
var bulk: FinamiInboxPlan!, group = long, single = long
let planning = seconds { bulk = FinamiInboxPlan(cafe, events: many, saved: [], in: long, rate: nil) }
let applying = try seconds { try bulk.command!.apply(to: &group) }
for answer in bulk.answers { try answer.apply(to: &single) }
check(group.operations == single.operations && group.captureHandled == single.captureHandled && group.merchantRules == single.merchantRules, "a group writes the same as one answer after another")
check(bulk.skipped > 0 && bulk.answers.count + bulk.skipped == many.count, "repeats inside the choice are still held back (\(bulk.skipped))")
check(planning < index * 25 && applying < index * 25, "60 events cost less than 25 indexes of the journal: \(Int(planning / index)) and \(Int(applying / index))")
print("INBOX BULK: OK")
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiEditConflict.swift Finora/FinamiInboxBulk.swift Finora/FinamiIncomingChoice.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/MoneyCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
