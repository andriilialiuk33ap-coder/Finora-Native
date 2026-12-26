#!/usr/bin/env bash
# РО4 (owner, 2026-12-23): a new screenshot of a known installment says what was paid and offers the expense.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences|DashboardItem|AppearancePreferences):'
  echo 'struct DashboardItem: Codable { var categorySelection: [String]? = nil }'
  echo 'struct AppearancePreferences: Codable { var hideAmounts: Bool? = nil; var designEditorFavorites: [String]? = nil }'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every name, amount and card is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let day: TimeInterval = 86400
let now = Date(timeIntervalSince1970: 1_796_500_000), due = now.addingTimeInterval(-2 * day)
var phone = Obligation(id: "phone", kind: .installment, name: "Телефон", target: 3_000_000, paid: 1_500_000, monthly: 250_000, due: due)
let tablet = Obligation(id: "tablet", kind: .installment, name: "Планшет", target: 900_000, paid: 0, monthly: 90_000, due: due)
func draft(_ remaining: Int64?, name: String = "", total: Int64? = 3_000_000, monthly: Int64? = 250_000, paid: Int? = nil, count: Int? = nil) -> ScanInstallmentDraft {
    var d = ScanInstallmentDraft(); d.name = name; d.total = total; d.remaining = remaining; d.monthly = monthly; d.paidCount = paid; d.paymentCount = count; return d
}
func match(_ d: ScanInstallmentDraft, _ all: [Obligation], bank: String? = nil, photo: Set<String> = ["new"]) -> FinamiInstallmentMatch { finamiInstallmentMatch(d, bank: bank, photoIDs: photo, obligations: all) }

check(match(draft(1_250_000), [phone, tablet]) == .init(id: "phone", others: []), "the contract is found by its total and monthly amount")
var twin = phone; twin.id = "twin"; twin.name = "Навушники"
check(match(draft(1_250_000), [phone, twin]) == .init(id: nil, others: ["phone", "twin"]), "two equal contracts are asked about, not guessed")
check(match(draft(1_250_000, name: "навушники "), [phone, twin]).id == "twin", "the name decides between equal ones")
phone.creditBank = "pumb"; twin.creditBank = "abank"
check(match(draft(1_250_000), [phone, twin], bank: "ПУМБ").id == "phone", "another bank is another contract")
phone.creditBank = nil; twin.creditBank = nil
twin.scanFingerprint = "seen"
check(match(draft(1_250_000), [phone, twin], photo: ["seen"]).id == "twin", "the same screenshot belongs to its contract")
check(match(draft(1_250_000, total: 700_000), [phone, tablet]) == .init(id: nil, others: []), "an unknown contract is a new one")
check(match(draft(nil, total: nil, monthly: nil), [phone]).id == nil && match(draft(1_250_000, name: "Телефон", total: nil), [phone]).id == "phone", "without a total only the name can tell")
func counted(_ monthly: Int64, name: String = "") -> ScanInstallmentDraft { var d = draft(1_000_000, name: name, monthly: monthly); d.monthlyEstimated = true; return d }
check(match(counted(1_000_000), [phone]) == .init(id: nil, others: ["phone"]), "another purchase of the same price is asked about, not written over the contract")
check(match(counted(250_000), [phone]).id == "phone" && match(counted(1_000_000, name: "Телефон"), [phone]).id == "phone", "the same payment or name still finds it")
check(match(draft(1_250_000, monthly: nil), [phone]) == .init(id: nil, others: ["phone"]) && match(draft(1_250_000, name: "Телефон", monthly: nil), [phone]).id == "phone", "without a payment the same price alone is not enough")
var loan = phone; loan.kind = .owe
check(match(draft(1_250_000), [loan]).id == nil, "a debt to a person is not an installment")

