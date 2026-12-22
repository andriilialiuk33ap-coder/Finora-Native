#!/usr/bin/env bash
# 2026-12-14: a payment written into the history of a subscription by hand has already moved its next date. Linking the
# real debit to it must not move the date again. All data is invented. The manual step does what SubscriptionEditor does.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
# ChatGPT, 16.12: every switch «окрема оплата» leaves out a marked payment that the question already covers, in the payment
# sheet and in the operation editor alike, as finamiConfirmPayment does. The views do not compile here, so the source is read.
for view in Finora/FinamiPayments.swift Finora/FinamiOperations.swift; do
  grep -q 'let asked = .*finamiAskedMarkedRecords(' "$view" && grep -q 'filter { !asked.contains($0.id) }' "$view" \
    || { echo "FAIL: $view lists a marked payment in its separate-payment switch"; exit 1; }
done
echo "PASS: both separate-payment switches leave marked payments to the question"
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
func refused(_ label: String, saying text: String = "", _ action: () throws -> Void) {
    do { try action() } catch {
        precondition(text.isEmpty || error.localizedDescription.contains(text), label + ": " + error.localizedDescription)
        print("PASS: " + label); return
    }
    preconditionFailure(label)
}
let calendar = Calendar.current
let today = calendar.startOfDay(for: Date()).addingTimeInterval(60)
func days(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today)! }
let card = Account(id: "card", name: "Test card", opening: 100_000), other = Account(id: "other", name: "Other card", opening: 100_000)
let charge = Operation(id: "charge", kind: .expense, amount: 19900, date: today, note: "TEST SERVICE", account: card.id)

func start(period: SubscriptionPeriod = .month, operations: [Operation] = [charge]) -> Database {
    var d = Database()
    d.accounts = [card, other]; d.operations = operations
    d.subscriptions = [SubscriptionRecord(id: "sub", name: "Test sub", amount: 19900, period: period, next: today)]
    d.reminders = [PersonalReminder(title: "Test sub", date: days(20), linkedID: "sub"), PersonalReminder(title: "Other", date: days(3))]
    return d
}
func byHand(_ d: inout Database, date: Date = today) throws {
    let opened = d.subscriptions![0]
    var r = opened
    let end = FinamiRecurrence.nextDue(after: r.next, adding: r.period.component, step: r.period.step, day: r.billingDay)!
    r.billingDay = FinamiRecurrence.dayToKeep(r.billingDay, for: r.next)
    r.payments.append(.init(date: date, amount: r.amount, currency: r.currency, through: end)); r.next = end
    try FinamiCommand.saveSubscription(r, FinamiEditConflictGuard(saved: opened)).apply(to: &d)
}
func request(_ d: Database, _ mode: FinamiPaymentMode, _ answer: FinamiUnlinkedAnswer? = nil, existing: Operation? = charge, date: Date = today,
             separate: Set<FinamiSimilarRecord> = [], searchDays: Int = 7) -> FinamiPaymentRequest {
    FinamiPaymentRequest(payment: finamiUpcomingPayments(d).first { $0.id == "sub" }!, mode: mode, paidDate: date, accountID: card.id,
                         existing: mode == .existing ? existing : nil, searchDays: searchDays, separate: separate, unlinked: answer)
}
func apply(_ r: FinamiPaymentRequest, _ d: inout Database) throws { try FinamiCommand.confirmPayment(r).apply(to: &d) }
func spent(_ d: Database) -> Int64 { d.operations.filter { $0.account == card.id }.reduce(0) { $0 + $1.amount } }
func reminders(_ d: Database) -> [Date] { (d.reminders ?? []).map(\.date) }
func found(_ d: Database, _ date: Date = today) -> [SubscriptionPayment] { finamiUnlinkedPayments(subscription: "sub", currency: "UAH", amount: 19900, date: date, in: d) }

// Without an answer nothing is linked, in every mode.
var manual = start(); try byHand(&manual)
let once = manual.subscriptions![0]
check(found(manual).count == 1 && once.payments.count == 1 && manual.paidRecords == nil, "a manual entry is waiting for its debit")
for mode in FinamiPaymentMode.allCases {
    var d = manual; if mode == .newOperation { d.operations = [] }
    refused("no answer is refused: " + mode.rawValue, saying: "вже є така оплата") { try apply(request(d, mode), &d) }
}

