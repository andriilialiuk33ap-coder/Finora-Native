#!/usr/bin/env bash
# «Найбільше змінилось» compares categories over the same days as the totals above it.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ name: String) { precondition(condition(), name); print("PASS: " + name) }
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
let december = calendar.dateInterval(of: .month, for: day(2026, 12, 10))!, november = calendar.dateInterval(of: .month, for: day(2026, 11, 10))!
let ops = [Operation(kind: .expense, amount: 5000, date: day(2026, 11, 4), category: "Кафе", account: "a"),
           Operation(kind: .expense, amount: 10000, date: day(2026, 12, 4), category: "Кафе", account: "a"),
           Operation(kind: .refund, amount: 3000, date: day(2026, 12, 5), category: "Кафе", account: "a"),
           Operation(kind: .expense, amount: 20000, date: day(2026, 12, 23), category: "Кафе", account: "a"),
           Operation(kind: .expense, amount: 700, date: day(2026, 12, 6), category: "Таксі", account: "b")]
let today = day(2026, 12, 17)
func insights(elapsed: Bool, now: Date, account: String? = nil) -> FinamiReportInsights {
    FinamiReportInsights(operations: ops, current: december, previous: november, account: account, expense: 0, now: now, elapsed: elapsed, calendar: calendar)
}
let same = insights(elapsed: true, now: today)
check(same.currentCategories["Кафе"] == 7000 && same.previousCategories["Кафе"] == 5000, "the same days: a later date of the month does not count yet, a refund does")
let totals = finamiComparableTotals(operations: ops, current: december, previous: november, account: nil, now: today, elapsed: true, calendar: calendar)
check(same.currentCategories.values.reduce(0, +) == totals.current.expense && same.previousCategories.values.reduce(0, +) == totals.previous.expense, "categories add up to the compared totals")
// Audit 22.12, AI3-39: a later date is planned in this mode as well, so the categories agree with the total of the report.
let whole = insights(elapsed: false, now: today)
check(whole.currentCategories["Кафе"] == 7000 && whole.previousCategories["Кафе"] == 5000, "whole periods: the whole month before, and this one without later dates")
let past = insights(elapsed: true, now: day(2027, 1, 10))
check(past.currentCategories["Кафе"] == 27000, "a finished month counts whole")
check(insights(elapsed: true, now: today, account: "b").currentCategories == ["Таксі": 700], "one account")
// Decision 10: the arrow beside an account. The same days and the same sums as the account rows of the report.
check(same.currentAccounts == ["a": 7000, "b": 700] && same.previousAccounts == ["a": 5000], "expenses of every account in the compared days")
check(["a", "b"].allSatisfy { id in
    let one = finamiComparableTotals(operations: ops, current: december, previous: november, account: id, now: today, elapsed: true, calendar: calendar)
    return one.current.expense == same.currentAccounts[id] ?? 0 && one.previous.expense == same.previousAccounts[id] ?? 0
}, "one pass gives the same as comparing each account alone")
let own = [Operation(kind: .transfer, amount: 10000, date: day(2026, 12, 4), category: "Без категорії", account: "a", destination: "b")]
let moved = FinamiReportInsights(operations: own, current: december, previous: november, account: nil, expense: 0, now: today, elapsed: true, calendar: calendar)
check(moved.currentAccounts.isEmpty, "a transfer between own accounts is not spending of either")
// The daily average spreads only what was spent in the days passed (ChatGPT, c946b99 №6).
for elapsed in [true, false] {
    let running = FinamiReportInsights(operations: ops, current: december, previous: november, account: nil, expense: 27700, now: today, elapsed: elapsed, calendar: calendar)
    check(running.days == 17 && running.averagePerDay == 7700 / 17, "a payment written for 23 December does not raise the average on the 17th (elapsed \(elapsed))")
}
check(FinamiReportInsights(operations: ops, current: december, previous: november, account: nil, expense: 27700, now: day(2027, 1, 10), elapsed: true, calendar: calendar).averagePerDay == 27700 / 31, "a finished month spreads its whole spending")
check(FinamiReportInsights(operations: ops, current: december, previous: november, account: nil, expense: 27700, now: day(2026, 11, 20), elapsed: true, calendar: calendar).averagePerDay == nil, "a month that has not started has no average")
// Breakdown rows (ChatGPT, c946b99 №3 and №7)
let rows: [(name: String, value: Int64)] = [("A", 10000), ("B", -3000), ("C", 0), ("D", 20000)]
let open = finamiBreakdown(rows, amount: \.value, name: \.name, masked: false)
check(open.spent.map(\.name) == ["D", "A"] && open.refunded.map(\.name) == ["B"], "spending largest first, a refund row stays as a negative row, a zero row is left out")
let spentTotal = open.spent.reduce(Int64(0)) { $0 + $1.value }
let refundTotal = open.refunded.reduce(Int64(0)) { $0 + $1.value }
check(spentTotal == 30000 && refundTotal == -3000, "spending and signed refunds are grouped separately")
check(spentTotal + refundTotal == 27000, "the rows add up to the net total")
let hidden = finamiBreakdown(rows, amount: \.value, name: \.name, masked: true, fixed: ["B", "A", "D"])
check(hidden.spent.map(\.name) == ["B", "A", "D"] && hidden.refunded.isEmpty, "hidden sums: the fixed order, nothing apart for negative rows")
let changed: [(name: String, value: Int64)] = [("A", 2000), ("B", 30000), ("C", 0), ("D", -10)]
check(finamiBreakdown(changed, amount: \.value, name: \.name, masked: true, fixed: ["B", "A", "D"]).spent.map(\.name) == hidden.spent.map(\.name), "hidden sums: changing them does not change the order")
check(finamiBreakdown(rows, amount: \.value, name: \.name, masked: true).spent.map(\.name) == ["A", "B", "D"], "hidden sums without an order of their own: by name")
check(finamiBreakdown(rows, amount: \.value, name: \.name, masked: true, fixed: ["D"]).spent.map(\.name) == ["D", "A", "B"], "unknown names follow the fixed ones, by name")
check(FinamiReportInsights().currentCategories.isEmpty, "an empty report")
// 2026-12-21 (found by ChatGPT): «Без категорії» opens the captured purchases it counts
var applePay = Operation(kind: .expense, amount: 4200, date: day(2026, 12, 8), category: "Без категорії", account: "a"); applePay.captureSource = "Apple Pay"
let manual = Operation(kind: .expense, amount: 900, date: day(2026, 12, 9), category: "Без категорії", account: "b")
var unsure = Operation(kind: .receipt, amount: 1500, date: day(2026, 12, 10), category: "Без категорії", account: "a"); unsure.receiptTreatment = .pending
let queue = [applePay, manual, unsure]
check(applePay.needsCaptureAttention && !applePay.requiresReview && unsure.requiresReview && !manual.needsCaptureAttention, "the case: a captured purchase only lacks a category")
check(finamiReviewEntries(queue, ids: [applePay.id], inbox: false, account: nil).isEmpty, "the earlier review list leaves it out")
check(finamiReviewEntries(queue, ids: [applePay.id], inbox: false, uncategorized: true, account: nil).map(\.id) == [applePay.id], "«Без категорії» shows it")
check(finamiReviewEntries(queue, ids: [unsure.id, applePay.id], inbox: false, account: nil).map(\.id) == [unsure.id], "«Потребують уточнення» is unchanged")
check(finamiReviewEntries(queue, ids: [], inbox: true, account: nil).map(\.id) == [unsure.id, applePay.id], "the inbox: everything that needs an answer, newest first")
check(finamiReviewEntries(queue, ids: [manual.id], inbox: false, uncategorized: true, account: nil).isEmpty, "a record typed by hand is not asked about")
check(finamiReviewEntries(queue, ids: [applePay.id], inbox: false, uncategorized: true, account: "b").isEmpty, "one account")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/FinamiReportCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
