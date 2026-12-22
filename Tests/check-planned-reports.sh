#!/usr/bin/env bash
# Audit 22.12: operations with a later date are planned, not done. Reports, the home cards, limits, currencies and exports.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
if grep -n 'net: s\.nativeBalance(a)\|amount: s\.nativeBalance(a)' Finora/FinamiBalanceView.swift; then fail "the balance to compare with the bank contains later operations"; fi
grep -q 'finamiCurrencyTotals(' Finora/IzanamiFeatures.swift || fail "the page of currencies has its own calculation"
grep -q 'FinamiBudgetUsage.calculate(' Finora/FinamiPlanningView.swift || fail "the limits of categories count later operations"
grep -q 'finamiExportDate(' Finora/FinamiStore.swift || fail "Store.csv writes dates of Greenwich"
for view in FinamiReports FinamiLookReports; do grep -q 'FinamiPlannedNote(' "Finora/$view.swift" || fail "$view does not name planned operations"; done
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func at(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, year: Int = 2026) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))! }
func op(_ kind: Kind, _ amount: Int64, _ date: Date, _ category: String = "Food") -> Operation { Operation(kind: kind, amount: amount, date: date, category: category, note: "Test", account: "a") }
let now = at(12, 17, 15)
let rows = [op(.expense, 5_000, at(12, 5)), op(.expense, 700, at(12, 17, 23, 59)), op(.expense, 1_000, at(12, 18, 0)), op(.income, 9_000, at(12, 25), "Salary"),
            op(.expense, 3_000, at(11, 20)), op(.expense, 200, at(11, 5)), op(.unclassifiedDebit, 400, at(12, 24))]
func month(_ date: Date) -> FinamiReportSnapshot { FinamiReportSnapshot(operations: rows, date: date, annual: false, account: nil, now: now, calendar: cal) }

// AI3-39
let current = month(now)
check(current.totals.expense == 5_700 && current.totals.income == 0, "today until midnight is done, tomorrow is not")
check(current.planned.expense == 1_000 && current.planned.income == 9_000 && current.planned.count == 3, "later operations are named separately")
check(current.categories == ["Food": 5_700] && current.accounts["a"]?.expense == 5_700, "categories and accounts agree with the total")
check(current.periods.values.reduce(0) { $0 + $1.expense } == 5_700 && current.periods[at(12, 18, 0)] == nil, "the chart too")
check(current.reviewIDs.isEmpty && current.totals.review == 0, "a planned operation is not waiting for an answer in this report")
check(month(at(11, 10)).totals.expense == 3_200 && month(at(11, 10)).planned.count == 0, "a finished month is not changed")
let coming = FinamiReportSnapshot(operations: [op(.expense, 800, at(1, 5, year: 2027))], date: at(1, 1, year: 2027), annual: false, account: nil, now: now, calendar: cal)
check(coming.totals.count == 0 && coming.planned.expense == 800, "a coming month is only planned")
check(FinamiReportSnapshot(operations: rows, date: now, annual: true, account: nil, now: now, calendar: cal).totals.expense == 8_900, "the same in a year")
let interval = current.interval, previous = current.previousInterval
let whole = finamiComparableTotals(operations: rows, current: interval, previous: previous, account: nil, now: now, elapsed: false, calendar: cal)
check(whole.current.expense == 5_700 && whole.previous.expense == 3_200, "a comparison with a whole month counts done operations only")
let equal = finamiComparableTotals(operations: rows, current: interval, previous: previous, account: nil, now: now, elapsed: true, calendar: cal)
check(equal.current.expense == 5_700 && equal.previous.expense == 200, "equal days as before")
for elapsed in [true, false] {
    let more = FinamiReportInsights(operations: rows, current: interval, previous: previous, account: nil, expense: current.totals.expense, now: now, elapsed: elapsed, calendar: cal)
    check(more.currentCategories == ["Food": 5_700] && more.incomeSources.isEmpty && more.averagePerDay == 5_700 / 17, "categories, incomes and the average of a day (elapsed \(elapsed))")
}
var cache = FinamiReportCache()
check(cache.snapshot(operations: rows, date: now, annual: false, account: nil, now: now, calendar: cal).totals.expense == 5_700
      && cache.snapshot(operations: rows, date: now, annual: false, account: nil, now: at(12, 18), calendar: cal).totals.expense == 6_700, "a new day is calculated again")
let home = FinamiDashboardMetrics(operations: rows.filter { $0.date >= interval.start }, now: now, calendar: cal)
check(home.expense == 5_700 && home.income == 0 && home.categories.map(\.value) == [5_700] && home.recent.count == 5, "the home card, with every operation in its list")

