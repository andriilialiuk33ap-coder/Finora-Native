#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every payment, shop and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }

struct Series {
    var start: Date
    var component = Calendar.Component.day
    var step = 7
    var stored: Int? = nil
    var amount: Int64 = 10_000
    var remaining: Int64? = nil
    var following: Int64? = nil
    func plan(_ from: Date, _ to: Date) -> [FinamiPlannedOccurrence]? {
        finamiPlannedOccurrences(id: "x", start: start, amount: amount, remaining: remaining, subsequentAmount: following, component: component, step: step, interval: DateInterval(start: from, end: to), calendar: cal, day: stored)
    }
    // The plain definition: every period one by one, without any limit.
    func reference(_ from: Date, _ to: Date) -> [FinamiPlannedOccurrence] {
        var result: [FinamiPlannedOccurrence] = [], left = remaining, index = 0
        while true {
            let date = FinamiRecurrence.date(from: start, adding: component, value: step * index, day: stored, calendar: cal)!
            let planned = index == 0 ? amount : (following ?? amount)
            let charge = min(planned, left ?? planned)
            guard date < to, charge > 0 else { return result }
            if date >= from { result.append(.init(id: "x|" + String(date.timeIntervalSinceReferenceDate), paymentID: "x", date: date, amount: charge, projected: index > 0)) }
            if let value = left { left = value - charge }
            index += 1
        }
    }
}

// A missed weekly payment does not remove the following ones. It is counted separately.
let december = day(2026, 12, 1, hour: 0), january = day(2027, 1, 1, hour: 0)
let weekly = Series(start: day(2026, 11, 25))
let due = FinamiDueTotals(weekly.plan(weekly.start, january)!, today: december)
check(due?.planned == 50_000 && due?.overdue == 10_000 && due?.overdueCount == 1, "five payments in December and one missed payment")
check(weekly.plan(december, january)?.map { cal.component(.day, from: $0.date) } == [2, 9, 16, 23, 30], "the calendar has the same dates")
let debt = Series(start: day(2026, 10, 10), component: .month, step: 1, remaining: 25_000)
let left = FinamiDueTotals(debt.plan(debt.start, january)!, today: december)
check(left?.overdue == 20_000 && left?.overdueCount == 2 && left?.planned == 5_000, "missed payments still use up the same debt")

// No hidden limit: a start long ago gives every date, and the future ones are found directly.
let old = Series(start: day(1979, 11, 14))
let all = old.plan(old.start, january)
check(all == old.reference(old.start, january) && all!.count > 2_400, "more than 2400 periods are complete")
check(old.plan(december, january) == all!.filter { $0.date >= december } && old.plan(december, january)!.count >= 4, "future payments of an old schedule are not lost")
check(FinamiRecurrence.overduePeriods(from: old.start, adding: .day, step: 7, today: december, calendar: cal) == all!.filter { $0.date < december }.count, "overdue periods have no limit")

// The direct result equals the plain definition for short months, leap years, clock changes and partly paid debts.
let starts = [day(1999, 1, 31), day(2020, 2, 29), day(2024, 10, 27, hour: 3), day(2025, 3, 30, hour: 4), day(2026, 2, 28), day(2026, 8, 31, hour: 0), day(2027, 6, 30, hour: 23)]
let windows = [(day(2024, 2, 1, hour: 0), day(2024, 3, 1, hour: 0)), (day(2026, 2, 28), day(2026, 2, 28, hour: 13)), (day(2026, 10, 25), day(2028, 3, 1)), (day(1990, 1, 1), day(2030, 1, 1))]
var compared = 0, equal = true
for start in starts {
    for (component, step) in [(.day, 1), (.day, 7), (.month, 1), (.month, 3), (.year, 1)] as [(Calendar.Component, Int)] {
        for stored in [nil, 29, 31] as [Int?] {
            for (remaining, following) in [(nil, nil), (95_000, nil), (95_000, 30_000), (4_000, 30_000), (1_000_000, 7_777)] as [(Int64?, Int64?)] {
                let series = Series(start: start, component: component, step: step, stored: stored, remaining: remaining, following: following)
                for (from, to) in windows where component != .day || step != 1 || remaining != nil || cal.dateComponents([.day], from: max(from, start), to: to).day! < 5_000 {
                    compared += 1
                    if series.plan(from, to) != series.reference(from, to) { equal = false; print(series, from, to) }
                }
            }
        }
    }
}
check(equal && compared > 1_500, "\(compared) schedules equal the plain definition")