check(finamiInstallmentNews(phone, remaining: 1_250_000) == .paid(250_000, count: 1), "one payment")
check(finamiInstallmentNews(phone, remaining: 1_000_000) == .paid(500_000, count: 2), "two payments")
check(finamiInstallmentNews(phone, remaining: 1_400_000) == .paid(100_000, count: nil), "an uneven difference is not called a number of payments")
check(finamiInstallmentNews(phone, remaining: 1_500_000) == .same && finamiInstallmentNews(phone, remaining: 1_600_000) == .more(100_000), "no new payment, and a larger debt")
check(finamiInstallmentNews(phone, remaining: 0) == .paid(1_500_000, count: 6), "closed")
var part = phone; part.currentDuePaid = 100_000; part.paid += 100_000
check(finamiInstallmentNews(part, remaining: 1_250_000) == .paid(150_000, count: 1), "the rest of a month that was paid in part")

check(finamiInstallmentRemaining(draft(1_250_000), contract: phone) == 1_250_000, "the debt from the screenshot")
check(finamiInstallmentRemaining(draft(nil, paid: 7, count: 12), contract: phone) == 1_250_000, "the debt counted from «7 of 12»")
check(finamiInstallmentRemaining(draft(nil, paid: 12, count: 12), contract: phone) == 0 && finamiInstallmentRemaining(draft(nil), contract: phone) == nil, "closed, and an unread debt stays unknown")
check(finamiInstallmentRemaining(draft(nil, paid: 7, count: 10), contract: phone) == nil, "a count that does not fit the contract gives nothing")

func debit(_ id: String, _ amount: Int64, days: Double, kind: Kind = .creditRepayment, account: String = "card") -> Operation { Operation(id: id, kind: kind, amount: amount, date: due.addingTimeInterval(days * day), category: "Без категорії", note: "Оплата", account: account) }
let ledger = [debit("this", 250_000, days: 0), debit("early", 250_000, days: -20), debit("before", 250_000, days: -31), debit("other", 410_000, days: 0), debit("income", 250_000, days: 0, kind: .income), debit("future", 250_000, days: 9), debit("usd", 250_000, days: 0, account: "usd"), debit("used", 250_000, days: 1)]
let used = FinamiPaidRecord(paymentID: "tablet", scheduledDate: due, paidDate: due, amount: 250_000, currency: "UAH", accountID: "card", operationID: "used")
let accounts = [Account(id: "card", name: "Картка"), { var a = Account(id: "usd", name: "Долари"); a.currency = "USD"; return a }()]
func look(_ rows: [Operation], fees: Set<Int64> = []) -> [FinamiScanDebit] { finamiInstallmentDebits(phone, paid: 250_000, operations: rows, records: [used], accounts: accounts, fees: fees, now: now) }
let found = finamiInstallmentDebits(phone, paid: 250_000, operations: ledger, records: [used], accounts: accounts, now: now)
check(found.map(\.id) == ["this", "early", "usd"] && found.map(\.sure) == [true, true, false], "expenses of this payment: the same sum near the date and free; dollars stand last and are not sure")
check(finamiInstallmentLikely(found, contract: phone, paid: 250_000) == ["this"], "the only one near the date is offered as the answer")
check(finamiInstallmentLikely(look([ledger[0], debit("second", 250_000, days: 1)]), contract: phone, paid: 250_000).isEmpty, "two equally possible expenses are left to the person")
check(finamiInstallmentLikely(look([ledger[1]]), contract: phone, paid: 250_000).isEmpty, "a much earlier expense is only listed")

