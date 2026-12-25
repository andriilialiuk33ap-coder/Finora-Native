#!/usr/bin/env bash
# One debit never closes two payments: the operation of a payment entered in the editor of a contract is linked to it,
# and a statement row that can already be part of the paid amount needs an answer. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself: the screens ask through the same rules as the save.
grep -q 'FinamiEditorPayment(before: before, operation:' Finora/FinamiObligationViews.swift
grep -q 'finamiMaybeCounted(selected, for: payment, in: s.db)' Finora/FinamiPayments.swift
grep -q 'finamiMaybeCounted(saved, for: payment, in: s.db)' Finora/FinamiOperations.swift
for file in FinamiPayments FinamiOperations; do grep -q 'FinamiMarkedQuestion(found: found' "Finora/$file.swift"; done
grep -q 'finamiAttachMarkedPayment(FinamiSimilarRecord(record), to: op' Finora/FinamiStatementSave.swift
if grep -nE 'marked: marked[A-Za-z]*\.isEmpty' Finora/FinamiPayments.swift Finora/FinamiOperations.swift; then
  echo "FAIL: the answer about a marked payment is always sent, also when the mark is gone"; exit 1
fi
grep -q 'mode: mode, seen: Set(finamiInstallmentMarks(' Finora/BankImport.swift
grep -q 'marked: .different(choice.seen)' Finora/FinamiStatementSave.swift
grep -q 'guard choice.answers(marks)' Finora/FinamiStatementSave.swift
if grep -nE 'finamiInstallmentMode\(' Finora/BankImport.swift Finora/FinamiStatementSave.swift; then
  echo "FAIL: the import offers every possible answer (finamiInstallmentModes), not one guess"; exit 1
fi
echo "PASS: the editor, the payment sheet, the operation and the import use the shared rules"

source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
func result(_ command: FinamiCommand, _ d: Database) -> Database? {
    var copy = d
    // The reason is printed, so a refusal that was not expected says why.
    do { try command.apply(to: &copy); try FinamiDatabaseSafety.validate(copy) } catch { print("  refused: \(error)"); return nil }
    // The same checks as every write of the store.
    guard finamiLinkedOperationsPreserved(before: d, after: copy),
          finamiPaymentIntegrityPreserved(beforeOperations: d.operations, beforeAccounts: d.accounts, beforeRecords: d.paidRecords ?? [],
                                          afterOperations: copy.operations, afterAccounts: copy.accounts, afterRecords: copy.paidRecords ?? []) else { return nil }
    return copy
}
let day: TimeInterval = 86_400
// Rounded down: a payment can never be dated in the future (Codex, 21.12).
let now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))
var empty = Database()
empty.accounts.append(Account(id: "card", name: "Card", opening: 1_000_000))
func upcoming(_ d: Database) -> FinamiPayment { finamiUpcomingPayments(d).first { $0.id == "debt" }! }
func eligible(_ d: Database) -> [String] {
    finamiEligiblePaymentOperations(d.operations, records: d.paidRecords ?? [], account: "card", currency: "UAH", amount: 10_000, date: now).map(\.id)
}
func link(_ op: Operation, _ d: Database, separate: Set<FinamiSimilarRecord> = []) -> FinamiCommand {
    .confirmPayment(FinamiPaymentRequest(payment: upcoming(d), mode: .existing, paidDate: now, accountID: "card", existing: op, separate: separate))
}

