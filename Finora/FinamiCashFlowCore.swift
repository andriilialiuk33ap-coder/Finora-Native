import Foundation

// Cash Flow is a read-only simulation of own money. It never changes the ledger or a schedule, never treats credit as
// money, and uses the same balance calculation (finamiPlanning) for every line.

/// One dated change of own money in hryvnia, already signed.
struct FinamiCashEvent: Identifiable, Equatable {
    enum Kind: Equatable { case payment, overdue, recorded, income, extra, trial }
    let id: String
    let kind: Kind
    let title: String
    let date: Date
    let amount: Int64
    // The operation of a recorded event.
    var operation: String? = nil
    // A scheduled payment that the journal confirms. The usual forecast counts them as one payment, the cautious one as
    // two. Nothing is linked or removed.
    var cautiousOnly = false
}

/// A day on which something happens. Ordinary spending since the previous step is part of it, so every balance adds up.
struct FinamiCashStep: Identifiable, Equatable {
    let date: Date
    let spending: Int64
    let events: [FinamiCashEvent]
    // After payments and spending, before income of the same day.
    let beforeIncome: Int64
    let balance: Int64
    var id: Date { date }
}
struct FinamiCashLine: Equatable {
    let result: FinamiPlanningResult
    let steps: [FinamiCashStep]
    /// The first of the hardest days. Income of the same day does not help: a payment may be taken first.
    var lowest: FinamiPlanningDay? { result.days.min { $0.beforeIncome < $1.beforeIncome } }
}
struct FinamiCashFlow: Equatable {
    let usual: FinamiCashLine
    // Never above the usual line on any day.
    let cautious: FinamiCashLine
    var isRange: Bool { usual.result.days != cautious.result.days }
}

private func finamiCashLine(start: Date, opening: Int64, reserve: Int64, spending: [Int64], events: [FinamiCashEvent], calendar: Calendar) -> FinamiCashLine? {
    let today = calendar.startOfDay(for: start)
    guard let end = calendar.date(byAdding: .day, value: spending.count, to: today) else { return nil }
    let inside = events.filter { $0.date >= today && $0.date < end && $0.amount != 0 }
    let entries = inside.map { FinamiPlanningEntry(date: $0.date, amount: $0.amount) }
    guard let result = finamiPlanning(start: today, opening: opening, reserve: reserve, spending: spending, entries: entries, calendar: calendar) else { return nil }
    let groups = Dictionary(grouping: inside, by: { calendar.startOfDay(for: $0.date) })
    var steps: [FinamiCashStep] = [], waiting: Int64 = 0
    for (index, day) in result.days.enumerated() {
        let (sum, overflow) = waiting.addingReportingOverflow(spending[index])
        guard !overflow else { return nil }
        waiting = sum
        // Payments first, in the same order as in the calculation.
        let events = (groups[day.date] ?? []).sorted { $0.amount == $1.amount ? $0.id < $1.id : $0.amount < $1.amount }
        guard !events.isEmpty || index == result.days.count - 1 else { continue }
        steps.append(.init(date: day.date, spending: waiting, events: events, beforeIncome: day.beforeIncome, balance: day.balance))
        waiting = 0
    }
    return .init(result: result, steps: steps)
}
/// usual and cautious: ordinary spending of every day. nil for invalid input or an overflow: there is no partial forecast.
func finamiCashFlow(start: Date, opening: Int64, reserve: Int64, usual: [Int64], cautious: [Int64], events: [FinamiCashEvent], calendar: Calendar = .current) -> FinamiCashFlow? {
    guard usual.count == cautious.count, zip(usual, cautious).allSatisfy({ $0 <= $1 }),
          events.allSatisfy({ FinamiRecurrence.valid($0.date) && (!$0.cautiousOnly || $0.amount <= 0) }),
          let first = finamiCashLine(start: start, opening: opening, reserve: reserve, spending: usual, events: events.filter { !$0.cautiousOnly }, calendar: calendar),
          let second = finamiCashLine(start: start, opening: opening, reserve: reserve, spending: cautious, events: events, calendar: calendar) else { return nil }
    return .init(usual: first, cautious: second)
}

// MARK: Ordinary spending

