#!/usr/bin/env bash
# C2-005: kopiykas are rounding only when there are fewer of them than payments, and they stay a debt until the person closes
# them. No call here has a default answer written out where the default itself is checked. Every example is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
{ echo 'import Foundation'; sed -n '/^enum OperationSort:/,/^}/p' Finora/IzanamiFeatures.swift; sed -n '/^func finamiPaymentCount/,/^}/p' Finora/FinamiRedesignParts.swift; sed -n '/^func finamiWeekdayName(/,/^func finamiRealMinus(/p' Finora/FinamiDesignSystem.swift; } > "$tmp/Sort.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func check(_ ok: @autoclosure () throws -> Bool, _ label: String) { if (try? ok()) == true { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let day: TimeInterval = 86_400, now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down)), noon = Calendar.current.startOfDay(for: now)
// Three payments of 100,00 for 300,02: the last usual one leaves 0,02.
func loan(_ kind: ObligationKind = .installment) -> Obligation { Obligation(id: "L", kind: kind, name: "Phone", target: 30_002, paid: 20_000, monthly: 10_000, due: noon) }
func book(_ o: Obligation) -> Database { var d = Database(); d.accounts = [Account(id: "card", name: "Card", opening: 1_000_000)]; d.obligations = [o]; return d }
func paid(_ amount: Int64, _ change: (inout FinamiPaymentRequest) -> Void = { _ in }) throws -> Database {
    var d = book(loan())
    var request = FinamiPaymentRequest(payment: finamiUpcomingPayments(d)[0], mode: .markOnly, paidDate: noon, amount: amount)
    change(&request)
    try finamiConfirmPayment(request, in: &d); try FinamiDatabaseSafety.validate(d)
    return d
}

// 1. No answer: the debt stays, everywhere.
let left = try paid(10_000)
check(left.obligations[0].remaining == 2 && left.obligations[0].due > noon && left.obligations[0].currentDuePaid == nil, "without an answer 0,02 stay a debt and the month is closed")
check(finamiUpcomingPayments(left).first?.amount == 2, "the next payment is what is left")
check(finamiPaymentCount(target: 30_002, paid: 30_000, monthly: 10_000, confirmedSchedule: false, payments: 3).map { $0.paid < $0.total } == true, "the count of payments shows that one is left")
for kind in [ObligationKind.installment, .owe, .recurring] {
    var o = loan(kind)
    check(finamiApplyEditorPayment(&o, amount: 10_000) && o.remaining == 2, "the same in the editor of the contract: \(kind)")
}
check(FinamiInstallmentChoice(contract: "L", mode: .current).closesRounding == false, "and for a row of a statement")
var undone = left
try finamiUndoPayment(undone.paidRecords![0].id, in: &undone)
check(undone.obligations == [loan()], "undo returns the contract as it was")

// 2. The answer «close».
let closed = try paid(10_000) { $0.closesRounding = true }
check(closed.obligations[0].remaining == 0 && finamiUpcomingPayments(closed).isEmpty, "the person closes them")
var reopened = closed
try finamiUndoPayment(reopened.paidRecords![0].id, in: &reopened)
check(reopened.obligations == [loan()], "this can be undone too")

// 3. What the screen shows is what will be saved, for every sum and both answers.
var different: [Int64] = []
for amount in Int64(1)...10_002 where amount > 9_700 || amount % 97 == 0 {
    for closes in [false, true] {
        var o = loan()
        let shown = o.debt(after: amount, closesRounding: closes)
        if !finamiApplyInstallment(&o, scheduled: o.due, amount: amount, closesRounding: closes) || o.remaining != shown { different.append(amount) }
    }
}
check(different.isEmpty, "«Після сплати» is the saved debt \(different.prefix(5))")
check(loan().roundingRest(after: 10_000) == 2 && loan().roundingRest(after: 10_001) == 1, "the question is asked when kopiykas are left")
check([9_000, 9_999, 10_002].allSatisfy { loan().roundingRest(after: $0) == nil }, "and not for a smaller sum or the whole debt")

