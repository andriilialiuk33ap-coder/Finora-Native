#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; echo 'enum ReminderScheduler {'; sed -n '/^    struct ShortMonth:/,/^    }/p' Finora/FinamiReminderViews.swift; grep '^    static let februaries' Finora/FinamiReminderViews.swift; sed -n '/^    static func shortMonths(/,/^    }/p' Finora/FinamiReminderViews.swift; echo '}'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every shop and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }
let now = day(2026, 11, 18)

// Daily limit: fixed in the morning and used up by today's spending.
func limit(_ spent: Int64, _ today: Int64, _ date: Date = now) -> FinamiDailyLimit { FinamiDailyLimit(budget: 3_200_000, spent: spent, spentToday: today, now: date, calendar: cal)! }
let approved = limit(1_900_000, 106_100)
check(approved.daysLeft == 13 && approved.remaining == 1_300_000 && approved.limit == 108_161 && approved.left == 2_061, "limit of the approved example")
check((0..<20).allSatisfy { limit(1_900_000 + Int64($0) * 10_000, 106_100 + Int64($0) * 10_000).limit == 108_161 }, "spending today never changes today's limit")
check(limit(1_910_000, 116_100).left == -7_939, "exceeded limit is negative")
check(limit(3_300_000, 0).limit == 0 && limit(3_300_000, 0).remaining == -100_000 && limit(3_300_000, 0).spentFraction == 1, "exceeded budget")
check(limit(3_000_000, 50_000, day(2026, 11, 30)).limit == 250_000 && limit(0, 0, day(2026, 11, 1)).daysLeft == 30, "first and last day")
check(FinamiDailyLimit(budget: 0, spent: 5, spentToday: 5, now: now, calendar: cal) == nil, "no limit without a budget")
func reserved(_ planned: Int64) -> FinamiDailyLimit { FinamiDailyLimit(budget: 3_200_000, spent: 1_900_000, spentToday: 106_100, planned: planned, now: now, calendar: cal)! }
check(reserved(200_000).remaining == 1_100_000 && reserved(200_000).limit == 92_776 && reserved(200_000).spent == 1_900_000, "planned operations are reserved, not shown as spent")
check(reserved(1_500_000).remaining == -200_000 && !reserved(1_500_000).overspent && reserved(1_500_000).limit == 0 && reserved(-5) == reserved(0), "planned operations can exceed the budget before it is spent")

// Category history: enough agreeing operations of one shop, or of one chain.
func buy(_ note: String, _ category: String, _ count: Int = 1, kind: Kind = .expense) -> [Operation] { (0..<count).map { _ in Operation(kind: kind, amount: 100, date: now, category: category, note: note) } }
let allowed = ["Food", "Fuel", "Gifts"]
func guess(_ operations: [Operation], _ note: String, _ kind: Kind = .expense) -> FinamiCategoryHistory.Guess? { FinamiCategoryHistory(operations: operations).guess(note, kind: kind, allowed: allowed) }
check(guess(buy("Corner Store", "Food", 3), "CORNER STORE") == FinamiCategoryHistory.Guess(category: "Food", matches: 3, total: 3, sameMerchant: true), "three agreeing operations")
check(guess(buy("Corner Store", "Food", 2), "Corner Store") == nil, "two operations are not enough")
check(guess(buy("Corner Store", "Food", 3) + buy("Corner Store", "Gifts", 2), "Corner Store") == nil, "disagreement gives no guess")
check(guess(buy("Corner Store", "Food", 4) + buy("Corner Store", "Gifts", 1), "Corner Store")?.matches == 4, "four of five is enough")
check(guess(buy("Corner Store", "Hidden", 5), "Corner Store") == nil, "hidden category is not suggested")
check(guess(buy("Corner Store", "Food", 5), "Corner Store", .income) == nil, "expenses do not teach income")
check(guess(buy("Apple Pay", "Food", 9), "Apple Pay") == nil && guess(buy("Bank message", "Food", 9), "Bank message") == nil, "a source is not a shop")
check(guess(buy("Corner Store", "Без категорії", 9) + buy("Corner Store", "Інше", 9), "Corner Store") == nil, "missing categories teach nothing")
let chain = buy("Petrol 101", "Fuel", 2) + buy("Petrol 202", "Fuel", 2)
check(guess(chain, "Petrol 303") == FinamiCategoryHistory.Guess(category: "Fuel", matches: 4, total: 4, sameMerchant: false), "another branch of a chain")
check(guess(chain + buy("Petrol 303", "Gifts", 2) + buy("Petrol 303", "Food", 2), "Petrol 303") == nil, "a disputed branch is not hidden by its chain")

