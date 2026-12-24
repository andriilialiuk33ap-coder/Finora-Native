import Foundation

// All report amounts use the recorded UAH ledger value, never today's FX rate.
/// «Враховано 96% операцій». Rounded down, so it never says 100% while something is left. nil: nothing is left out.
func finamiCountedPercent(count: Int, uncounted: Int) -> Int? {
    guard count > 0, uncounted > 0 else { return nil }
    return max(0, count - uncounted) * 100 / count
}

struct FinamiReportTotals {
    var income: Int64 = 0
    var expense: Int64 = 0
    var refunds: Int64 = 0
    var receipts: Int64 = 0
    var neutralReceipts: Int64 = 0
    var transfersIn: Int64 = 0
    var transfersOut: Int64 = 0
    var creditDraw: Int64 = 0
    var creditTopUp: Int64 = 0
    var creditRepayment: Int64 = 0
    var unclassifiedIn: Int64 = 0
    var unclassifiedOut: Int64 = 0
    var count = 0
    var review = 0
    /// Movements nobody has decided about yet. They are in neither income nor spending, so a report has to name them.
    var uncounted = 0
    var uncountedIn: Int64 = 0
    var uncountedOut: Int64 = 0
    var net: Int64 { income - expense }
    var incoming: Int64 { income + neutralReceipts + refunds + transfersIn + creditDraw + creditTopUp + unclassifiedIn }
    // Gross movements are separate from income/expense. For internal transfers,
    // each account sees only its own leg; the aggregate sees both legs once.
    mutating func add(_ o: Operation, account: String? = nil) {
        if let account, o.account != account && !(o.kind == .transfer && o.destination == account) { return }
        count += 1
        switch o.kind {
        case .income: income += o.amount
        case .receipt:
            receipts += o.amount
            income += o.incomeValue
            neutralReceipts += o.amount - o.incomeValue
        case .refund: refunds += o.amount
        case .transfer:
            if account == nil || account == o.account { transfersOut += o.amount }
            if !o.destination.isEmpty && (account == nil || account == o.destination) { transfersIn += o.amount }
        case .movementIn: transfersIn += o.amount
        case .movementOut: transfersOut += o.amount
        case .creditDraw: creditDraw += o.amount
        case .creditRepaymentIncoming: creditTopUp += o.amount
        case .creditRepayment: creditRepayment += o.amount
        case .unclassifiedCredit: unclassifiedIn += o.amount
        case .unclassifiedDebit: unclassifiedOut += o.amount
        case .expense: break
        }
        expense += o.expenseValue
        if o.requiresReview { review += 1 }
        if o.requiresReview && !o.countsAsIncome {
            // A receipt answered «Не враховувати» only lacks a category: the decision about its sum is made.
            if o.kind == .receipt && o.receiptTreatment == .neutral { return }
            uncounted += 1
            if o.kind == .unclassifiedDebit { uncountedOut += o.amount - o.neutralFee } else { uncountedIn += o.amount }
        }
    }
}
// Stable per-account display choices, independent of the ledger and report math.
enum FinamiAccountReportField: String, CaseIterable, Identifiable {
    case expense, income, refunds, transfersIn, transfersOut, creditDraw, creditTopUp, creditRepayment, unclassifiedIn, unclassifiedOut, net, review, receipts
    var id: String { rawValue }
    var title: String {
        switch self {
        case .expense: return "Чисті витрати"
        case .income: return "Доходи"
        case .refunds: return "Повернення покупок"
        case .receipts: return "Зарахування (усі)"
        case .transfersIn: return "Вхідні перекази / поповнення"
        case .transfersOut: return "Вихідні перекази / зняття"
        case .creditDraw: return "Отримано кредиту"
        case .creditTopUp: return "Поповнення кредитки"
        case .creditRepayment: return "Погашення кредиту"
        case .unclassifiedIn: return "Неуточнені надходження"
        case .unclassifiedOut: return "Неуточнені списання"
        case .net: return "Різниця доходів і витрат"
        case .review: return "Уточнити операції"
        }
    }
    static let compact: [Self] = [.expense, .income]
    static func selected(account: String, preferences: [String: [String]]?) -> [Self] {
        guard let saved = preferences?[account] else { return allCases }
        let keys = Set(saved)
        return allCases.filter { keys.contains($0.rawValue) }
    }
    static func updating(_ preferences: [String: [String]]?, account: String, fields: [Self]) -> [String: [String]] {
        var result = preferences ?? [:]
        let keys = Set(fields.map(\.rawValue))
        result[account] = allCases.map(\.rawValue).filter { keys.contains($0) }
        return result
    }
    var needsIncomeEnabled: Bool { self == .income || self == .net }
    func amount(_ t: FinamiReportTotals) -> Int64? {
        switch self {
        case .expense: return t.expense
        case .income: return t.income
        case .refunds: return t.refunds
        case .receipts: return t.receipts
        case .transfersIn: return t.transfersIn
        case .transfersOut: return t.transfersOut
        case .creditDraw: return t.creditDraw
        case .creditTopUp: return t.creditTopUp
        case .creditRepayment: return t.creditRepayment
        case .unclassifiedIn: return t.unclassifiedIn
        case .unclassifiedOut: return t.unclassifiedOut
        case .net: return t.net
        case .review: return nil
        }
    }
    func isVisible(in totals: FinamiReportTotals, showIncome: Bool) -> Bool {
        if needsIncomeEnabled && !showIncome { return false }
        switch self {
        case .expense, .income, .net: return true
        case .review: return totals.review > 0
        default: return (amount(totals) ?? 0) != 0
        }
    }
}
/// The period kinds of the Reports tab. The stored preference keeps "month" and "year"; nil and unknown values mean a year.
enum FinamiReportPeriodKind: String, CaseIterable {
    case week, month, year, custom
    init(stored: String?) { self = stored.flatMap(Self.init(rawValue:)) ?? .year }
}
struct FinamiReportSnapshot {
    /// Only what has happened: until the end of today, when the report knows the day.
    var totals = FinamiReportTotals()
    /// Operations of the same period with a later date. No other figure of the report contains them.
    var planned = FinamiReportTotals()
    var previous = FinamiReportTotals()
    var categories: [String: Int64] = [:]
    var accounts: [String: FinamiReportTotals] = [:]
    var periods: [Date: FinamiReportTotals] = [:]
    var reviewIDs: [String] = []
    let interval: DateInterval
    let previousInterval: DateInterval
    let hasValidPeriod: Bool
    static func periods(for date: Date, annual: Bool, calendar: Calendar) -> (DateInterval, DateInterval)? {
        guard date.timeIntervalSinceReferenceDate.isFinite else { return nil }
        let unit: Calendar.Component = annual ? .year : .month
        guard let current = calendar.dateInterval(of: unit, for: date), current.duration > 0,
              let prior = calendar.date(byAdding: unit, value: -1, to: current.start),
              let previous = calendar.dateInterval(of: unit, for: prior), previous.duration > 0,
              previous.end <= current.start else { return nil }
        return (current, previous)
    }
    /// 2026-12-09 · Reports A: a week, a month or a year around `date`, or the whole days from `from` to `to`.
    /// The previous period is the one just before, of the same calendar unit or of the same number of days.
    /// nil for an unusable date or a custom period longer than ten years.
    static func periods(_ kind: FinamiReportPeriodKind, date: Date, from: Date, to: Date, calendar: Calendar) -> (DateInterval, DateInterval)? {
        switch kind {
        case .month: return periods(for: date, annual: false, calendar: calendar)
        case .year: return periods(for: date, annual: true, calendar: calendar)
        case .week:
            guard date.timeIntervalSinceReferenceDate.isFinite,
                  let current = calendar.dateInterval(of: .weekOfYear, for: date), current.duration > 0,
                  let prior = calendar.date(byAdding: .day, value: -1, to: current.start),
                  let previous = calendar.dateInterval(of: .weekOfYear, for: prior), previous.duration > 0,
                  previous.end <= current.start else { return nil }
            return (current, previous)
        case .custom:
            guard from.timeIntervalSinceReferenceDate.isFinite, to.timeIntervalSinceReferenceDate.isFinite else { return nil }
            let start = calendar.startOfDay(for: min(from, to))
            guard let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: max(from, to))), end > start,
                  let days = calendar.dateComponents([.day], from: start, to: end).day, days > 0, days <= 3660,
                  let previousStart = calendar.date(byAdding: .day, value: -days, to: start), previousStart < start else { return nil }
            return (DateInterval(start: start, end: end), DateInterval(start: previousStart, end: start))
        }
    }
    init(operations: [Operation], date: Date, annual: Bool, account: String?, now: Date? = nil, calendar: Calendar = .current) {
        if let resolved = Self.periods(for: date, annual: annual, calendar: calendar) {
            self.init(operations: operations, interval: resolved.0, previous: resolved.1, bucket: annual ? .month : .day, account: account, now: now, calendar: calendar)
        } else {
            self.init(invalid: DateInterval(start: Date(timeIntervalSinceReferenceDate: 0), duration: 0))
        }
    }
    private init(invalid empty: DateInterval) {
        interval = empty; previousInterval = empty; hasValidPeriod = false
    }
    /// Any period with the one it is compared to; `bucket` is the step of `periods` (a day, or a month for a year).
    /// now: nil counts every operation of the period, whenever it is.
    init(operations: [Operation], interval: DateInterval, previous: DateInterval, bucket: Calendar.Component, account: String?, now: Date? = nil, calendar: Calendar = .current) {
        let planFrom = now.map { finamiPlannedFrom($0, calendar: calendar) } ?? .distantFuture
        self.interval = interval; previousInterval = previous
        hasValidPeriod = interval.duration > 0 && previous.duration > 0 && previous.end <= interval.start
        guard hasValidPeriod else { return }
        // Half-open intervals prevent midnight at the start of the next period being counted twice.
        for o in operations {
            guard account == nil || o.account == account || (o.kind == .transfer && o.destination == account) else { continue }
            if o.date >= interval.start && o.date < interval.end {
                if o.date >= planFrom { planned.add(o, account: account); continue }
                totals.add(o, account: account)
                if o.requiresReview { reviewIDs.append(o.id) }
                o.eachShare { categories[$0, default: 0] += $1 }
                if account == nil || account == o.account {
                    accounts[o.account, default: FinamiReportTotals()].add(o, account: o.account)
                }
                if o.kind == .transfer && !o.destination.isEmpty && o.destination != o.account && (account == nil || account == o.destination) {
                    accounts[o.destination, default: FinamiReportTotals()].add(o, account: o.destination)
                }
                if let key = calendar.dateInterval(of: bucket, for: o.date)?.start {
                    periods[key, default: FinamiReportTotals()].add(o, account: account)
                }
            } else if o.date >= previousInterval.start && o.date < previousInterval.end { self.previous.add(o, account: account) }
        }
    }
    /// Every step of the chart in order, under the same keys as `periods`. A custom period can start in the middle of a
    /// month, while the sums of a month are kept under its first day. A custom period has at most 3660 days, so no step is cut.
    func chartKeys(_ bucket: Calendar.Component, calendar: Calendar = .current) -> [Date] {
        guard hasValidPeriod, var cursor = calendar.dateInterval(of: bucket, for: interval.start)?.start else { return [] }
        var keys: [Date] = []
        while cursor < interval.end && keys.count < 3700 {
            keys.append(cursor)
            guard let step = calendar.date(byAdding: bucket, value: 1, to: cursor),
                  let next = calendar.dateInterval(of: bucket, for: step)?.start, next > cursor else { break }
            cursor = next
        }
        return keys
    }
    var sortedCategories: [(key: String, value: Int64)] {
        categories.filter { $0.value != 0 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    }
}
/// The rows of a report breakdown in reading order. Spending first, largest first; then the rows where refunds were larger,
/// as negative sums, so the rows add up to the net total. Zero rows are left out. With hidden sums the order may not depend on
/// them: every non-zero row in one list, in `fixed` order and then by name, with no separate place for the negative ones.
func finamiBreakdown<Row>(_ rows: [Row], amount: (Row) -> Int64, name: (Row) -> String, masked: Bool, fixed: [String] = []) -> (spent: [Row], refunded: [Row]) {
    let shown = rows.filter { amount($0) != 0 }
    if masked {
        let rank = Dictionary(fixed.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return (shown.sorted { a, b in
            switch (rank[name(a)], rank[name(b)]) {
            case let (x?, y?): return x < y
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil): return name(a).localizedStandardCompare(name(b)) == .orderedAscending
            }
        }, [])
    }
    let spent = shown.filter { amount($0) > 0 }.sorted { amount($0) == amount($1) ? name($0) < name($1) : amount($0) > amount($1) }
    let refunded = shown.filter { amount($0) < 0 }.sorted { amount($0) == amount($1) ? name($0) < name($1) : amount($0) < amount($1) }
    return (spent, refunded)
}
// Reorder a visible subset without dropping or moving hidden items out of their slots.
func finamiReorderSubset(_ all: [String], orderedSubset: [String]) -> [String] {
    let selected = Set(orderedSubset)
    guard selected.count == orderedSubset.count, selected.isSubset(of: Set(all)), Set(all).count == all.count else { return all }
    var iterator = orderedSubset.makeIterator()
    return all.map { selected.contains($0) ? (iterator.next() ?? $0) : $0 }
}

