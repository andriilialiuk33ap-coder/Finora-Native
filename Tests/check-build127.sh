#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct FinamiScheduleRow:/,/^}/p' Finora/FinamiScanCore.swift; sed -n '/^struct FinamiPayment:/,/^\/\/\/ One unpaid date/p' Finora/FinamiPaymentPlan.swift | sed '$d'; } > "$tmp/Payment.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ name: String) { precondition(value(), name); print("PASS: " + name) }
let cal = Calendar.current
let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 1))!
let end = cal.date(byAdding: .day, value: 30, to: start)!
let weekly = FinamiPayment(id: "weekly", name: "Weekly", kind: "Subscription", date: start, amount: 300, currency: "UAH", remaining: nil, subscription: true, component: .day, step: 7)
let usd = FinamiPayment(id: "usd", name: "USD", kind: "Subscription", date: start, amount: 2000, currency: "USD", remaining: nil, subscription: true)
check(finamiReferenceSubscriptionTotals([weekly, usd], before: end) == ["UAH": 1500, "USD": 2000], "five weekly payments and USD subtotal without conversion")
var overdue = weekly; overdue.date = cal.date(byAdding: .day, value: -7, to: start)!
check(finamiReferenceSubscriptionTotals([overdue, usd], before: end) == ["UAH": 1800, "USD": 2000], "overdue period is not lost")
var future = usd; future.date = end
check(finamiReferenceSubscriptionTotals([future], before: end) == [:], "exclusive horizon")
var damaged = weekly; damaged.step = 0
check(finamiReferenceSubscriptionTotals([damaged, usd], before: end) == nil, "invalid recurrence never yields a partial subtotal")
var huge = weekly; huge.amount = Int64.max
check(finamiReferenceSubscriptionTotals([huge], before: end) == nil, "checked subtotal overflow")
SWIFT
swiftc "$tmp/Payment.swift" Finora/FinamiRecurrence.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
file=Finora/FinamiReferenceHomes.swift
grep -q 'if showsIncome { parts.append' "$file"
grep -q 'if showsExpenses { parts.append' "$file"
grep -q 'if showsCharts && showsExpenses' "$file"
grep -q 'if showsCharts {' "$file"
grep -q 'if masked { return "••••" }' "$file"
grep -q 'finamiReferenceSubscriptionTotals(payments, before: limit)' "$file"
grep -q 'refreshCapturesInBackground(force: true)' Finora/AutomationView.swift
grep -q 'refreshCapturesInBackground(force: true)' Finora/FinamiReports.swift
echo 'PASS: reference display flags, privacy and explicit inbox retry wiring (source checks)'

# CI regression: the design-specific viewport helper is not a generic page helper.
python3 - <<'PY'
from pathlib import Path
import re
source = Path('UITests/FinamiUITests.swift').read_text()
for name, expected in {
    'testOperationSelectionSheets': ('revealEditorControl(', 'revealSelectionOption('),
    'testCashFlowIncomeAndSimulation': ('revealCashControl(',),
    'testCashFlowShowsBothDailyAmountsAndSavesScenario': ('revealCashControl(',),
    'testHealthCheckNamesBrokenSchedule': ('scrollID: "qa.health.scroll"',),
    'testExistingOperationLinksToInstallment': ('identifier: "qa.operation.payment"', 'revealSelectionOption('),
}.items():
    match = re.search(r'^    func ' + name + r'\(\) \{(.*?)(?=^    (?:private )?func |\Z)', source, re.M | re.S)
    assert match, name
    body = match.group(1)
    assert 'revealAppearanceControl(' not in body, name + ': wrong design viewport'
    assert all(token in body for token in expected), name + ': missing explicit viewport'
    print('PASS: explicit page context ' + name)
for file, token in [('FinamiOperations.swift', '"qa.editor.scroll"'), ('FinamiCashFlowView.swift', '"qa.cash.scroll"'), ('FinamiHealthView.swift', '"qa.health.scroll"'), ('FinamiOperationSelection.swift', 'identifier + ".scroll"')]:
    assert '.accessibilityIdentifier(' + token + ')' in (Path('Finora') / file).read_text(), file
    assert token in source or file == 'FinamiOperationSelection.swift', file
body = source.split('func testAlternateHomeCanBeEnabledAndRestored()', 1)[1].split('func testAllFiveTabsOpen()', 1)[0]
assert '?.isSelected == true' in body and body.count('app.terminate()') == 2 and 'XCTAssertFalse(summary.exists)' in body
assert len(re.findall(r'^\s*func test\w+\s*\(', source, re.M)) >= 55
print('PASS: layout selection acknowledged and both directions checked after restart; all 55 UI scenarios retained (source checks)')
PY
