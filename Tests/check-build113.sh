#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; sed -n '/^struct FinamiExpectedIncome:/,/^}/p' Finora/Domain/FinancialRecords.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every payment, account and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }
let today = day(2026, 12, 1, hour: 0)
func event(_ id: String, _ date: Date, _ amount: Int64, cautious: Bool = false) -> FinamiCashEvent { .init(id: id, kind: amount < 0 ? .payment : .income, title: id, date: date, amount: amount, cautiousOnly: cautious) }
func flow(_ opening: Int64, _ usual: [Int64], _ cautious: [Int64]? = nil, _ events: [FinamiCashEvent] = [], reserve: Int64 = 0) -> FinamiCashFlow? {
    finamiCashFlow(start: today, opening: opening, reserve: reserve, usual: usual, cautious: cautious ?? usual, events: events, calendar: cal)
}

// The example shown to the owner: 12 000, 400 a day from 2 December, 5 000, 3 800 and an income of 20 000.
let spending = finamiCashSpending(start: today, horizon: 14, workday: 40_000, weekend: 40_000, spentToday: 40_000, calendar: cal)!
check(spending.count == 14 && spending[0] == 0 && spending.dropFirst().allSatisfy { $0 == 40_000 }, "today's spending is not expected again")
let example = flow(1_200_000, spending, nil, [event("loan", day(2026, 12, 5), -500_000), event("utilities", day(2026, 12, 10), -380_000), event("salary", day(2026, 12, 12), 2_000_000)])!
check(example.usual.steps.map { cal.component(.day, from: $0.date) } == [5, 10, 12, 14], "a step for every event and the last day")
check(example.usual.steps.map(\.balance) == [540_000, -40_000, 1_880_000, 1_800_000], "balances of the example")
check(example.usual.lowest?.beforeIncome == -120_000 && example.usual.lowest?.date == day(2026, 12, 12, hour: 0), "the hardest moment is before the income of that day")
check(example.usual.steps[2].beforeIncome == -120_000 && !example.isRange, "income does not hide the shortage, and equal lines are not a range")

// Every step explains its balance completely.
func explained(_ line: FinamiCashLine, _ opening: Int64) -> Bool {
    var balance = opening
    for step in line.steps {
        let debits = step.events.filter { $0.amount < 0 }.reduce(Int64(0)) { $0 + $1.amount }
        let credits = step.events.filter { $0.amount > 0 }.reduce(Int64(0)) { $0 + $1.amount }
        guard balance - step.spending + debits == step.beforeIncome, step.beforeIncome + credits == step.balance else { return false }
        balance = step.balance
    }
    return balance == line.result.closing
}
check(explained(example.usual, 1_200_000), "opening, spending and events add up to every balance")
let mixed = flow(500_000, [0, 100, 200, 300, 400], [50, 150, 200, 900, 400], [event("b", day(2026, 12, 2), -70), event("a", day(2026, 12, 2), -70), event("in", day(2026, 12, 2), 500), event("same", day(2026, 12, 4), -1_000, cautious: true), event("late", day(2026, 12, 6, hour: 0), -5), event("old", day(2026, 11, 30), -5)])!
check(explained(mixed.usual, 500_000) && explained(mixed.cautious, 500_000) && mixed.isRange, "both lines add up")
check(mixed.usual.steps[0].events.map(\.id) == ["a", "b", "in"] && !mixed.usual.steps.contains { $0.events.contains { ["same", "late", "old"].contains($0.id) } }, "payments come first, and only dates inside the period count")
check(mixed.cautious.steps.contains { $0.events.contains { $0.id == "same" } }, "a possible repeat is counted twice only in the cautious line")
check(zip(mixed.usual.result.days, mixed.cautious.result.days).allSatisfy { $0.beforeIncome >= $1.beforeIncome && $0.balance >= $1.balance }, "the cautious line is never higher")
check(flow(100, [5], [4]) == nil && flow(100, [5, 5], [5]) == nil && flow(100, []) == nil && flow(100, [-1]) == nil, "invalid spending gives no forecast")
check(flow(100, [1], nil, [event("x", today, 5, cautious: true)]) == nil && flow(100, [1], nil, [event("x", Date(timeIntervalSinceReferenceDate: .infinity), -5)]) == nil, "invalid events give no forecast")
check(flow(Int64.max, [0], nil, [event("x", today, Int64.max)]) == nil, "an overflow gives no forecast")
check(flow(1_000, [0, 0], nil, [event("x", day(2026, 12, 2), -900)], reserve: 200)?.usual.result.firstReserveShortfall == day(2026, 12, 2, hour: 0), "the reserve is still checked")