// 1. A payment with an operation from the editor of a contract.
for kind in [ObligationKind.recurring, .owe, .installment] {
    let debt = Obligation(id: "debt", kind: kind, name: "Debt", target: 60_000, paid: 5_000, monthly: 10_000, due: now.addingTimeInterval(-day))
    var after = debt
    after.paid += 10_000
    after.due = debt.due.addingTimeInterval(30 * day)
    let op = Operation(id: "op", kind: .creditRepayment, amount: 10_000, date: now.addingTimeInterval(-60), category: "Інше", note: "Debt", account: "card")
    var base = empty
    base.obligations = [debt]
    base.reminders = [PersonalReminder(id: "r", title: "Debt", date: now.addingTimeInterval(day), linkedID: "debt")]
    let saved = result(.saveObligation(after, payment: FinamiEditorPayment(before: debt, operation: op), FinamiEditConflictGuard(saved: debt)), base)!
    let records = saved.paidRecords ?? []
    check(saved.operations.map(\.id) == ["op"] && records.count == 1 && records[0].operationID == "op" && records[0].amount == 10_000 && records[0].paymentID == "debt",
          "\(kind): the operation is linked to its payment")
    check(eligible(saved).isEmpty && result(link(op, saved, separate: [FinamiSimilarRecord(op)]), saved) == nil, "\(kind): it cannot become the next payment")
    check(!finamiLinkedOperationsPreserved(before: saved, after: base), "\(kind): and cannot disappear silently")
    // The payment can be cancelled, then the debit is free again.
    let undone = result(.undoPayment(records[0].id), saved)!
    check(undone.obligations == [debt] && (undone.paidRecords ?? []).isEmpty && undone.operations.map(\.id) == ["op"] && undone.reminders?.count == 1,
          "\(kind): a cancelled payment returns the contract and keeps the debit")
    check(eligible(undone) == ["op"], "\(kind): which can be linked again")
    // An amount that is not the payment is an error.
    var wrong = after
    wrong.paid += 1
    check(result(.saveObligation(wrong, payment: FinamiEditorPayment(before: debt, operation: op), FinamiEditConflictGuard(saved: debt)), base) == nil, "\(kind): the paid amount and the debit have to agree")
}
// A new contract with its first payment.
let fresh = Obligation(id: "debt", kind: .owe, name: "Debt", target: 60_000, monthly: 10_000, due: now)
var paidFresh = fresh
paidFresh.paid = 10_000
let first = Operation(id: "op", kind: .creditRepayment, amount: 10_000, date: now.addingTimeInterval(-60), category: "Інше", note: "Debt", account: "card")
let created = result(.saveObligation(paidFresh, payment: FinamiEditorPayment(before: fresh, operation: first), FinamiEditConflictGuard(FinamiEdit.new(fresh))), empty)!
check(created.paidRecords?.first?.operationID == "op" && eligible(created).isEmpty, "a new contract links its first payment too")
// Money that comes back to the owner is not a debit.
let lent = Obligation(id: "debt", kind: .owed, name: "Friend", target: 60_000, due: now)
var returned = lent
returned.paid = 10_000
let incoming = Operation(id: "in", kind: .movementIn, amount: 10_000, date: now.addingTimeInterval(-60), category: "Інше", note: "Friend", account: "card")
var friend = empty
friend.obligations = [lent]
let back = result(.saveObligation(returned, payment: FinamiEditorPayment(before: lent, operation: incoming), FinamiEditConflictGuard(saved: lent)), friend)!
check(back.operations.map(\.id) == ["in"] && (back.paidRecords ?? []).isEmpty, "a returned loan keeps its income without a payment record")