// Bounded to one snapshot. The owning Store invalidates after every database replacement.
struct FinamiReportCache {
    private struct Key: Equatable {
        let interval: DateInterval
        let previous: DateInterval
        let bucket: Calendar.Component
        let account: String?
        let planFrom: Date?
        let calendar: Calendar
    }
    private var entry: (key: Key, value: FinamiReportSnapshot)?
    mutating func removeAll() { entry = nil }
    mutating func snapshot(operations: [Operation], date: Date, annual: Bool, account: String?, now: Date? = nil, calendar: Calendar = .current) -> FinamiReportSnapshot {
        guard let periods = FinamiReportSnapshot.periods(for: date, annual: annual, calendar: calendar) else {
            return FinamiReportSnapshot(operations: operations, date: date, annual: annual, account: account, now: now, calendar: calendar)
        }
        return snapshot(operations: operations, interval: periods.0, previous: periods.1, bucket: annual ? .month : .day, account: account, now: now, calendar: calendar)
    }
    mutating func snapshot(operations: [Operation], interval: DateInterval, previous: DateInterval, bucket: Calendar.Component, account: String?, now: Date? = nil, calendar: Calendar = .current) -> FinamiReportSnapshot {
        let key = Key(interval: interval, previous: previous, bucket: bucket, account: account, planFrom: now.map { finamiPlannedFrom($0, calendar: calendar) }, calendar: calendar)
        if let entry, entry.key == key { return entry.value }
        let value = FinamiReportSnapshot(operations: operations, interval: interval, previous: previous, bucket: bucket, account: account, now: now, calendar: calendar)
        entry = (key, value)
        return value
    }
}

