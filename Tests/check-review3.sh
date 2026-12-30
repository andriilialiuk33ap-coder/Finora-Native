#!/usr/bin/env bash
# 2026-12-23, review 3: sums that did not agree with each other. Every example is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
{ echo 'import Foundation'; sed -n '/^enum OperationSort:/,/^}/p' Finora/IzanamiFeatures.swift; sed -n '/^func finamiPaymentCount/,/^}/p' Finora/FinamiRedesignParts.swift; sed -n '/^func finamiWeekdayName(/,/^func finamiRealMinus(/p' Finora/FinamiDesignSystem.swift; } > "$tmp/Sort.swift"
{ echo 'import Foundation'; sed -n '/^func finamiReminderToEdit(/,/^}/p' Finora/FinamiReminderSaving.swift; } > "$tmp/Reminder.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
setvbuf(stdout, nil, _IONBF, 0)
func check(_ ok: Bool, _ label: String) { if !ok { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
let day: TimeInterval = 86_400, now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))

// 103. The kopiykas that rounding leaves belong to the last payment.
func count(_ target: Int64, _ paid: Int64, _ monthly: Int64) -> [Int] { finamiPaymentCount(target: target, paid: paid, monthly: monthly, confirmedSchedule: false).map { [$0.paid, $0.total] } ?? [] }
check(count(1_000_000, 0, 333_333) == [0, 3] && count(1_250_000, 0, 208_333) == [0, 6] && count(1_000_000, 0, 333_334) == [0, 3], "three payments are three, six are six")
check(count(250_000, 0, 100_000) == [0, 3] && count(500, 0, 100_000) == [0, 1], "a smaller last payment is still a payment")
func loan(_ target: Int64, _ monthly: Int64) -> Obligation { Obligation(id: "a", kind: .installment, name: "A", target: target, monthly: monthly, due: now) }
for (target, monthly, times) in [(Int64(1_000_000), Int64(333_333), 3), (1_250_000, 208_333, 6), (1_000_000, 333_334, 3), (250_000, 100_000, 3)] {
    let o = loan(target, monthly)
    let plan = finamiPlannedOccurrences(id: "a", start: o.due, amount: o.nextCharge, remaining: o.remaining, subsequentAmount: o.monthly, component: .month, step: 1, interval: DateInterval(start: now, duration: 900 * day))!
    check(plan.count == times && plan.map(\.amount).reduce(0, +) == target, "\(target) by \(monthly): the plan has \(times) dates and the whole debt")
    var exact = o, usual = o
    for _ in 0..<times { check(finamiApplyInstallment(&exact, scheduled: exact.due, amount: exact.nextCharge), "the next payment is accepted") }
    for _ in 0..<times { check(finamiApplyInstallment(&usual, scheduled: usual.due, amount: min(monthly, usual.remaining), closesRounding: true), "so is the usual sum") }
    check(exact.remaining == 0 && usual.remaining == 0 && usual.currentDuePaid == nil, "and nothing is left")
}
var part = loan(1_000_000, 333_333); part.paid = 666_666
check(part.nextCharge == 333_334, "the last payment takes the kopiyka")
var small = part
check(finamiApplyInstallment(&small, scheduled: small.due, amount: 330_000) && small.remaining == 3_334 && small.currentDuePaid == 330_000, "a payment that is short by more than rounding forgives nothing")
check(finamiApplyInstallment(&small, scheduled: small.due, amount: 3_333, closesRounding: true) && small.remaining == 0, "its rest settles the debt")
var typed = part
check(finamiApplyEditorPayment(&typed, amount: 333_333, closesRounding: true) && typed.remaining == 0 && typed.currentDuePaid == nil, "the same in the editor of the contract")
let entered = FinamiEditorPayment(before: part, operation: Operation(id: "e", kind: .creditRepayment, amount: 333_333, date: now, account: "card"))
let revised = try finamiEditorPaymentRecord(entered, after: typed, prior: [], renewed: [])?.obligationUndo
check(revised?.afterPaid == 999_999 && revised?.afterTarget == 999_999 && revised?.target == 1_000_000, "actual payments become the total, preserving the old one for undo")
var debts = Database(); debts.accounts.append(Account(id: "card", name: "Card", opening: 1_000_000)); debts.obligations = [part]
let last = finamiUpcomingPayments(debts)[0]
try finamiConfirmPayment(.init(payment: last, mode: .markOnly, paidDate: now, amount: 333_333, closesRounding: true), in: &debts)
check(debts.obligations[0].remaining == 0 && finamiUpcomingPayments(debts).isEmpty, "paid by the usual sum: no payment of one kopiyka next month")
try FinamiDatabaseSafety.validate(debts)
try finamiUndoPayment(debts.paidRecords![0].id, in: &debts)
check(debts.obligations == [part], "and it can be undone")