// 2. Debits saved by the editor before this rule have no record. They are linked only after an answer.
var old = empty
old.obligations = [Obligation(id: "debt", kind: .recurring, name: "Debt", target: 60_000, paid: 10_000, monthly: 10_000, due: now)]
old.operations = [first]
check(finamiMaybeCounted(first, for: upcoming(old), in: old), "an old debit of the editor is recognized")
check(result(link(first, old), old) == nil, "it is not linked without an answer")
let answered = result(link(first, old, separate: [FinamiSimilarRecord(first)]), old)!
check(answered.obligations[0].paid == 20_000 && answered.paidRecords?.count == 1, "the answer «not counted yet» links it")
let editorLink = FinamiPaymentRequest(payment: upcoming(old), mode: .newOperation, paidDate: first.date, accountID: "card", kind: .creditRepayment, draft: first)
check(result(.linkPayment(editorLink, currencies: ["card": "UAH"], FinamiEditConflictGuard(saved: first)), old) == nil, "the editor of the operation asks as well")
var renamed = old
renamed.obligations[0].name = "New name"
check(result(link(first, renamed), renamed) == nil, "renamed contract still needs an answer")
check(result(link(first, renamed, separate: [FinamiSimilarRecord(first)]), renamed)?.obligations[0].paid == 20_000, "a different payment can be confirmed after a rename")
var oldExpense = renamed
oldExpense.operations[0].kind = .expense
check(result(link(oldExpense.operations[0], oldExpense), oldExpense) == nil, "renamed recurring debit also needs an answer")
var anonymous = renamed
anonymous.operations[0].note = ""
check(result(link(anonymous.operations[0], anonymous), anonymous) == nil, "unrecorded paid amount still requires confirmation with an empty note")
anonymous.obligations[0].paid = 0
check(result(link(anonymous.operations[0], anonymous), anonymous)?.obligations[0].paid == 10_000, "default category and empty note alone are not a previous payment")
var noPriorPayment = renamed
noPriorPayment.obligations[0].paid = 0
check(result(link(first, noPriorPayment), noPriorPayment)?.obligations[0].paid == 10_000, "a named manual debit is safe on a renamed contract with zero paid")
noPriorPayment.obligations[0].name = first.note
check(result(link(first, noPriorPayment), noPriorPayment)?.obligations[0].paid == 10_000, "matching names do not make a first payment a duplicate")
noPriorPayment.operations[0].bankKey = "QA|statement"
check(result(link(noPriorPayment.operations[0], noPriorPayment), noPriorPayment)?.obligations[0].paid == 10_000, "a statement debit with nothing paid is not a manual repayment")
for kind in [ObligationKind.recurring, .owe] {
    var base = empty
    var debt = old.obligations[0]
    debt.kind = kind
    debt.paid = 0
    base.obligations = [debt]
    var paid = debt
    paid.paid = 10_000
    var noLog = result(.saveObligation(paid, payment: nil, FinamiEditConflictGuard(saved: debt)), base)!
    var bankDebit = first
    bankDebit.note = "Bank debit"
    bankDebit.category = "Без категорії"
    bankDebit.bankKey = "QA|1"
    bankDebit.kind = .expense
    noLog.operations = [bankDebit]
    check(result(link(bankDebit, noLog), noLog) == nil, "no second payment without an answer")
    let history = FinamiPaymentRequest(payment: upcoming(noLog), mode: .existing, paidDate: now, accountID: "card", existing: bankDebit, alreadyCounted: true)
    var attached = result(.confirmPayment(history), noLog)!
    check(attached.obligations[0].paid == paid.paid && attached.obligations[0].due == paid.due && attached.operations.count == 1, "attach without changing amount, date or ledger")
    check(result(.confirmPayment(history), attached) == nil, "history cannot be reused")
    var other = bankDebit
    other.id = "second"
    attached.operations.append(other)
    let stale = FinamiPaymentRequest(payment: upcoming(attached), mode: .existing, paidDate: now, accountID: "card", existing: other, alreadyCounted: true)
    check(result(.confirmPayment(stale), attached) == nil, "recheck the unrecorded amount before attaching")
    check(result(link(other, attached), attached)?.obligations[0].paid == 20_000, "a debit with no unrecorded amount needs no answer")
    try finamiUndoPayment(history.id, in: &attached)
    check(attached.obligations[0].paid == paid.paid && attached.obligations[0].due == paid.due && attached.paidRecords?.isEmpty == true, "undo removes only the historical link")
}

// 3. A statement row for an installment.
let due = bankDate("2026-12-05 12:00:00")!
let laptop = Obligation(id: "laptop", kind: .installment, name: "Laptop", target: 400_000, paid: 120_000, monthly: 40_000, due: due)
func modes(_ days: Double, tracked: Int64, amount: Int64 = 40_000, of o: Obligation = laptop) -> [FinamiInstallmentMode] {
    finamiInstallmentModes(o, amount: amount, date: due.addingTimeInterval(-days * day), tracked: tracked)
}
for days in [15.0, 14, 1, 0, -3] { check(modes(days, tracked: 0) == [.current, .historical], "\(days) days before the due date: a debit that fits into the paid amount needs an answer") }
for days in [30.0, 16] { check(modes(days, tracked: 0) == [.historical], "\(days) days before: history only, the limit of 15 days stays") }
check(modes(1, tracked: 80_000) == [.current, .historical], "exactly the part without records is still possible")
check(modes(1, tracked: 80_001) == [.current] && modes(1, tracked: 120_000) == [.current], "a debit that does not fit completely is the current payment")
check(modes(30, tracked: 120_000).isEmpty, "and an old one does not fit at all")
var done = laptop
done.paid = done.target
check(modes(1, tracked: 0, of: done) == [.historical] && modes(-40, tracked: 0, of: done) == [.historical], "a paid contract can still take its earlier payments as history")
check(modes(1, tracked: done.target, of: done).isEmpty, "but not more than were paid")
var last = laptop
last.paid = last.target - 10_000
check(modes(1, tracked: 0, of: last) == [.historical], "a debit above the remaining debt is history only")
var unpaid = laptop
unpaid.paid = 0
check(modes(1, tracked: 0, of: unpaid) == [.current], "nothing is paid yet: no question")
var planned = laptop
planned.confirmedSchedule = [FinamiScheduleRow(date: due, amount: 280_000)]
check(modes(1, tracked: 0, amount: 300_000, of: planned).isEmpty, "an amount above the debt still fits nothing")