// The same payment: the existing debit.
var linked = manual
let same = FinamiUnlinkedAnswer.same(found(manual)[0])
let first = request(manual, .existing, same)
try apply(first, &linked)
check(linked.subscriptions == manual.subscriptions && reminders(linked) == reminders(manual), "the date, the history and the reminders do not move")
check(linked.paidRecords?.count == 1 && linked.paidRecords![0].id == once.payments[0].id && linked.paidRecords![0].operationID == "charge", "one record shares the identifier of the entry")
check(linked.paidRecords![0].scheduledDate == today && linked.operations == manual.operations, "the record belongs to the closed period, the ledger is unchanged")
check(found(linked).isEmpty, "the entry is not offered again")
refused("the same request twice", saying: "вже") { try apply(first, &linked) }
refused("the same debit for another period") { var d = linked; try apply(request(d, .existing), &d) }
check(finamiPaymentIntegrityIssues(operations: linked.operations, accounts: linked.accounts, records: linked.paidRecords!).isEmpty, "the link passes the integrity check")

// The same payment: a new debit.
var created = manual; created.operations = []
try apply(request(created, .newOperation, same), &created)
check(created.operations.count == 1 && spent(created) == 19900 && created.subscriptions == manual.subscriptions, "one expense is added, the date stays")
check(created.paidRecords?.count == 1 && created.paidRecords![0].operationID == created.operations[0].id, "the new expense is linked at once")
var doubled = manual
refused("a similar debit still has to be reviewed", saying: "схоже списання") { try apply(request(doubled, .newOperation, same), &doubled) }

// The same payment: marking it only would record it twice.
refused("mark only never repeats the entry", saying: "вже записано") { var d = manual; try apply(request(d, .markOnly, same), &d) }

// The editor of an operation uses the same rule.
var edited = manual
let payment = finamiUpcomingPayments(edited).first { $0.id == "sub" }!
func fromEditor(_ answer: FinamiUnlinkedAnswer?) -> FinamiCommand {
    let r = FinamiPaymentRequest(payment: payment, mode: .newOperation, paidDate: charge.date, accountID: card.id, kind: .expense, amount: 19900, unlinked: answer, draft: charge)
    return .linkPayment(r, currencies: [card.id: "UAH"], FinamiEditConflictGuard(saved: charge))
}
refused("the operation editor asks too", saying: "вже є така оплата") { var d = edited; try fromEditor(nil).apply(to: &d) }
try fromEditor(same).apply(to: &edited)
check(edited.operations.count == 1 && edited.subscriptions == manual.subscriptions && edited.paidRecords?.count == 1, "the operation editor links without another period")

// Another payment closes one more period.
for mode in FinamiPaymentMode.allCases {
    var d = manual; if mode == .newOperation { d.operations = [] }
    try apply(request(d, mode, .different(found(d))), &d)
    let r = d.subscriptions![0]
    check(r.payments.count == 2 && r.next > once.next && d.paidRecords?.count == 1 && r.payments[1].id == d.paidRecords![0].id, "another payment closes one more period: " + mode.rawValue)
    // A payment only marked as paid waits for its debit as well (16.12).
    let waiting = mode == .markOnly ? [once.payments[0], r.payments[1]] : [once.payments[0]]
    check(Set(found(d).map(\.id)) == Set(waiting.map(\.id)), "the first entry still waits for its debit: " + mode.rawValue)
}

// Two real payments of one day, and the person chooses which of them the debit is.
var two = start(); try byHand(&two); try byHand(&two)
check(found(two).count == 2, "both entries are offered")
refused("an answer about one of them is not enough", saying: "вже є така оплата") { var d = two; try apply(request(d, .existing, .different([found(two)[0]])), &d) }
let second = two.subscriptions![0].payments[1]
try apply(request(two, .existing, .same(second)), &two)
check(two.subscriptions![0].payments.count == 2 && found(two) == [two.subscriptions![0].payments[0]] && two.paidRecords![0].id == second.id, "only the chosen entry is linked")

