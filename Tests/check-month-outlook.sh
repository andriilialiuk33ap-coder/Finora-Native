#!/usr/bin/env bash
# ПМ2: what this month may end with. Spent, known payments and ordinary spending add up, and no payment counts twice.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every shop and amount is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let cal = Calendar.current
func day(_ month: Int, _ day: Int, _ hour: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))! }
func plus(_ date: Date, _ days: Int) -> Date { cal.date(byAdding: .day, value: days, to: date)! }
func spend(_ amount: Int64, _ date: Date, _ category: String = "Food", note: String = "Shop", id: String = UUID().uuidString) -> Operation {
    Operation(id: id, kind: .expense, amount: amount, date: date, category: category, note: note, account: "a")
}
func due(_ amount: Int64, _ date: Date, _ name: String = "Video", original: Int64? = nil, currency: String = "UAH") -> FinamiKnownPayment {
    .init(name: name, date: date, amount: amount, original: original ?? amount, currency: currency)
}
let now = day(12, 22, 15)
let daily = (0..<70).map { spend(10_000, plus(now, -$0)) }
func outlook(_ extra: [Operation] = [], _ payments: [FinamiKnownPayment] = [], linked: Set<String> = [], at date: Date = now) -> FinamiMonthOutlook? {
    FinamiAssistant.outlook(daily + extra, linked: linked, payments: payments, now: date)
}
let plain = outlook()!
check(plain.spent == 220_000 && plain.known == 0 && plain.ordinary == 90_000 && plain.total == 310_000, "22 days are spent and nine ordinary days are left")
check(plain.total == FinamiAssistant.forecast(daily, now: now)!.total, "without payments it is the forecast of the assistant")
let paid = outlook([], [due(20_000, day(12, 25)), due(30_000, day(12, 22, 0), "Sport")])!
check(paid.known == 50_000 && paid.total == 360_000 && paid.spent + paid.known + paid.ordinary == paid.total, "known payments are added and the three parts make the total")
check(outlook([], [due(20_000, day(1, 2)), due(20_000, day(12, 21))])?.known == 0, "another month and a missed date are not in it")

// The history of a payment is not ordinary spending, or the payment would count twice.
// Every second day: a single large debit would hardly change an ordinary day anyway.
let old = (1...30).map { spend(700_000, plus(now, -2 * $0), "Video", note: "VIDEO*PLAN", id: "old\($0)") }, ids = Set(old.map(\.id))
check(outlook(old, [due(700_000, day(12, 25))], linked: ids)?.ordinary == 90_000, "a linked debit is taken out of ordinary spending")
check(outlook(old, [due(700_000, day(12, 25))])?.ordinary == 90_000, "so is one with the same name and sum")
check(outlook(old, [due(700_000, day(12, 25), "Rent")])!.ordinary > 90_000 && outlook(old, [])!.ordinary > 90_000, "an equal sum alone proves nothing")

// The same payment written in the journal ahead.
let ahead = spend(20_000, day(12, 26), "Video", note: "Video", id: "ahead")
check(outlook([ahead], [due(20_000, day(12, 25))])?.known == 20_000, "a payment that is written ahead counts once")
check(outlook([ahead], [due(20_000, day(12, 25)), due(20_000, day(12, 27))])?.known == 40_000, "and covers one date only")
check(outlook([ahead], [due(20_000, day(12, 25))], linked: ["ahead"])?.known == 40_000, "a linked one has moved the schedule already, so the next date is another payment")
check(outlook([spend(20_000, day(12, 21), "Video", note: "Video")], [due(20_000, day(12, 23))])?.known == 0, "a debit of these days with the name of the payment is that payment")
check(outlook([spend(20_000, day(12, 21), note: "Bakery")], [due(20_000, day(12, 23))])?.known == 20_000, "another shop is not")
var dollars = spend(84_000, day(12, 21), "Video", note: "Video"); dollars.originalAmount = -2_000; dollars.originalCurrency = "USD"
check(outlook([dollars], [due(83_000, day(12, 23), original: 2_000, currency: "USD")])?.known == 0, "a dollar payment is known by the sum of the shop")

// Written ahead in a usual category: it is part of the ordinary days.
let food = outlook([spend(30_000, day(12, 28))])!
check(food.known == 30_000 && food.ordinary == 60_000 && food.total == 310_000, "a planned shopping replaces ordinary shopping")

// Edges.
let last = outlook([], [due(20_000, day(12, 31))], at: day(12, 31, 15))!
check(last.ordinary == 0 && last.known == 20_000, "the last day has no ordinary days left")
let short = FinamiAssistant.outlook([spend(50_000, now)], linked: [], payments: [due(20_000, day(12, 25))], now: now)!
check(short.basis == .short && short.ordinary == 0 && short.total == 70_000, "without history only what is known")
check(FinamiAssistant.outlook([], linked: [], payments: [], now: now)?.total == 0, "an empty journal")
check(outlook([], [due(.max, day(12, 25)), due(.max, day(12, 26))]) == nil, "a sum that does not fit is no sum")

// «Враховано N% операцій»
check(finamiCountedPercent(count: 75, uncounted: 3) == 96 && finamiCountedPercent(count: 1000, uncounted: 1) == 99, "never 100% while something is left")
check(finamiCountedPercent(count: 3, uncounted: 3) == 0 && finamiCountedPercent(count: 4, uncounted: 0) == nil && finamiCountedPercent(count: 0, uncounted: 0) == nil, "nothing to say without a gap")
if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift Finora/FinamiPaymentCore.swift Finora/FinamiUserData.swift Finora/FinamiReportCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
view = Path('Finora/FinamiLookReports.swift').read_text(encoding='utf-8')
assert 'qa.look.reports.outlook' in view and 's.monthOutlook()' in view, 'the block of the forecast is missing'
assert 'finamiCountedPercent(' in view and 'Враховано \\(' in view, 'the row about counted operations is missing'
store = Path('Finora/FinamiStore.swift').read_text(encoding='utf-8')
assert 'paymentMasked' in store.split('func monthOutlook(')[1].split('\n  }\n')[0], 'a hidden payment must stay out of the sum'
print('PASS: the report shows both')
PY
