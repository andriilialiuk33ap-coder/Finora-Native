#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself.
if grep -rnE '(OpEditor|AccountEditor|SubscriptionEditor|ObligationEditor|ReminderEditor)\((original|a):' Finora --include='*.swift'; then
  echo "FAIL: every caller says whether a record is new or saved"; exit 1
fi
if grep -nE 'separate\.contains\(\$0\.id\)|ledger\.balance\(account\)' Finora/FinamiPaymentPlan.swift Finora/FinamiCaptureCore.swift Finora/FinamiCommands.swift; then
  echo "FAIL: compare complete records, and correct a balance at one moment"; exit 1
fi
if sed -n '/^private struct ScanBalanceReview/,/^}/p' Finora/FinamiScan.swift | grep 'visibleMoney' | grep -v 'accountMasked'; then
  echo "FAIL: every amount of this screen follows the privacy of its account"; exit 1
fi
echo "PASS: explicit modes, complete records, balances at one moment and private amounts"

source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every name, date and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
func result(_ command: FinamiCommand, _ d: Database) -> Database? {
    var copy = d
    do { try command.apply(to: &copy); return copy } catch { return nil }
}
func reason(_ command: FinamiCommand, _ d: Database) -> FinamiEditConflict? {
    var copy = d
    do { try command.apply(to: &copy); return nil } catch { return error as? FinamiEditConflict }
}
let day: TimeInterval = 86_400
let now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded()), tomorrow = now.addingTimeInterval(day)
let paid = now.addingTimeInterval(-3_600)
let card = Account(id: "card", name: "Card", opening: 100_000)
var base = Database()
base.accounts.append(card)

// 1. The bank shows 800 today, and 70 are planned for tomorrow: 800 today and 730 tomorrow.
func balance(_ d: Database, _ date: Date) -> Int64 {
    let account = d.accounts.first(where: { $0.id == "card" })!
    return FinamiLedgerIndex(operations: d.operations, accounts: d.accounts).balanceAt(account, date: date)
}
var planned = base
planned.operations = [Operation(id: "past", kind: .expense, amount: 3_000, date: paid, account: "card"),
                      Operation(id: "future", kind: .expense, amount: 7_000, date: tomorrow, account: "card")]
let corrected = result(.correctBalance(card, net: 80_000, date: now, limit: nil), planned)!
check(balance(corrected, now) == 80_000, "a later expense does not change the corrected balance today")
check(balance(corrected, tomorrow.addingTimeInterval(1)) == 73_000, "and is counted tomorrow")
let control = result(.reconcileAccount(card, FinamiBankBalance(net: 10_000, date: paid, estimated: false), available: nil), planned)!
let moved = result(.correctBalance(control.accounts[1], net: 80_000, date: now, limit: nil), control)!
check(balance(moved, now) == 80_000, "an account with a control balance is exact today too")
check(balance(moved, tomorrow.addingTimeInterval(1)) == 73_000, "and tomorrow")
var income = planned
income.operations[1].kind = .income
let withIncome = result(.correctBalance(card, net: 80_000, date: now, limit: nil), income)!
check(balance(withIncome, now) == 80_000 && balance(withIncome, tomorrow.addingTimeInterval(1)) == 87_000, "a later income works in the same way")

