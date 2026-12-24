#!/usr/bin/env bash
# №7, ПЛ2а: what is left of a limit is added to the next month, only for the categories a person has switched on.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models | sed -e "s/^struct DashboardItem: Codable {}/struct DashboardItem: Codable { var categorySelection: [String]? = nil }/" -e "s/var hideAmounts: Bool? = nil }/var hideAmounts: Bool? = nil; var designEditorFavorites: [String]? = nil }/" > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every category and amount is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let cal = Calendar.current
func day(_ month: Int, _ day: Int, year: Int = 2026) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: 12))! }
func spend(_ amount: Int64, _ date: Date, _ category: String = "Cafe", kind: Kind = .expense) -> Operation { Operation(kind: kind, amount: amount, date: date, category: category, note: "Shop", account: "a") }
let now = day(12, 22), rows = [spend(165_000, day(11, 9)), spend(141_000, day(12, 5)), spend(90_000, day(11, 3), "Food")]
func limit(_ category: String = "Cafe", rows operations: [Operation] = rows, base: Int64 = 200_000, carry: [String]? = ["Cafe"], month: Date = now, now: Date = now) -> FinamiMonthLimit {
    .calculate(category, limit: base, carry: carry, operations: operations, month: month, now: now)
}
check(limit() == .init(base: 200_000, carried: 35_000) && limit().total == 235_000, "2 000 with 1 650 spent in November give 350 more in December")
check(limit(carry: nil).total == 200_000 && limit(carry: ["Food"]).total == 200_000, "switched off by default and for each category apart")
check(limit(rows: [spend(250_000, day(11, 9))]).total == 200_000, "an exceeded limit takes nothing from the next month")
check(limit(rows: [spend(200_000, day(11, 9))]).carried == 0, "a limit spent exactly leaves nothing")
check(limit(rows: [spend(5_000, day(12, 2))]).carried == 0, "no records in November say nothing about what was left")
check(limit(rows: [spend(5_000, day(11, 2), "Food")]).carried == 200_000, "a month with records and nothing in this category leaves all of it")
check(limit(rows: [spend(10_000, day(11, 2), kind: .refund)]).carried == 200_000, "a refund never makes more than one limit")
check(limit(rows: rows + [spend(20_000, day(10, 9))]).carried == 35_000, "only the last month, it does not pile up")
check(limit(month: day(11, 15)).carried == 0 && limit(rows: rows + [spend(150_000, day(10, 9))], month: day(11, 15)).carried == 50_000, "an earlier month has its own remainder")
check(limit(month: day(1, 10, year: 2027)).carried == 0, "December is not over, so January gets nothing yet")
check(limit(rows: [spend(165_000, day(12, 9))], month: day(1, 3, year: 2027), now: day(1, 3, year: 2027)).carried == 35_000, "the new year is an ordinary month")
check(limit(base: 0).total == 0 && limit(base: -5).total == 0, "without a limit there is nothing to carry")
check(limit(rows: [spend(1, day(11, 2), "Food")], base: .max).total == .max, "a huge limit does not overflow")
check(limit(carry: ["Cafe"]).covers(141_000) && !limit(carry: nil).covers(210_000) && limit().covers(210_000), "the carried part can be spent")

// Switching, renaming and removing.
var d = Database(); d.expenseCategories = ["Cafe", "Food", "Інше", "Без категорії"]; d.limits = ["Cafe": 200_000, "Food": 10]
d.carryLimit("Cafe", true); d.carryLimit("Cafe", true)
check(d.limitCarry == ["Cafe"], "one switch is saved once")
check((try? JSONDecoder().decode(Database.self, from: JSONEncoder().encode(d)))?.limitCarry == ["Cafe"], "and is kept in the file")
check(FinamiCategoryCore.edit(&d, income: false, old: "Cafe", new: "Coffee") && d.limitCarry == ["Coffee"], "a renamed category keeps its switch")
check(FinamiCategoryCore.edit(&d, income: false, old: "Food", new: "Coffee", merge: true) && d.limitCarry == ["Coffee"], "merging into it keeps it")
d.carryLimit("Coffee", false)
check(d.limitCarry == nil, "switched off, nothing is left in the data")
if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift Finora/FinamiPaymentCore.swift Finora/FinamiUserData.swift Finora/FinamiReportCore.swift Finora/FinamiCategoryCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
import re
from pathlib import Path
# Every screen has to show the limit with the carried part. Only the pages that edit it read the plain one.
for path in Path('Finora').rglob('*.swift'):
    text = path.read_text(encoding='utf-8')
    if path.name in {'FinamiBudgetViews.swift', 'FinamiLookMoney.swift'}: continue
    assert 's.db.limits[' not in text and 'in s.db.limits.sorted' not in text, 'a limit without the carried part in ' + path.name
money = Path('Finora/FinamiLookMoney.swift').read_text(encoding='utf-8')
assert 'qa.look.budget.carry.' in money and 'carryLimit(' in money, 'the switch is missing'
print('PASS: no screen shows a limit without its carried part')
PY