// Only what has happened is compared: until the end of today. elapsed: the same number of calendar days of the previous
// period too. Full historical periods remain full.
func finamiComparableTotals(operations: [Operation], current: DateInterval, previous: DateInterval, account: String?, now: Date = Date(), elapsed: Bool, calendar: Calendar = .current) -> (current: FinamiReportTotals, previous: FinamiReportTotals) {
    var a = FinamiReportTotals(), b = FinamiReportTotals()
    var currentEnd = current.end, previousEnd = previous.end
    if current.start <= now && now < current.end {
        currentEnd = min(current.end, finamiPlannedFrom(now, calendar: calendar))
        if elapsed {
            let days = calendar.dateComponents([.day], from: current.start, to: currentEnd).day ?? 0
            previousEnd = min(previous.end, calendar.date(byAdding: .day, value: days, to: previous.start) ?? previous.end)
        }
    } else if now < current.start { currentEnd = current.start }
    for o in operations {
        if o.date >= current.start && o.date < currentEnd { a.add(o, account: account) }
        if o.date >= previous.start && o.date < previousEnd { b.add(o, account: account) }
    }
    return (a,b)
}

/// The days both sides of the comparison add up while the period still runs; nil when whole periods are compared.
func finamiComparedDays(current: DateInterval, now: Date, elapsed: Bool, calendar: Calendar = .current) -> Int? {
    guard elapsed, current.start <= now, now < current.end else { return nil }
    let end = min(current.end, finamiPlannedFrom(now, calendar: calendar))
    return max(1, calendar.dateComponents([.day], from: current.start, to: end).day ?? 1)
}
/// The months «Операції» offer: this one first and eleven before it, then the month chosen in Reports when it is another one.
func finamiMonthChoices(today: Date, chosen: Date, calendar: Calendar = .current) -> [Date] {
    guard let first = calendar.dateInterval(of: .month, for: today)?.start else { return [today] }
    var months = (0..<12).compactMap { calendar.date(byAdding: .month, value: -$0, to: first) }
    if let month = calendar.dateInterval(of: .month, for: chosen)?.start, !months.contains(month) { months.append(month) }
    return months
}

