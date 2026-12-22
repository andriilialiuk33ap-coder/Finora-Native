#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself.
if grep -rnE '\.(confirmPayment|undoObligationPayment|finishCapture)\(payment|undoObligationPayment\(|finishCapture\(' Finora --include='*.swift'; then
  echo "FAIL: payments and answers from the inbox are commands"; exit 1
fi
if grep -rnE 'allowSeparate|acceptNew|separatePayment *= *(true|false)' Finora --include='*.swift'; then
  echo "FAIL: a separate payment names the similar records that were seen"; exit 1
fi
for file in FinamiEditConflict FinamiCommands FinamiPaymentPlan FinamiCaptureCore FinamiCategoryRule; do
  if grep -nE 'import (SwiftUI|UIKit)|[^A-Za-z]Store[^A-Za-z.]*\(|@MainActor' "Finora/$file.swift"; then
    echo "FAIL: $file must work without screens and without Store"; exit 1
  fi
done
echo "PASS: payments and the inbox use commands, and their code needs no screen"

source Tests/model-safety-fixture.sh
# The real reminder and capture settings instead of the short ones of the fixture.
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
func refused(_ command: FinamiCommand, _ d: Database) -> Bool {
    if case .related(let text)? = reason(command, d) { return !text.isEmpty }
    return false
}
let hour: TimeInterval = 3_600
// Whole seconds, so differences between dates are exact.
let paid = Date(timeIntervalSinceReferenceDate: (Date().timeIntervalSinceReferenceDate - 5 * hour).rounded())

// Confirming a payment.
let card = Account(id: "card", name: "Card", opening: 1_000_000)
let loan = Obligation(id: "loan", kind: .installment, name: "Phone", target: 30_000, monthly: 10_000, due: paid)
var base = Database()
base.accounts.append(card)
base.obligations = [loan]
base.subscriptions = [SubscriptionRecord(id: "music", name: "Music", amount: 5_000, next: paid)]
base.reminders = [PersonalReminder(id: "remind", title: "Phone", date: paid.addingTimeInterval(-hour), linkedID: "loan")]
func payment(_ id: String, _ d: Database) -> FinamiPayment { finamiUpcomingPayments(d).first(where: { $0.id == id })! }
func request(_ id: String, _ mode: FinamiPaymentMode, existing: Operation? = nil, separate: [Operation] = []) -> FinamiPaymentRequest {
    FinamiPaymentRequest(payment: payment(id, base), mode: mode, paidDate: paid, accountID: "card", existing: existing, kind: .creditRepayment, separate: Set(separate.map { FinamiSimilarRecord($0) }))
}
let pay = request("loan", .newOperation)
let done = result(.confirmPayment(pay), base)!
check(done.obligations[0].remaining == 20_000 && done.obligations[0].due > paid, "a payment moves the schedule")
check(done.operations.count == 1 && done.operations[0].account == "card" && done.operations[0].amount == 10_000, "records its operation")
check(done.paidRecords!.map(\.id) == [pay.id] && done.paidRecords![0].operationID == done.operations[0].id, "its history")
let distance = done.reminders![0].date.timeIntervalSince(done.obligations[0].due)
check(done.reminders!.count == 1 && distance == -hour, "and the reminder at the same distance")
check(refused(.confirmPayment(pay), done), "the same request cannot be recorded twice")
check(refused(.confirmPayment(request("loan", .newOperation)), done), "neither can a new request for the old payment")

// While the command waits, Apple Pay records the same purchase.
let captured = Operation(id: "captured", kind: .expense, amount: 10_000, date: paid, note: "Shop", account: "card", captureSource: "Apple Pay")
var later = base
later.operations = [captured]
check(refused(.confirmPayment(pay), later), "a similar operation that came later stops the payment")
let seen = request("loan", .newOperation, separate: [captured])
check(result(.confirmPayment(seen), later)!.operations.count == 2, "an operation that was seen and called different does not")
var another = later
another.operations.append(Operation(id: "newer", kind: .expense, amount: 10_000, date: paid, account: "card"))
check(refused(.confirmPayment(seen), another), "but one more similar operation does")
let existing = result(.confirmPayment(request("loan", .existing, existing: captured)), another)!
check(existing.operations.count == 2 && existing.paidRecords![0].operationID == "captured", "an existing operation is linked without a second one")
var removed = another
removed.operations.removeFirst()
check(reason(.confirmPayment(request("loan", .existing, existing: captured)), removed) == .removed, "a removed operation cannot be linked")
check(result(.confirmPayment(request("loan", .markOnly)), later)!.operations == [captured], "marking as paid changes no operation")