// Forecast: one large purchase does not change an ordinary day.
func spend(_ amount: Int64, _ date: Date, _ category: String = "Food", _ id: String = UUID().uuidString) -> Operation { Operation(id: id, kind: .expense, amount: amount, date: date, category: category, note: "Test") }
let daily = (1...40).map { spend(10_000, cal.date(byAdding: .day, value: -$0, to: now)!) }
let ordinary = FinamiAssistant.OrdinaryDays(workday: 10_000, weekend: 10_000, basis: .days)
check(FinamiAssistant.ordinaryDays(daily, now: now, calendar: cal) == ordinary, "ordinary day")
check(FinamiAssistant.ordinaryDays(daily + [spend(5_000_000, day(2026, 11, 10))], now: now, calendar: cal) == ordinary, "one large purchase is not ordinary")
check(FinamiAssistant.ordinaryDays(Array(daily.prefix(20)), now: now, calendar: cal) == nil, "short history has no ordinary day")
let weeks = (1...70).map { offset -> Operation in
    let date = cal.date(byAdding: .day, value: -offset, to: now)!
    return spend(cal.isDateInWeekend(date) ? 30_000 : 10_000, date)
}
check(FinamiAssistant.ordinaryDays(weeks, now: now, calendar: cal) == FinamiAssistant.OrdinaryDays(workday: 10_000, weekend: 30_000, basis: .weekdays), "workdays and weekends")
check(FinamiAssistant.limitedMean([0, 0, 100, 100, 200, 200, 300, 400, 500, 600]) == 230, "larger ordinary days count, unlike in a median")
check(FinamiAssistant.limitedMean(Array(repeating: 0, count: 24) + Array(repeating: 7_000, count: 4)) == 1_000 && FinamiAssistant.limitedMean([]) == 0, "rare spending is not lost")
let typical = FinamiAssistant.forecast(daily, now: now, calendar: cal)
check(typical?.basis == .days && typical?.actual == 170_000 && typical?.total == 290_000, "seventeen days spent and twelve ordinary days left")
let average = FinamiAssistant.forecast(Array(daily.prefix(17)), now: now, calendar: cal)
check(average?.basis == .month && average?.total == 283_333, "average of the month without history")
// Operations with a later date are planned, not spent. In a usual category they are not added to the ordinary days.
let small = FinamiAssistant.forecast(daily + [spend(50_000, day(2026, 11, 25))], now: now, calendar: cal)
check(small?.actual == 170_000 && small?.planned == 50_000 && small?.total == 290_000, "a future operation is not counted twice")
let large = FinamiAssistant.forecast(daily + [spend(500_000, day(2026, 11, 25))], now: now, calendar: cal)
check(large?.total == 670_000, "the forecast is never lower than what is already recorded")
check(FinamiAssistant.forecast(daily + [spend(5_000, day(2026, 11, 18, hour: 20))], now: now, calendar: cal)?.actual == 175_000, "the whole of today is actual")
check(FinamiAssistant.forecast(daily + [spend(5_000, day(2026, 12, 1, hour: 0))], now: now, calendar: cal) == typical, "the next month does not count")