// Ordinary spending by kind of day. 1 December 2026 is a Tuesday.
let week = finamiCashSpending(start: today, horizon: 7, workday: 100, weekend: 300, spentToday: 30, calendar: cal)!
check(week == [70, 100, 100, 100, 300, 300, 100], "workdays and weekends")
check(finamiCashSpending(start: today, horizon: 1, workday: 100, weekend: 0, spentToday: 500, calendar: cal) == [0] && finamiCashSpending(start: today, horizon: 1, workday: 100, weekend: 0, spentToday: -500, calendar: cal) == [100], "a refund today does not raise the forecast")
check(finamiCashSpending(start: today, horizon: 0, workday: 1, weekend: 1, spentToday: 0, calendar: cal) == nil && finamiCashSpending(start: today, horizon: 7, workday: -1, weekend: 1, spentToday: 0, calendar: cal) == nil, "invalid input")

// A recorded future expense replaces only the same category in the same month, and the parts add up exactly.
func reduced(_ values: [Int64], _ expenses: [FinamiCashExpense], _ shares: [String: Double]) -> [Int64]? { finamiCashWithoutOverlap(values, start: today, expenses: expenses, shares: shares, calendar: cal) }
let two = Array(repeating: Int64(100), count: 62)
let food = reduced(two, [.init(date: day(2026, 12, 20), category: "Food", amount: 1_000)], ["Food": 0.5, "Fun": 0.5])!
check(food.prefix(31).reduce(0, +) == 3_100 - 1_000 && Array(food.suffix(31)) == Array(two.suffix(31)), "only the month of the expense")
check(reduced(two, [.init(date: day(2026, 12, 20), category: "Food", amount: 9_000)], ["Food": 0.5])!.prefix(31).reduce(0, +) == 1_550, "at most the usual share of the category")
check(reduced(two, [.init(date: day(2026, 12, 20), category: "Rent", amount: 9_000)], ["Food": 1]) == two && reduced(two, [.init(date: day(2026, 12, 20), category: "Food", amount: -50)], ["Food": 1]) == two && reduced(two, [], ["Food": 1]) == two, "another category, a refund or nothing")
let uneven = (0..<62).map { Int64($0 * 37 % 101) }
let part = reduced(uneven, [.init(date: day(2026, 12, 3), category: "A", amount: 777), .init(date: day(2027, 1, 3), category: "B", amount: 333)], ["A": 0.6, "B": 0.4])!
check(part.prefix(31).reduce(0, +) == uneven.prefix(31).reduce(0, +) - 777 && part.suffix(31).reduce(0, +) == uneven.suffix(31).reduce(0, +) - 333 && zip(part, uneven).allSatisfy { $0 >= 0 && $0 <= $1 }, "no kopeck is lost and no day grows")