// The payment itself changed.
var moved = base
moved.obligations[0].due = paid.addingTimeInterval(-hour)
check(refused(.confirmPayment(pay), moved), "another date stops the payment")
var yearly = base
yearly.subscriptions![0].period = .year
let subscribe = request("music", .newOperation)
check(refused(.confirmPayment(subscribe), yearly), "so does another period with the same date and amount")
let subscribed = result(.confirmPayment(subscribe), base)!
check(subscribed.subscriptions![0].payments.count == 1 && subscribed.subscriptions![0].next > paid, "a subscription moves one period")
var nextBase = subscribed
nextBase.operations = []
let next = payment("music", nextBase)
let again = FinamiPaymentRequest(payment: next, mode: .markOnly, paidDate: paid)
check(refused(.confirmPayment(again), nextBase), "a recent payment of a subscription needs an answer")
var knowing = again
knowing.separate = [FinamiSimilarRecord(nextBase.paidRecords![0])]
check(result(.confirmPayment(knowing), nextBase)!.paidRecords!.count == 2, "which names the recorded payment")
check(knowing.id == again.id, "a changed request is still the same request")
var broken = base
broken.obligations[0].confirmedSchedule = [FinamiScheduleRow(date: paid, amount: 2_500)]
let brokenPayment = payment("loan", broken)
check(refused(.confirmPayment(FinamiPaymentRequest(payment: brokenPayment, mode: .markOnly, paidDate: paid)), broken), "a schedule that cannot move is an error, not silence")
var dollars = base
dollars.accounts.append(Account(id: "usd", name: "Dollars", opening: 1_000_000, currency: "USD"))
dollars.subscriptions = [SubscriptionRecord(id: "cloud", name: "Cloud", amount: 1_000, currency: "USD", next: paid)]
let cloud = FinamiPaymentRequest(payment: payment("cloud", dollars), mode: .newOperation, paidDate: paid, accountID: "usd", kind: .expense)
check(refused(.confirmPayment(cloud), dollars), "a payment in dollars needs a rate")
dollars.currencyPreferences = CurrencyPreferences(usdRate: "40")
let older = result(.confirmPayment(cloud), dollars)!.operations.last!
dollars.currencyPreferences = CurrencyPreferences(usdRate: "50")
let newer = result(.confirmPayment(cloud), dollars)!.operations.last!
check(older.amount == 40_000 && newer.amount == 50_000 && newer.sourceMinor == 1_000, "and uses the newest one")

// An operation from its editor becomes the payment.
let draft = Operation(id: "draft", kind: .creditRepayment, amount: 10_000, date: paid, note: "Loan", account: "card")
let editor = FinamiEditConflictGuard(FinamiEdit.saved(draft))
let linkRequest = FinamiPaymentRequest(payment: payment("loan", base), mode: .newOperation, paidDate: paid, accountID: "card", kind: .creditRepayment, draft: draft)
let link = FinamiCommand.linkPayment(linkRequest, currencies: ["card": "UAH"], editor)
var saved = base
saved.operations = [draft]
guard let linked = result(link, saved) else {
    fatalError("First debit on an unpaid installment was rejected: \(String(describing: reason(link, saved)))")
}
check(linked.operations == [draft] && linked.paidRecords![0].operationID == "draft", "the edited operation is the payment")
var changedDraft = saved
changedDraft.operations[0].note = "Changed elsewhere"
check(reason(link, changedDraft) == .changed, "an old draft cannot replace a newer operation through a payment")
check(reason(link, base) == .removed, "or bring back a removed one")
var otherCurrency = saved
otherCurrency.accounts[1].currency = "USD"
check(refused(link, otherCurrency), "and its amounts belong to the currencies of its accounts")

// Undo.
let undo = FinamiCommand.undoPayment(pay.id)
let undone = result(undo, done)!
check(undone.obligations == [loan] && undone.paidRecords!.isEmpty && undone.operations == done.operations, "undo restores the schedule and keeps the operation")
check(undone.reminders! == base.reminders!, "and the reminder")
check(refused(undo, undone), "it works only once")
let second = FinamiPaymentRequest(payment: payment("loan", done), mode: .markOnly, paidDate: paid)
let twice = result(.confirmPayment(second), done)!
check(refused(undo, twice), "only the last payment can be undone")
check(result(.undoPayment(second.id), twice)!.obligations == done.obligations, "the last one can")
var editedReminder = done
editedReminder.reminders![0].title = "Changed"
// 22.12.2026: a reminder edited later no longer locks the payment (AI3-34). Its date returns, its new title stays.
let undoneEdited = result(undo, editedReminder)!
check(undoneEdited.obligations == [loan] && undoneEdited.reminders!.map(\.title) == ["Changed"] && undoneEdited.reminders![0].date == base.reminders![0].date, "a changed reminder is not replaced")