// 2. An answer about a similar operation belongs to what was on the screen.
base.obligations = [Obligation(id: "loan", kind: .installment, name: "Phone", target: 30_000, monthly: 10_000, due: paid)]
let similar = Operation(id: "similar", kind: .expense, amount: 10_000, date: paid, note: "Coffee Kyiv", account: "card")
var seen = base
seen.operations = [similar]
let payment = finamiUpcomingPayments(base).first(where: { $0.id == "loan" })!
let pay = FinamiCommand.confirmPayment(FinamiPaymentRequest(payment: payment, mode: .newOperation, paidDate: paid, accountID: "card", kind: .creditRepayment, separate: [FinamiSimilarRecord(similar)]))
let event = CapturedPayment(id: UUID().uuidString, date: paid, account: "card", currency: "UAH", minor: 10_000, merchant: "Shop", source: "Apple Pay", incoming: false, clearPurchase: true)
let purchase = FinamiCaptureBatch.operation(event, kind: .expense, in: base, rate: nil, category: { _, _ in "Без категорії" })!
let answer = FinamiCommand.answerCapture(FinamiCaptureAnswer(event: event, operation: purchase, separate: [FinamiSimilarRecord(similar)]))
check(result(pay, seen) != nil && result(answer, seen) != nil, "an operation that was seen and did not change stops nothing")
var changes: [(String, Operation)] = []
func change(_ name: String, _ update: (inout Operation) -> Void) {
    var copy = similar
    update(&copy)
    changes.append((name, copy))
}
change("seller") { $0.note = "Another shop" }
// The usual rule for names leaves out the city.
change("city in the name") { $0.note = "Coffee" }
change("date") { $0.date = paid.addingTimeInterval(-60) }
change("type") { $0.kind = .creditRepayment }
change("bank") { $0.sourceBank = "Test" }
for (name, operation) in changes {
    var d = base
    d.operations = [operation]
    check(reason(pay, d) != nil, "a changed \(name) needs a new answer for a payment")
    check(reason(answer, d) != nil, "a changed \(name) needs a new answer in the inbox")
}
var spaces = similar
spaces.note = " coffee   KYIV"
check(FinamiSimilarRecord(spaces) == FinamiSimilarRecord(similar), "capital letters and spaces do not matter")
var unnamed = similar
unnamed.note = ""
var category = unnamed
category.category = "Other"
check(FinamiSimilarRecord(unnamed) != FinamiSimilarRecord(category), "without a seller, the visible category matters")
let record = FinamiPaidRecord(id: "similar", paymentID: "loan", scheduledDate: paid, paidDate: paid, amount: 10_000, currency: "UAH", accountID: "card", operationID: nil)
var otherRecord = record
otherRecord.amount = 1
check(FinamiSimilarRecord(record) != FinamiSimilarRecord(otherRecord), "a changed payment record needs a new answer")
check(FinamiSimilarRecord(record) != FinamiSimilarRecord(similar), "a record and an operation are never the same")

// 3. A chosen operation is linked only as it was chosen.
let link = FinamiCommand.confirmPayment(FinamiPaymentRequest(payment: payment, mode: .existing, paidDate: paid, accountID: "card", existing: similar))
check(result(link, seen)!.paidRecords!.first!.operationID == "similar", "an unchanged operation is linked")
for (name, operation) in changes {
    var d = base
    d.operations = [operation]
    check(reason(link, d) == .changed, "an operation with a changed \(name) is not linked")
}
check(reason(link, base) == .removed, "neither is a removed one")
check(reason(.confirmPayment(FinamiPaymentRequest(payment: payment, mode: .existing, paidDate: paid, accountID: "card")), seen) != nil, "an operation has to be chosen")

// 4. A record that was removed before its editor opened does not come back.
let subscription = SubscriptionRecord(id: "music", name: "Music", amount: 5_000, next: paid)
let contract = base.obligations[0]
let reminder = PersonalReminder(id: "remind", title: "Phone", date: tomorrow)
let group = FinamiPartnerGroup(id: "group", name: "Partner", limit: 1_000)
let empty = Database()
check(reason(.saveSubscription(subscription, FinamiEditConflictGuard(FinamiEdit.saved(subscription))), empty) == .removed, "a removed subscription stays removed")
check(reason(.saveObligation(contract, payment: nil, FinamiEditConflictGuard(FinamiEdit.saved(contract))), empty) == .removed, "a removed contract")
check(reason(.saveAccount(card, balance: nil, FinamiEditConflictGuard(FinamiEdit.saved(card))), empty) == .removed, "a removed account")
check(reason(.saveOperation(similar, currencies: [:], learn: false, FinamiEditConflictGuard(FinamiEdit.saved(similar))), empty) == .removed, "a removed operation")
check(reason(.saveReminder(reminder, FinamiEditConflictGuard(FinamiEdit.saved(reminder))), empty) == .removed, "a removed reminder")
check(reason(.savePartnerGroup(group, FinamiEditConflictGuard(FinamiEdit.saved(group))), empty) == .removed, "a removed partner group")
// The hour is set here: a date between three and four in the morning is moved on purpose, so the test must not take it from the clock.
func new(at hour: Int) -> SubscriptionRecord { var r = subscription; r.next = Calendar.current.date(bySettingHour: hour, minute: 30, second: 0, of: now)!; return r }
func created(_ r: SubscriptionRecord) -> SubscriptionRecord { result(.saveSubscription(r, FinamiEditConflictGuard(FinamiEdit.new(r))), empty)!.subscriptions![0] }
let create = FinamiCommand.saveSubscription(subscription, FinamiEditConflictGuard(FinamiEdit.new(subscription)))
check(created(new(at: 12)) == new(at: 12), "a new record can still be created")
var moved4 = new(at: 3); moved4.next = Calendar.current.date(bySettingHour: 4, minute: 0, second: 0, of: now)!
check(created(new(at: 3)) == moved4, "a date in the hour of the clock change becomes four o'clock, and nothing else changes")
check(reason(create, result(create, empty)!) == .changed, "but only once")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/commands"
"$tmp/commands"