// Anything that cannot be complete gives no answer instead of a smaller one.
var broken = weekly
broken.step = 0
check(broken.plan(december, january) == nil, "a schedule without a step")
broken = weekly
broken.start = Date(timeIntervalSinceReferenceDate: .infinity)
check(broken.plan(december, january) == nil, "an invalid date")
check(Series(start: day(1900, 1, 1), step: 1).plan(day(1900, 1, 1), january) == nil, "too many dates in one answer")
check(Series(start: day(1900, 1, 1), step: 1).plan(december, january)?.count == 31, "the same schedule still works for one month")
check(Series(start: day(1900, 1, 1), step: 1, following: 0).plan(day(1900, 1, 1), january)?.count == 1 && Series(start: day(1900, 1, 1), step: 1, remaining: 25_000).plan(day(1900, 1, 1), january)?.count == 3, "an old schedule that has ended is still complete")
check(FinamiRecurrence.overduePeriods(from: december, adding: .hour, step: 1, today: january, calendar: cal) == nil, "an unsupported period")
func row(_ amount: Int64) -> FinamiPlannedOccurrence { .init(id: "1", paymentID: "1", date: january, amount: amount, projected: false) }
check(FinamiDueTotals([row(Int64.max), row(1)], today: december) == nil && FinamiDueTotals([], today: december)?.planned == 0, "an overflow gives no total")
check(Series(start: december, amount: 0).plan(december, january) == [] && Series(start: december, remaining: 0).plan(december, january) == [] && Series(start: january).plan(december, january) == [], "nothing to pay is a complete answer")

// Utilities, rent and communications: two similar months in a row are not a tariff.
let account = Account(id: "a", name: "Card"), now = day(2026, 11, 18)
func bills(_ amounts: [Int64], _ category: String) -> FinamiRecurringCandidate? {
    let first = 12 - amounts.count
    let rows = amounts.enumerated().map { Operation(kind: .expense, amount: $0.element, date: day(2026, first + $0.offset, 10), category: category, note: "City Services", account: "a") }
    let found = finamiRecurringCandidates(operations: rows, accounts: [account], now: now, calendar: cal)
    precondition(found.count <= 1)
    return found.first
}
let utility = bills([70_000, 100_000, 104_000, 130_000], "🧾 Комунальні")
check(utility?.variable == true && utility?.changedPrice == false && utility?.amount == 102_000, "changing utilities are not a tariff rise")
check(bills([100_000, 104_000, 130_000], "🧾 Комунальні") == nil, "three changing amounts are not enough to say anything")
let similar = bills([100_000, 104_000, 102_000], "🧾 Комунальні")
check(similar?.variable == false && similar?.changedPrice == false, "three similar bills are regular, without a price change")
let phone = bills([20_000, 20_000, 20_000, 25_000], "📱 Зв’язок")
check(phone?.variable == false && phone?.changedPrice == true && phone?.amount == 25_000, "a constant price that rises is still a new tariff")
check(bills([10_000, 10_300, 12_000], "📺 Підписки")?.changedPrice == true, "subscriptions are unchanged")

