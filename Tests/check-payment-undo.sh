#!/usr/bin/env bash
# 2026-12-22: a wrong payment can always be corrected. A payment of a subscription can be cancelled like one of a contract,
# a debit can be unlinked from a payment that was changed or removed, reminders follow a changed date, and a refund linked
# to the wrong purchase returns to its own category. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# The views do not compile here, so the source is read: every place offers the same action.
for view in FinamiObligationViews FinamiSubscriptionViews FinamiOperations; do
  grep -q 'FinamiPaidRecordActions(record: ' "Finora/$view.swift" || { echo "FAIL: $view cannot correct a payment"; exit 1; }
done
for view in FinamiObligationViews FinamiSubscriptionViews; do
  grep -q 'moveReminders: moveReminders' "Finora/$view.swift" || { echo "FAIL: $view does not say whether reminders follow the date"; exit 1; }
done
grep -q 'finamiLinkRefund(' Finora/FinamiRefundReview.swift && grep -q 'finamiUnlinkRefund(' Finora/FinamiRefundReview.swift \
  || { echo "FAIL: the refund screen changes the category itself"; exit 1; }
echo "PASS: the screens use the shared rules"

source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences|DashboardItem|AppearancePreferences):'
  echo 'struct DashboardItem: Codable { var categorySelection: [String]? = nil }'
  echo 'struct AppearancePreferences: Codable { var hideAmounts: Bool? = nil; var designEditorFavorites: [String]? = nil }'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
func result(_ command: FinamiCommand, _ d: Database) -> Database? {
    var copy = d
    do { try command.apply(to: &copy); try FinamiDatabaseSafety.validate(copy) } catch { return nil }
    // The same checks as every write of the store.
    guard finamiLinkedOperationsPreserved(before: d, after: copy),
          finamiPaymentIntegrityPreserved(beforeOperations: d.operations, beforeAccounts: d.accounts, beforeRecords: d.paidRecords ?? [],
                                          afterOperations: copy.operations, afterAccounts: copy.accounts, afterRecords: copy.paidRecords ?? []) else { return nil }
    // Through a file, as the app keeps it.
    return try! JSONDecoder().decode(Database.self, from: JSONEncoder().encode(copy))
}
let calendar = Calendar.current
let now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))
func days(_ n: Int, from date: Date = now) -> Date { calendar.date(byAdding: .day, value: n, to: date)! }
func payment(_ id: String, _ d: Database) -> FinamiPayment { finamiUpcomingPayments(d).first { $0.id == id }! }
func pay(_ id: String, _ op: Operation?, _ d: Database, unlinked: FinamiUnlinkedAnswer? = nil, separate: Set<FinamiSimilarRecord> = []) -> FinamiCommand {
    .confirmPayment(FinamiPaymentRequest(payment: payment(id, d), mode: op == nil ? .markOnly : .existing, paidDate: op?.date ?? now, accountID: "card",
                                         existing: op, separate: separate, unlinked: unlinked))
}
func canUndo(_ d: Database) -> Bool { finamiUndoablePayment(d.paidRecords!.last!.id, in: d) != nil }
/// The debit can be corrected: its account and amount change, and it can be removed.
func free(_ id: String, _ d: Database) -> Bool {
    guard let op = d.operations.first(where: { $0.id == id }) else { return false }
    var other = op; other.account = "other"; other.amount += 1
    return result(.saveOperation(other, currencies: ["other": "UAH"], learn: false, FinamiEditConflictGuard(saved: op)), d) != nil
        && result(.removeOperation(id, FinamiEditConflictGuard(saved: op)), d) != nil
}
let debit = Operation(id: "debit", kind: .expense, amount: 10_000, date: now.addingTimeInterval(-60), category: "Інше", note: "Test service", account: "card", importBatch: "file")
var empty = Database()
empty.accounts += [Account(id: "card", name: "Card", opening: 1_000_000), Account(id: "other", name: "Other", opening: 1_000_000)]
empty.operations = [debit]