/// Extra figures for the report overview, from the same ledger values and account rule as FinamiReportSnapshot.
struct FinamiReportInsights: Equatable {
    /// Expense per category in the previous period; cut to the same number of days while the current one is still running.
    var previousCategories: [String: Int64] = [:]
    /// Expense per category in the current period up to the end of today, so later dates do not count yet.
    var currentCategories: [String: Int64] = [:]
    /// Expense per account in the same days.
    var previousAccounts: [String: Int64] = [:]
    var currentAccounts: [String: Int64] = [:]
    /// Income per category in the current period.
    var incomeSources: [String: Int64] = [:]
    /// Net expense per day passed so far, of what was spent in those days; nil when no day has passed.
    var averagePerDay: Int64? = nil
    /// Days the average is spread over.
    var days = 0
    /// The compared days of both periods.
    var currentRange: DateInterval? = nil
    var previousRange: DateInterval? = nil
    /// ЧМ2: why the period is dearer or cheaper, at most three, and the change of all other categories together.
    var reasons: [FinamiSpendingReason] = []
    var otherChange: Int64 = 0
    init() {}
    init(operations: [Operation], current: DateInterval, previous: DateInterval, account: String?, expense: Int64, now: Date = Date(), elapsed: Bool, calendar: Calendar = .current) {
        guard current.duration > 0, previous.duration > 0 else { return }
        var previousEnd = previous.end
        var currentEnd = current.end
        if current.start <= now && now < current.end {
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
            currentEnd = min(current.end, tomorrow)
            if elapsed {
                let passed = calendar.dateComponents([.day], from: current.start, to: currentEnd).day ?? 0
                previousEnd = min(previous.end, calendar.date(byAdding: .day, value: passed, to: previous.start) ?? previous.end)
            }
        } else if now < current.start { currentEnd = current.start }
        days = max(0, calendar.dateComponents([.day], from: current.start, to: currentEnd).day ?? 0)
        currentRange = DateInterval(start: current.start, end: max(current.start, currentEnd))
        previousRange = DateInterval(start: previous.start, end: max(previous.start, previousEnd))
        // While the period runs, the days are those passed so far, so only what was spent in them is spread over them:
        // a payment already written for a later date does not raise the average.
        var passed = FinamiReportTotals()
        for o in operations {
            guard account == nil || o.account == account || (o.kind == .transfer && o.destination == account) else { continue }
            if currentEnd < current.end && o.date >= current.start && o.date < currentEnd { passed.add(o, account: account) }
            if o.date >= previous.start && o.date < previousEnd && o.expenseValue != 0 {
                o.eachShare { previousCategories[$0, default: 0] += $1 }
                if account == nil || o.account == account { previousAccounts[o.account, default: 0] += o.expenseValue }
            }
            if o.date >= current.start && o.date < currentEnd && o.expenseValue != 0 {
                o.eachShare { currentCategories[$0, default: 0] += $1 }
                if account == nil || o.account == account { currentAccounts[o.account, default: 0] += o.expenseValue }
            }
            if o.date >= current.start && o.date < currentEnd && o.incomeValue != 0 && (account == nil || o.account == account) {
                let name = o.category.trimmingCharacters(in: .whitespacesAndNewlines)
                incomeSources[name.isEmpty ? "Без категорії" : name, default: 0] += o.incomeValue
            }
        }
        averagePerDay = days > 0 ? (currentEnd < current.end ? passed.expense : expense) / Int64(days) : nil
    }
    /// Change of one category against the previous period, as a fraction; nil when there is nothing to compare with.
    func change(_ category: String, current: Int64) -> Double? {
        guard let before = previousCategories[category], before > 0, current >= 0 else { return nil }
        return Double(current - before) / Double(before)
    }
    var sortedIncomeSources: [(key: String, value: Int64)] {
        incomeSources.filter { $0.value != 0 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    }
}
// MARK: Why the period is dearer

struct FinamiSpendingReason: Equatable, Identifiable {
    enum Cause: Equatable {
        /// How many and the day of the largest one.
        case large(Int, Date)
        /// Purchases now and before.
        case often(Int, Int), rarer(Int, Int)
        case subscription(String)
        case fresh, dearer, cheaper, gone, refunds, refundsBefore
    }
    let category: String
    let change: Int64
    let cause: Cause
    var id: String { category }
}
func finamiReasonText(_ cause: FinamiSpendingReason.Cause, day: (Date) -> String) -> String {
    func times(_ count: Int) -> String {
        let last = count % 10, two = count % 100
        return "\(count) " + (last == 1 && two != 11 ? "раз" : (2...4).contains(last) && !(12...14).contains(two) ? "рази" : "разів")
    }
    switch cause {
    case .large(let count, let date): return count == 1 ? "велика покупка, " + day(date) : "\(count) великі покупки, найбільша " + day(date)
    case .often(let now, let before), .rarer(let now, let before): return times(now) + " замість \(before)"
    case .subscription(let name): return "нова підписка «" + name + "»"
    case .fresh: return "раніше витрат не було"
    case .dearer: return "покупки в середньому дорожчі"
    case .cheaper: return "покупки в середньому дешевші"
    case .gone: return "цього разу витрат немає"
    case .refunds: return "більше повернень"
    case .refundsBefore: return "минулого разу було більше повернень"
    }
}
/// Operations of subscriptions whose very first payment is in this period. names: only those that may be shown.
func finamiNewSubscriptions(names: [String: String], records: [(payment: String, operation: String?, date: Date)], since start: Date) -> [String: String] {
    let old = Set(records.filter { $0.date < start }.map(\.payment))
    var result: [String: String] = [:]
    for record in records where !old.contains(record.payment) {
        if let operation = record.operation, let name = names[record.payment] { result[operation] = name }
    }
    return result
}
extension FinamiReportInsights {
    /// The same operations and days as the categories of the comparison. Only reasons in the direction of the whole change are named.
    func explained(_ operations: [Operation], account: String?, newSubscriptions: [String: String]) -> Self {
        struct Side { var buys: [(amount: Int64, date: Date)] = [], refunds: Int64 = 0, subscriptions: [String: Int64] = [:] }
        guard let currentRange, let previousRange else { return self }
        let changes = Set(currentCategories.keys).union(previousCategories.keys).map { (category: $0, change: (currentCategories[$0] ?? 0) - (previousCategories[$0] ?? 0)) }
        let whole = changes.reduce(Int64(0)) { $0 + $1.change }
        guard whole != 0 else { return self }
        let top = changes.filter { whole > 0 ? $0.change > 0 : $0.change < 0 }
            .sorted { $0.change.magnitude == $1.change.magnitude ? $0.category < $1.category : $0.change.magnitude > $1.change.magnitude }.prefix(3)
        let wanted = Set(top.map(\.category))
        var now: [String: Side] = [:], before: [String: Side] = [:]
        for o in operations where account == nil || o.account == account || (o.kind == .transfer && o.destination == account) {
            let isNow = o.date >= currentRange.start && o.date < currentRange.end
            guard isNow || (o.date >= previousRange.start && o.date < previousRange.end) else { continue }
            // One purchase counts once, also when two of its parts are in the same category.
            for share in o.shares where wanted.contains(share.category) {
                var side = (isNow ? now : before)[share.category] ?? Side()
                if share.amount > 0 {
                    side.buys.append((share.amount, o.date))
                    if let name = newSubscriptions[o.id] { side.subscriptions[name, default: 0] += share.amount }
                } else { side.refunds -= share.amount }
                if isNow { now[share.category] = side } else { before[share.category] = side }
            }
        }
        func cause(_ category: String, _ change: Int64) -> FinamiSpendingReason.Cause {
            let a = now[category] ?? Side(), b = before[category] ?? Side(), most = Double(change.magnitude) * 0.6
            let returned = Double(a.refunds - b.refunds)
            if change < 0 {
                if returned >= most { return .refunds }
                if a.buys.isEmpty { return .gone }
                return a.buys.count < b.buys.count ? .rarer(a.buys.count, b.buys.count) : .cheaper
            }
            if let new = a.subscriptions.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), Double(new.value) >= most { return .subscription(new.key) }
            if -returned >= most { return .refundsBefore }
            guard !b.buys.isEmpty else { return .fresh }
            let usual = b.buys.reduce(0.0) { $0 + Double($1.amount) } / Double(b.buys.count)
            var extra = 0.0, count = 0
            let large = a.buys.filter { Double($0.amount) >= usual * 2 }.sorted { $0.amount > $1.amount }
            for buy in large.prefix(3) where extra < Double(change.magnitude) * 0.85 {
                extra += Double(buy.amount) - usual; count += 1
            }
            if extra >= most, let first = large.first { return .large(count, first.date) }
            return a.buys.count > b.buys.count ? .often(a.buys.count, b.buys.count) : .dearer
        }
        var result = self
        result.reasons = top.map { .init(category: $0.category, change: $0.change, cause: cause($0.category, $0.change)) }
        result.otherChange = whole - top.reduce(Int64(0)) { $0 + $1.change }
        return result
    }
}