// Answers from the inbox.
let event = CapturedPayment(id: UUID().uuidString, date: paid, account: "card", currency: "UAH", minor: 10_000, merchant: "Shop", source: "Apple Pay", incoming: false, clearPurchase: true)
func operation(_ e: CapturedPayment, _ d: Database) -> Operation {
    FinamiCaptureBatch.operation(e, kind: .expense, in: d, rate: nil, category: { _, _ in "Без категорії" })!
}
let purchase = operation(event, base)
let answer = FinamiCaptureAnswer(event: event, operation: purchase)
let answered = result(.answerCapture(answer), base)!
check(answered.operations == [purchase] && answered.captureHandled! == [event.id], "an answer records its operation")
check(refused(.answerCapture(answer), answered), "only once")
check(refused(.answerCapture(FinamiCaptureAnswer(event: event, operation: nil)), answered), "a recorded event cannot be dismissed later")
let dismissed = result(.answerCapture(FinamiCaptureAnswer(event: event, operation: nil)), base)!
check(dismissed.operations.isEmpty && dismissed.captureHandled! == [event.id], "a dismissed event records nothing")
check(refused(.answerCapture(answer), later), "a similar operation that came later stops the answer")
let different = FinamiCaptureAnswer(event: event, operation: purchase, separate: [FinamiSimilarRecord(captured)])
check(result(.answerCapture(different), later)!.operations.count == 2, "one that was seen does not")
check(refused(.answerCapture(different), another), "but one more does")
var message = event
message.messageFingerprint = "same text"
var handled = base
handled.captureMessageFingerprints = ["same text"]
check(refused(.answerCapture(FinamiCaptureAnswer(event: message, operation: purchase)), handled), "a repeated message needs an answer")
check(result(.answerCapture(FinamiCaptureAnswer(event: message, operation: purchase, repeated: true)), handled) != nil, "and can be accepted")
var noCard = base
noCard.accounts.removeLast()
check(refused(.answerCapture(answer), noCard), "a removed account stops the answer")

// One tap repeats an earlier answer only while it is still the suggestion.
var lessons: [String: FinamiCaptureLesson] = [:]
let taught = Operation(id: "taught", kind: .expense, amount: 1, date: paid, category: base.expenseCategories[0], account: "card")
FinamiCaptureLearning.remember(event, operation: taught, in: &lessons, now: paid)
var learned = base
learned.captureLessons = FinamiCaptureLessons(lessons)
let rule = FinamiCategoryRule(learned)
let ready = FinamiCaptureBatch.suggested(event, in: learned, rate: nil, category: { rule.category($0, kind: $1) })!
check(ready.operation.category == base.expenseCategories[0] && ready.confirmations == 1, "a lesson completes the event")
let quick = FinamiCommand.answerCapture(FinamiCaptureAnswer(event: ready.event, operation: ready.operation, remember: true, suggestion: (received: event, shown: ready)))
let taken = result(quick, learned)!
check(taken.operations == [ready.operation] && taken.captureLessons!.items.values.first!.confirmations == 2, "it is saved and counted")
FinamiCaptureLearning.remember(event, operation: taught, in: &lessons, now: paid)
var counted = learned
counted.captureLessons = FinamiCaptureLessons(lessons)
check(result(quick, counted) != nil, "another answer with the same result does not stop it")
var otherLesson: [String: FinamiCaptureLesson] = [:]
var relearned = taught
relearned.category = base.expenseCategories[1]
FinamiCaptureLearning.remember(event, operation: relearned, in: &otherLesson, now: paid)
var changedLesson = learned
changedLesson.captureLessons = FinamiCaptureLessons(otherLesson)
check(refused(quick, changedLesson), "another category does")
var forgotten = learned
forgotten.captureLessons = nil
check(refused(quick, forgotten), "and so does a removed lesson")