// 1. A payment of a subscription (CW-5, AI3-33).
var plan = empty
let plain = SubscriptionRecord(id: "sub", name: "Test service", amount: 10_000, period: .month, next: days(-1))
plan.subscriptions = [plain]
plan.reminders = [PersonalReminder(id: "r", title: "Test service", date: days(5), linkedID: "sub"), PersonalReminder(id: "other", title: "Other", date: days(5))]
let paidPlan = result(pay("sub", debit, plan), plan)!
check(!free("debit", paidPlan), "a linked debit is still protected")
check(canUndo(paidPlan), "the payment of a subscription can be cancelled")
let undonePlan = result(.undoPayment(paidPlan.paidRecords![0].id), paidPlan)
check(undonePlan?.subscriptions == [plain] && undonePlan?.paidRecords?.isEmpty == true, "the date and the history are as before it")
check(undonePlan?.reminders?.sorted { $0.id < $1.id } == plan.reminders?.sorted { $0.id < $1.id }, "the reminders too")
check(undonePlan?.operations == [debit] && undonePlan.map { free("debit", $0) } == true, "the debit stays and can be corrected")
var renamed = paidPlan
renamed.subscriptions![0].name = "Renamed"; renamed.subscriptions![0].amount = 12_000
let undoneRenamed = result(.undoPayment(renamed.paidRecords![0].id), renamed)
check(undoneRenamed?.subscriptions?[0].name == "Renamed" && undoneRenamed?.subscriptions?[0].amount == 12_000 && undoneRenamed?.subscriptions?[0].next == plain.next,
      "a new name or price does not prevent it and is kept")
var redated = paidPlan
redated.subscriptions![0].next = days(3, from: redated.subscriptions![0].next)
check(!canUndo(redated), "a date chosen after the payment is never replaced")
let twicePlan = result(pay("sub", nil, paidPlan, separate: [FinamiSimilarRecord(paidPlan.paidRecords![0])]), paidPlan)
check(twicePlan.map { finamiUndoablePayment($0.paidRecords![0].id, in: $0) == nil && canUndo($0) } == true, "only the last payment can be cancelled")
let backOnce = twicePlan.flatMap { result(.undoPayment($0.paidRecords![1].id), $0) }
check(backOnce?.subscriptions == paidPlan.subscriptions && backOnce.map(canUndo) == true, "one after another")
var shortMonth = plan
shortMonth.subscriptions![0].next = calendar.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 12))!
let shortPaid = result(pay("sub", debit, shortMonth), shortMonth)!
check(shortPaid.subscriptions![0].billingDay == 31 && result(.undoPayment(shortPaid.paidRecords![0].id), shortPaid)?.subscriptions == shortMonth.subscriptions,
      "the last day of a short month returns too")

// 2. The debit is unlinked and the payment stays in the history.
let loose = result(.unlinkPayment(paidPlan.paidRecords![0].id), paidPlan)
check(loose?.subscriptions == paidPlan.subscriptions && loose?.reminders == paidPlan.reminders && loose?.operations == [debit], "unlinking changes neither the date nor the ledger")
check(loose?.paidRecords?.count == 1 && loose?.paidRecords?[0].operationID == nil && loose?.paidRecords?[0].accountID == nil, "the payment stays, without a debit")
check(loose.map { free("debit", $0) } == true, "and the debit can be corrected")
check(loose.map { result(.unlinkPayment($0.paidRecords![0].id), $0) == nil } == true, "it works only once")
if let loose {
    check(result(pay("sub", debit, loose), loose) == nil, "linking it again asks whether it is the same payment")
    let again = result(pay("sub", debit, loose, unlinked: .same(loose.subscriptions![0].payments[0])), loose)
    check(again?.subscriptions == loose.subscriptions && again?.paidRecords?.count == 1 && again?.paidRecords?[0].operationID == "debit", "and does not close a second period")
    check(result(.undoPayment(loose.paidRecords![0].id), loose)?.subscriptions == [plain], "the unlinked payment can still be cancelled")
}
// Records of older versions have nothing to return to, but their debit is not locked for ever.
var older = paidPlan
older.paidRecords![0].subscriptionUndo = nil
check(!canUndo(older) && result(.unlinkPayment(older.paidRecords![0].id), older).map { free("debit", $0) } == true, "a payment of an older version can be unlinked")
let text = String(decoding: try! JSONEncoder().encode(older.paidRecords!), as: UTF8.self)
check(!text.contains("subscriptionUndo"), "and its file does not change")