// The same payment or income written twice. Names, dates, currency and single use.
func record(_ id: String, _ date: Date, _ amount: Int64, _ currency: String = "UAH", name: String = "") -> FinamiCashRecord { .init(id: id, date: date, amount: amount, currency: currency, name: name, purpose: .purchase) }
func matches(_ items: [FinamiCashRecord], _ records: [FinamiCashRecord], days: Int = 3, percent: Int64 = 0) -> Set<String> {
    let found = finamiCashMatches(items, in: records, days: days, percent: percent, calendar: cal)
    return found.confirmed.union(found.similar)
}
func confirmed(_ item: FinamiCashRecord, _ other: FinamiCashRecord) -> Bool { finamiCashMatches([item], in: [other], days: 3, calendar: cal).confirmed == [item.id] }
check(matches([record("a", day(2026, 12, 5), 100)], [record("1", day(2026, 12, 8, hour: 23), 100)]) == ["a"] && matches([record("a", day(2026, 12, 5), 100)], [record("1", day(2026, 12, 9, hour: 0), 100)]).isEmpty, "three calendar days")
check(matches([record("a", day(2026, 12, 5), 100)], [record("1", day(2026, 12, 5), 101)]).isEmpty && matches([record("a", day(2026, 12, 5), 100)], [record("1", day(2026, 12, 5), 100, "USD")]).isEmpty, "exact amount and currency")
check(matches([record("a", day(2026, 12, 5), 100), record("b", day(2026, 12, 7), 100)], [record("1", day(2026, 12, 6, hour: 1), 100)]).count == 1, "one operation covers one payment")
check(matches([record("far", day(2026, 12, 5), 100), record("near", day(2026, 12, 7), 100)], [record("1", day(2026, 12, 7), 100)]) == ["near"], "the nearest date is paired first")
let netflix = record("n", day(2026, 12, 5), 10_000, name: "netflix")
check(!confirmed(netflix, record("1", day(2026, 12, 5), 10_000, name: "coffee")) && !confirmed(netflix, record("1", day(2026, 12, 5), 10_000)) && confirmed(netflix, record("1", day(2026, 12, 5), 10_000, name: "netflix com")), "a subscription also needs its name")
let salary = [record("s", day(2026, 12, 12), 100_000)]
check(matches(salary, [record("1", day(2026, 12, 8), 90_000)], days: 5, percent: 10) == ["s"] && matches(salary, [record("1", day(2026, 12, 8), 89_999)], days: 5, percent: 10).isEmpty, "an income may differ by ten percent")

// Expected income.
let tomorrow = day(2026, 12, 2, hour: 0)
func dates(_ income: FinamiExpectedIncome, _ end: Date) -> [String]? {
    finamiIncomeDates(income, from: tomorrow, until: end, calendar: cal)?.map { let c = cal.dateComponents([.month, .day], from: $0); return "\(c.month!)-\(c.day!)" }
}
check(dates(.init(amount: 1, date: day(2026, 8, 31), monthly: true), day(2027, 4, 1, hour: 0)) == ["12-31", "1-31", "2-28", "3-31"], "a monthly income keeps the 31st")
check(dates(.init(amount: 1, date: day(2026, 12, 1), monthly: false), day(2027, 4, 1)) == [] && dates(.init(amount: 1, date: tomorrow, monthly: false), day(2027, 4, 1)) == ["12-2"], "today is not added")
check(dates(.init(amount: 1, date: day(2026, 12, 1), monthly: true), day(2027, 2, 1, hour: 0)) == ["1-1"], "a monthly income of today starts next month")
check(dates(.init(amount: 0, date: day(2026, 12, 5)), day(2027, 1, 1)) == [] && dates(.init(amount: 1, date: tomorrow), tomorrow) == [] && dates(.init(amount: 1, date: Date(timeIntervalSinceReferenceDate: .infinity)), day(2027, 1, 1)) == nil, "empty and invalid incomes")
let legacy = finamiExpectedIncomes(saved: nil, amount: 500, date: tomorrow)
check(legacy.count == 1 && legacy[0].amount == 500 && legacy[0].date == tomorrow && !legacy[0].monthly, "the income of an older scenario is kept")
check(finamiExpectedIncomes(saved: [], amount: 500, date: tomorrow).isEmpty && finamiExpectedIncomes(saved: nil, amount: 500, date: nil).isEmpty, "a saved list always wins")