/// What was already spent today is not expected again.
func finamiCashSpending(start: Date, horizon: Int, workday: Int64, weekend: Int64, spentToday: Int64, calendar: Calendar = .current) -> [Int64]? {
    guard (1...366).contains(horizon), workday >= 0, weekend >= 0 else { return nil }
    let today = calendar.startOfDay(for: start)
    var result: [Int64] = []
    for index in 0..<horizon {
        guard let date = calendar.date(byAdding: .day, value: index, to: today) else { return nil }
        let value = calendar.isDateInWeekend(date) ? weekend : workday
        result.append(index == 0 ? max(0, value - min(value, max(0, spentToday))) : value)
    }
    return result
}
struct FinamiCashExpense: Equatable {
    let date: Date
    let category: String
    let amount: Int64
    var operation: String? = nil
}
/// A recorded future expense can replace ordinary spending only in its own category and calendar month, and only up to
/// what that category usually takes. Within a month every day becomes smaller in the same proportion.
func finamiCashWithoutOverlap(_ spending: [Int64], start: Date, expenses: [FinamiCashExpense], shares: [String: Double], calendar: Calendar = .current) -> [Int64]? {
    guard !expenses.isEmpty, !shares.isEmpty else { return spending }
    let today = calendar.startOfDay(for: start)
    var months: [Date: [Int]] = [:]
    for index in spending.indices {
        guard spending[index] >= 0, let date = calendar.date(byAdding: .day, value: index, to: today), let month = calendar.dateInterval(of: .month, for: date)?.start else { return nil }
        months[month, default: []].append(index)
    }
    guard let end = calendar.date(byAdding: .day, value: spending.count, to: today) else { return nil }
    var planned: [Date: [String: Int64]] = [:]
    for expense in expenses where expense.date >= today && expense.date < end {
        guard let month = calendar.dateInterval(of: .month, for: expense.date)?.start else { return nil }
        planned[month, default: [:]][expense.category, default: 0] += expense.amount
    }
    var result = spending
    for (month, categories) in planned {
        guard let indices = months[month] else { continue }
        var total: Int64 = 0
        for index in indices {
            let (sum, overflow) = total.addingReportingOverflow(spending[index])
            guard !overflow else { return nil }
            total = sum
        }
        guard total > 0, total <= FinamiCashFlowLimits.spending else { if total == 0 { continue }; return nil }
        var overlap: Int64 = 0
        for (category, amount) in categories {
            let usual = Int64(Double(total) * min(1, max(0, shares[category] ?? 0)))
            overlap += min(max(0, amount), usual)
        }
        let kept = total - min(total, overlap)
        // Exact: the parts of a month always add up to what is kept.
        var passed: Int64 = 0, given: Int64 = 0
        for index in indices.sorted() {
            passed += spending[index]
            let part = total.dividingFullWidth(kept.multipliedFullWidth(by: passed)).quotient
            result[index] = part - given
            given = part
        }
    }
    return result
}
enum FinamiCashFlowLimits {
    // Far above any real month, and safe for the sums above.
    static let spending: Int64 = 1_000_000_000_000_000
}

// MARK: The same payment or income written twice