// 99. The day of the month is not a part of the sum.
for (text, sum) in [("оренда 12 тисяч 22 грудня", Int64(1_200_000)), ("12 тисяч 22 числа", 1_200_000), ("12 тисяч 5-го", 1_200_000), ("5 тисяч 200 за продукти", 520_000), ("5 тисяч 200 гривень", 520_000)] {
    check(finamiVoiceAmount(text) == sum, "«\(text)»")
}

// 98. Undoing a payment also returns the price that its debit has set.
func subscription(_ price: Int64) -> Database {
    var db = Database(); db.accounts.append(Account(id: "card", name: "Card", opening: 1_000_000))
    db.subscriptions = [SubscriptionRecord(id: "s", name: "S", amount: price, currency: "UAH", period: .month, next: now.addingTimeInterval(-day))]
    return db
}
var db = subscription(10_000)
let first = db.subscriptions![0], bill = finamiUpcomingPayments(db)[0]
try finamiConfirmPayment(.init(payment: bill, mode: .markOnly, paidDate: now.addingTimeInterval(-day)), in: &db)
let debit = Operation(id: "d", kind: .expense, amount: 12_000, date: now.addingTimeInterval(-day), category: "Без категорії", note: "S", account: "card")
db.operations = [debit]
try finamiConfirmPayment(.init(payment: finamiUpcomingPayments(db)[0], mode: .existing, paidDate: debit.date, accountID: "card", existing: debit, amount: 12_000, unlinked: .same(db.subscriptions![0].payments.last!), price: .always), in: &db)
check(db.subscriptions![0].amount == 12_000, "the debit sets the new price")
var changed = db; changed.subscriptions![0].amount = 15_000
try finamiUndoPayment(db.paidRecords![0].id, in: &db)
check(db.subscriptions![0].amount == 10_000 && db.subscriptions![0].next == first.next, "undo returns the old one")
try finamiUndoPayment(changed.paidRecords![0].id, in: &changed)
check(changed.subscriptions![0].amount == 15_000, "a price typed since then stays")

// 104. A refund of a split purchase.
var buy = Operation(id: "buy", kind: .expense, amount: 100_000, date: now.addingTimeInterval(-2 * day), category: "Продукти", note: "Shop", account: "card")
buy.split = [.init(category: "Дім", amount: 70_000)]
let back = Operation(id: "back", kind: .refund, amount: 70_000, date: now.addingTimeInterval(-day), category: "Інше", note: "Shop", account: "card")
func net(_ rows: [Operation], _ name: String) -> Int64 { rows.map { $0.share(of: name) }.reduce(0, +) }
check(finamiRefundPart(buy, amount: 70_000) == "Дім" && finamiRefundPart(buy, amount: 5_000) == "Продукти", "the part of the same sum is offered first")
var rows = [buy, back]
check(finamiLinkRefund("back", to: "buy", category: "Дім", in: &rows) && finamiSynchronizeRefundLinks(&rows), "linked to a part")
check(net(rows, "Продукти") == 30_000 && net(rows, "Дім") == 0, "the refund lowers its own part, also after saving")
var whole = rows; whole[0].split = nil
check(finamiSynchronizeRefundLinks(&whole) && whole[1].category == "Продукти", "without the split it follows the purchase")
check(finamiUnlinkRefund("back", in: &rows) && rows[1] == back, "unlinking returns the refund as it was")
check(!finamiLinkRefund("back", to: "buy", category: "Авто", in: &rows), "a category that the purchase does not have is refused")
var receipt = back; receipt.kind = .receipt; receipt.receiptTreatment = .reimbursement; receipt.refundOriginalID = "buy"; receipt.receiptExpenseCategory = "Дім"
var paidBack = [buy, receipt]
check(finamiSynchronizeRefundLinks(&paidBack) && net(paidBack, "Дім") == 0 && net(paidBack, "Продукти") == 30_000, "the same for a compensation")

// 102, 105. The sum above the list is the sum of Reports.
let future = Operation(id: "f", kind: .expense, amount: 50_000, date: now.addingTimeInterval(3 * day), category: "Дім", account: "card")
check(FinamiOperationTotals([buy, future], before: finamiPlannedFrom(now))?.expense == 100_000, "a later operation is not spent yet")
check(FinamiOperationTotals([buy, future], category: "Дім", before: finamiPlannedFrom(now))?.expense == 70_000, "a split purchase counts with its part")
check(finamiFilterCategories([buy]) == ["Дім", "Продукти"], "a category of a part is in the filter")