// The archive.
var archived = base
check(finamiRemoveInstallment("loan", from: &archived), "an installment is archived")
let restore = FinamiCommand.restoreInstallment(loan)
check(result(restore, archived)!.obligations == [loan], "it can be restored")
check(reason(restore, result(restore, archived)!) == .removed, "only once")
var changedArchive = archived
changedArchive.removedInstallments![0].paid = 5
check(reason(restore, changedArchive) == .changed, "and only as it was shown")

// B137: permanent deletion of an archived installment preserves every financial record.
var paidArchive = done
check(finamiRemoveInstallment("loan", from: &paidArchive), "B137 archive a contract with a real payment")
let archivedContract = paidArchive.removedInstallments![0]
let purge = FinamiCommand.purgeInstallment(archivedContract)
let purged = result(purge, paidArchive)!
let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
check(purged.removedInstallments!.isEmpty && purged.obligations == paidArchive.obligations, "B137 removes only archived contract")
check(purged.operations == paidArchive.operations && purged.accounts == paidArchive.accounts, "B137 keeps operations and accounts unchanged")
let retainedHistory = try encoder.encode(purged.paidRecords) == encoder.encode(paidArchive.paidRecords)
check(retainedHistory, "B137 preserves paid records byte for byte")
check(finamiPaymentIntegrityIssues(operations: purged.operations, accounts: purged.accounts, records: purged.paidRecords ?? []).isEmpty, "B137 preserves payment link integrity")
check(result(purge, purged) == nil && result(purge, done) == nil, "B137 cannot delete twice or delete an active contract")
var stale = paidArchive; stale.removedInstallments![0].name += " changed"
check(reason(purge, stale) == .changed, "B137 rejects stale confirmation")
var fullyPaidArchive = paidArchive; fullyPaidArchive.removedInstallments![0].paid = archivedContract.target
check(result(.purgeInstallment(fullyPaidArchive.removedInstallments![0]), fullyPaidArchive)?.removedInstallments?.isEmpty == true, "B137 allows fully paid archive deletion")
check(finamiUndoablePayment(pay.id, in: purged) == nil, "B137 no undo of a permanently deleted schedule")

// Balances. Operations that were saved before the command belong to the calculation.
var spent = base
spent.operations.append(Operation(id: "spent", kind: .expense, amount: 7_000, date: paid, account: "card"))
func balance(_ d: Database) -> Int64 {
    let account = d.accounts.first(where: { $0.id == "card" })!
    return FinamiLedgerIndex(operations: d.operations, accounts: d.accounts).balance(account)
}
let now = Date()
let reconcile = FinamiCommand.reconcileAccount(card, FinamiBankBalance(net: 50_000, date: now, estimated: true), available: 60_000)
let reconciled = result(reconcile, spent)!
check(balance(reconciled) == 50_000 && balance(result(reconcile, base)!) == 50_000, "a control balance is exact with every journal")
check(reconciled.accounts[1].reconciliationEstimated == true && reconciled.balanceObservations!["card"]!.available == 60_000, "with its details")
check(reason(reconcile, reconciled) == .changed, "a changed account stops it")
let correct = FinamiCommand.correctBalance(card, net: 80_000, date: now, limit: nil)
check(balance(result(correct, spent)!) == 80_000 && balance(result(correct, base)!) == 80_000, "a screenshot corrects an account without a control balance")
check(result(correct, spent)!.accounts[1].reconciliationDate == nil, "and adds none")
let controlled = reconciled.accounts[1]
var onlyOpening = reconciled
onlyOpening.accounts[1].opening = 80_000
check(balance(onlyOpening) == 50_000, "with a control balance, another opening balance changes nothing")
let fixed = result(.correctBalance(controlled, net: 80_000, date: now.addingTimeInterval(1), limit: 5_000), reconciled)!
check(balance(fixed) == 80_000 && fixed.accounts[1].creditLimit == 5_000, "so the control balance is corrected")
check(refused(.correctBalance(card, net: 999_999_999_999_999, date: now, limit: nil), base), "a sum that is too large is refused")

// New operations of one action.
let exchange = [Operation(id: "x1", kind: .transfer, amount: 1_000, date: paid, account: cash, destination: "card"), Operation(id: "x2", kind: .expense, amount: 10, date: paid, account: cash)]
let add = FinamiCommand.addOperations(exchange, currencies: [cash: "UAH", "card": "UAH"])
check(result(add, base)!.operations == exchange, "an exchange is added with its fee")
check(reason(add, result(add, base)!) == .changed, "only once")
check(refused(.addOperations(exchange, currencies: [cash: "USD"]), base), "and only for the currencies of its accounts")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/commands"
"$tmp/commands"