// Recorded future operations follow the ledger: they are not available before their own day.
let card = Account(id: "card", name: "Card", opening: 100_000), cash1 = Account(id: "cash1", name: "Cash", opening: 0)
let credit = Account(id: "credit", name: "Credit", opening: 5_000, accountType: "credit", creditLimit: 100_000)
let accounts = [card, cash1, credit], cutoff = tomorrow.addingTimeInterval(-0.001)
let operations = [
    Operation(id: "past", kind: .expense, amount: 10_000, date: day(2026, 11, 20), account: "card"),
    Operation(id: "evening", kind: .expense, amount: 1_000, date: day(2026, 12, 1, hour: 23), account: "card"),
    Operation(id: "salary", kind: .income, amount: 50_000, date: day(2026, 12, 10, hour: 9), account: "card"),
    Operation(id: "rent", kind: .expense, amount: 20_000, date: day(2026, 12, 10, hour: 20), account: "card"),
    Operation(id: "move", kind: .transfer, amount: 30_000, date: day(2026, 12, 11), account: "card", destination: "cash1"),
    Operation(id: "outside", kind: .transfer, amount: 7_000, date: day(2026, 12, 12), account: "card", destination: "excluded"),
    Operation(id: "credit", kind: .expense, amount: 8_000, date: day(2026, 12, 13), account: "credit"),
    Operation(id: "more", kind: .expense, amount: 8_000, date: day(2026, 12, 14), account: "credit"),
    Operation(id: "midnight", kind: .income, amount: 1, date: tomorrow, account: "cash1")
]
let index = FinamiLedgerIndex(operations: operations, accounts: accounts)
let balances = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, index.balanceAt($0, date: cutoff)) })
check(balances == ["card": 89_000, "cash1": 0, "credit": 5_000], "the opening balance has today's operations and no later ones")
let recorded = finamiRecordedEvents(accounts: accounts, balances: balances, operations: operations, after: cutoff, calendar: cal, title: { $0.id }, own: { amount, _ in amount }).events
check(recorded.map(\.title) == ["midnight", "rent", "salary", "outside", "credit"] && recorded.map(\.amount) == [1, -20_000, 50_000, -7_000, -5_000], "own transfers change nothing, and a credit card takes only its own money")
check(recorded.allSatisfy { $0.operation == $0.title && $0.kind == .recorded && $0.date >= tomorrow } && Set(recorded.map(\.id)).count == recorded.count, "every event names its operation")
let end = day(2026, 12, 31)
let own = accounts.reduce(Int64(0)) { $0 + max(0, index.balanceAt($1, date: end)) }
check(balances.values.reduce(0) { $0 + max(0, $1) } + recorded.reduce(0) { $0 + $1.amount } == own, "the events lead exactly to the later balance")
let anchored = { () -> Account in var value = card; value.reconciliationDate = day(2026, 11, 30); value.reconciliationNet = 70_000; return value }()
let anchorIndex = FinamiLedgerIndex(operations: operations, accounts: [anchored])
let anchorStart = anchorIndex.balanceAt(anchored, date: cutoff)
let fromAnchor = finamiRecordedEvents(accounts: [anchored], balances: ["card": anchorStart], operations: operations, after: cutoff, calendar: cal, title: { $0.id }, own: { amount, _ in amount }).events
check(anchorStart == 69_000 && anchorStart + fromAnchor.reduce(0) { $0 + $1.amount } == anchorIndex.balanceAt(anchored, date: end), "a reconciled account starts from its confirmed balance")

// Ordinary spending for longer forecasts.
let now = day(2026, 12, 1)
func spend(_ id: String, _ amount: Int64, _ offset: Int, _ category: String = "Food") -> Operation { Operation(id: id, kind: .expense, amount: amount, date: cal.date(byAdding: .day, value: -offset, to: now)!, category: category, note: "Test", account: "card") }
let history = (1...70).map { spend("d\($0)", 10_000, $0) }
let plain = FinamiAssistant.ordinarySpending(history, excluding: [], now: now, calendar: cal)!
check(plain.workday == 10_000 && plain.weekend == 10_000 && plain.fullWorkday == 10_000 && plain.fullWeekend == 10_000 && plain.shares == ["Food": 1], "steady spending")
let large = FinamiAssistant.ordinarySpending(history + [spend("large", 4_000_000, 4, "Rent")], excluding: [], now: now, calendar: cal)!
check(large.workday == 10_000 && large.fullWorkday == 110_000 && large.fullWeekend == 10_000, "a large purchase is complete only in the cautious average")
check(FinamiAssistant.ordinarySpending(history + [spend("large", 4_000_000, 4, "Rent")], excluding: ["large"], now: now, calendar: cal) == plain, "a scheduled payment is not ordinary spending")
check(FinamiAssistant.ordinarySpending(Array(history.prefix(20)), excluding: [], now: now, calendar: cal) == nil, "a short history gives no guess")
SWIFT
swiftc "$tmp/Models.swift" Finora/FinamiIntelligenceCore.swift Finora/BankCore.swift Finora/FinamiScanCore.swift Finora/MoneyCore.swift Finora/FinamiRecurrence.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