// 3. The subscription or the contract is removed (CW-5, CW-25).
let withoutPlan = result(.removeSubscription("sub", FinamiEditConflictGuard(saved: paidPlan.subscriptions![0])), paidPlan)!
check(withoutPlan.paidRecords?.count == 1 && !free("debit", withoutPlan), "removing a subscription changes nothing in the history on its own")
check(!canUndo(withoutPlan) && result(.unlinkPayment(withoutPlan.paidRecords![0].id), withoutPlan).map { free("debit", $0) } == true, "its debit can be unlinked")
for kind in [ObligationKind.recurring, .owe, .installment] {
    var base = empty
    let contract = Obligation(id: "debt", kind: kind, name: "Debt", target: 60_000, paid: 0, monthly: 10_000, due: days(-1))
    base.obligations = [contract]
    base.reminders = [PersonalReminder(id: "r", title: "Debt", date: days(5), linkedID: "debt")]
    let paid = result(pay("debt", debit, base), base)!
    let id = paid.paidRecords![0].id
    check(canUndo(paid), "\(kind): a payment can be cancelled")

    // 4. Only what the payment itself has changed is compared (AI3-34).
    var changed = paid
    changed.obligations[0].monthly = 12_000
    check(result(.undoPayment(id), changed).map { $0.obligations[0].monthly == 12_000 && $0.obligations[0].paid == 0 && $0.obligations[0].due == contract.due } == true, "\(kind): a new monthly amount is kept")
    changed = paid; changed.obligations[0].target = 70_000
    check(result(.undoPayment(id), changed).map { $0.obligations[0].target == 70_000 && $0.obligations[0].paid == 0 } == true, "\(kind): a new total is kept")
    changed = paid; changed.reminders! += [PersonalReminder(id: "new", title: "New", date: days(9), linkedID: "debt")]
    check(result(.undoPayment(id), changed)?.reminders.map { Set($0.map(\.id)) == ["r", "new"] && $0.first { $0.id == "new" }?.date == days(9) && $0.first { $0.id == "r" }?.date == days(5) } == true,
          "\(kind): a new reminder is kept, the old one returns")
    changed = paid; changed.reminders![0].title = "Mine"
    check(result(.undoPayment(id), changed)?.reminders.map { $0[0].title == "Mine" && $0[0].date == days(5) } == true, "\(kind): a renamed reminder keeps its name")
    changed = paid; changed.reminders![0].date = days(2)
    check(result(.undoPayment(id), changed)?.reminders?[0].date == days(2), "\(kind): a reminder moved by hand stays there")
    changed = paid; changed.reminders = []
    check(result(.undoPayment(id), changed)?.reminders?.isEmpty == true, "\(kind): a removed reminder does not return")
    changed = paid; changed.obligations[0].due = days(3, from: paid.obligations[0].due)
    check(!canUndo(changed), "\(kind): a date chosen after the payment is never replaced")
    let looseDebt = result(.unlinkPayment(id), changed)
    check(looseDebt?.obligations == changed.obligations && looseDebt.map { free("debit", $0) } == true, "\(kind): but its debit can be unlinked")
    changed = paid; changed.obligations[0].paid = 20_000
    check(!canUndo(changed), "\(kind): a paid amount typed by hand is never replaced")

    let removed = result(.removeObligation("debt", FinamiEditConflictGuard(saved: paid.obligations[0])), paid)!
    check(!free("debit", removed) && result(.unlinkPayment(id), removed).map { free("debit", $0) } == true, "\(kind): the debit of a removed contract can be unlinked")
    if kind == .installment {
        let restored = result(.restoreInstallment(paid.obligations[0]), removed)!
        check(result(.undoPayment(id), restored)?.obligations == [contract], "installment: from the archive the payment can be cancelled again")
    }
}
// A part of the amount, and then another monthly amount: the old part would not fit it.
var partial = empty
partial.obligations = [Obligation(id: "debt", kind: .installment, name: "Debt", target: 60_000, paid: 9_000, monthly: 19_000, due: days(-1), currentDuePaid: 9_000)]
var partlyPaid = result(pay("debt", debit, partial), partial)!
check(canUndo(partlyPaid), "the rest of a partly paid month can be cancelled")
partlyPaid.obligations[0].monthly = 5_000
check(!canUndo(partlyPaid), "but not after a new monthly amount")
// A total below what had been paid before.
var small = empty
small.obligations = [Obligation(id: "debt", kind: .owe, name: "Debt", target: 60_000, paid: 30_000, monthly: 10_000, due: days(-1))]
var smaller = result(pay("debt", debit, small), small)
if smaller == nil { // The debit can be a part of the paid amount: that question has its own test.
    smaller = result(.confirmPayment(FinamiPaymentRequest(payment: payment("debt", small), mode: .existing, paidDate: debit.date, accountID: "card", existing: debit, separate: [FinamiSimilarRecord(debit)])), small)
}
smaller!.obligations[0].target = 20_000
check(!canUndo(smaller!), "a contract is never returned above its total")