// Several rows of the same installment.
func row(_ days: Double, _ amount: Int64 = 40_000) -> BankRow {
    BankRow(source: "Test", date: due.addingTimeInterval(-days * day), signed: -amount, note: "Payment", original: amount, currency: "UAH", fee: 0)
}
let a = row(14), b = row(1), c = row(0)
var partly = laptop
partly.paid = 40_000
func left(_ r: BankRow, _ choices: [String: FinamiInstallmentChoice], records: [FinamiPaidRecord] = []) -> [FinamiInstallmentMode] {
    finamiInstallmentModes(partly, row: r, rows: [a, b, c], choices: choices, records: records)
}
let counted = FinamiInstallmentChoice(contract: "laptop", mode: .historical), current = FinamiInstallmentChoice(contract: "laptop", mode: .current)
check(left(b, [:]) == [.current, .historical], "the first row has both answers")
check(left(b, [a.id: counted]) == [.current], "one counted payment is not used by two rows")
check(left(b, [a.id: current]) == [.historical], "one current payment is not used by two rows")
check(left(c, [a.id: counted, b.id: current]).isEmpty, "a third row has no place left")
check(left(b, [b.id: current]) == [.current, .historical], "a row does not block itself")
check(left(b, [a.id: FinamiInstallmentChoice(contract: "other", mode: .current)]) == [.current, .historical], "another contract does not matter")
let known = FinamiPaidRecord(paymentID: "laptop", scheduledDate: due, paidDate: due, amount: 40_000, currency: "UAH", accountID: "card", operationID: "x")
check(left(b, [:], records: [known]) == [.current], "a recorded payment fills the paid amount")

// The answer decides what the save does.
let recent = Operation(id: "bank", kind: .creditRepayment, amount: 40_000, date: now.addingTimeInterval(-day), note: "Payment", account: "card")
var bank = empty
bank.obligations = [Obligation(id: "debt", kind: .installment, name: "Laptop", target: 400_000, paid: 40_000, monthly: 40_000, due: now.addingTimeInterval(5 * day))]
bank.operations = [recent]
let history = finamiHistoricalPaymentRecord(obligation: bank.obligations[0], operation: recent, accounts: bank.accounts, records: [])!
var kept = bank
kept.paidRecords = [history]
check(kept.obligations[0].paid == 40_000 && result(link(recent, kept), kept) == nil, "«already counted»: the debt stays and the debit is used")
check(result(link(recent, bank), bank) == nil, "ambiguous installment needs an answer")
check(result(link(recent, bank, separate: [FinamiSimilarRecord(recent)]), bank)?.obligations[0].paid == 80_000, "«current payment»: the debt becomes smaller once")