var db = Database(); db.accounts = accounts; db.operations = [ledger[0], ledger[7]]; db.paidRecords = [used]
var after = phone; after.paid = 1_750_000; after.due = due.addingTimeInterval(31 * day); db.obligations = [after]
var linked = db
try finamiRecordScanned(before: phone, after: after, linked: ["this": 250_000], added: nil, in: &linked)
let record = linked.paidRecords!.last!
check(linked.operations.count == 2 && record.operationID == "this" && record.amount == 250_000 && record.historicalOnly == true && linked.obligations == db.obligations, "a linked expense is not written twice and the debt falls once")
check(finamiPaymentIntegrityIssues(operations: linked.operations, accounts: linked.accounts, records: linked.paidRecords!).isEmpty, "the link is sound")
try finamiUndoPayment(record.id, in: &linked)
check(linked.paidRecords!.count == 1 && linked.obligations.first!.paid == 1_750_000, "cancelling it frees the expense, the debt stays as the bank shows it")
var added = db
let fresh = finamiNewPaymentOperation(name: "Телефон", account: accounts[0], currency: "UAH", amount: 250_000, date: now, kind: .creditRepayment, rate: nil, categories: [])!
try finamiRecordScanned(before: phone, after: after, linked: [:], added: fresh, in: &added)
check(added.operations.count == 3 && added.paidRecords!.last!.operationID == fresh.id, "a new expense is written and linked")
func refused(_ linked: [String: Int64], _ added: Operation?) -> Bool { var copy = db; do { try finamiRecordScanned(before: phone, after: after, linked: linked, added: added, in: &copy); return false } catch { return copy.operations.count == db.operations.count && copy.paidRecords!.count == 1 } }
check(refused(["used": 250_000], nil) && refused(["gone": 250_000], nil) && refused(["this": 0], nil) && refused(["this": 260_000], nil) && refused(["this": 250_000], fresh), "a used or missing expense, one that covers nothing or more than it took, and more than was paid are refused and nothing changes")
var untouched = db; try finamiRecordScanned(before: phone, after: after, linked: [:], added: nil, in: &untouched)
check(untouched.paidRecords!.count == 1, "only the debt can be updated")

// The bank adds its fee, or the money leaves an account in dollars.
let withFee = debit("fee", 254_900, days: 0)
check(look([withFee]).first.map { $0.covers == 250_000 && $0.extra == 4_900 && !$0.dollars } == true, "an expense with a fee: the payment and the difference are told apart")
check(finamiInstallmentLikely(look([withFee]), contract: phone, paid: 250_000).isEmpty, "an unknown difference is never chosen by itself")
check(finamiInstallmentLikely(look([withFee], fees: [4_900]), contract: phone, paid: 250_000) == ["fee"], "the fee confirmed before is offered first")
check(look([withFee, ledger[0]]).map(\.id) == ["this", "fee"], "the exact sum stands first")
check(look([debit("far", 254_900, days: -20), debit("big", 300_000, days: 0), debit("less", 249_000, days: 0)]).isEmpty, "a far, a much larger and a smaller expense are not a payment with a fee")
var dollars = Operation(id: "dollars", kind: .expense, amount: 252_000, date: due, category: "Без категорії", note: "Оплата", account: "usd")
dollars.sourceMinor = 6_098; dollars.entryCurrency = "USD"; dollars.exchangeRate = "41.32"
check(look([dollars]).first.map { $0.covers == 250_000 && $0.dollars && $0.extra == 0 } == true, "a dollar expense that is near by its rate")
check(finamiInstallmentLikely(look([dollars], fees: [2_000]), contract: phone, paid: 250_000).isEmpty, "dollars always wait for the person")
var paidFee = db; paidFee.operations.append(withFee)
try finamiRecordScanned(before: phone, after: after, linked: ["fee": 250_000], added: nil, in: &paidFee)
let feeRecord = paidFee.paidRecords!.last!
check(feeRecord.amount == 250_000 && feeRecord.chargedAmount == 254_900 && feeRecord.chargedCurrency == "UAH" && paidFee.obligations == db.obligations && paidFee.operations.last == withFee, "the debt falls by the payment only and the expense keeps its whole sum")
check(finamiInstallmentFees("phone", records: paidFee.paidRecords!) == [4_900] && finamiInstallmentFees("tablet", records: paidFee.paidRecords!).isEmpty, "the confirmed fee is remembered for this contract only")
var paidDollars = db; paidDollars.operations.append(dollars)
try finamiRecordScanned(before: phone, after: after, linked: ["dollars": 250_000], added: nil, in: &paidDollars)
let dollarRecord = paidDollars.paidRecords!.last!
check(dollarRecord.amount == 250_000 && dollarRecord.currency == "UAH" && dollarRecord.chargedAmount == 6_098 && dollarRecord.chargedCurrency == "USD" && finamiInstallmentFees("phone", records: paidDollars.paidRecords!).isEmpty, "dollars are kept beside the hryvnias and are not a fee")
check([paidFee, paidDollars].allSatisfy { finamiPaymentIntegrityIssues(operations: $0.operations, accounts: $0.accounts, records: $0.paidRecords!).isEmpty }, "both links are sound")