// S: the limit of a category
let used = FinamiBudgetUsage.calculate(rows, now: now, month: now, category: "Food", calendar: cal)
check(used.actual == 5_700 && used.planned == 1_000, "a limit counts what is spent")
check(FinamiBudgetUsage.calculate(rows, now: now, month: at(11, 1), category: "Food", calendar: cal) == .init(actual: 3_200, planned: 0), "a past month completely")
check(FinamiBudgetUsage.calculate(rows, now: at(11, 10), month: now, category: "Food", calendar: cal).actual == 0, "a coming month not at all")

// №11, №23
func foreign(_ kind: Kind, _ amount: Int64, _ original: Int64?, _ currency: String) -> Operation { var o = op(kind, amount, at(12, 6)); o.originalAmount = original; o.originalCurrency = currency; return o }
let mixed = rows + [foreign(.expense, 41_230, nil, "USD"), foreign(.expense, 84_000, 2_000, "USD"), foreign(.refund, 42_000, 1_000, "USD"), foreign(.expense, 4_900, -100, "EUR"), op(.refund, 500, at(12, 7))]
let totals = finamiCurrencyTotals(mixed.filter { $0.date >= interval.start }, now: now, calendar: cal)
check(totals.map(\.code) == ["UAH", "USD", "EUR"], "every currency has its line")
check(totals[0].expense == 5_200 && totals[0].income == 0, "refunds are taken from hryvnias as in the reports, later operations wait")
check(totals[1].expense == 1_000 && totals[1].unknown == 1 && totals[2].expense == 100, "hryvnias are never shown as dollars")
check(finamiCurrencyTotals([], now: now, calendar: cal).map(\.code) == ["UAH", "USD"], "an empty month")
check(foreign(.expense, 41_230, nil, "USD").originalMinor == nil && foreign(.expense, 4_900, 100, "EUR").originalMinor == 100 && op(.expense, 5, now).originalMinor == 5, "one rule for the original amount")

// AI3-54 and planned rows of an export
func report(_ rows: [Operation], amounts: Bool = true) -> FinamiExportReport { FinamiExportReport(operations: rows, account: nil, accountNames: ["a": "A"], includeAmounts: amounts, includeNotes: true, now: now, calendar: cal) }
let winter = report([op(.expense, 100, at(12, 1, 0, 30))]), summer = report([op(.expense, 100, at(7, 1, 0, 30))])
check(winter.operationRows[0][0].text == "Дата (Europe/Kyiv)" && winter.operationRows[1][0].text == "2026-12-01 00:30" && summer.operationRows[1][0].text == "2026-07-01 00:30", "local time in winter and in summer")
check(winter.sheets[5].rows[1][0].text == "2026-12", "and the same month")
check(String(decoding: winter.csvData, as: UTF8.self).contains("\"2026-12-01 00:30\""), "CSV")
let parts = finamiWorkbookParts(winter.sheets), sheet = String(decoding: parts["xl/worksheets/sheet2.xml"]!, as: UTF8.self)
// 46357 = 1 December 2026
check(sheet.contains("<c r=\"A2\" s=\"1\"><v>46357.0208333333") && parts["xl/styles.xml"] != nil, "Excel gets a real date")
check(String(decoding: parts["[Content_Types].xml"]!, as: UTF8.self).contains("/xl/styles.xml") && String(decoding: parts["xl/_rels/workbook.xml.rels"]!, as: UTF8.self).contains("styles.xml"), "and a workbook that knows its styles")
let exported = report(mixed)
let summary = exported.sheets[0].rows.map { $0.map(\.text) }
check(summary[3] == ["Чисті витрати", "965.3"], "the total of done operations")
check(summary.contains(["Заплановані витрати (ще не настали)", "10"]) && summary.contains(["Заплановані надходження (ще не настали)", "90"]), "planned sums have their own lines")
check(exported.operationRows.count == mixed.count + 1 && exported.operationRows.filter { $0[1].text.hasSuffix(" · заплановано") }.count == 3, "every operation stays in the list, planned ones are marked")
check(exported.operationRows.contains { $0[2].text == "412.3" && $0[8].text == "невідомо" && $0[9].text == "USD" }, "an unknown amount in dollars is called unknown")
check(report(mixed, amounts: false).sheets[0].rows.dropFirst().allSatisfy { $0[1].text == "—" } && report(mixed, amounts: false).operationRows.dropFirst().allSatisfy { $0[8].text == "—" }, "hidden amounts stay hidden")
check(report(rows.filter { $0.date < at(12, 18, 0) }).sheets[0].rows.count == 5, "without planned operations nothing is added")

print(failures == 0 ? "All planned operations passed" : "FAILED: \(failures)")
exit(failures == 0 ? 0 : 1)
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/FinamiReportCore.swift Finora/FinamiQualityCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiRecurrence.swift Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/FinamiExportCore.swift Finora/FinamiExportReport.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
