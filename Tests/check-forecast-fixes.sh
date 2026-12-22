#!/usr/bin/env bash
# Audit 22.12: the assistant, the cash forecast and an installment without a monthly amount.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
grep -q 'qa.cash.arrived.other' Finora/FinamiCashFlowView.swift || { echo "FAIL: the screen cannot say that an income is another one"; exit 1; }
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every shop and amount is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let cal = Calendar.current
func day(_ month: Int, _ day: Int, _ hour: Int = 12, year: Int = 2026) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }
func plus(_ date: Date, _ days: Int) -> Date { cal.date(byAdding: .day, value: days, to: date)! }
func spend(_ amount: Int64, _ date: Date, _ category: String = "Food", id: String = UUID().uuidString) -> Operation { Operation(id: id, kind: .expense, amount: amount, date: date, category: category, note: "Test", account: "a") }
func back(_ amount: Int64, _ date: Date, of purchase: String?, _ category: String = "Food") -> Operation {
    var o = Operation(kind: .refund, amount: amount, date: date, category: category, note: "Test", account: "a"); o.refundOriginalID = purchase; return o
}
func forecast(_ rows: [Operation], _ now: Date) -> FinamiSpendingForecast? { FinamiAssistant.forecast(rows, now: now) }
func advice(_ rows: [Operation], _ budget: Int64, _ now: Date) -> [FinamiInsight] { FinamiAssistant.insights(rows, budget: budget, now: now, money: { String($0) }) }

// NEW-98: one rent on the first day is not thirty-one rents.
let rent = spend(1_000_000, day(12, 1, 10), "Home")
let first = forecast([rent], day(12, 1, 15))
check(first?.total == 1_000_000 && first?.ordinary == 0 && first?.basis == .short, "one day of records gives no ordinary day")
check(!advice([rent], 2_000_000, day(12, 1, 15)).contains { $0.id == "forecast" }, "and no warning about the budget")
check(advice([rent], 900_000, day(12, 1, 15)).first?.tone == .warning, "a budget that is spent already is still named")
check(advice([rent], 2_000_000, day(12, 1, 15)).first?.id == "day", "the limit of the day does not need a forecast")
check(forecast([rent, spend(20_000, day(12, 2)), spend(20_000, day(12, 3))], day(12, 3, 15))?.basis == .short, "three days are not enough either")
let week = [rent] + (2...7).map { spend(20_000, day(12, $0)) }
check(forecast(week, day(12, 7, 15))?.ordinary == 7 * 20_000 * 24 / 7 && forecast(week, day(12, 7, 15))?.basis == .month, "after a week the largest day counts as the second largest")
let since = (0..<20).map { spend(10_000, plus(day(12, 1), -$0)) }
check(forecast(since + [spend(1_000_000, day(12, 1, 10), "Home")], day(12, 1, 15))?.ordinary == 30 * 10_000, "records of the month before count too")
check(forecast((1...40).map { spend(10_000, plus(day(12, 1), -$0)) } + [rent], day(12, 1, 15))?.basis == .days, "a long history is used as before")

// NEW-99: money returned today is spread over the days that are left.
func limit(_ spent: Int64, _ today: Int64) -> FinamiDailyLimit { FinamiDailyLimit(budget: 300_000, spent: spent, spentToday: today, now: day(12, 22))! }
check(limit(0, -100_000).limit == 30_000 && limit(0, -100_000).left == 30_000, "a refund does not have to be spent today")
check(limit(50_000, 20_000).limit == 27_000 && limit(50_000, 20_000).left == 7_000, "a day with spending is counted as before")
let returned = advice([spend(100_000, day(12, 10), "Shoes", id: "s"), back(100_000, day(12, 22, 10), of: "s", "Shoes")], 300_000, day(12, 22))
check(returned.first?.title.contains("30000") == true && returned.first?.detail.contains("повернено 100000") == true && returned.allSatisfy { !$0.detail.contains("-") }, "the advice names the refund and no negative spending")