// Forecast: a range, and an overlap only within the same category.
func spend(_ amount: Int64, _ date: Date, _ category: String = "Food", _ id: String = UUID().uuidString) -> Operation { Operation(id: id, kind: .expense, amount: amount, date: date, category: category, note: "Test") }
let independent = FinamiSpendingForecast(actual: 1_800_000, planned: 1_000_000, ordinary: 600_000, overlap: 0, basis: .days)
check(independent.low == 2_800_000 && independent.high == 3_400_000 && independent.total == 3_400_000, "independent spending is added")
let covered = FinamiSpendingForecast(actual: 1_800_000, planned: 1_000_000, ordinary: 600_000, overlap: 9_000_000, basis: .days)
check(covered.total == covered.low && covered.overlap == 600_000, "the forecast never leaves its range")
let daily = (1...40).map { spend(10_000, cal.date(byAdding: .day, value: -$0, to: now)!) }
func forecast(_ extra: [Operation]) -> FinamiSpendingForecast { FinamiAssistant.forecast(daily + extra, now: now, calendar: cal)! }
let rent = forecast([spend(200_000, day(2026, 11, 25), "Rent")])
check(rent.overlap == 0 && rent.total == 490_000 && rent.low == 370_000 && rent.high == 490_000, "planned rent does not replace food")
let food = forecast([spend(200_000, day(2026, 11, 25))])
check(food.overlap == 120_000 && food.total == 370_000, "planned food replaces at most ordinary food")
let mixed = forecast([spend(50_000, day(2026, 11, 25)), spend(100_000, day(2026, 11, 26), "Rent")])
check(mixed.overlap == 50_000 && mixed.total == 390_000 && mixed.low == 320_000 && mixed.high == 440_000, "each category is compared separately")
let short = FinamiAssistant.forecast(Array(daily.prefix(17)) + [spend(50_000, day(2026, 11, 25), "Rent")], now: now, calendar: cal)!
check(short.basis == .month && short.overlap == 0 && short.total == 333_333, "a short history uses the categories of this month")
func advice(_ operations: [Operation], _ budget: Int64) -> [FinamiInsight] { FinamiAssistant.insights(operations, budget: budget, now: now, calendar: cal, money: { String($0) }) }
let narrow = advice(daily + [spend(50_000, day(2026, 11, 25))], 300_000)
check(narrow.contains { $0.id == "forecast-range" && $0.tone == .neutral && $0.detail.contains("340000") } && !narrow.contains { $0.id == "forecast" }, "only the upper bound is above the budget")
check(advice(daily + [spend(100_000, day(2026, 11, 26), "Rent")], 300_000).contains { $0.id == "forecast" && $0.detail.contains("390000") && $0.detail.contains("290000") }, "a warning names its range")
check(!advice(daily, 300_000).contains { $0.id.hasPrefix("forecast") }, "no range without planned operations")

// The usual price: purchases at the same moment are not earlier than each other.
let moment = day(2026, 11, 15)
let earlier = (1...8).map { spend(Int64($0) * 5_000, cal.date(byAdding: .day, value: -20 - $0, to: now)!, "Gifts") }
check(advice(Array(earlier.reversed()) + [spend(67_500, moment, "Gifts", "big")], 0).contains { $0.id == "unusual-big" && $0.detail.contains("22500") }, "the median of unsorted earlier purchases")
let together = earlier.map { (item: Operation) -> Operation in
    var copy = item
    copy.date = moment
    return copy
}
check(!advice(together + [spend(90_000, moment, "Gifts", "big")], 0).contains { $0.id == "unusual-big" }, "the same moment is not earlier")

// Saved rules give the same answers with the prepared index.
let saved = ["expense:corner store": "Food", "expense:CORNER  STORE": "Food", "expense:one shop": "Food", "expense:One-Shop": "Gifts", "income:corner store": "Salary", "broken": "Food"]
let rules = FinamiMerchantRules(saved)
func category(_ note: String, _ kind: Kind = .expense, _ allowed: [String] = ["Food", "Gifts"]) -> String { finamiIntelligentCategory(note, kind: kind, allowed: allowed, rules: rules) }
check(category("Corner, Store!") == "Food" && category("corner store", .income, ["Salary"]) == "Salary", "an agreed rule for its own type")
check(category("ONE SHOP!") == "Без категорії" && category("one shop") == "Food", "a conflict is not resolved, an exact name still is")
check(category("Corner, Store!", .expense, ["Gifts"]) == "Без категорії" && category("Unknown") == "Без категорії", "a hidden category is not suggested")
check(["Corner, Store!", "ONE SHOP!", "one shop", "broken", ""].allSatisfy { category($0) == finamiIntelligentCategory($0, kind: .expense, allowed: ["Food", "Gifts"], learned: saved) }, "both calls agree")
SWIFT
swiftc -O "$tmp/Models.swift" Finora/FinamiIntelligenceCore.swift Finora/BankCore.swift Finora/FinamiScanCore.swift Finora/MoneyCore.swift Finora/FinamiRecurrence.swift Finora/FinamiAssistantCore.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