// КС3, «Без витрати»: the paid months stay in the calendar as paid ones, without an expense (owner, 2026-12-26).
func marks(_ before: Obligation, paid: Int64, linked: [String: Int64] = [:], added: Operation? = nil, _ change: (inout Database) -> Void = { _ in }) -> [FinamiPaidRecord] {
    var copy = db, next = before; next.paid += paid; copy.obligations = [next]; copy.paidRecords = nil; change(&copy)
    finamiMarkScanned(before: before, after: next, linked: linked, added: added, now: now, in: &copy)
    check(copy.operations == db.operations || added != nil, "marking writes no expense")
    return copy.paidRecords ?? []
}
let month = Calendar.current.date(byAdding: .month, value: -1, to: due)!
let one = marks(phone, paid: 250_000)
check(one.count == 1 && one[0].operationID == nil && one[0].amount == 250_000 && one[0].paidDate == due && one[0].paymentID == "phone", "a payment seen only on the screenshot is kept as paid on its date")
var behind = phone; behind.due = month
check(marks(behind, paid: 500_000).map(\.paidDate) == [month, due] && marks(behind, paid: 500_000).map(\.amount) == [250_000, 250_000], "each missed month has its own mark")
check(marks(behind, paid: 500_000, linked: ["this": 250_000]).map(\.paidDate) == [month], "the month of a linked expense is not marked twice")
check(marks(phone, paid: 250_000, linked: ["this": 250_000]).isEmpty && marks(phone, paid: 0).isEmpty, "nothing is marked when an expense covers it or nothing was paid")
check(marks(phone, paid: 1_500_000).map(\.amount) == [250_000, 1_250_000] && marks(phone, paid: 1_500_000).allSatisfy { $0.paidDate <= now }, "an early closing is marked today, never in the future")
check(marks(phone, paid: 100_000).map(\.amount) == [100_000], "an uneven sum is one mark")
var planned = phone; planned.due = month; planned.confirmedSchedule = [FinamiScheduleRow(date: month, amount: 200_000), FinamiScheduleRow(date: due, amount: 300_000), FinamiScheduleRow(date: due.addingTimeInterval(31 * day), amount: 1_000_000)]
check(marks(planned, paid: 500_000).map(\.amount) == [200_000, 300_000] && marks(planned, paid: 500_000).map(\.paidDate) == [month, due], "a bank schedule gives its own dates and sums")
// Some banks show only the debt that is left as the sum of the contract: what was paid must not become zero.
check(finamiInstallmentTotal(1_500_000, contract: phone, remaining: 1_500_000) == 3_000_000 && finamiInstallmentTotal(1_500_000, contract: phone, remaining: 1_250_000) == 3_000_000, "the sum of a known contract stays, so its paid part does too")
check(finamiInstallmentTotal(3_600_000, contract: phone, remaining: 3_100_000) == 3_600_000 && finamiInstallmentTotal(nil, contract: phone, remaining: nil) == 3_000_000, "only a debt above the whole sum needs the new one")
// Both steps on one database, as the window does (ChatGPT, 2026-12-26): a linked month never takes another one with it.
func both(_ linked: [String: Int64], on date: Date, added: Operation? = nil, times: Int = 1) throws -> [FinamiPaidRecord] {
    var copy = db, next = behind; next.paid += 500_000; copy.obligations = [next]; copy.paidRecords = nil; copy.operations[0].date = date
    // An expense never covers more than it took.
    if let sum = linked["this"], sum > copy.operations[0].amount { copy.operations[0].amount = sum; copy.operations[0].sourceMinor = nil }
    try finamiRecordScanned(before: behind, after: next, linked: linked, added: added, now: now, in: &copy)
    for _ in 0..<times { finamiMarkScanned(before: behind, after: next, linked: linked, added: added, now: now, in: &copy) }
    let again = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(copy)).paidRecords!
    check(again.count == copy.paidRecords!.count, "the history is the same after a new start")
    return again.sorted { $0.scheduledDate < $1.scheduledDate }
}
let atDue = finamiNewPaymentOperation(name: "Телефон", account: accounts[0], currency: "UAH", amount: 250_000, date: due, kind: .creditRepayment, rate: nil, categories: [])!
for (name, rows) in [("no link", try both([:], on: due)), ("the first month", try both(["this": 250_000], on: month)), ("the second month", try both(["this": 250_000], on: due)),
                     ("a new expense", try both([:], on: due, added: atDue)), ("seen twice", try both(["this": 250_000], on: due, times: 2))] {
    check(rows.map(\.amount) == [250_000, 250_000] && rows.map(\.scheduledDate) == [month, due], "both months are in the history: " + name)
}
let partly = try both(["this": 100_000], on: due)
check(partly.reduce(0) { $0 + $1.amount } == 500_000 && partly.filter { $0.operationID != nil }.map(\.amount) == [100_000], "a part of a month is completed by a mark")
let whole = try both(["this": 500_000], on: due, times: 2)
check(whole.count == 1 && whole[0].scheduledDate == month, "one expense for both months stays one record")
// A wrong debt corrected back and forth does not pay one month twice.
var swing = db; swing.obligations = [after]; swing.paidRecords = nil
for _ in 0..<2 { finamiMarkScanned(before: phone, after: after, linked: [:], added: nil, now: now, in: &swing) }
check(swing.paidRecords!.count == 1, "one month has one mark")
var later = db; finamiMarkScanned(before: phone, after: after, linked: [:], added: nil, now: now, in: &later)
let mark = later.paidRecords!.last!
check(finamiInstallmentMarks(after, amount: 250_000, date: due, records: later.paidRecords!).map(\.id) == [mark.id], "a debit that comes later finds the mark")
try finamiAttachMarkedPayment(FinamiSimilarRecord(mark), to: ledger[0], in: &later)
check(later.paidRecords!.last!.operationID == "this" && later.obligations == db.obligations, "and is joined to it without lowering the debt again")
try finamiUnlinkPayment(mark.id, in: &later)
check(later.paidRecords!.last!.id == mark.id && later.paidRecords!.last!.operationID == nil, "without its debit the month is still paid")

