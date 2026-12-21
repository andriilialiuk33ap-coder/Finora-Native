#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct FinamiScheduleRow:/,/^}/p' Finora/FinamiScanCore.swift; sed -n '/^struct FinamiPayment:/,/^\/\/\/ One unpaid date/p' Finora/FinamiPaymentPlan.swift | sed '$d'; sed -n '/^func finamiPaymentCount/,/^}/p' Finora/FinamiRedesignParts.swift; sed -n '/^struct FinamiDuePayment/,/^}/p' Finora/FinamiPaymentPlan.swift; } > "$tmp/Payment.swift"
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
// The last installment date comes from the calendar's own dates (ChatGPT, c946b99 №4).
func on(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }
let partly = FinamiPayment(id: "i", name: "Installment", kind: "Розстрочка", date: on(2027, 1, 15), amount: 40_000, currency: "UAH", remaining: 190_000, subscription: false, recurringAmount: 100_000, agreedDay: 15)
check(partly.lastDate == on(2027, 3, 15), "600 of the first 1 000 paid: 400, 1 000 and 500 end in March, not February")
let endOfMonth = FinamiPayment(id: "e", name: "Installment", kind: "Розстрочка", date: on(2026, 2, 28), amount: 100_000, currency: "UAH", remaining: 200_000, subscription: false, recurringAmount: 100_000, agreedDay: 31)
check(endOfMonth.lastDate == on(2026, 3, 31), "the agreed 31st comes back after February")
check(weekly.lastDate == nil, "a subscription has no last date")
var bank = partly; bank.confirmedSchedule = [FinamiScheduleRow(date: on(2027, 1, 15), amount: 40_000), FinamiScheduleRow(date: on(2027, 6, 2), amount: 150_000)]
check(bank.lastDate == on(2027, 6, 2), "a bank schedule keeps the bank's last date")
var far = partly; far.confirmedSchedule = [FinamiScheduleRow(date: on(2026, 1, 15), amount: 40_000), FinamiScheduleRow(date: on(2086, 2, 15), amount: 150_000)]
check(far.lastDate == on(2086, 2, 15), "a bank schedule ends on its own last date, however far (ChatGPT, bf6da2f №3)")
// Only the earliest unpaid date opens the payment (ChatGPT, bf6da2f №1).
let late = partly.occurrences(in: DateInterval(start: on(2027, 1, 1), end: on(2027, 3, 1)))!.map { FinamiDuePayment(payment: partly, occurrence: $0) }
check(late.map(\.isFirstUnpaid) == [true, false], "of two missed dates of one contract only the earliest opens it")
let endless = FinamiPayment(id: "t", name: "Tiny", kind: "Розстрочка", date: on(2027, 1, 15), amount: 1, currency: "UAH", remaining: 1_000_000_000, subscription: false, recurringAmount: 1)
check(endless.lastDate == nil, "dates that never reach the remainder give no date")
// A contract paid in full has every payment done (ChatGPT, c946b99 №5).
check(finamiPaymentCount(target: 250_000, paid: 250_000, monthly: 100_000, confirmedSchedule: false).map { [$0.paid, $0.total] } == [3, 3], "paid in full is 3 of 3, not 2 of 3")
check(finamiPaymentCount(target: 250_000, paid: 200_000, monthly: 100_000, confirmedSchedule: false).map { [$0.paid, $0.total] } == [2, 3], "two whole payments of three")
check(finamiPaymentCount(target: 250_000, paid: 60_000, monthly: 100_000, confirmedSchedule: false).map { [$0.paid, $0.total] } == [0, 3], "a part of the first payment is not a payment yet")
check(finamiPaymentCount(target: 250_000, paid: 250_000, monthly: 100_000, confirmedSchedule: true) == nil, "a bank schedule gives no count")
SWIFT
swiftc "$tmp/Payment.swift" Finora/FinamiRecurrence.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
# The reference homes that showed these subtotals were retired; the pure helper above stays covered.
grep -q 'refreshCapturesInBackground(force: true)' Finora/AutomationView.swift
grep -q 'refreshCapturesInBackground(force: true)' Finora/FinamiReports.swift
echo 'PASS: subscription subtotals and explicit inbox retry wiring (source checks)'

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
# 2026-12-09: the simplified home and the home layout picker were removed at the owner's request, and with them
# testAlternateHomeCanBeEnabledAndRestored. 58 scenarios minus the five retired homes and that one.
assert 'func testAlternateHomeCanBeEnabledAndRestored()' not in source
names = re.findall(r'^\s*func (test\w+)\s*\(', source, re.M)
assert len(names) >= 58 and len(set(names)) == len(names)
assert {'testInboxFiltersAndDiagnostics', 'testCaptureLinksExistingExpense', 'testSeparateManualPurchase',
        'testUseExistingDebitFromCheckout', 'testFullInstallmentPreview', 'testDuplicateSubscriptionPeriod', 'testManualSubscriptionPaymentIsNotRepeated'} <= set(names)
print(f'PASS: {len(names)} distinct UI methods discovered (source check)')
PY