// A link to an amount that was already counted is only a link.
var counted = empty
counted.obligations = [Obligation(id: "debt", kind: .recurring, name: "Test service", target: 60_000, paid: 10_000, monthly: 10_000, due: days(20))]
counted.paidRecords = [FinamiPaidRecord(id: "h", paymentID: "debt", scheduledDate: debit.date, paidDate: debit.date, amount: 10_000, currency: "UAH", accountID: "card", operationID: "debit", historicalOnly: true)]
let uncounted = result(.unlinkPayment("h"), counted)
check(uncounted?.paidRecords?.isEmpty == true && uncounted?.obligations == counted.obligations, "a link to a counted payment disappears completely")

// 5. A statement with a debit of a removed subscription can be deleted (CW-27).
func removal(_ d: Database) -> FinamiBatchRemoval { FinamiBatchRemoval("file", operations: d.operations, linked: Set((d.paidRecords ?? []).compactMap(\.operationID))) }
check(removal(withoutPlan).blockedMessage?.contains("Відв’язати від оплати") == true, "the message names the action that exists")
check(result(.unlinkPayment(withoutPlan.paidRecords![0].id), withoutPlan).map { removal($0).blocked.isEmpty && removal($0).removed.count == 1 } == true, "and after it the statement can be deleted")

