import Foundation

// Planning is a read-only simulation, separate from the actual ledger.
struct FinamiPlanningEntry: Equatable {
    let date: Date
    let amount: Int64 // signed UAH minor units
}
struct FinamiPlanningDay: Equatable, Identifiable {
    let date: Date
    let balance: Int64
    let beforeIncome: Int64
    var id: Date { date }
}
struct FinamiPlanningResult: Equatable {
    let days: [FinamiPlanningDay]
    let closing: Int64
    let safeDaily: Int64
    let freeBeforeIncome: Int64
    let firstReserveShortfall: Date?
}
func finamiPlanning(start: Date, horizon: Int, opening: Int64, reserve: Int64, daily: Int64, entries: [FinamiPlanningEntry], calendar: Calendar = .current) -> FinamiPlanningResult? {
    guard (1...366).contains(horizon) else { return nil }
    return finamiPlanning(start: start, opening: opening, reserve: reserve, spending: Array(repeating: daily, count: horizon), entries: entries, calendar: calendar)
}
/// spending: ordinary spending of every day, so its count is the horizon.
func finamiPlanning(start: Date, opening: Int64, reserve: Int64, spending: [Int64], entries: [FinamiPlanningEntry], calendar: Calendar = .current) -> FinamiPlanningResult? {
    let horizon = spending.count
    guard (1...366).contains(horizon), reserve >= 0, spending.allSatisfy({ $0 >= 0 }), entries.count <= 100_000 else { return nil }
    let day = calendar.startOfDay(for: start)
    guard let end = calendar.date(byAdding: .day, value: horizon, to: day) else { return nil }
    var incoming: [Date: Decimal] = [:], outgoing: [Date: Decimal] = [:]
    for entry in entries where entry.date >= day && entry.date < end {
        let key = calendar.startOfDay(for: entry.date)
        if entry.amount >= 0 { incoming[key, default: 0] += Decimal(entry.amount) }
        else { outgoing[key, default: 0] += Decimal(entry.amount) }
    }
    func exact(_ n: Decimal) -> Int64? {
        guard n >= Decimal(Int64.min), n <= Decimal(Int64.max) else { return nil }
        return NSDecimalNumber(decimal: n).int64Value
    }
    var balance = Decimal(opening), noDaily = balance, noIncome = balance, safe = Decimal(Int64.max), firstShortfall: Date?
    var result: [FinamiPlanningDay] = []
    for i in 0..<horizon {
        guard let date = calendar.date(byAdding: .day, value: i, to: day) else { return nil }
        let debit = outgoing[date, default: 0], credit = incoming[date, default: 0]
        noDaily += debit; noIncome += debit
        // Conservative: debit before income on the same date. No assumed intraday credit.
        let limit = (noDaily - Decimal(reserve)) / Decimal(i + 1)
        safe = min(safe, limit)
        balance += debit - Decimal(spending[i])
        guard let pre = exact(balance) else { return nil }
        if balance < Decimal(reserve) && firstShortfall == nil { firstShortfall = date }
        balance += credit; noDaily += credit
        guard let closing = exact(balance) else { return nil }
        result.append(.init(date: date, balance: closing, beforeIncome: pre))
    }
    var floored = Decimal(), dailyLimit = max(0, safe)
    NSDecimalRound(&floored, &dailyLimit, 0, .down)
    guard let close = exact(balance), let capacity = exact(floored), let free = exact(noIncome - Decimal(reserve)) else { return nil }
    return .init(days: result, closing: close, safeDaily: capacity, freeBeforeIncome: free, firstReserveShortfall: firstShortfall)
}
/// One dated payment of a confirmed schedule. Detected but unconfirmed payments are never part of these totals.
struct FinamiCommitment: Equatable {
    let date: Date
    let amount: Int64
    let currency: String
    let group: String
}
struct FinamiCommitmentMonth: Equatable, Identifiable {
    let start: Date
    // Currencies are never added together.
    let totals: [String: Int64]
    let groups: [String: [String: Int64]]
    let count: Int
    var id: Date { start }
}
struct FinamiCommitmentPlan: Equatable {
    let overdue: [String: Int64]
    let overdueCount: Int
    // The current month starts today; all others are complete.
    let months: [FinamiCommitmentMonth]
    let totals: [String: Int64]
}
/// nil when the input is invalid or a sum would overflow: an incomplete total must not look like a real one.
func finamiCommitmentPlan(_ items: [FinamiCommitment], now: Date, months: Int, calendar: Calendar = .current) -> FinamiCommitmentPlan? {
    let today = calendar.startOfDay(for: now)
    guard (1...24).contains(months), items.count <= 100_000, let first = calendar.dateInterval(of: .month, for: now)?.start else { return nil }
    let starts = (0..<months).compactMap { calendar.date(byAdding: .month, value: $0, to: first) }
    guard starts.count == months, let end = calendar.date(byAdding: .month, value: months, to: first) else { return nil }
    var overdue: [String: Int64] = [:], totals: [String: Int64] = [:], overdueCount = 0
    var monthTotals = Array(repeating: [String: Int64](), count: months)
    var monthGroups = Array(repeating: [String: [String: Int64]](), count: months)
    var counts = Array(repeating: 0, count: months)
    func add(_ amount: Int64, _ currency: String, to sums: inout [String: Int64]) -> Bool {
        let (sum, overflow) = (sums[currency] ?? 0).addingReportingOverflow(amount)
        sums[currency] = sum
        return !overflow
    }
    for item in items {
        guard item.amount > 0, item.date.timeIntervalSinceReferenceDate.isFinite else { return nil }
        if item.date < today {
            guard add(item.amount, item.currency, to: &overdue) else { return nil }
            overdueCount += 1
            continue
        }
        guard item.date < end, let index = starts.lastIndex(where: { $0 <= item.date }) else { continue }
        var group = monthGroups[index][item.group] ?? [:]
        guard add(item.amount, item.currency, to: &totals), add(item.amount, item.currency, to: &monthTotals[index]),
              add(item.amount, item.currency, to: &group) else { return nil }
        monthGroups[index][item.group] = group
        counts[index] += 1
    }
    let rows = (0..<months).map { FinamiCommitmentMonth(start: starts[$0], totals: monthTotals[$0], groups: monthGroups[$0], count: counts[$0]) }
    return .init(overdue: overdue, overdueCount: overdueCount, months: rows, totals: totals)
}
// Envelope budgets allocate limits, not balances or additional expenses.
struct FinamiEnvelopeStatus: Equatable {
    let limit: Int64
    let spent: Int64
    var remaining: Int64 { limit - spent }
}
func finamiEnvelope(limit: Int64, spent: Int64) -> FinamiEnvelopeStatus? {
    guard limit > 0, limit <= 1_000_000_000_000, spent >= -1_000_000_000_000, spent <= 1_000_000_000_000 else { return nil }
    return .init(limit: limit, spent: spent)
}