// Older databases: a record and its entry have different identifiers, but the same date and sum.
var old = start()
try apply(request(old, .existing), &old)
check(old.paidRecords![0].id == old.subscriptions![0].payments[0].id, "a new link shares the identifier")
old.subscriptions![0].payments[0].id = "old-entry"
check(found(old).isEmpty, "an old link is recognized without changing it")
old.subscriptions![0].payments.append(.init(id: "by-hand", date: today, amount: 19900, currency: "UAH", through: days(60)))
check(found(old).map(\.id) == ["by-hand"], "one record explains only one of two equal entries")

// Weekly: the statement offers such a debit, because the next date is only a week away.
var weekly = start(period: .week); try byHand(&weekly)
let week = weekly.subscriptions![0].next
try apply(request(weekly, .existing, .same(found(weekly)[0])), &weekly)
check(weekly.subscriptions![0].next == week && calendar.isDate(week, inSameDayAs: days(7)), "a weekly subscription stays on its next week")

// The answer belongs to what was on the screen.
var altered = manual; altered.subscriptions![0].payments[0].amount = 18900
refused("the entry has changed since the question", saying: "змінено або прив’язано") { try apply(request(altered, .existing, same), &altered) }
var moved = manual; moved.operations[0].note = "OTHER SERVICE"
refused("the debit has changed since it was chosen") { try apply(request(moved, .existing, same), &moved) }

// Another sum or an older date is not this payment, and the real date of the debit counts.
var far = start(operations: [Operation(id: "charge", kind: .expense, amount: 19900, date: days(-20), note: "TEST SERVICE", account: card.id)])
try byHand(&far)
check(found(far, days(-20)).count == 1 && found(far, days(-7)).count == 1, "however far the debit is, only a person can say")
refused("a debit three weeks away needs an answer", saying: "вже є така оплата") { var d = far; try apply(request(d, .existing, existing: d.operations[0], searchDays: 30), &d) }
try apply(request(far, .existing, .different(found(far, days(-20))), existing: far.operations[0], searchDays: 30), &far)
check(far.subscriptions![0].payments.count == 2, "a debit of another month is another payment after the answer")
var price = manual; price.subscriptions![0].payments[0].amount = 18900
check(found(price).isEmpty, "another sum is not guessed")

// The agreed day of the month.
var monthEnd = SubscriptionRecord(id: "sub", name: "Test sub", amount: 19900, next: calendar.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 12))!)
let january = monthEnd.next
var ends = start(operations: [Operation(id: "charge", kind: .expense, amount: 19900, date: january, note: "TEST SERVICE", account: card.id)])
ends.subscriptions = [monthEnd]; try byHand(&ends, date: january)
monthEnd = ends.subscriptions![0]
try apply(request(ends, .existing, .same(monthEnd.payments[0]), existing: ends.operations[0], date: january), &ends)
check(ends.paidRecords![0].scheduledDate == january && ends.subscriptions == [monthEnd], "31 January keeps its day")

// ChatGPT, 16.12: a payment only marked as paid, then its debit linked. It closed a second period and wrote a second
// payment for one debit. Now the marked payment waits for its debit like an entry written by hand.
var marked = start()
try apply(request(marked, .markOnly), &marked)
let markedOnce = marked.subscriptions![0]
check(marked.paidRecords?.count == 1 && marked.paidRecords![0].operationID == nil && found(marked).count == 1, "a payment marked as paid waits for its debit")
refused("its debit without an answer is refused", saying: "вже є така оплата") { var d = marked; try apply(request(d, .existing), &d) }
var markedLinked = marked
try apply(request(marked, .existing, .same(found(marked)[0])), &markedLinked)
check(markedLinked.subscriptions == marked.subscriptions && reminders(markedLinked) == reminders(marked), "its debit does not close another period")
check(markedLinked.paidRecords?.count == 1 && markedLinked.paidRecords![0].id == marked.paidRecords![0].id
      && markedLinked.paidRecords![0].operationID == "charge" && markedLinked.paidRecords![0].accountID == card.id, "the same record gets the debit")