// 6. Reminders follow the date of the payment (AI3-45).
let own = PersonalReminder(id: "mine", title: "Two days before", date: days(8), linkedID: "x"), far = PersonalReminder(id: "far", title: "Week before", date: days(3), linkedID: "x")
let foreign = PersonalReminder(id: "foreign", title: "Other", date: days(8))
var contracts = empty
contracts.obligations = [Obligation(id: "x", kind: .recurring, name: "Rent", target: 60_000, paid: 0, monthly: 10_000, due: days(10))]
contracts.reminders = [own, far, foreign]
var plans = empty
plans.subscriptions = [SubscriptionRecord(id: "x", name: "Plan", amount: 10_000, period: .month, next: days(10))]
plans.reminders = [own, far, foreign]
func dates(_ d: Database?) -> [Date]? { d?.reminders?.sorted { $0.id < $1.id }.map(\.date) }  // far, foreign, mine
func moved(_ n: Int, move: Bool = true) -> [Database?] {
    var o = contracts.obligations[0], r = plans.subscriptions![0]
    o.due = days(n, from: o.due); r.next = days(n, from: r.next)
    return [result(.saveObligation(o, payment: nil, moveReminders: move, FinamiEditConflictGuard(saved: contracts.obligations[0])), contracts),
            result(.saveSubscription(r, moveReminders: move, FinamiEditConflictGuard(saved: plans.subscriptions![0])), plans)]
}
for (d, name) in zip(moved(7), ["contract", "subscription"]) { check(dates(d) == [days(10), days(8), days(15)], "\(name): a week later moves both reminders by a week") }
for (d, name) in zip(moved(-2), ["contract", "subscription"]) { check(dates(d) == [days(1), days(8), days(6)], "\(name): an earlier date moves them back") }
for (d, name) in zip(moved(-9), ["contract", "subscription"]) { check(dates(d) == [days(-6), days(8), days(-1)], "\(name): no reminder is lost when it is already past") }
for (d, name) in zip(moved(7, move: false), ["contract", "subscription"]) { check(dates(d) == [days(3), days(8), days(8)], "\(name): the person can leave them where they are") }
for (d, name) in zip(moved(0), ["contract", "subscription"]) { check(dates(d) == [days(3), days(8), days(8)], "\(name): without a new date nothing moves") }
// A payment entered in the editor moves the date, so it moves the reminders; cancelling returns both.
var typed = contracts.obligations[0]
typed.due = days(1, from: typed.due)
let beforeTyped = typed
check(finamiApplyEditorPayment(&typed, amount: 10_000), "a payment is typed in the editor")
let ledger = Operation(id: "typed", kind: .expense, amount: 10_000, date: now.addingTimeInterval(-30), category: "Інше", note: "Rent", account: "card")
let typedSaved = result(.saveObligation(typed, payment: FinamiEditorPayment(before: beforeTyped, operation: ledger), FinamiEditConflictGuard(saved: contracts.obligations[0])), contracts)!
let step = calendar.dateComponents([.day], from: calendar.startOfDay(for: beforeTyped.due), to: calendar.startOfDay(for: typed.due)).day!
check(dates(typedSaved) == [days(4 + step), days(8), days(9 + step)], "a payment from the editor moves the reminders with the date")
let typedBack = result(.undoPayment(typedSaved.paidRecords![0].id), typedSaved)
check(typedBack?.obligations == [beforeTyped] && dates(typedBack) == [days(4), days(8), days(9)], "cancelling it returns them to the chosen date")