// NEW-100: a purchase that was returned is not ordinary spending.
let now = day(12, 22)
func history(_ share: Int64, linked: Bool = true, after days: Int = 2) -> [Operation] {
    (1...70).flatMap { offset -> [Operation] in
        let date = plus(now, -offset)
        guard offset % 7 == 3 else { return [spend(10_000, date)] }
        let returned = plus(date, days)
        return [spend(300_000, date, "Shoes", id: "p\(offset)")] + (share > 0 && returned < now ? [back(share, returned, of: linked ? "p\(offset)" : nil, "Shoes")] : [])
    }
}
func usual(_ rows: [Operation]) -> FinamiOrdinarySpending { FinamiAssistant.ordinarySpending(rows, excluding: [], now: now)! }
func weekly(_ x: FinamiOrdinarySpending) -> Int64 { x.fullWorkday * 5 + x.fullWeekend * 2 }
let none = usual(history(0)), all = usual(history(300_000)), half = usual(history(150_000))
check(weekly(none) > 340_000 && weekly(all) <= 60_000 && weekly(all) > 50_000, "a full refund removes its purchase, not the food")
check(weekly(half) > 195_000 && weekly(half) < 212_000, "a partial refund removes its part")
check(weekly(usual(history(300_000, after: 10))) <= 160_000, "a later refund belongs to the day of its purchase")
check(weekly(usual(history(300_000, linked: false))) >= 300_000, "a refund without a purchase changes only its own day")
check(all.shares["Shoes"] ?? 0 < 0.01 && (all.shares["Food"] ?? 0) > 0.99, "and shares of categories follow")
check(usual((1...70).map { spend(10_000, plus(now, -$0)) } + [back(900_000, plus(now, -3), of: "old")]).fullWorkday == 10_000, "a refund of a purchase before the period takes nothing from it")

// NEW-104: February has no thirty-one days.
let march = advice([spend(100_000, day(2, 5, year: 2027)), spend(300_000, day(3, 5, year: 2027))], 0, day(3, 31, year: 2027)).first { $0.id == "growth-Food" }
check(march?.basis == "31 дн. цього місяця та 28 дн. минулого" && march?.detail.contains("за весь минулий місяць") == true, "a shorter month is named with its days")
check(advice([spend(100_000, day(11, 5)), spend(300_000, day(12, 5))], 0, day(12, 10)).first { $0.id == "growth-Food" }?.basis == "Перші 10 дн. обох місяців", "equal days are named as before")

// NEW-97, AI3-43: a dollar subscription charged to a hryvnia card.
func source(_ rows: [Operation], _ regular: [FinamiCashRegular] = []) -> FinamiCashSource {
    let accounts = [Account(id: "a", name: "A", opening: 10_000_000)]
    return FinamiCashSource(accounts: accounts, operations: rows, ledger: FinamiLedgerIndex(operations: rows, accounts: accounts), linked: [], regular: regular, rate: 42, schedule: true, now: now)
}
func plan(_ source: FinamiCashSource, _ due: [FinamiCashDue], _ change: (inout ForecastPreferences) -> Void = { _ in }) -> FinamiCashPlan {
    var value = ForecastPreferences(); value.days = 30; change(&value)
    return finamiCashPlan(.init(base: finamiCashBase(source)!, due: due, settings: value))!
}
func charge(_ original: Int64?, _ currency: String?, day number: Int = 20, note: String = "Netflix", id: String = "n") -> Operation {
    var o = spend(84_000, day(12, number), "Subscriptions", id: id); o.note = note; o.originalAmount = original; o.originalCurrency = currency; return o
}
func dollars(_ id: String, _ name: String = "netflix") -> FinamiCashDue {
    FinamiCashDue(record: .init(id: id, date: day(12, 20), amount: 2_000, currency: "USD", name: name, purpose: .purchase), title: id, value: 84_000, payment: id)
}
let seen = plan(source([charge(2_000, "USD")]), [dollars("one")])
check(seen.snapshot.matched == ["one"] && seen.snapshot.payments == 0 && seen.snapshot.overdue == 0, "a payment in dollars is known by the amount of the shop")
let negative = plan(source([charge(-2_000, "USD")]), [dollars("one")])
check(negative.snapshot.matched == ["one"], "banks write that amount with a minus too")
check(plan(source([charge(nil, "USD")]), [dollars("one")]).snapshot.payments == 84_000, "without that amount nothing is guessed")
check(plan(source([charge(2_000, "EUR")]), [dollars("one")]).snapshot.payments == 84_000, "twenty euros are not twenty dollars")
let both = plan(source([charge(2_000, "USD")]), [dollars("one"), dollars("two")])
check(both.snapshot.matched.count == 1 && both.snapshot.payments == 84_000, "one charge covers one of two equal subscriptions")
let regular = FinamiCashRegular(id: "n", name: "Netflix", date: day(12, 20), amount: 2_000, currency: "USD", component: .month, step: 1, day: nil, purpose: .purchase)
let months = (0..<3).map { index -> Operation in var o = charge(2_000, "USD", id: "m\(index)"); o.date = cal.date(byAdding: .month, value: -index, to: o.date)!; return o }
let food = (1...70).map { spend(20_000, plus(now, -$0)) }
check(finamiCashBase(source(food + months, [regular]))!.ordinary?.fullWeekend == 20_000 && finamiCashBase(source(food + months, [regular]))!.ordinary?.fullWorkday == 20_000, "and it is no ordinary spending any more")