struct FinamiCashRecord: Equatable {
    /// "either" and "unknown" are different things. A scheduled payment can accept both types, while an operation of an
    /// unknown type confirms nothing. One nil used to mean both, so an unclassified debit could confirm a loan payment.
    enum Purpose: Equatable { case purchase, repayment, either, unknown }
    let id: String
    let date: Date
    let amount: Int64
    let currency: String
    // The normalized shop or purpose, or an empty string when it says nothing.
    var name = ""
    var contract = FinamiContractIdentity.empty
    var purpose = Purpose.unknown
    /// The amount of the shop in its own currency, when a card of another currency was charged. nil: the bank did not say.
    var foreign: FinamiForeignAmount? = nil
}
/// The answer «this is another income» is about one expected income and one operation.
func finamiCashPairKey(_ item: String, _ record: String) -> String { item + "|" + record }
/// confirmed: something besides the amount and date proves that it is the same payment. similar: nothing does, so it is
/// only a hint. An independent operation often has the same amount as a payment.
struct FinamiCashMatches: Equatable {
    var confirmed = Set<String>()
    var similar = Set<String>()
}
private enum FinamiCashEvidence: Int {
    case confirmed, similar
    /// nil: they are certainly different payments.
    static func of(_ item: FinamiCashRecord, _ record: FinamiCashRecord) -> Self? {
        let contract = item.contract.relation(to: record.contract)
        if contract == .different { return nil }
        // A repayment is proved only by its bank and contract, and a purchase only by its name. Everything else is a hint.
        switch (item.purpose, record.purpose) {
        case (.repayment, .repayment), (.either, .repayment): return contract == .same ? .confirmed : .similar
        case (.purchase, .purchase), (.either, .purchase): return sameName(item.name, record.name) ? .confirmed : .similar
        default: return .similar
        }
    }
    // These words do not belong to a name: "netflix com" is "netflix". "bolt food" is not "bolt", so one name inside
    // another proves nothing.
    private static let technical: Set<String> = ["com", "net", "www", "inc", "llc", "ltd", "тов", "фоп"]
    private static func words(_ name: String) -> [Substring] { name.split(separator: " ").filter { !technical.contains(String($0)) } }
    private static func sameName(_ a: String, _ b: String) -> Bool {
        let first = words(a)
        return first.reduce(0) { $0 + $1.count } >= 3 && first == words(b)
    }
}
/// Better evidence is paired first, then the nearest date. Every record covers one item only. The caller decides what a
/// hint means, and must choose the safer side.
func finamiCashMatches(_ items: [FinamiCashRecord], in records: [FinamiCashRecord], days: Int, percent: Int64 = 0, calendar: Calendar = .current) -> FinamiCashMatches {
    var result = FinamiCashMatches()
    for pair in finamiCashPairs(items, in: records, days: days, percent: percent, calendar: calendar) ?? [] {
        if pair.confirmed { result.confirmed.insert(pair.item) } else { result.similar.insert(pair.item) }
    }
    return result
}
struct FinamiCashPair: Equatable {
    let item: String
    let record: String
    let confirmed: Bool
}
/// The same with the record of every item. nil only when it was cancelled.
func finamiCashPairs(_ items: [FinamiCashRecord], in records: [FinamiCashRecord], days: Int, percent: Int64 = 0, except: Set<String> = [], calendar: Calendar = .current,
                     isCancelled: () -> Bool = { false }) -> [FinamiCashPair]? {
    struct Stopped: Error {}
    var steps = 0
    // Asking can take longer than one comparison.
    func step() throws {
        steps += 1
        if steps % 512 == 0 && isCancelled() { throw Stopped() }
    }
    // Sorted by date inside every currency and, when it must be exact, amount. Only a few close records are ever compared.
    struct Key: Hashable { let currency: String; let amount: Int64 }
    func key(_ record: FinamiCashRecord) -> Key { Key(currency: record.currency, amount: percent == 0 ? record.amount : 0) }
    var index: [Key: [Int]] = [:]
    do {
        let order = try records.indices.sorted { first, second in
            try step()
            return records[first].date == records[second].date ? first < second : records[first].date < records[second].date
        }
        for number in order {
            index[key(records[number]), default: []].append(number)
            if percent == 0, let foreign = records[number].foreign { index[Key(currency: foreign.currency, amount: foreign.amount), default: []].append(number) }
        }
    } catch { return nil }
    // Only narrows the search, so it is wider than needed: a day with a clock change has 25 hours. Calendar days decide below.
    let window = Double(days + 2) * 86_400
    var pairs: [(evidence: Int, distance: Int, item: Int, record: Int)] = []
    for (number, item) in items.enumerated() where item.amount > 0 {
        if isCancelled() { return nil }
        guard let candidates = index[key(item)] else { continue }
        let first = item.date.addingTimeInterval(-window), last = item.date.addingTimeInterval(window)
        var low = 0, high = candidates.count
        while low < high {
            let middle = (low + high) / 2
            if records[candidates[middle]].date < first { low = middle + 1 } else { high = middle }
        }
        let day = calendar.startOfDay(for: item.date)
        for other in candidates[low...] {
            do { try step() } catch { return nil }
            let record = records[other]
            guard record.date <= last else { break }
            guard except.isEmpty || !except.contains(finamiCashPairKey(item.id, record.id)),
                  percent == 0 || abs(Double(record.amount) - Double(item.amount)) * 100 <= Double(item.amount) * Double(percent),
                  let evidence = FinamiCashEvidence.of(item, record),
                  let distance = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: record.date)).day,
                  abs(distance) <= days else { continue }
            pairs.append((evidence.rawValue, abs(distance), number, other))
        }
    }
    do {
        try pairs.sort { first, second in
            try step()
            return (first.evidence, first.distance, first.item, first.record) < (second.evidence, second.distance, second.item, second.record)
        }
    } catch { return nil }
    if isCancelled() { return nil }
    var usedItems = Set<Int>(), usedRecords = Set<Int>(), result: [FinamiCashPair] = []
    for pair in pairs where !usedItems.contains(pair.item) && !usedRecords.contains(pair.record) {
        usedItems.insert(pair.item)
        usedRecords.insert(pair.record)
        result.append(.init(item: items[pair.item].id, record: records[pair.record].id, confirmed: pair.evidence == FinamiCashEvidence.confirmed.rawValue))
    }
    return result
}

// MARK: Income

