#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; echo 'struct PersonalReminder: Codable { var id = UUID().uuidString; var linkedID: String? = nil }; struct Database { var operations: [Operation] = []; var paidRecords: [FinamiPaidRecord]? = nil; var obligations: [Obligation] = []; var removedInstallments: [Obligation]? = nil; var reminders: [PersonalReminder]? = nil; var partnerGroups: [FinamiPartnerGroup]? = nil }'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift Finora/Domain/PaymentModels.swift Finora/Domain/FinancialRecords.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }
func list(_ dates: [Date]) -> [String] { dates.map { let c = cal.dateComponents([.year, .month, .day], from: $0); return "\(c.year!)-\(c.month!)-\(c.day!)" } }

// Real payments: every short month moves only its own date.
var loan = Obligation(kind: .installment, name: "Test", target: 60000, monthly: 10000, due: day(2027, 1, 31))
var paid: [Date] = []
for _ in 0..<5 {
    precondition(finamiApplyInstallment(&loan, scheduled: loan.due, amount: 10000, calendar: cal))
    paid.append(loan.due)
}
check(list(paid) == ["2027-2-28", "2027-3-31", "2027-4-30", "2027-5-31", "2027-6-30"], "installment returns to the 31st")
var bill = Obligation(kind: .recurring, name: "Test", target: 40000, monthly: 10000, due: day(2028, 1, 30))
paid = []
for _ in 0..<3 {
    precondition(finamiAdvanceObligation(&bill, scheduled: bill.due, amount: 10000, calendar: cal))
    paid.append(bill.due)
}
check(list(paid) == ["2028-2-29", "2028-3-30", "2028-4-30"] && bill.dueDay == 30, "recurring payment returns to the 30th after a leap February")
// A date chosen by hand wins over the stored day even if an editor did not clear it.
loan.due = day(2027, 7, 15)
precondition(finamiApplyInstallment(&loan, scheduled: loan.due, amount: 5000, calendar: cal) == true && loan.due == day(2027, 7, 15))
check(FinamiRecurrence.agreedDay(31, for: loan.due, calendar: cal) == 15 && FinamiRecurrence.dayToKeep(31, for: loan.due, calendar: cal) == nil, "manual date replaces the agreed day")

// The calendar and the monthly forecast show the same dates as the real payments.
let range = DateInterval(start: day(2027, 1, 1), end: day(2027, 6, 1))
func plan(_ start: Date, _ stored: Int?) -> [String] {
    list(finamiPlannedOccurrences(id: "x", start: start, amount: 100, remaining: nil, component: .month, step: 1, interval: range, calendar: cal, day: stored)!.map(\.date))
}
check(plan(day(2027, 1, 31), nil) == ["2027-1-31", "2027-2-28", "2027-3-31", "2027-4-30", "2027-5-31"], "forecast from the 31st")
check(plan(day(2027, 2, 28), 31) == ["2027-2-28", "2027-3-31", "2027-4-30", "2027-5-31"], "forecast from a shortened month")
check(plan(day(2027, 2, 28), nil) == ["2027-2-28", "2027-3-28", "2027-4-28", "2027-5-28"], "an ordinary 28th stays the 28th")
check(finamiPlannedOccurrences(id: "x", start: day(2027, 2, 28), amount: 100, remaining: nil, component: .month, step: 1, interval: DateInterval(start: day(2027, 2, 1), end: day(2027, 3, 31, hour: 1)), calendar: cal, day: 31)?.count == 1, "monthly total uses the restored date")
let weeks = finamiPlannedOccurrences(id: "w", start: day(2027, 3, 20), amount: 100, remaining: nil, component: .day, step: 7, interval: DateInterval(start: day(2027, 3, 1), end: day(2027, 4, 20)), calendar: cal)!.map(\.date)
check(weeks.count == 5 && weeks.allSatisfy { cal.component(.hour, from: $0) == 12 }, "weekly time survives the clock change")
check(list([FinamiRecurrence.date(from: day(2028, 2, 29), adding: .year, value: 1, calendar: cal)!, FinamiRecurrence.date(from: day(2031, 2, 28), adding: .year, value: 1, day: 29, calendar: cal)!]) == ["2029-2-28", "2032-2-29"], "yearly payment on 29 February")
check(list([FinamiRecurrence.date(from: day(2027, 2, 28), adding: .month, value: -1, day: 31, calendar: cal)!]) == ["2027-1-31"], "start of the billing cycle")

// One payment closes one period, however late it is. Skipped periods stay overdue.
func next(_ due: Date, _ stored: Int? = nil) -> [String] {
    list([FinamiRecurrence.nextDue(after: due, adding: .month, step: 1, day: stored, calendar: cal)].compactMap { $0 })
}
func overdue(_ due: Date, _ today: Date, _ stored: Int? = nil) -> Int {
    FinamiRecurrence.overduePeriods(from: due, adding: .month, step: 1, day: stored, today: today, calendar: cal)!
}
check(next(day(2027, 12, 1)) == ["2028-1-1"] && next(day(2027, 8, 1)) == ["2027-9-1"], "one payment, one period")
check(next(day(2027, 2, 28), 31) == ["2027-3-31"], "next period after a short month")
check(FinamiRecurrence.nextDue(after: day(2027, 1, 1), adding: .month, step: 0, calendar: cal) == nil, "a cycle without a step is refused")
check(overdue(day(2027, 8, 1), day(2027, 11, 5)) == 4 && overdue(day(2027, 9, 1), day(2027, 11, 5)) == 3, "every payment leaves one overdue period fewer")
check(overdue(day(2027, 11, 5), day(2027, 11, 5, hour: 23)) == 0 && overdue(day(2027, 12, 1), day(2027, 11, 5)) == 0, "today and later are not overdue")
check(overdue(day(2027, 2, 28), day(2027, 3, 30), 31) == 1, "overdue periods use the agreed day")

// Undoing a payment restores the agreed day, including "no day". Older records do not have it.
let undo = FinamiObligationUndo(beforePaid: 0, beforeDue: day(2027, 1, 31), beforeProgress: nil, afterPaid: 100, afterDue: day(2027, 2, 28), afterProgress: nil, target: 1000, monthly: 100, priorReminders: [], renewedReminders: [], dueDay: .init(before: nil, after: 31))
let undoData = try JSONEncoder().encode(undo)
let savedUndo = try JSONDecoder().decode(FinamiObligationUndo.self, from: undoData)
check(savedUndo.dueDay == FinamiDueDayUndo(before: nil, after: 31), "both days survive saving")
var olderUndo = try JSONSerialization.jsonObject(with: undoData) as! [String: Any]
olderUndo.removeValue(forKey: "dueDay")
let olderRecord = try JSONDecoder().decode(FinamiObligationUndo.self, from: JSONSerialization.data(withJSONObject: olderUndo))
check(olderRecord.dueDay == nil && olderRecord.afterDue == undo.afterDue, "older undo records still open")

// Older databases and builds: the field is optional and absent until it is needed.
let plainJSON = String(decoding: try JSONEncoder().encode(Obligation(kind: .goal)), as: UTF8.self)
check(!plainJSON.contains("dueDay"), "unused field is not written")
let restored = try JSONDecoder().decode(Obligation.self, from: JSONEncoder().encode(bill))
check(restored.dueDay == 30 && restored.due == bill.due, "agreed day survives saving")
SWIFT
swiftc -warnings-as-errors "$tmp/Models.swift" Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/BankCore.swift Finora/FinamiCore.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiRecurrence.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