// 106. The same income as in Reports.
var gift = back; gift.kind = .receipt; gift.receiptTreatment = .income
func income(_ o: Operation) -> Int { FinamiHistoryQuery(kind: Kind.income.rawValue, account: "all", category: "all", search: "", sort: .newest, hideAmounts: false).apply(to: [o], names: [:]).count }
check(income(gift) == 1 && income(back) == 0 && income(receipt) == 0, "a receipt that counts as income is found")

// 107. An exchange with its accounts swapped.
let rate = Decimal(40), swapped = finamiSwappedExchange(received: 400_000, rate: rate)!
check(swapped.amount == 400_000 && fxMinor(swapped.amount, rate: fxRate(swapped.rate)!, divide: true) == 10_000, "100 $ to 4 000 ₴ becomes 4 000 ₴ to 100 $")
check(finamiSwappedExchange(received: nil, rate: rate) == nil && finamiSwappedExchange(received: 100, rate: nil) == nil, "without a rate nothing is guessed")

// 112
let used = FinamiBudgetUsage(actual: 70_000, planned: 5_000)
check(finamiBudgetText(used, budget: 100_000) { String($0) } == "лишилось 30000 · ще 5000 записано на майбутні дати", "the budget names what is written down ahead")
check(finamiBudgetText(.init(actual: 120_000, planned: 0), budget: 100_000) { String($0) } == "перевищено на 20000", "nothing more without it")

// 100. The same file with another answer.
var row = BankRow(source: "T", date: now, signed: 5_000, note: "X", original: 5_000, currency: "UAH", fee: 0); row.directionUnknown = true; row.operationType = "?"
var file = BankBatch(); file.rows = [row]
let out = bankApplyDirections(file, ["?": .outgoing]), into = bankApplyDirections(file, ["?": .incoming])
var saved = Operation(id: "k", kind: .expense, amount: 5_000, date: now, account: "card"); saved.bankKey = out.rows[0].key
func earlier(_ batch: BankBatch) -> [String] { FinamiEarlierImportIndex(operations: [saved], account: "card", batch: batch).matches(batch.rows[0]).map(\.id) }
check(earlier(into) == ["k"], "a second import with the other direction is a question")
var known = file; known.rows[0].directionUnknown = nil
check(earlier(known).isEmpty, "a refund that the bank itself has signed is not")

// 108
func reminder(_ id: String, _ offset: TimeInterval, on: Bool = true, _ repeats: ReminderRepeat = .once) -> PersonalReminder {
    var r = PersonalReminder(title: "R", date: now.addingTimeInterval(offset), linkedID: "a"); r.id = id; r.enabled = on; r.recurrence = repeats; return r
}
check(finamiReminderToEdit([reminder("old", -day)], for: "a", now: now) == nil, "a past reminder does not stand in the way of a new one")
check(finamiReminderToEdit([reminder("old", -day), reminder("off", day, on: false), reminder("new", day)], for: "a", now: now)?.id == "new", "the coming one opens")
check(finamiReminderToEdit([reminder("m", -day, .monthly)], for: "a", now: now)?.id == "m" && finamiReminderToEdit([reminder("new", day)], for: "b", now: now) == nil, "a repeating one stays, a foreign one does not")

// The account of the last payment.
func paid(_ id: String, _ offset: TimeInterval, _ account: String?) -> FinamiPaidRecord { FinamiPaidRecord(paymentID: id, scheduledDate: now, paidDate: now.addingTimeInterval(offset), amount: 1, currency: "UAH", accountID: account) }
let paidRows = [paid("a", -day, "card"), paid("a", -40 * day, "old"), paid("a", 0, nil), paid("b", 0, "other")]
check(finamiLastPaymentAccount("a", records: paidRows, accounts: ["card", "old", "other"]) == "card", "the last payment names the account, not the last row")
check(finamiLastPaymentAccount("a", records: paidRows, accounts: ["old", "other"]) == "old", "a deleted account is not offered")
check(finamiLastPaymentAccount("a", records: paidRows + [paid("a", -day, "old")], accounts: ["card", "old"]) == "old", "on the same day the later record wins")
check(finamiLastPaymentAccount("c", records: paidRows, accounts: ["card"]) == nil, "the first payment has nothing to offer")

// 113
check(finamiWeekdayName(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12))!) == "Середа", "Wednesday is «Середа»")
check(finamiSentenceCase("лютий 2027 р.") == "Лютий 2027 р." && finamiSentenceCase("").isEmpty && finamiRealMinus("-42 506 ₴") == "−42 506 ₴", "one capital letter and one minus")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Sort.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiHistoryQuery.swift Finora/FinamiLookOperationsCore.swift Finora/FinamiDateText.swift Finora/FinamiCore.swift Finora/FinamiAssistantCore.swift "$tmp/Reminder.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