// 4. The exact limit: n equal payments leave less than n kopiykas, and never more than one hundredth of a payment.
func asks(_ target: Int64, _ monthly: Int64, paidMonths: Int64) -> Bool {
    Obligation(id: "x", kind: .installment, name: "x", target: target, paid: monthly * paidMonths, monthly: monthly, due: noon).roundingRest(after: monthly) != nil
}
check(asks(30_002, 10_000, paidMonths: 2) && !asks(30_003, 10_000, paidMonths: 2), "three payments leave two kopiykas at most")
check(!asks(30_100, 10_000, paidMonths: 2), "1,00 is a debt, not rounding")
check(asks(120_011, 10_000, paidMonths: 11) && !asks(120_012, 10_000, paidMonths: 11), "twelve payments leave eleven")
var wrong = 0
for n in Int64(2)...36 { for target in stride(from: Int64(100_000), through: 101_000, by: 7) {
    let monthly = target / n, rest = target - monthly * n
    if (rest > 0 && rest <= monthly / 100) != asks(target, monthly, paidMonths: n - 1) { wrong += 1 }
} }
check(wrong == 0, "every sum divided into 2 to 36 equal payments is recognised, up to one hundredth of a payment (\(wrong))")

// 5. A statement keeps the answer of its row.
let row = BankRow(source: "ПУМБ", date: noon, signed: -10_000, note: "Phone", original: 10_000, currency: "UAH")
var debit = Operation(id: "d", kind: .creditRepayment, amount: 10_000, date: noon, note: "Phone", account: "card"); debit.bankKey = row.key; debit.importBatch = "b"
for (closes, rest) in [(nil, Int64(2)), (false, 2), (true, 0)] as [(Bool?, Int64)] {
    var choice = FinamiInstallmentChoice(contract: "L", mode: .current); if let closes { choice.closesRounding = closes }
    let saved = try FinamiImportPreparation.prepare(before: book(loan()), operations: [debit], recordUndo: false, choices: FinamiStatementChoices(account: "card", rows: [row], installments: [row.id: choice])).database
    check(saved.obligations[0].remaining == rest && saved.paidRecords?.count == 1, "import, answer \(closes.map(String.init) ?? "none"): \(rest) left")
}
// Precision 02. Compare with the real forecast, including the last uneven charge.
for (total, first, n, monthly) in [(100000,33333,3,33333),(12999,2000,12,1000),(100000,20000,3,40000),(100000,50000,3,25000),(100000,33500,3,33250),(100000,35000,3,32500)] as [(Int64,Int64,Int,Int64)] {
    let o = finamiInstallmentFromPayment(name: "Test", amount: first, date: noon, total: n, paidCount: 1, row: row, exactTarget: total, exactPaid: first)!
    let dates = finamiPlannedOccurrences(id: o.id, start: o.due, amount: o.nextCharge, remaining: o.remaining, subsequentAmount: o.monthly, component: .month, step: 1, interval: DateInterval(start: noon, duration: day*500), payments: o.roundingPayments)!
    check(o.monthly == monthly && dates.count == n-1 && dates.reduce(first) { $0 + $1.amount } == total, "forecast \(total), first \(first)")
}
check(FinamiInstallmentAmounts(amount: 50, total: 4, paidCount: 3, exactTarget: 80, exactPaid: 51) == nil, "previous payments cannot be zero")
check(FinamiInstallmentAmounts(amount: 50, total: 4, paidCount: 1, exactTarget: 52, exactPaid: 50) == nil, "each future payment needs a kopiyka")
check(finamiTermMonthly(target: 12999, left: 10999, count: 11, entered: 999) == nil, "reject a twelfth payment")
var small = loan(); small.target = 12999; small.paid = 2000; small.monthly = 1000
check(finamiApplyInstallment(&small, scheduled: noon, amount: 999) && small.due > noon && small.remaining == 10000, "one kopiyka stays in the debt")
var uneven = loan(); uneven.target = 100000; uneven.paid = 35000; uneven.monthly = 32500
let legacy = try JSONDecoder().decode(Obligation.self, from: JSONEncoder().encode(uneven))
check(legacy.paid == 35000 && legacy.monthly == 32500 && legacy.target == 100000, "legacy sums unchanged")
for whole in [true,false] {
    var d = book(uneven)
    try finamiConfirmPayment(.init(payment: finamiUpcomingPayments(d)[0], mode: .markOnly, paidDate: noon, amount: 30000, wholeMonth: whole), in: &d)
    let o = d.obligations[0]
    check(o.remaining == 35000 && (whole ? o.due > noon && o.monthly == 35000 : o.due == noon && o.monthly == 32500), "whole \(whole)")
    try finamiUndoPayment(d.paidRecords![0].id, in: &d)
    let u = d.obligations[0]
    check(u.target == uneven.target && u.paid == uneven.paid && u.monthly == uneven.monthly && u.due == noon && u.dueDay == uneven.dueDay && u.currentDuePaid == nil, "restore whole \(whole)")
}
var last = loan(); last.target = 99999; last.paid = 66666; last.monthly = 33333
let finalRow = BankRow(source: "ПУМБ", date: noon, signed: -33334, note: "Phone", original: 33334, currency: "UAH")
var charge = debit; charge.amount = 33334; charge.bankKey = finalRow.key
var settle = FinamiInstallmentChoice(contract:"L", mode:.current); settle.closesRounding = true
var finalDB = try FinamiImportPreparation.prepare(before: book(last), operations:[charge], recordUndo:false, choices: FinamiStatementChoices(account:"card", rows:[finalRow], installments:[finalRow.id:settle])).database
check(finalDB.obligations[0].target == 100000 && finalDB.obligations[0].paid == 100000 && finalDB.paidRecords?.first?.amount == 33334, "explicit last debit revises total")
if let id = finalDB.paidRecords?.first?.id {
    try finamiUndoPayment(id, in: &finalDB)
    check(finalDB.obligations[0].target == 99999 && finalDB.obligations[0].paid == 66666, "undo revised total")
    var batch = BankBatch(); batch.rows = [finalRow]
    check(FinamiStatementFacts(batch, account:"card", history:finalDB.operations, in:finalDB).rows.isEmpty && finalDB.operations.count == 1, "same file after unlink offers no second debit")
}
let prior = noon.addingTimeInterval(-32*day)
uneven.due = prior
let r1 = BankRow(source:"ПУМБ",date:prior,signed:-30000,note:"Phone",original:30000,currency:"UAH")
let r2 = BankRow(source:"ПУМБ",date:noon,signed:-35000,note:"Phone",original:35000,currency:"UAH")
var op1 = debit; op1.date = prior; op1.amount = 30000; op1.bankKey = r1.key
var op2 = debit; op2.id = "second"; op2.amount = 35000; op2.bankKey = r2.key
var pick = FinamiInstallmentChoice(contract:"L",mode:.current)
let waiting = try FinamiImportPreparation.prepare(before:book(uneven), operations:[op1], recordUndo:false, choices:FinamiStatementChoices(account:"card",rows:[r1],installments:[r1.id:pick])).database
check(waiting.obligations[0].paid == 35000 && waiting.operations.count == 1 && (waiting.paidRecords ?? []).isEmpty, "no answer keeps debit only")
pick.wholeMonth = true
let pair = try FinamiImportPreparation.prepare(before:book(uneven), operations:[op1,op2], recordUndo:false, choices:FinamiStatementChoices(account:"card",rows:[r1,r2],installments:[r1.id:pick,r2.id:.init(contract:"L",mode:.current)])).database
check(pair.obligations[0].remaining == 0 && pair.obligations[0].monthly == 35000 && pair.paidRecords?.count == 2, "second row uses new monthly")
pick.answerBasis = uneven
var changed = uneven; changed.monthly = 33000
let stale = try FinamiImportPreparation.prepare(before:book(changed), operations:[op1], recordUndo:false, choices:FinamiStatementChoices(account:"card",rows:[r1],installments:[r1.id:pick])).database
check(stale.operations.count == 1 && stale.obligations == [changed] && (stale.paidRecords ?? []).isEmpty, "changed monthly invalidates an old answer")
var forecastErrors = 0, accepted = 0
for i in 1...400 {
    let count = Int64(i % 59 + 2), left = Int64(i * 8191 % 50000 + 100)
    guard let m = finamiTermMonthly(target: left + 2000, left: left, count: count) else { continue }
    accepted += 1
    let planned = finamiPlannedOccurrences(id: "test", start: noon, amount: m, remaining: left, subsequentAmount: m, component: .month, step: 1, interval: DateInterval(start: noon, duration: day*2000), payments: finamiRoundingPayments(target: left + 2000, monthly:m))
    if planned?.count != Int(count) || planned?.reduce(Int64(0), { $0 + $1.amount }) != left { forecastErrors += 1 }
}
check(accepted > 350 && forecastErrors == 0, "forecast sample accepted \(accepted), forecastErrors \(forecastErrors)")
// Precision 03: a smaller last debit must not redistribute the whole balance.
var fixed = loan(); fixed.target = 1000000; fixed.paid = 0; fixed.monthly = 90000
check(finamiApplyInstallment(&fixed, scheduled: noon, amount: 89995) && fixed.monthly == 90000 && fixed.remaining == 910005 && fixed.estimatedTerms == 11, "keep 900 x 10 and 100.05")
for tracked: Int64 in [0,66666] {
    for amount: Int64 in [33333,33334] {
        let options = finamiInstallmentModes(last, amount: amount, date: noon.addingTimeInterval(-20*day), tracked: tracked)
        check(options.contains(.early) && options.contains(.historical) == (tracked == 0), "early final payment, tracked \(tracked), amount \(amount)")
    }
}
do {
    var phone = loan(); phone.target = 100000; phone.monthly = 25000; phone.paid = 0; phone.due = prior
    func line(_ amount:Int64, _ offset:Double) -> BankRow {
        BankRow(source:"ПУМБ", date:prior.addingTimeInterval(offset*day), signed:-amount, note:"Phone", original:amount, currency:"UAH")
    }
    let one = line(20000,0), two = line(5000,5), three = line(25000,32), rows = [three,two,one]
    var partial = FinamiInstallmentChoice(contract:"L",mode:.current); partial.wholeMonth = false
    let pay = FinamiInstallmentChoice(contract:"L",mode:.current)
    let choices = [one.id:partial,two.id:pay,three.id:pay]
    check(finamiInstallmentModes(phone,row:two,rows:rows,choices:[one.id:partial],records:[]).contains(.current), "partial leaves another payment available")
    let preview = finamiInstallmentAfter(phone,before:three,rows:rows,choices:choices)
    check(preview?.remaining == 75000 && preview?.nextCharge == 25000, "two parts close one month")
    let other = FinamiInstallmentChoice(contract:"B",mode:.current)
    check(finamiInstallmentAfter(phone,before:two,rows:rows,choices:[one.id:other]) == phone, "another contract is isolated")
    let same = line(5000,0)
    check(!finamiInstallmentModes(phone,row:same,rows:[one,same],choices:[one.id:partial],records:[]).contains(.current), "same time blocked")
    check(finamiInstallmentModes(phone,row:same,rows:[one,same],choices:[one.id:other],records:[]).contains(.current), "same time on another contract allowed")
    func imported(_ list:[BankRow], _ answers:[String:FinamiInstallmentChoice]) throws -> Database {
        let ops = list.map { r -> Operation in
            var op = debit; op.id = r.id; op.bankKey = r.key; op.amount = abs(r.signed); op.date = r.date
            return op
        }
        return try FinamiImportPreparation.prepare(before:book(phone), operations:ops, recordUndo:false, choices:FinamiStatementChoices(account:"card",rows:list,installments:answers)).database
    }
    let result = try imported(rows,choices)
    check(result.obligations[0].remaining == 50000 && result.paidRecords?.count == 3 && result.operations.count == 3, "200 + 50 + 250 recorded once")
    let first = line(25000,0), pending = line(20000,30)
    let gap = try imported([first,pending,three],[first.id:pay,pending.id:pay,three.id:pay])
    check(gap.obligations[0].remaining == 50000 && gap.operations.count == 3 && gap.paidRecords?.count == 2, "unanswered middle row kept only as debit")
}
// Precision 04. Model the selected button, then save the same answers through the real import.
do {
    func line(_ sum: Int64, _ age: Int, _ note: String = "Phone") -> BankRow {
        BankRow(source:"ПУМБ",date:noon.addingTimeInterval(-Double(age)*day),signed:-sum,note:note,original:sum,currency:"UAH")
    }
    func contract(_ target: Int64, paid: Int64 = 25000) -> Obligation {
        var o = loan(); o.target = target; o.paid = paid; o.monthly = 25000; o.due = noon.addingTimeInterval(-30*day); return o
    }
    func op(_ r: BankRow) -> Operation {
        var x = debit; x.id = r.id; x.date = r.date; x.bankKey = r.key; x.amount = abs(r.signed); return x
    }
    typealias Picks = [String:FinamiInstallmentChoice]
    let history = FinamiInstallmentChoice(contract:"L",mode:.historical)
    let early = FinamiInstallmentChoice(contract:"L",mode:.early)
    let current = FinamiInstallmentChoice(contract:"L",mode:.current)
    func commit(_ db: Database, _ rows:[BankRow], _ picks:Picks) throws -> Database {
        try FinamiImportPreparation.prepare(before:db,operations:db.operations + rows.map(op),recordUndo:false,
            choices:FinamiStatementChoices(account:"card",rows:rows,installments:picks)).database
    }
    // A historical debit rules out the mark only for farther debits on the same side.
    do {
        let o = contract(200_000, paid: 50_000)
        let first = line(25_000, 50), second = line(25_000, 20), date = line(25_000, 58).date
        let mark = FinamiPaidRecord(paymentID: o.id, scheduledDate: date, paidDate: date, amount: 25_000, currency: "UAH")
        var original = book(o)
        original.paidRecords = [mark]
        let rows = [second, first], link = FinamiInstallmentMode.marked(mark.id)
        let seen: Set<FinamiSimilarRecord> = [FinamiSimilarRecord(mark)]
        let past = FinamiInstallmentChoice(contract: o.id, mode: .historical, seen: seen)
        let picks = [first.id: past]
        func menu(_ answers: Picks, debits: [String: Operation]? = nil) -> [FinamiInstallmentMode] {
            finamiInstallmentModes(o, row: second, rows: rows, choices: answers, records: [mark], debits: debits)
        }
        let saved = try commit(original, [first], picks)
        let actual = finamiInstallmentModes(saved.obligations[0], row: second, rows: [second], choices: [:], records: saved.paidRecords ?? [])
        check(!menu(picks).contains(link) && menu(picks) == actual && !actual.isEmpty, "history preview matches every option after saving the first debit")
        check(saved.obligations[0].remaining == 150_000 && saved.paidRecords?.first(where: { $0.operationID == first.id })?.differentFrom == [mark.id], "history records the distinction without reducing debt")
        check(menu([:]).contains(link) && menu(picks, debits: [second.id: op(second)]).contains(link), "removed or ineligible history restores the mark")
        let queue = finamiQueueBefore(o, row: second, rows: rows, choices: picks, records: [mark])
        func offered(_ age: Int) -> Bool { queue.modes(25_000, date: line(25_000, age).date).contains(link) }
        check(offered(55) && offered(50) && offered(60) && !offered(20), "nearer, equal and opposite dates keep the mark, farther does not")
        var other = o
        other.id = "other"
        var separate = mark
        separate.id = "other-mark"
        separate.paymentID = other.id
        check(finamiInstallmentModes(other, row: second, rows: rows, choices: picks, records: [mark, separate]).contains(.marked(separate.id)), "another contract keeps its own mark")
        let prior = FinamiInstallmentChoice(contract: o.id, mode: link, seen: seen)
        check(finamiInstallmentModes(o, row: first, rows: rows, choices: [second.id: prior], records: [mark]).contains(.historical), "earlier historical choice stays available")
        check(queue.applying(prior, amount: 25_000, date: second.date) == nil, "a previously selected later mark becomes stale")
        let both = try commit(original, rows, [first.id: past, second.id: prior])
        check(both.operations.count == 2 && both.obligations[0].remaining == 150_000 && both.paidRecords?.count == 2 && both.paidRecords?.contains(where: { $0.id == mark.id && $0.operationID == nil }) == true, "stale choice saves the debit without replacing or attaching the mark")
    }
    let h = line(25000,80), e = line(25000,50)
    for (total,sum,whole,balance) in [(100000,25000,nil,25000),(100000,20000,true,30000),(100000,20000,false,30000),(75000,25001,nil,0),(75000,24999,nil,0)] as [(Int64,Int64,Bool?,Int64)] {
        let o = contract(total), r = line(sum,1), rows = [r,e,h]
        var picks = [h.id:history,e.id:early]
        let q = finamiQueueBefore(o,row:r,rows:rows,choices:picks,records:[])
        var answer = current; answer.wholeMonth = whole; answer.closesRounding = q.state.canAdjustLast(sum); answer.answerBasis = q.state
        picks[r.id] = answer
        let saved = try commit(book(o),rows,picks)
        check(q.state.remaining == total-50000 && q.applying(answer,amount:sum,date:r.date)?.state == saved.obligations[0] && saved.obligations[0].remaining == balance && saved.paidRecords?.count == 3, "history, early, \(sum), whole \(String(describing: whole))")
    }
    let o = contract(125000,paid:50000), large = line(50000,80), old = op(line(10000,90))
    var db = book(o); db.operations = [old]
    db.paidRecords = [finamiHistoricalPaymentRecord(obligation:o,operation:old,accounts:db.accounts,records:[])!]
    let r = line(25000,1), rows = [large,e,r], picks = [large.id:history,e.id:early,r.id:current]
    let before = finamiQueueBefore(o,row:r,rows:rows,choices:picks,records:db.paidRecords!)
    let saved = try commit(db,rows,picks)
    check(before.state.remaining == 75000 && saved.obligations[0].remaining == 50000 && saved.paidRecords?.count == 2, "stale history must not authorize early payment")
    check(finamiInstallmentModes(o,row:e,rows:rows,choices:[large.id:history],records:db.paidRecords!) == [.historical], "stale history leaves the right menu option")
    let a = line(25000,80,"A"), b = line(25000,80,"B"), base = contract(100000)
    for same in [[a,b],[b,a]] {
        let both = [a.id:history,b.id:history]
        let tied = try commit(book(base),same,both)
        check(tied.paidRecords?.count == 1 && tied.paidRecords?.first?.operationID == same[0].id && finamiInstallmentModes(base,row:same[1],rows:same,choices:both,records:[]).isEmpty,"history tie respects source order")
    }
    let later = line(25000,40)
    check(finamiInstallmentModes(base,row:e,rows:[later,e],choices:[later.id:history],records:[]) == [.historical],"a later history row never authorizes early payment")
    var marked = book(base)
    try finamiConfirmPayment(.init(payment:finamiUpcomingPayments(marked)[0],mode:.markOnly,paidDate:noon,amount:25000),in:&marked)
    let refreshed = finamiQueueBefore(marked.obligations[0],row:r,rows:[r],choices:[:],records:marked.paidRecords!)
    let markedSave = try commit(marked,[r],[r.id:current])
    check(refreshed.applying(current,amount:25000,date:r.date) == nil && markedSave.obligations == marked.obligations,"new mark invalidates choice before save")
    var tested = 0
    for (initial, prefix, chosen, target, expected) in [
        (book(base),[BankRow](),Picks(),r,[FinamiInstallmentMode.current,.historical]),
        (book(base),[h],[h.id:history],e,[.early]),
        (db,[large],[large.id:history],e,[.historical]),
        (book(base),[h,e],[h.id:history,e.id:early],line(20000,1),[.current]),
        (book(contract(75000)),[h,e],[h.id:history,e.id:early],line(25001,1),[.current]),
        (marked,[],[:],r,[.marked(marked.paidRecords![0].id),.current,.historical])
    ] as [(Database,[BankRow],Picks,BankRow,[FinamiInstallmentMode])] {
        let items = prefix + [target], original = initial.obligations[0], records = initial.paidRecords ?? []
        let menu = finamiInstallmentModes(original,row:target,rows:items,choices:chosen,records:records)
        check(Set(menu) == Set(expected),"all eligible buttons \(menu)")
        let queue = finamiQueueBefore(original,row:target,rows:items,choices:chosen,records:records)
        let value = abs(target.signed)
        for button in menu {
            var answer = FinamiInstallmentChoice(contract:"L",mode:button)
            answer.seen = Set(finamiInstallmentMarks(original,amount:value,date:target.date,records:records).map { FinamiSimilarRecord($0) })
            if queue.state.needsTermChoice(value) { answer.wholeMonth = false; answer.answerBasis = queue.state }
            if queue.state.canAdjustLast(value) { answer.closesRounding = true; answer.answerBasis = queue.state }
            var selected = chosen; selected[target.id] = answer
            let stored = try commit(initial,items,selected)
            check(stored.paidRecords?.contains { $0.operationID == target.id } == true && queue.applying(answer,amount:value,date:target.date)?.state == stored.obligations[0], "button saves \(button)")
            tested += 1
        }
    }
    check(tested >= 8,"tested \(tested) menu choices")
    let single = [h.id:history]
    for kind in [Kind.creditRepayment,.expense,.transfer] {
        var joined = op(h); joined.bankKey = nil; joined.kind = kind
        let attached = finamiAttachStatement(h,to:&joined,account:"card",batch:"test")
        let allowed = attached && finamiAvailableDebit(joined,account:"card",used:[])
        check(allowed == (kind == .creditRepayment) && !finamiAvailableDebit(joined,account:"card",used:[joined.id]),"attachment eligibility \(kind)")
    }
    var priorDebit = op(h); priorDebit.bankKey = nil; priorDebit.importBatch = nil
    var existing = book(base); existing.operations = [priorDebit]
    var attached = priorDebit
    check(finamiAttachStatement(h,to:&attached,account:"card",batch:"join"),"attach to existing repayment")
    let joined = try FinamiImportPreparation.prepare(before:existing,operations:[attached],recordUndo:false,choices:FinamiStatementChoices(account:"card",rows:[h],installments:single)).database
    check(joined.operations.count == 1 && joined.paidRecords?.first?.operationID == attached.id,"joined repayment links without duplicate")
    var incoming = op(h); incoming.id = "counterpart"; incoming.account = "other"; incoming.kind = .income; incoming.bankKey = "other-key"
    for counterpart in [nil, Optional(incoming)] {
        let transfer = finamiStatementTransfer(base:op(h),row:h,account:"card",otherAccount:"other",counterpart:counterpart)
        check(transfer.map { !finamiAvailableDebit($0,account:"card",used:[]) } == true,"exclude transfer, paired: \(counterpart != nil)")
    }
    for active in [false,true,false,true] {
        let eligible = active ? [h.id:op(h)] : [:]
        let available = finamiInstallmentModes(base,row:e,rows:[h,e],choices:single,records:[],debits:eligible)
        check(available == (active ? [.early] : [.historical]),"reversing a skip or transfer preserves choice \(active)")
    }
    var bank = finamiUpcomingPayments(book(base))[0]
    bank.confirmedSchedule = [FinamiScheduleRow(date:noon,amount:25000)]
    check(bank.requiresUpdatedSchedule(30000) && !bank.requiresUpdatedSchedule(75000) && !bank.requiresUpdatedSchedule(20000),"bank schedule permits partial or full payoff")
}
if failures > 0 { print("FAIL: \(failures)"); exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Sort.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiHistoryQuery.swift Finora/FinamiLookOperationsCore.swift Finora/FinamiDateText.swift Finora/FinamiCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiStatementSave.swift Finora/FinamiStatementFacts.swift Finora/FinamiStatementRepeats.swift Finora/FinamiStatementSubscriptions.swift Finora/FinamiIncomingChoice.swift Finora/FinamiImportPreparation.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
import re
pay = open('Finora/FinamiPayments.swift', encoding='utf-8').read()
edit = open('Finora/FinamiObligationViews.swift', encoding='utf-8').read()
assert re.search(r'onChange\(of:enteredAmount\)[^\n]*closesRounding=false', pay), 'another sum needs another answer'
assert re.search(r'onChange\(of: \[payment, target, paid, monthly, remainingText\]\)[^\n]*closesRounding = false', edit), 'also in the editor'
assert 'closesRounding: closesRounding && roundingRest != nil' in pay and '@State private var closesRounding = false' in pay
print('PASS: an answer belongs to one sum (source check)')
PY