// NEW-101: an advance that looks like the salary.
let advance = Operation(id: "advance", kind: .income, amount: 1_000_000, date: day(12, 20), category: "Salary", note: "Advance", account: "a")
func salary(_ rows: [Operation], other: [String]? = nil) -> FinamiCashPlan {
    plan(source(food + rows), []) { $0.incomes = [FinamiExpectedIncome(id: "z", name: "Salary", amount: 1_050_000, date: day(12, 25))]; $0.otherIncomes = other }
}
let counted = salary([advance])
check(counted.snapshot.arrived == 1 && counted.snapshot.arrivals.map(\.title) == ["Salary"] && counted.snapshot.arrivals.first?.date == day(12, 25), "the person sees which income is meant")
let key = counted.snapshot.arrivals.first?.id ?? "-"
let answered = salary([advance], other: [key])
check(answered.snapshot.arrived == 0 && answered.events.contains { $0.kind == .income && $0.amount == 1_050_000 }, "after «it is another income» the salary is expected again")
let wage = Operation(id: "wage", kind: .income, amount: 1_050_000, date: day(12, 22), category: "Salary", note: "Salary", account: "a")
let arrived = salary([advance, wage], other: [key])
check(arrived.snapshot.arrived == 1 && arrived.snapshot.arrivals.first?.id != key, "the real salary is still recognized, so it is not counted twice")
check(salary([Operation(id: "far", kind: .income, amount: 500_000, date: day(12, 20), account: "a")]).snapshot.arrived == 0, "a much smaller advance was never taken for the salary")
check(finamiCashScenario(ForecastPreferences(days: 7), incomesOf: ForecastPreferences(otherIncomes: ["x"])).otherIncomes == ["x"], "saving a scenario keeps the answers")
check(finamiIncomeAnswers(Array(repeating: "old", count: 3) + ["b"], adding: "c") == ["old", "b", "c"] && finamiIncomeAnswers((0..<300).map(String.init), adding: "c").count == 200, "answers do not grow without end")

// №10: a part of an installment that has no monthly amount.
var loan = Obligation(kind: .installment, name: "Loan", target: 100_000, paid: 0, monthly: 0, due: day(12, 25))
check(finamiApplyInstallment(&loan, scheduled: day(12, 25), amount: 30_000) && loan.paid == 30_000 && loan.currentDuePaid == nil && loan.due == day(12, 25) && loan.nextCharge == 70_000, "the debt is smaller and its date stays")
var database = Database(); database.obligations = [loan]
check((try? FinamiDatabaseSafety.validate(database)) != nil, "and it can be saved")
check(finamiApplyInstallment(&loan, scheduled: day(12, 25), amount: 70_000) && loan.remaining == 0, "the rest closes it")
var monthly = Obligation(kind: .installment, name: "Loan", target: 100_000, paid: 0, monthly: 50_000, due: day(12, 25))
check(finamiApplyInstallment(&monthly, scheduled: day(12, 25), amount: 30_000) && monthly.currentDuePaid == 30_000, "a monthly amount is counted as before")

print(failures == 0 ? "All forecast corrections passed" : "FAILED: \(failures)")
exit(failures == 0 ? 0 : 1)
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift Finora/FinamiPaymentCore.swift Finora/FinamiUserData.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
