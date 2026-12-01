#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every shop and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }
let now = day(2026, 11, 18)
let account = Account(id: "a", name: "Card")

// Regular payments: changing bills and yearly payments, without turning ordinary shopping into a bill.
func charges(_ rows: [(Date, Int64)], _ category: String, _ note: String = "City Services") -> [Operation] {
    rows.map { Operation(kind: .expense, amount: $0.1, date: $0.0, category: category, note: note, account: "a") }
}
func found(_ operations: [Operation], _ date: Date = now) -> [FinamiRecurringCandidate] { finamiRecurringCandidates(operations: operations, accounts: [account], now: date, calendar: cal) }
let bill: [(Date, Int64)] = [(day(2026, 8, 12), 90_000), (day(2026, 9, 14), 120_000), (day(2026, 10, 10), 70_000), (day(2026, 11, 13), 150_000)]
let utility = found(charges(bill, "🧾 Комунальні"))
check(utility.count == 1 && utility[0].variable && utility[0].cadence == "month" && utility[0].amount == 105_000 && utility[0].next == day(2026, 12, 13), "changing monthly bill with its usual amount")
check(!utility[0].changedPrice, "a changing bill has no price change")
check(found(charges(bill, "🛒 Продукти")).isEmpty && found(charges(bill, "Без категорії")).isEmpty, "ordinary shopping is not a bill")
check(found(charges(Array(bill.suffix(3)), "🧾 Комунальні")).isEmpty, "three changing amounts are not enough")
check(found(charges(bill + [(day(2026, 10, 20), 80_000)], "🧾 Комунальні")).isEmpty, "two charges in one month")
check(found(charges([bill[0], bill[1], (day(2026, 10, 10), 20_000), bill[3]], "🧾 Комунальні")).isEmpty, "amounts differ too much")
check(found(charges(bill, "🧾 Комунальні"), day(2027, 1, 10)).isEmpty, "an old bill is not suggested")
let year: [(Date, Int64)] = [(day(2025, 11, 10), 100_000), (day(2026, 11, 12), 110_000)]
let insurance = found(charges(year, "🛡️ Страхування"))
check(insurance.count == 1 && insurance[0].cadence == "year" && insurance[0].next == day(2027, 11, 12) && insurance[0].count == 2 && insurance[0].changedPrice, "yearly payment")
check(found(charges(year, "Без категорії")).isEmpty && found(charges(year, "🎁 Подарунки")).isEmpty, "two purchases a year apart are not a payment")
check(found(charges(year + [(day(2026, 3, 1), 100_000)], "🛡️ Страхування")).isEmpty, "other charges of the shop rule a yearly payment out")
let monthEnd = found(charges([(day(2026, 12, 31), 10_000), (day(2027, 1, 31), 10_000), (day(2027, 2, 28), 10_000)], "📺 Підписки"), day(2027, 3, 5))
check(monthEnd.count == 1 && monthEnd[0].next == day(2027, 3, 31) && monthEnd[0].billingDay == 31, "the 31st is recognized after February")
let shorter = found(charges([(day(2026, 8, 31), 10_000), (day(2026, 9, 30), 10_000), (day(2026, 10, 31), 10_000)], "📺 Підписки"), day(2026, 11, 5))
check(shorter.count == 1 && shorter[0].next == day(2026, 11, 30) && shorter[0].billingDay == 31, "a shorter next month keeps the 31st")

// Future obligations: overdue, the rest of this month and complete months. Currencies stay apart.
func item(_ date: Date, _ amount: Int64, _ currency: String = "UAH", _ group: String = "A") -> FinamiCommitment { .init(date: date, amount: amount, currency: currency, group: group) }
let items = [item(day(2026, 11, 1), 10_000), item(day(2026, 11, 20), 5_000), item(day(2026, 11, 18, hour: 0), 3_000, "USD", "B"), item(day(2026, 12, 5), 7_000), item(day(2027, 1, 31, hour: 23), 1_000, "UAH", "B"), item(day(2027, 2, 1, hour: 0), 9_000)]
let plan = finamiCommitmentPlan(items, now: now, months: 3, calendar: cal)!
check(plan.overdue == ["UAH": 10_000] && plan.overdueCount == 1, "overdue payments are separate")
check(plan.months.map(\.start) == [day(2026, 11, 1, hour: 0), day(2026, 12, 1, hour: 0), day(2027, 1, 1, hour: 0)], "three calendar months")
check(plan.months[0].totals == ["UAH": 5_000, "USD": 3_000] && plan.months[0].count == 2 && plan.months[0].groups == ["A": ["UAH": 5_000], "B": ["USD": 3_000]], "rest of this month, today included")
check(plan.months[1].totals == ["UAH": 7_000] && plan.months[2].totals == ["UAH": 1_000] && plan.totals == ["UAH": 13_000, "USD": 3_000], "complete months and totals")
check(finamiCommitmentPlan([], now: now, months: 12, calendar: cal)?.months.count == 12, "empty months are still shown")
check(finamiCommitmentPlan([item(now, 0)], now: now, months: 3, calendar: cal) == nil && finamiCommitmentPlan([item(now, Int64.max), item(now, 1)], now: now, months: 3, calendar: cal) == nil, "invalid or overflowing input gives no total")
check(finamiCommitmentPlan([], now: now, months: 0, calendar: cal) == nil && finamiCommitmentPlan([], now: now, months: 25, calendar: cal) == nil, "bounded period")

// A category offer is saved only while everything it was based on still holds.
let waiting = Operation(id: "1", kind: .expense, amount: 100, category: "Без категорії", note: "Shop", account: "a")
let offer = FinamiCategoryOffer(id: "1", kind: .expense, note: "Shop", category: "Food")
func current(_ operation: Operation?, _ suggestion: String = "Food") -> [String: String] { finamiCurrentOffers([offer], operations: operation.map { [$0] } ?? [], suggestion: { _ in suggestion }) }
check(current(waiting) == ["1": "Food"], "unchanged offer")
var changed = waiting; changed.kind = .income
check(current(changed).isEmpty, "changed type")
changed = waiting; changed.note = "Other shop"
check(current(changed).isEmpty, "changed description")
changed = waiting; changed.category = "Gifts"
check(current(changed).isEmpty && current(nil).isEmpty, "answered or deleted operation")
check(current(waiting, "Fuel").isEmpty && current(waiting, "Без категорії").isEmpty, "changed or unavailable category")

// A large old journal changes nothing but the fact that history exists.
func spend(_ amount: Int64, _ date: Date) -> Operation { Operation(kind: .expense, amount: amount, date: date, category: "Food", note: "Test", account: "a") }
let recent = (1...90).map { spend(10_000 + Int64($0 % 7) * 1_000, cal.date(byAdding: .day, value: -$0, to: now)!) }
let old = (0..<40_000).map { spend(50_000, day(2020, 1, 1).addingTimeInterval(Double($0) * 3_600)) }
func advice(_ operations: [Operation]) -> [FinamiInsight] { FinamiAssistant.insights(operations, budget: 300_000, now: now, calendar: cal, money: { String($0) }) }
check(advice(old + recent) == advice([old[0]] + recent) && !advice(recent).isEmpty, "old operations do not change the advice")
SWIFT
swiftc -O "$tmp/Models.swift" Finora/FinamiIntelligenceCore.swift Finora/BankCore.swift Finora/FinamiScanCore.swift Finora/MoneyCore.swift Finora/FinamiRecurrence.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