check(found(markedLinked).isEmpty && markedLinked.operations == marked.operations, "nothing is offered again, the ledger is unchanged")
refused("the debit is not linked to it twice") { var d = markedLinked; try apply(request(d, .existing, .same(found(marked)[0])), &d) }
check(finamiPaymentIntegrityIssues(operations: markedLinked.operations, accounts: markedLinked.accounts, records: markedLinked.paidRecords!).isEmpty, "the marked link passes the integrity check")
var markedNew = marked; markedNew.operations = []
try apply(request(markedNew, .newOperation, .same(found(markedNew)[0])), &markedNew)
check(markedNew.operations.count == 1 && spent(markedNew) == 19900 && markedNew.subscriptions == marked.subscriptions
      && markedNew.paidRecords?.count == 1 && markedNew.paidRecords![0].operationID == markedNew.operations[0].id, "a new debit for a marked payment, without another period")
refused("marking it again is not needed", saying: "вже записано") { var d = marked; try apply(request(d, .markOnly, .same(found(marked)[0])), &d) }
var markedOther = marked
try apply(request(markedOther, .existing, .different(found(marked))), &markedOther)
check(markedOther.subscriptions![0].payments.count == 2 && markedOther.subscriptions![0].next > markedOnce.next && markedOther.paidRecords?.count == 2,
      "another payment still closes another period")
var olderMark = marked; olderMark.paidRecords![0].id = "older-mark"
check(found(olderMark).count == 1, "an older marked record is recognized by date and sum")
try apply(request(olderMark, .existing, .same(found(olderMark)[0])), &olderMark)
check(olderMark.paidRecords?.count == 1 && olderMark.paidRecords![0].id == "older-mark" && olderMark.paidRecords![0].operationID == "charge"
      && olderMark.subscriptions == marked.subscriptions, "an older marked record gets the debit")

// ChatGPT, 16.12 (review): the «Це інша, окрема оплата» switch had to be on before the question could call it the same.
// A marked payment is answered by the question alone; a payment that already has its debit still needs the switch.
func asked(_ d: Database) -> Set<String> { finamiAskedMarkedRecords(subscription: "sub", currency: "UAH", amount: 19900, date: today, in: d) }
check(asked(marked) == [marked.paidRecords![0].id] && asked(markedLinked).isEmpty, "only a record without its debit is left to the question")
var markedNewOther = marked; markedNewOther.operations = []
try apply(request(markedNewOther, .newOperation, .different(found(markedNewOther))), &markedNewOther)
check(markedNewOther.paidRecords?.count == 2 && markedNewOther.subscriptions![0].payments.count == 2, "«another payment» needs no switch for a marked one")
var markedTwice = marked
try apply(request(markedTwice, .markOnly, .different(found(markedTwice))), &markedTwice)
check(markedTwice.paidRecords?.count == 2 && markedTwice.paidRecords!.allSatisfy { $0.operationID == nil }, "marking another payment needs no switch either")
refused("a payment with its debit still needs the switch", saying: "Схожу оплату") { var d = markedLinked; d.operations = []; try apply(request(d, .newOperation), &d) }
// ChatGPT, 16.12: the form says today, the debit and the mark are two weeks earlier, and the search reaches 30 days.
// The question is about the debit's own date, so the mark is still found.
let early = Operation(id: "charge", kind: .expense, amount: 19900, date: days(-15), note: "TEST SERVICE", account: card.id)
var markedEarly = start(operations: [early])
try apply(request(markedEarly, .markOnly, date: days(-15)), &markedEarly)
let earlySub = markedEarly.subscriptions!
check(found(markedEarly, days(-15)).count == 1, "the mark waits for its debit")
try apply(request(markedEarly, .existing, .same(found(markedEarly, days(-15))[0]), existing: early, date: today, searchDays: 30), &markedEarly)
check(markedEarly.subscriptions == earlySub && markedEarly.paidRecords?.count == 1 && markedEarly.paidRecords![0].operationID == "charge",
      "a debit two weeks before the form's date joins its mark")