# The service lists: damaged files, failed writes and reminders after a damaged list.
{ echo 'import Foundation'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Reminder.swift"
cat > "$tmp/Harness.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
@MainActor final class Phone {
    var saved: [PersonalReminder] = []
    var notifications: [String: PersonalReminder] = [:]
}
@main struct Harness {
    @MainActor static func main() async throws {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: folder) }

        // A damaged file is not an empty list.
        let file = folder.appendingPathComponent("marks.json"), stored = FinamiLocalList(file: file)
        let broken = Data("broken".utf8)
        try broken.write(to: file)
        var thrown = false
        do { _ = try stored.read() } catch { thrown = true }
        check(thrown, "a damaged file is an error")
        let damaged = FinamiServiceList(file: file)
        let kept = try Data(contentsOf: stored.damagedFile)
        check(damaged.damaged && damaged.items.isEmpty && kept == broken, "it is reported and kept aside")
        check(damaged.save(["one"]), "new items can be written")
        let next = FinamiServiceList(file: file)
        check(next.damaged && next.items == ["one"], "the next process still knows about it until it was reported")
        next.forgetDamagedFile()
        let later = FinamiServiceList(file: file)
        check(next.damaged && !later.damaged && later.items == ["one"], "and only once")

        // A failed write keeps the items, and the next write repairs the file.
        try manager.removeItem(at: file)
        try manager.createDirectory(at: file.appendingPathComponent("inside"), withIntermediateDirectories: true)
        check(!later.save(["one", "two"]) && later.writeFailed && later.items == ["one", "two"], "a failed write is reported and loses nothing in memory")
        later.retry()
        check(later.writeFailed, "a retry can fail too")
        try manager.removeItem(at: file)
        later.retry()
        let repaired = try stored.read()
        check(!later.writeFailed && repaired == ["one", "two"], "a later write saves all items")
        check(later.save([]) && !manager.fileExists(atPath: file.path), "an empty list has no file")

        // Reminders after a damaged list: only those that have notifications here are compared.
        check(finamiReminderID(request: "izanami.reminder.a") == "a", "a notification names its reminder")
        check(finamiReminderID(request: "izanami.reminder.a.month4") == "a" && finamiReminderID(request: "izanami.reminder.a.february0") == "a", "so do those of short months")
        check(finamiReminderID(request: "finami-wallet-amount") == nil && finamiReminderID(request: "izanami.reminder.") == nil, "other notifications do not")
        let soon = Date().addingTimeInterval(3_600)
        let changed = PersonalReminder(id: "changed", title: "New", date: soon), absent = PersonalReminder(id: "absent", title: "Absent", date: soon)
        let phone = Phone()
        phone.saved = [changed, absent]
        phone.notifications = ["changed": PersonalReminder(id: "changed", title: "Old", date: soon), "removed": PersonalReminder(id: "removed", title: "Removed", date: soon)]
        let reminders = folder.appendingPathComponent("reminders.json")
        try broken.write(to: reminders)
        var questions = 0, reports = 0
        let sync = FinamiReminderSync(
            center: FinamiReminderCenter(allow: { asks in if asks { questions += 1 } }, set: { phone.notifications[$0.id] = $0 },
                                         clear: { phone.notifications[$0] = nil }, shown: { Set(phone.notifications.keys) }),
            list: FinamiServiceList(file: reminders), saved: { phone.saved }, report: { _ in reports += 1 })
        check(sync.listDamaged, "the damaged list is known")
        await sync.start().value
        check(phone.notifications == ["changed": changed], "an old notification is updated, a removed one is cleared, and nothing else is scheduled")
        check(sync.waitingCount == 0 && questions == 0 && reports == 0, "without a question or a message")
        check(!manager.fileExists(atPath: FinamiLocalList(file: reminders).damagedFile.path), "then the damaged file is not needed")
        sync.request(["changed", "absent"])
        await sync.start().value
        check(phone.notifications == ["changed": changed, "absent": absent] && questions == 2, "a person can set all reminders on this iPhone")
    }
}
SWIFT
swiftc -swift-version 5 "$tmp/Reminder.swift" Finora/FinamiLocalList.swift Finora/FinamiReminderSaving.swift "$tmp/Harness.swift" -o "$tmp/lists"
"$tmp/lists"