phone.confirmedSchedule = (0..<6).map { FinamiScheduleRow(date: due.addingTimeInterval(Double($0) * 31 * day), amount: 250_000) }
let rows = finamiScheduleLeft(phone, remaining: 1_000_000)
check(rows?.count == 4 && rows?.first?.date == phone.confirmedSchedule![2].date, "whole payments leave the confirmed schedule")
check(finamiScheduleLeft(phone, remaining: 1_100_000) == nil && finamiScheduleLeft(phone, remaining: 0)?.isEmpty == true, "an uneven sum needs a new schedule")
print(failures == 0 ? "INSTALLMENT SCAN: OK" : "FAIL: \(failures) checks"); if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiCategoryCore.swift Finora/FinamiInstallmentScan.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
s = Path('Finora/FinamiScan.swift').read_text(encoding='utf-8')
view = s.split('private struct ScanInstallmentReview')[1]
look = view.split('private func debitTitle(')[1].split('\n}\n')[0]
for part in ('FinamiSaveBar(', 'Схоже, оплачено', 'Нової оплати не видно', 'Додати нову витрату', 'Була оплата?', 'Ні, виправити залишок', 'Без витрати', 'wasPaid == true, let previous', 'savedHidden', 'схоже на комісію', 'за курсом'): assert part in look, part
assert 'finamiInstallmentMatch(' in view and 'finamiRecordScanned(' in view and 'finamiMarkScanned(' in view
print('PASS: the window finds the contract, says what was paid and asks about the expense (source checks)')
PY