// CW-31, AI3-32: a debit that came more than a week after its mark closed one more period without a question.
for (period, name) in [(SubscriptionPeriod.week, "week"), (.month, "month"), (.year, "year")] {
    for late in [0, 1, 6, 7, 8, 15, 30, 31, 60, 200, 365] {
        let debit = Operation(id: "charge", kind: .expense, amount: 19900, date: today, note: "TEST SERVICE", account: card.id)
        var d = start(period: period, operations: [debit])
        try apply(request(d, .markOnly, date: days(-late)), &d)
        let before = d.subscriptions!
        refused("\(name), \(late) days late: the debit needs an answer", saying: "вже є така оплата") { var copy = d; try apply(request(copy, .existing, existing: debit), &copy) }
        try apply(request(d, .existing, .same(found(d)[0]), existing: debit), &d)
        check(d.subscriptions == before && d.paidRecords?.count == 1 && d.paidRecords![0].operationID == "charge", "\(name), \(late) days late: one period for one debit")
    }
}
// The answer «another payment» is remembered, so an old mark does not ask every month.
let laterDebit = Operation(id: "second", kind: .expense, amount: 19900, date: days(-10), note: "TEST SERVICE", account: card.id)
let nextDebit = Operation(id: "third", kind: .expense, amount: 19900, date: days(0), note: "TEST SERVICE", account: card.id)
let ownDebit = Operation(id: "own", kind: .expense, amount: 19900, date: days(-38), note: "TEST SERVICE", account: card.id)
var mixed = start(operations: [laterDebit, nextDebit, ownDebit])
try apply(request(mixed, .markOnly, date: days(-40)), &mixed)
try apply(request(mixed, .existing, .different(found(mixed, days(-10))), existing: laterDebit, date: days(-10)), &mixed)
check(found(mixed, days(0)).isEmpty, "a later debit does not ask about it again")
check(found(mixed, days(-38)).count == 1, "a debit nearer to the mark still asks: it can be its own")
var kept = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(mixed))
check(found(kept, days(0)).isEmpty, "the answer survives reopening")
try apply(request(kept, .existing, existing: nextDebit), &kept)
check(kept.paidRecords?.count == 3 && kept.subscriptions![0].payments.count == 3, "and the next debit closes its own period at once")
kept.paidRecords!.removeAll { $0.operationID != nil }
check(found(kept, days(0)).contains { $0.id == mixed.paidRecords![0].id }, "without that payment the question is open again")
// Only marking every period never asks about the earlier marks (each one is a deliberate tap), also every week (AI3-64).
for period in SubscriptionPeriod.allCases {
    let step = period == .week ? 7 : period == .month ? 30 : 365
    var d = start(period: period, operations: [])
    for n in [3, 2, 1] { try apply(request(d, .markOnly, date: days(-n * step)), &d) }
    check(d.paidRecords?.count == 3, "\(period.rawValue): three marks in a row without a question")
    refused("\(period.rawValue): the same day twice still asks", saying: "вже є така оплата") { var copy = d; try apply(request(copy, .markOnly, date: days(-step)), &copy) }
}
// Weekly debits: the previous week is not a similar payment. A debit of the same days still is.
var weekly2 = start(period: .week, operations: [])
try apply(request(weekly2, .newOperation, date: days(-7)), &weekly2)
weekly2.operations[0].account = other.id; weekly2.paidRecords![0].accountID = other.id
try apply(request(weekly2, .newOperation), &weekly2)
check(weekly2.paidRecords?.count == 2, "a weekly payment does not ask about the week before")
refused("a weekly payment two days later still asks", saying: "Схожу оплату") { var d = weekly2; d.paidRecords![1].accountID = other.id; d.operations[1].account = other.id; d.paidRecords![1].paidDate = days(-2); try apply(request(d, .newOperation), &d) }
// After the file is written and read: one debit, one payment, the same next date, nothing offered again.
let markedReopened = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(markedLinked))
check(markedReopened.operations.count == 1 && markedReopened.paidRecords?.count == 1 && markedReopened.subscriptions![0].payments.count == 1
      && markedReopened.subscriptions![0].next == markedOnce.next && found(markedReopened).isEmpty, "the marked link survives reopening")

// Everything is the same after the file is written and read.
let reopened = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(linked))
check(found(reopened).isEmpty && reopened.subscriptions == linked.subscriptions && reopened.paidRecords!.count == 1 && reopened.operations == linked.operations, "the link survives reopening")
print("PASS: subscription links")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/links"
"$tmp/links"