// Advice: every item has its basis, and small changes are not reported.
func advice(_ operations: [Operation], budget: Int64 = 0) -> [FinamiInsight] { FinamiAssistant.insights(operations, budget: budget, now: now, calendar: cal, money: { String($0) }) }
check(advice([]).isEmpty, "nothing to say without data")
let grown = advice([spend(100_000, day(2026, 10, 5)), spend(160_000, day(2026, 11, 5))])
check(grown.map(\.id) == ["growth-Food"] && grown[0].title.contains("60000") && grown[0].basis.contains("18"), "growth over the same days")
check(advice([spend(100_000, day(2026, 10, 25)), spend(160_000, day(2026, 11, 5))]).isEmpty, "later days of the previous month do not count")
check(advice([spend(100_000, day(2026, 10, 5)), spend(125_000, day(2026, 11, 5))]).isEmpty, "a small change is not reported")
let usual = (1...8).map { spend(20_000, cal.date(byAdding: .day, value: -20 - $0, to: now)!, "Gifts") }
check(advice(usual + [spend(60_000, day(2026, 11, 15), "Gifts", "big")]).contains { $0.id == "unusual-big" }, "three times the usual price")
check(!advice(usual + [spend(59_999, day(2026, 11, 15), "Gifts", "big")]).contains { $0.id == "unusual-big" }, "just below three times")
check(!advice(Array(usual.prefix(7)) + [spend(90_000, day(2026, 11, 15), "Gifts", "big")]).contains { $0.id == "unusual-big" }, "too few earlier purchases")
let overspent = advice([spend(120_000, now)], budget: 100_000)
check(overspent.first?.id == "day" && overspent.first?.tone == .warning && !overspent.contains { $0.id == "forecast" }, "exceeded budget is said once")
check(advice(daily, budget: 200_000).contains { $0.id == "forecast" && $0.detail.contains("290000") }, "forecast above the budget")
let relaxed = advice(daily, budget: 900_000)
check(!relaxed.contains { $0.id == "forecast" } && relaxed.first?.id == "day" && relaxed.first?.tone == .good, "enough budget gives no forecast warning")
// 170 000 in 18 days of November against 100 000 in 18 days of October. Other advice does not depend on the budget.
check(relaxed.contains { $0.id == "growth-Food" && $0.tone == .neutral && $0.title.contains("70000") }, "growth is still reported when the budget is enough")
check(relaxed.allSatisfy { !$0.basis.isEmpty }, "every advice names its basis")
let booked = advice([spend(50_000, day(2026, 11, 5)), spend(80_000, day(2026, 11, 25))], budget: 100_000)
check(booked.first?.title == "Заплановані витрати перевищать бюджет" && booked.first?.detail.contains("30000") == true && !booked.contains { $0.id == "forecast" }, "planned operations above the budget are named as planned")

// Monthly reminders on days 29...31 also work in shorter months.
func months(_ date: Date, _ recurrence: ReminderRepeat, _ today: Date = day(2026, 12, 1)) -> [String] {
    ReminderScheduler.shortMonths(PersonalReminder(title: "Test", date: date, recurrence: recurrence), now: today, calendar: cal).map { extra in
        (extra.repeats ? "every" : String(extra.date.year!)) + "-\(extra.date.month!)-\(extra.date.day!) \(extra.date.hour!)" + extra.suffix
    }
}
check(months(day(2026, 10, 31, hour: 9), .monthly) == ["every-4-30 9.month4", "every-6-30 9.month6", "every-9-30 9.month9", "every-11-30 9.month11", "2027-2-28 9.february0", "2028-2-29 9.february1", "2029-2-28 9.february2"], "31st, with the real last day of February")
check(months(day(2026, 10, 30), .monthly) == ["2027-2-28 12.february0", "2028-2-29 12.february1", "2029-2-28 12.february2"], "30th")
check(months(day(2026, 10, 29), .monthly) == ["2027-2-28 12.february0", "2029-2-28 12.february1", "2030-2-28 12.february2"], "29th has one reminder in a leap year too")
check(months(day(2028, 2, 29), .yearly) == ["2027-2-28 12.february0", "2029-2-28 12.february1", "2030-2-28 12.february2"], "yearly reminder on 29 February")
check(months(day(2026, 10, 30), .monthly, day(2027, 3, 1)).first == "2028-2-29 12.february0", "past dates are replaced by later ones")
check(months(day(2027, 1, 28), .monthly).isEmpty && months(day(2027, 1, 31), .yearly).isEmpty && months(day(2027, 1, 31), .daily).isEmpty, "no extra reminders elsewhere")
SWIFT
swiftc "$tmp/Models.swift" Finora/FinamiIntelligenceCore.swift Finora/BankCore.swift Finora/FinamiScanCore.swift Finora/MoneyCore.swift Finora/FinamiRecurrence.swift Finora/FinamiAssistantCore.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
