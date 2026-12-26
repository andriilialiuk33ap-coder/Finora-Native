#!/usr/bin/env bash
# The spending strip of «Звіти» shows the same money as the report, also when a long custom period starts mid-month.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ name: String) { precondition(condition(), name); print("PASS: " + name) }
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? TimeZone(identifier: "Europe/Kiev")!
func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }
func spent(_ amount: Int64, _ date: Date) -> Operation { Operation(kind: .expense, amount: amount, date: date, category: "Food", account: "a") }
func snapshot(_ from: Date, _ to: Date, _ bucket: Calendar.Component, _ operations: [Operation]) -> FinamiReportSnapshot {
    let pair = FinamiReportSnapshot.periods(.custom, date: from, from: from, to: to, calendar: calendar)!
    return FinamiReportSnapshot(operations: operations, interval: pair.0, previous: pair.1, bucket: bucket, account: nil, calendar: calendar)
}
func drawn(_ x: FinamiReportSnapshot, _ bucket: Calendar.Component) -> Int64 {
    x.chartKeys(bucket, calendar: calendar).reduce(0) { $0 + (x.periods[$1]?.expense ?? 0) }
}
let autumn = [spent(100000, day(2026, 9, 20, 12)), spent(50000, day(2026, 10, 25, 3)), spent(300000, day(2026, 11, 5, 12)), spent(200000, day(2026, 12, 20, 23))]

let middle = snapshot(day(2026, 9, 15), day(2026, 12, 20), .month, autumn)
check(middle.totals.expense == 650000 && drawn(middle, .month) == 650000, "a period from the middle of a month shows every expense")
check(middle.chartKeys(.month, calendar: calendar) == [day(2026, 9, 1), day(2026, 10, 1), day(2026, 11, 1), day(2026, 12, 1)], "one step for every month it touches")
let last = snapshot(day(2026, 8, 31), day(2026, 12, 20), .month, autumn)
check(drawn(last, .month) == 650000 && last.chartKeys(.month, calendar: calendar).count == 5, "a period from the 31st skips no month")
let first = snapshot(day(2026, 9, 1), day(2026, 12, 20), .month, autumn)
check(drawn(first, .month) == 650000 && first.chartKeys(.month, calendar: calendar).count == 4, "a period from the 1st is unchanged")
let outside = snapshot(day(2026, 9, 25), day(2026, 12, 10), .month, autumn)
check(outside.totals.expense == 350000 && drawn(outside, .month) == 350000, "the first and the last month hold only days of the period")
let years = snapshot(day(2017, 1, 15), day(2026, 12, 20), .month, autumn)
check(drawn(years, .month) == 650000 && years.chartKeys(.month, calendar: calendar).count == 120, "ten years are drawn to the end")
let days = snapshot(day(2026, 10, 15), day(2026, 12, 15), .day, autumn)
check(days.totals.expense == 350000 && drawn(days, .day) == 350000 && days.chartKeys(.day, calendar: calendar).count == 62, "62 days, also across the 25-hour day")
let single = snapshot(day(2026, 11, 5), day(2026, 11, 5), .day, autumn)
check(drawn(single, .day) == 300000 && single.chartKeys(.day, calendar: calendar).count == 1, "one day is one step")
let year = FinamiReportSnapshot(operations: autumn, date: day(2026, 6, 1), annual: true, account: nil, calendar: calendar)
check(drawn(year, .month) == 650000 && year.chartKeys(.month, calendar: calendar).count == 12, "a year has twelve months")
let empty = snapshot(day(2026, 9, 15), day(2026, 12, 20), .month, [])
check(drawn(empty, .month) == 0 && empty.chartKeys(.month, calendar: calendar).count == 4, "no expenses stay no expenses")
let broken = FinamiReportSnapshot(operations: autumn, date: Date(timeIntervalSinceReferenceDate: .nan), annual: false, account: nil, calendar: calendar)
check(broken.chartKeys(.day, calendar: calendar).isEmpty, "an impossible period has no steps")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/FinamiReportCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
# The chart of the screen takes its steps from the checked function, and no other screen draws the periods in its own way.
[ "$(grep -c 'let keys = x.chartKeys(bucket)' Finora/FinamiLookReports.swift)" = 1 ] || { echo "FAIL: the chart of FinamiLookReports does not use chartKeys"; exit 1; }
[ "$(grep -rl '\.periods\[' Finora)" = "Finora/FinamiLookReports.swift" ] || { echo "FAIL: another screen draws the periods"; exit 1; }
if grep -n 'keys.count < 62' Finora/FinamiLookReports.swift Finora/FinamiReports.swift; then echo "FAIL: a chart counts its own steps"; exit 1; fi
echo "PASS: the spending chart uses the checked steps"