// 7. A refund linked to the wrong purchase (NEW-103).
var shop = empty
shop.expenseCategories += ["Одяг", "Їжа", "Техніка"].filter { !shop.expenseCategories.contains($0) }
let buy = Operation(id: "buy", kind: .expense, amount: 5_000, date: days(-5), category: "Одяг", note: "Shop", account: "card")
let buy2 = Operation(id: "buy2", kind: .expense, amount: 5_000, date: days(-6), category: "Техніка", note: "Shop", account: "card")
let back = Operation(id: "back", kind: .refund, amount: 5_000, date: days(-1), category: "Їжа", note: "Shop", account: "card")
let credit = Operation(id: "back", kind: .unclassifiedCredit, amount: 5_000, date: days(-1), category: "Без категорії", note: "Shop", account: "card", bankType: "Повернення")
for original in [back, credit] {
    var d = shop; d.operations = [buy, buy2, original]
    check(finamiLinkRefund("back", to: "buy", in: &d.operations) && d.operations[2].kind == .refund && d.operations[2].category == "Одяг" && d.operations[2].refundOriginalID == "buy", "\(original.kind): a linked refund takes the category of its purchase")
    d = try! JSONDecoder().decode(Database.self, from: JSONEncoder().encode(d))
    let linked = d
    check(finamiUnlinkRefund("back", in: &d.operations) && d.operations[2] == original, "\(original.kind): unlinking returns the type and the category")
    d = linked; d.operations[2].category = "Техніка"
    check(finamiUnlinkRefund("back", in: &d.operations) && d.operations[2].category == "Техніка" && d.operations[2].kind == .refund && d.operations[2].refundOriginalID == nil, "\(original.kind): a category chosen later is kept")
    d = linked
    check(finamiLinkRefund("back", to: "buy2", in: &d.operations) && finamiUnlinkRefund("back", in: &d.operations) && d.operations[2] == original, "\(original.kind): also after another purchase")
    d = linked
    check(FinamiCategoryCore.edit(&d, income: false, old: "Одяг", new: "Речі") && finamiUnlinkRefund("back", in: &d.operations) && d.operations[2] == original, "\(original.kind): and after the category of the purchase was renamed")
}
var renamedOwn = shop; renamedOwn.operations = [buy, back]
_ = finamiLinkRefund("back", to: "buy", in: &renamedOwn.operations)
check(FinamiCategoryCore.edit(&renamedOwn, income: false, old: "Їжа", new: "Продукти для дому") && finamiUnlinkRefund("back", in: &renamedOwn.operations) && renamedOwn.operations[1].category == "Продукти для дому", "a renamed category does not return under its old name")
var oldLink = shop; var oldBack = back; oldBack.refundOriginalID = "buy"; oldBack.category = "Одяг"; oldLink.operations = [buy, oldBack]
check(finamiUnlinkRefund("back", in: &oldLink.operations) && oldLink.operations[1].refundOriginalID == nil && oldLink.operations[1].category == "Одяг", "a link of an older version is only removed")
check(!finamiUnlinkRefund("missing", in: &oldLink.operations) && !finamiLinkRefund("back", to: "missing", in: &oldLink.operations) && !finamiLinkRefund("buy", to: "back", in: &oldLink.operations), "an operation that is gone or is not a refund changes nothing")

// 6. A payment that was written by hand into the history of a subscription, without a debit.
var hand = SubscriptionRecord(id: "hand", name: "Test", amount: 100, period: .month, next: calendar.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 12))!)
let first = hand
for id in ["a", "b"] {
    let end = FinamiRecurrence.nextDue(after: hand.next, adding: hand.period.component, step: hand.period.step, day: hand.billingDay)!
    hand.billingDay = FinamiRecurrence.dayToKeep(hand.billingDay, for: hand.next)
    hand.payments.append(SubscriptionPayment(id: id, date: now, amount: 100, currency: "UAH", through: end)); hand.next = end
}
check(calendar.component(.day, from: hand.next) == 31 && hand.payments[0].through != hand.next, "two months by hand")
let one = finamiRemoveWrittenPayment("b", from: hand)
check(one?.payments.map(\.id) == ["a"] && one?.next == hand.payments[0].through, "the last one returns the date before it, also at the end of a short month")
let none = one.flatMap { finamiRemoveWrittenPayment("a", from: $0) }
check(none?.payments.isEmpty == true && none?.next == first.next, "and the first one the first date")
let middle = finamiRemoveWrittenPayment("a", from: hand)
check(middle?.payments.map(\.id) == ["b"] && middle?.next == hand.next, "an earlier entry goes without moving the date")
var movedDate = hand; movedDate.next = days(3, from: hand.next)
check(finamiRemoveWrittenPayment("b", from: movedDate)?.next == movedDate.next, "a date chosen later stays")
check(finamiRemoveWrittenPayment("missing", from: hand) == nil, "an unknown entry changes nothing")

if failures > 0 { print("FAILED: \(failures)"); exit(1) }
print("All payment corrections passed")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiCategoryCore.swift "$tmp/main.swift" -o "$tmp/undo"
"$tmp/undo"