/// Change of a total as a fraction; nil when the previous value is zero or negative.
func finamiChange(current: Int64, previous: Int64) -> Double? {
    guard previous > 0, current >= 0 else { return nil }
    return Double(current - previous) / Double(previous)
}

struct FinamiComparisonCache {
    private struct Key: Equatable { let current: DateInterval; let previous: DateInterval; let account: String?; let day: Date; let elapsed: Bool; let calendar: Calendar }
    private var entry: (Key, FinamiReportTotals, FinamiReportTotals)?
    mutating func removeAll() { entry = nil }
    mutating func totals(operations: [Operation], current: DateInterval, previous: DateInterval, account: String?, now: Date = Date(), elapsed: Bool, calendar: Calendar = .current) -> (current: FinamiReportTotals, previous: FinamiReportTotals) {
        let key = Key(current:current,previous:previous,account:account,day:calendar.startOfDay(for:now),elapsed:elapsed,calendar:calendar)
        if let entry, entry.0 == key { return (entry.1,entry.2) }
        let result = finamiComparableTotals(operations:operations,current:current,previous:previous,account:account,now:now,elapsed:elapsed,calendar:calendar)
        entry = (key,result.current,result.previous)
        return result
    }
}

/// The operations of a month in the currency of each purchase. Refunds are taken away as in the reports, a fee stays in
/// hryvnias, later operations wait. unknown: operations whose amount in that currency the bank did not name.
struct FinamiCurrencyTotal: Equatable, Identifiable {
    let code: String
    var income: Int64 = 0
    var expense: Int64 = 0
    var unknown = 0
    var id: String { code }
}
func finamiCurrencyTotals(_ operations: [Operation], now: Date, calendar: Calendar = .current) -> [FinamiCurrencyTotal] {
    let end = finamiPlannedFrom(now, calendar: calendar)
    var result = ["UAH": FinamiCurrencyTotal(code: "UAH"), "USD": FinamiCurrencyTotal(code: "USD")]
    for o in operations where o.date < end && (o.incomeValue != 0 || o.expenseValue != 0) {
        let code = (o.originalCurrency ?? "UAH").uppercased()
        if code == "UAH" || ![Kind.income, .receipt, .expense, .refund].contains(o.kind) {
            result["UAH"]?.income += o.incomeValue
            result["UAH"]?.expense += o.expenseValue
            continue
        }
        var line = result[code] ?? FinamiCurrencyTotal(code: code)
        if let original = o.originalMinor.map({ abs($0) }) {
            if o.incomeValue != 0 { line.income += original }
            if o.expenseValue != 0 { line.expense += o.expenseValue > 0 ? original : -original }
        } else { line.unknown += 1 }
        result[code] = line
    }
    let first = ["UAH", "USD"]
    return (first + result.keys.filter { !first.contains($0) }.sorted()).compactMap { result[$0] }
}

/// The operations a review list shows, newest first. The inbox: everything that still needs an answer. Otherwise the chosen
/// records that still need review; with `uncategorized`, also a captured purchase still without a category, which the home
/// counts under «Без категорії» (2026-12-21, found by ChatGPT: the row opened an empty list).
func finamiReviewEntries(_ operations: [Operation], ids: Set<String>, inbox: Bool, uncategorized: Bool = false, account: String?) -> [Operation] {
    operations.filter { o in
        let open = inbox ? o.needsCaptureAttention : ids.contains(o.id) && (o.requiresReview || (uncategorized && o.needsCaptureAttention))
        return open && (account == nil || o.account == account)
    }.sorted { $0.date > $1.date }
}