/// The single income of older builds becomes the first entry of the list.
func finamiExpectedIncomes(saved: [FinamiExpectedIncome]?, amount: Int64, date: Date?) -> [FinamiExpectedIncome] {
    if let saved { return saved }
    guard amount > 0, let date else { return [] }
    return [FinamiExpectedIncome(id: "legacy", name: "Очікуваний дохід", amount: amount, date: date)]
}
enum FinamiIncomeChange: Equatable { case saved([FinamiExpectedIncome]), stale, full }
/// original: the income as it was when its editor was opened, or nil for a new one. value: nil deletes it.
/// A newer version is never overwritten, and a deleted income never comes back.
func finamiChangedIncomes(_ list: [FinamiExpectedIncome], id: String, original: FinamiExpectedIncome?, value: FinamiExpectedIncome?) -> FinamiIncomeChange {
    let index = list.firstIndex { $0.id == id }
    guard index.map({ list[$0] }) == original else { return .stale }
    var result = list
    if let index {
        if let value { result[index] = value } else { result.remove(at: index) }
    } else if let value {
        guard list.count < 100 else { return .full }
        result.append(value)
    }
    return .saved(result)
}
/// From tomorrow only: today's income is either in the journal already or has not arrived. nil: it cannot be calculated.
func finamiIncomeDates(_ income: FinamiExpectedIncome, from tomorrow: Date, until end: Date, calendar: Calendar = .current) -> [Date]? {
    guard FinamiRecurrence.valid(income.date), FinamiRecurrence.valid(tomorrow), FinamiRecurrence.valid(end) else { return nil }
    guard income.amount > 0, end > tomorrow else { return [] }
    if !income.monthly { return income.date >= tomorrow && income.date < end ? [income.date] : [] }
    return finamiPlannedOccurrences(id: income.id, start: income.date, amount: income.amount, remaining: nil, component: .month, step: 1,
                                    interval: DateInterval(start: tomorrow, end: end), calendar: calendar)?.map(\.date)
}

// MARK: Recorded future operations

/// What every operation with a later date does to own money, by the ledger's own rules: transfers between included
/// accounts change nothing, and spending from a card without own money only increases its debt.
/// balances: the net balance of every included account at the cutoff. own: the value of its own part in hryvnia, or nil when
/// it is not known. An unknown value is never replaced with zero: the result names its day, and only a known loss is kept.
/// After a cancellation the result is not complete, so the caller has to check it too.
func finamiRecordedEvents(accounts: [Account], balances: [String: Int64], operations: [Operation], after cutoff: Date, calendar: Calendar = .current,
                          isCancelled: () -> Bool = { false }, title: (Operation) -> String, own: (Int64, Account) -> Int64?) -> (events: [FinamiCashEvent], unknown: [Date]) {
    var moves: [(day: Date, operation: Operation)] = []
    for operation in operations {
        let dates = [operation.date] + (operation.groupedBankParts ?? []).map(\.date)
        for day in Set(dates.filter { $0 > cutoff }.map { calendar.startOfDay(for: $0) }) { moves.append((day, operation)) }
    }
    // Payments of a day before its income, the same as in the forecast itself.
    moves.sort {
        if $0.day != $1.day { return $0.day < $1.day }
        if $0.operation.kind.incoming != $1.operation.kind.incoming { return !$0.operation.kind.incoming }
        return $0.operation.date == $1.operation.date ? $0.operation.id < $1.operation.id : $0.operation.date < $1.operation.date
    }
    var net = balances
    var result: [FinamiCashEvent] = [], unknown: [Date] = []
    for (number, move) in moves.enumerated() {
        if number % 64 == 0, isCancelled() { break }
        guard let next = calendar.date(byAdding: .day, value: 1, to: move.day) else { continue }
        // Exactly this day, by the same rule as every balance of the ledger.
        let start = max(cutoff, move.day.addingTimeInterval(-0.001)), end = next.addingTimeInterval(-0.001)
        var change: Int64 = 0, known = true
        for account in accounts where account.id == move.operation.account || (move.operation.kind == .transfer && account.id == move.operation.destination) {
            let before = net[account.id] ?? 0
            let after = before + FinamiLedgerIndex.movement(move.operation, account: account.id, after: start, until: end)
            net[account.id] = after
            if let old = own(max(0, before), account), let new = own(max(0, after), account) { change += new - old } else { known = false }
        }
        if !known {
            unknown.append(move.day)
            change = min(change, 0)
        }
        guard change != 0 else { continue }
        result.append(.init(id: "recorded-" + move.operation.id + "-" + String(move.day.timeIntervalSinceReferenceDate),
                            kind: .recorded, title: title(move.operation), date: max(move.day, cutoff), amount: change, operation: move.operation.id))
    }
    return (result, unknown)
}