// 4. A payment that was only marked as paid gets its debit later (№29).
for kind in [ObligationKind.recurring, .owe, .installment] {
    var base = empty
    base.obligations = [Obligation(id: "debt", kind: kind, name: "Debt", target: 60_000, monthly: 10_000, due: now.addingTimeInterval(-2 * day))]
    base.reminders = [PersonalReminder(id: "r", title: "Debt", date: now.addingTimeInterval(day), linkedID: "debt")]
    let mark = FinamiPaymentRequest(payment: upcoming(base), mode: .markOnly, paidDate: now.addingTimeInterval(-day))
    var marked = result(.confirmPayment(mark), base)!
    var debit = Operation(id: "bank", kind: .creditRepayment, amount: 10_000, date: now.addingTimeInterval(-day), category: "Без категорії", note: "Bank", account: "card")
    debit.bankKey = "QA|1"
    marked.operations = [debit]
    let record = marked.paidRecords![0]
    func answer(_ value: FinamiMarkedAnswer?, _ d: Database, counted: Bool = false) -> FinamiCommand {
        .confirmPayment(FinamiPaymentRequest(payment: upcoming(d), mode: .existing, paidDate: now, accountID: "card", existing: debit, alreadyCounted: counted, marked: value))
    }
    let same = FinamiMarkedAnswer.same(FinamiSimilarRecord(record)), different = FinamiMarkedAnswer.different([FinamiSimilarRecord(record)])
    check(marked.obligations[0].paid == 10_000 && record.operationID == nil, "\(kind): marked once")
    check(result(answer(nil, marked), marked) == nil, "\(kind): its debit needs an answer")
    let joined = result(answer(same, marked), marked)!
    let after = joined.paidRecords![0]
    check(joined.obligations == marked.obligations && joined.operations == marked.operations && joined.reminders?.map(\.id) == marked.reminders?.map(\.id), "\(kind): the same payment changes no debt, date, operation or reminder")
    check(joined.paidRecords!.count == 1 && after.id == record.id && after.operationID == "bank" && after.accountID == "card" && after.paidDate == record.paidDate && after.scheduledDate == record.scheduledDate,
          "\(kind): the marked record only gets the debit")
    check(eligible(joined).isEmpty && result(answer(same, marked), joined) == nil, "\(kind): the debit cannot be used again")
    let undone = result(.undoPayment(record.id), joined)!
    check(undone.obligations == base.obligations && undone.paidRecords!.isEmpty && undone.operations.map(\.id) == ["bank"], "\(kind): cancelling returns the contract and keeps the debit")
    let twice = result(answer(different, marked), marked)!
    check(twice.obligations[0].paid == 20_000 && twice.paidRecords!.count == 2, "\(kind): another payment is counted after the answer")
    // The answer is about what was on the screen.
    var changed = marked
    changed.paidRecords![0].amount = 9_000
    check(result(answer(same, changed), changed) == nil, "\(kind): a changed mark is not used")
    var gone = marked
    gone.paidRecords = []
    check(result(answer(same, gone), gone) == nil, "\(kind): a removed mark is not used")
    // A new operation and the editor of an operation ask as well.
    func new(_ value: FinamiMarkedAnswer?, _ d: Database) -> FinamiCommand {
        .confirmPayment(FinamiPaymentRequest(payment: upcoming(d), mode: .newOperation, paidDate: now, accountID: "card", kind: .creditRepayment, separate: [FinamiSimilarRecord(debit)], marked: value))
    }
    check(result(new(nil, marked), marked) == nil, "\(kind): a new debit needs an answer too")
    let written = result(new(same, marked), marked)!
    check(written.obligations == marked.obligations && written.operations.count == 2 && written.paidRecords!.count == 1 && written.paidRecords![0].operationID != nil, "\(kind): a new debit joins the mark")
    func edited(_ value: FinamiMarkedAnswer?) -> FinamiCommand {
        .linkPayment(FinamiPaymentRequest(payment: upcoming(marked), mode: .newOperation, paidDate: debit.date, accountID: "card", kind: .creditRepayment, draft: debit, marked: value), currencies: ["card": "UAH"], FinamiEditConflictGuard(saved: debit))
    }
    check(result(edited(nil), marked) == nil, "\(kind): the editor of the operation asks")
    check(result(edited(same), marked)?.obligations == marked.obligations, "\(kind): and joins the mark")
    // Part of the paid amount has no record: history of its own only when the debit is not the marked payment.
    var partly = marked
    partly.obligations[0].paid += 10_000
    check(result(answer(nil, partly, counted: true), partly) == nil && result(answer(same, partly, counted: true), partly) == nil, "\(kind): history does not bypass the question")
    let apart = result(answer(different, partly, counted: true), partly)!
    check(apart.obligations == partly.obligations && apart.paidRecords!.count == 2, "\(kind): a different counted payment stays history")
    // However long ago it was marked, one debit is never counted without an answer (Codex, 22.12).
    var later = marked
    later.paidRecords![0].paidDate = now.addingTimeInterval(-29 * day)
    later.paidRecords![0].scheduledDate = now.addingTimeInterval(-31 * day)
    let older = FinamiSimilarRecord(later.paidRecords![0])
    check(result(answer(nil, later), later) == nil, "\(kind): an old mark needs an answer too")
    check(result(answer(.same(older), later), later)?.obligations == later.obligations, "\(kind): and can take its debit")
    check(result(answer(.different([older]), later), later)?.obligations[0].paid == 20_000, "\(kind): the payment of the next month is counted after the answer")
    // The answer is remembered for debits farther from the mark, not for one that is nearer to it.
    let told = result(answer(.different([older]), later), later)!
    func asks(_ days: Double) -> Bool { finamiMarkedPayments("debt", currency: "UAH", amount: 10_000, date: now.addingTimeInterval(days * day), records: told.paidRecords!).contains { $0.id == record.id } }
    check(!asks(30) && !asks(0) && asks(-28), "\(kind): an old mark does not ask every month")
    check((told.paidRecords ?? []).last?.differentFrom == [record.id], "\(kind): the answer is kept in the payment it was given for")
    // The chosen mark got another debit in a second window: the answer is refused, not turned into a new payment.
    var taken = marked
    var second = debit
    second.id = "second"
    taken.operations.append(second)
    taken.paidRecords![0].operationID = "second"
    taken.paidRecords![0].accountID = "card"
    check(result(answer(same, taken), taken) == nil, "\(kind): a mark used in another window is not replaced by a new payment")
    let free = finamiMarkedPayments("debt", currency: "UAH", amount: 10_000, date: now, records: taken.paidRecords!)
    check(free.isEmpty && !finamiMarkedSettled(same, free) && finamiMarkedSettled(nil, free) && finamiMarkedSettled(.different([]), free), "\(kind): the screens wait for a new answer")
    check(!finamiMarkedSettled(nil, marked.paidRecords!) && !finamiMarkedSettled(.different([]), marked.paidRecords!) && finamiMarkedSettled(same, marked.paidRecords!), "\(kind): a new mark needs its own answer")
}
// №97: the bank took a slightly different sum than the marked one, for example with a commission.
do {
    var base = empty
    base.obligations = [Obligation(id: "debt", kind: .installment, name: "Debt", target: 600_000, monthly: 100_000, due: now.addingTimeInterval(-2 * day))]
    var marked = result(.confirmPayment(FinamiPaymentRequest(payment: upcoming(base), mode: .markOnly, paidDate: now.addingTimeInterval(-day))), base)!
    let record = marked.paidRecords![0]
    for (label, taken) in [("more", Int64(100_500)), ("less", 99_500)] {
        let debit = Operation(id: "bank", kind: .creditRepayment, amount: taken, date: now.addingTimeInterval(-day), category: "Без категорії", note: "Bank", account: "card")
        marked.operations = [debit]
        func answer(_ value: FinamiMarkedAnswer?) -> FinamiCommand {
            .confirmPayment(FinamiPaymentRequest(payment: upcoming(marked), mode: .existing, paidDate: now, accountID: "card", existing: debit, amount: taken, marked: value))
        }
        check(result(answer(nil), marked) == nil, "№97, \(label): a debit near the marked sum needs an answer, the debt does not shrink twice")
        let joined = result(answer(.same(FinamiSimilarRecord(record))), marked)!
        let after = joined.paidRecords![0]
        check(joined.obligations == marked.obligations && joined.paidRecords!.count == 1 && after.amount == 100_000 && after.operationID == "bank", "№97, \(label): the same payment keeps the debt and the marked sum")
        check(after.chargedAmount == taken && after.chargedCurrency == "UAH", "№97, \(label): what the bank took is kept beside it")
        let reread = try JSONDecoder().decode(FinamiPaidRecord.self, from: JSONEncoder().encode(after))
        check(reread.chargedAmount == taken, "№97, \(label): also after saving")
        var free = joined
        try finamiUnlinkPayment(record.id, in: &free)
        check(free.paidRecords![0].chargedAmount == nil && free.paidRecords![0].chargedCurrency == nil, "№97, \(label): unlinking returns a plain mark")
        check(result(.undoPayment(record.id), joined)!.obligations == base.obligations, "№97, \(label): cancelling returns the contract")
        check(result(answer(.different([FinamiSimilarRecord(record)])), marked)?.obligations[0].paid == 100_000 + taken, "№97, \(label): another payment is counted after the answer")
    }
    // A record cannot claim a charge equal to its own sum, and the debit has to agree with what was kept.
    var linked = record
    linked.operationID = "bank"; linked.accountID = "card"; linked.chargedCurrency = "UAH"
    func issues(_ charged: Int64, debit: Int64) -> [FinamiPaymentIntegrityIssue.Kind] {
        linked.chargedAmount = charged
        return finamiPaymentIntegrityIssues(operations: [Operation(id: "bank", kind: .creditRepayment, amount: debit, date: now, account: "card")], accounts: marked.accounts, records: [linked]).map(\.kind)
    }
    check(issues(100_500, debit: 100_500).isEmpty && issues(100_500, debit: 100_600) == [.wrongAmount] && issues(100_000, debit: 100_000) == [.invalidRecord], "№97: the data check knows both sums")
}
// Two marks: the person chooses which one.
let near = FinamiPaidRecord(id: "near", paymentID: "laptop", scheduledDate: due, paidDate: due, amount: 40_000, currency: "UAH", accountID: nil, operationID: nil)
let far = FinamiPaidRecord(id: "far", paymentID: "laptop", scheduledDate: due.addingTimeInterval(-15 * day), paidDate: due.addingTimeInterval(-15 * day), amount: 40_000, currency: "UAH", accountID: nil, operationID: nil)
let foreign = FinamiPaidRecord(id: "usd", paymentID: "laptop", scheduledDate: due, paidDate: due, amount: 40_000, currency: "USD", accountID: nil, operationID: nil)
check(finamiMarkedPayments("laptop", currency: "UAH", amount: 40_000, date: due, records: [far, known, foreign, near]).map(\.id) == ["near", "far"], "the nearest mark first, without linked and foreign ones")
func marks(_ amount: Int64, _ records: [FinamiPaidRecord]) -> [String] { finamiMarkedPayments("laptop", currency: "UAH", amount: amount, date: due, records: records).map(\.id) }
check(marks(40_001, [near]) == ["near"] && marks(120_000, [near]) == ["near"] && marks(120_003, [near]).isEmpty && marks(13_333, [near]) == ["near"] && marks(13_332, [near]).isEmpty, "№97: another sum asks too, a completely different one does not")
var other = near; other.id = "other"; other.amount = 41_000
check(marks(40_000, [other, far]) == ["far", "other"], "№97: the same sum comes first")
check(finamiMarkedPayments("x", currency: "UAH", amount: 40_000, date: due, records: [near]).isEmpty, "the contract has to agree")
// A statement row, also more than 15 days before the next date.
var early = laptop
early.paid = 40_000
early.due = due.addingTimeInterval(30 * day)
func way(_ r: BankRow, _ o: Obligation, _ choices: [String: FinamiInstallmentChoice] = [:], _ records: [FinamiPaidRecord] = [near]) -> [FinamiInstallmentMode] {
    finamiInstallmentModes(o, row: r, rows: [a, b, c], choices: choices, records: records)
}
check(way(c, early) == [.marked("near")], "an early debit can join its mark")
check(finamiInstallmentCandidates(row: c, kind: .creditRepayment, obligations: [early], records: [near]).map(\.id) == ["laptop"], "and the contract is offered")
check(finamiInstallmentCandidates(row: row(0, 41_000), kind: .creditRepayment, obligations: [early], records: [near]).isEmpty, "№97: a near sum alone does not name an unknown contract")
check(way(c, partly) == [.marked("near"), .current], "near the due date both answers are offered")
check(way(c, early, [b.id: FinamiInstallmentChoice(contract: "laptop", mode: .marked("near"))]).isEmpty, "one mark is not used by two rows")
// CW-30: a mark that appeared after the choice in the preview is not «another payment» by itself.
let choice = FinamiInstallmentChoice(contract: "laptop", mode: .current, seen: [FinamiSimilarRecord(near)])
check(choice.answers([near]) && choice.answers([]) && !choice.answers([near, far]), "a new mark needs a new answer")
check(!FinamiInstallmentChoice(contract: "laptop", mode: .current).answers([near]), "also when there was none before")
var touched = near; touched.paidDate = due.addingTimeInterval(day)
check(!choice.answers([touched]), "and when the seen mark has changed")
print("PASS: one debit, one payment")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift "$tmp/main.swift" -o "$tmp/double"
"$tmp/double"
