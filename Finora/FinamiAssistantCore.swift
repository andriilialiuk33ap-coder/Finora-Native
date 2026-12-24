import Foundation

/// How much of the monthly budget can still be spent today. Derived data only; the ledger never changes.
struct FinamiDailyLimit: Equatable {
    let budget: Int64
    // Until the end of today.
    let spent: Int64
    let spentToday: Int64
    // Operations already recorded with a later date this month. They are reserved, not shown as spent.
    let planned: Int64
    let day: Int
    let days: Int

    init?(budget: Int64, spent: Int64, spentToday: Int64, planned: Int64 = 0, now: Date, calendar: Calendar = .current) {
        guard budget > 0, let days = calendar.range(of: .day, in: .month, for: now)?.count else { return nil }
        self.budget = budget
        self.spent = spent
        self.spentToday = spentToday
        self.planned = max(0, planned)
        self.day = calendar.component(.day, from: now)
        self.days = days
    }
    /// Today is included.
    var daysLeft: Int { max(1, days - day + 1) }
    var remaining: Int64 { budget - spent - planned }
    var overspent: Bool { spent > budget }
    /// Refunds of today above its spending. They belong to the whole month, so they are shared between the days that are left.
    var returnedToday: Int64 { max(0, -spentToday) }
    /// Fixed for the whole day: the money left this morning, shared equally between the remaining days.
    var limit: Int64 { max(0, (remaining + max(0, spentToday)) / Int64(daysLeft)) }
    /// Negative after today's limit has been exceeded.
    var left: Int64 { limit - max(0, spentToday) }
    var spentFraction: Double { min(1, max(0, Double(spent) / Double(budget))) }
    var elapsedFraction: Double { min(1, max(0, Double(day) / Double(days))) }
}

/// Current month budget: signed net expenses already incurred, and separately recorded future expenses.
/// Categories use the same shares (including fees and linked refunds) as financial reports.
struct FinamiBudgetUsage: Equatable {
    let actual: Int64
    let planned: Int64
    var reserved: Int64 { max(0, planned) }
    func remaining(limit: Int64) -> Int64 { limit - actual }
    func remainingAfterPlanned(limit: Int64) -> Int64 { limit - actual - reserved }
    /// month: any day of another month. A past one is spent completely, a coming one is only planned.
    static func calculate(_ operations: [Operation], now: Date, month other: Date? = nil, category: String? = nil, calendar: Calendar = .current) -> Self {
        guard let month = calendar.dateInterval(of: .month, for: other ?? now),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return .init(actual: 0, planned: 0) }
        var actual: Int64 = 0, planned: Int64 = 0
        for row in operations where row.date >= month.start && row.date < month.end {
            let value = category.map(row.share) ?? row.expenseValue
            if row.date < tomorrow { actual += value } else { planned += value }
        }
        return .init(actual: actual, planned: planned)
    }
}

/// №7, ПЛ2а: the limit of one month with what was left of the month before. Only the last month counts, so it never piles up,
/// and an exceeded limit takes nothing away. The remainder is measured with the limit as it is now.
struct FinamiMonthLimit: Equatable {
    let base: Int64
    let carried: Int64
    var total: Int64 {
        let (sum, overflow) = base.addingReportingOverflow(carried)
        return overflow ? .max : sum
    }
    func covers(_ spent: Int64) -> Bool { spent <= total }
    /// operations: at least all of the month before `month`.
    static func calculate(_ category: String, limit: Int64, carry: [String]?, operations: [Operation], month: Date, now: Date, calendar: Calendar = .current) -> Self {
        let base = max(0, limit), plain = Self(base: base, carried: 0)
        // A month that is not over can still be spent. A month without any record says nothing about what was left.
        guard base > 0, carry?.contains(category) == true, let start = calendar.dateInterval(of: .month, for: month)?.start, start <= now,
              let before = calendar.date(byAdding: .month, value: -1, to: start), operations.contains(where: { $0.date >= before && $0.date < start }) else { return plain }
        let (left, overflow) = base.subtractingReportingOverflow(FinamiBudgetUsage.calculate(operations, now: now, month: before, category: category, calendar: calendar).actual)
        return .init(base: base, carried: overflow ? base : min(base, max(0, left)))
    }
}

/// «лишилось 3 000 ₴ · ще 500 ₴ записано на майбутні дати»: what is written down ahead is not spent yet, but it is not free.
func finamiBudgetText(_ usage: FinamiBudgetUsage, budget: Int64, money: (Int64) -> String) -> String {
    let left = usage.actual > budget ? "перевищено на " + money(usage.actual - budget) : "лишилось " + money(budget - usage.actual)
    return usage.reserved > 0 ? left + " · ще " + money(usage.reserved) + " записано на майбутні дати" : left
}

/// Money already spent, operations with a later date and ordinary future spending are kept apart.
struct FinamiSpendingForecast: Equatable {
    enum Basis: Equatable { case weekdays, days, month, short }
    let actual: Int64
    let planned: Int64
    let ordinary: Int64
    // How much of the planned money ordinary spending of the same categories already covers. An estimate.
    let overlap: Int64
    let basis: Basis
    init(actual: Int64, planned: Int64, ordinary: Int64, overlap: Int64, basis: Basis) {
        self.actual = actual
        self.planned = max(0, planned)
        self.ordinary = max(0, ordinary)
        self.overlap = max(0, min(overlap, self.planned, self.ordinary))
        self.basis = basis
    }
    /// All planned payments are part of ordinary spending.
    var low: Int64 { actual + max(ordinary, planned) }
    /// None of them is.
    var high: Int64 { actual + ordinary + planned }
    /// Always between the two.
    var total: Int64 { high - overlap }
    var explanation: String {
        switch basis {
        case .weekdays: return "Звичайні будні й вихідні за останні 8 тижнів; вплив разових великих покупок обмежено"
        case .days: return "Звичайний день за останні 4 тижні; вплив разових великих покупок обмежено"
        case .month: return "Середнє відтоді, як є записи: історії ще замало; вплив найбільшого дня обмежено"
        case .short: return "Лише вже записані операції: для прогнозу звичайних витрат потрібен щонайменше тиждень записів"
        }
    }
}

/// An unpaid date of a payment that is spending. amount is in hryvnia, original in the currency of the payment.
struct FinamiKnownPayment: Equatable {
    let name: String
    let date: Date
    let amount: Int64
    let original: Int64
    let currency: String
}
/// ПМ2: what this month may end with. The three parts always add up to the total.
struct FinamiMonthOutlook: Equatable {
    let spent: Int64
    /// Unpaid payments and operations that are written ahead.
    let known: Int64
    /// An estimate, without what the known part already covers.
    let ordinary: Int64
    let basis: FinamiSpendingForecast.Basis
    var total: Int64 { spent + known + ordinary }
}

struct FinamiInsight: Identifiable, Equatable {
    enum Tone: Equatable { case good, neutral, warning }
    let id: String
    let icon: String
    let title: String
    let detail: String
    // Every advice says which data it comes from.
    let basis: String
    let tone: Tone
}

/// What an ordinary day costs, for forecasts longer than this month.
struct FinamiOrdinarySpending: Equatable {
    // The influence of unusually large days is limited.
    let workday: Int64
    let weekend: Int64
    // The plain average with every large purchase. It is never lower.
    let fullWorkday: Int64
    let fullWeekend: Int64
    let basis: FinamiSpendingForecast.Basis
    let shares: [String: Double]
}

/// Local analysis of the user's own journal: no network, no model download and the same answer for the same data.
enum FinamiAssistant {
    /// One pass over a journal of any size. Every later step reads only the recent rows.
    private struct Recent {
        let rows: [Operation]
        let firstExpense: Date?
        /// The days of purchases that a refund points to.
        let purchases: [String: Date]
        /// Excluded operations still show how long the history is.
        init(_ operations: [Operation], now: Date, calendar: Calendar, excluding: Set<String> = [], isCancelled: () -> Bool = { false }) {
            let start = calendar.date(byAdding: .day, value: -181, to: calendar.startOfDay(for: now)) ?? .distantPast
            var rows: [Operation] = [], first: Date?
            for (number, operation) in operations.enumerated() {
                if number % 1_024 == 0, isCancelled() { break }
                if operation.date >= start && !excluding.contains(operation.id) { rows.append(operation) }
                if operation.expenseValue > 0, first.map({ operation.date < $0 }) ?? true { first = operation.date }
            }
            let wanted = Set(rows.compactMap(\.refundOriginalID))
            purchases = wanted.isEmpty ? [:] : Dictionary(rows.filter { $0.kind == .expense && wanted.contains($0.id) }.map { ($0.id, $0.date) }, uniquingKeysWith: { first, _ in first })
            self.rows = rows
            self.firstExpense = first
        }
        /// Net spending of whole days by category. A linked refund belongs to the day of its purchase: money that came back was
        /// not ordinary spending. A refund of a purchase outside these days takes nothing from them. nil: cancelled.
        func days(from start: Date, count: Int, until end: Date, calendar: Calendar, isCancelled: () -> Bool = { false }) -> [[String: Int64]]? {
            var categories = Array(repeating: [String: Int64](), count: count), steps = 0
            for row in rows where row.date >= start && row.date < end && row.expenseValue != 0 {
                steps += 1
                if steps % 256 == 0, isCancelled() { return nil }
                var date = row.date
                if row.refundOriginalID != nil {
                    guard let bought = row.refundOriginalID.flatMap({ purchases[$0] }), bought >= start else { continue }
                    date = bought
                }
                let index = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? -1
                if categories.indices.contains(index) { row.eachShare { categories[index][$0, default: 0] += $1 } }
            }
            return categories
        }
    }
    struct OrdinaryDays: Equatable {
        let workday: Int64
        let weekend: Int64
        let basis: FinamiSpendingForecast.Basis
    }
    /// The median of values that are already sorted.
    private static func middle(_ sorted: [Int64]) -> Int64 {
        guard !sorted.isEmpty else { return 0 }
        let index = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[index] : (sorted[index - 1] + sorted[index]) / 2
    }
    private static func insert(_ value: Int64, into sorted: inout [Int64]) {
        var low = 0, high = sorted.count
        while low < high {
            let index = (low + high) / 2
            if sorted[index] < value { low = index + 1 } else { high = index }
        }
        sorted.insert(value, at: low)
    }
    /// An average in which a single unusual day counts only up to a limit. A median ignores all larger days
    /// and was too low for ordinary spending, which has many small days and some larger ones.
    static func limitedMean(_ values: [Int64]) -> Int64 {
        guard !values.isEmpty else { return 0 }
        let limit = dayLimit(values)
        return values.reduce(Int64(0)) { $0 + min($1, limit) } / Int64(values.count)
    }
    private static func average(_ values: [Int64]) -> Int64 {
        values.isEmpty ? 0 : values.reduce(0, +) / Int64(values.count)
    }
    private static func dayLimit(_ values: [Int64]) -> Int64 {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        func rank(_ percent: Int) -> Int64 { sorted[max(0, (percent * sorted.count + 99) / 100 - 1)] }
        let low = rank(25), high = rank(75), top = rank(90)
        // Without spending on most days the quartiles say nothing.
        return high > 0 ? min(top, high + (high - low) * 3 / 2) : top
    }
    private static func expenses(_ operations: [Operation], from start: Date, to end: Date) -> Int64 {
        operations.reduce(Int64(0)) { $1.date >= start && $1.date < end ? $0 + $1.expenseValue : $0 }
    }
    private struct Day {
        let weekend: Bool
        let total: Int64
        let categories: [String: Int64]
    }
    private struct Ordinary {
        let days: OrdinaryDays
        let fullWorkday: Int64
        let fullWeekend: Int64
        // The share of every category. An unusually large day counts here only up to the same limit.
        let shares: [String: Double]
    }
    private static func shares(_ days: [Day], limit: (Day) -> Int64) -> [String: Double] {
        var sums: [String: Double] = [:]
        for day in days where day.total > 0 {
            let part = Double(min(day.total, limit(day))) / Double(day.total)
            for (category, amount) in day.categories { sums[category, default: 0] += Double(amount) * part }
        }
        let positive = sums.filter { $0.value > 0 }
        let total = positive.values.reduce(0, +)
        return total > 0 ? positive.mapValues { $0 / total } : [:]
    }
    /// Full days before today only. The window must be covered by history, or empty days would lower the result.
    private static func ordinary(_ recent: Recent, now: Date, calendar: Calendar, isCancelled: () -> Bool = { false }) -> Ordinary? {
        if isCancelled() { return nil }
        let today = calendar.startOfDay(for: now)
        guard let first = recent.firstExpense else { return nil }
        func window(_ count: Int) -> [Day]? {
            guard let start = calendar.date(byAdding: .day, value: -count, to: today), first < start,
                  let categories = recent.days(from: start, count: count, until: today, calendar: calendar, isCancelled: isCancelled) else { return nil }
            return categories.enumerated().map { entry -> Day in
                let date = calendar.date(byAdding: .day, value: entry.offset, to: start) ?? start
                return Day(weekend: calendar.isDateInWeekend(date), total: max(0, entry.element.values.reduce(0, +)), categories: entry.element)
            }
        }
        if let days = window(56) {
            let workdays = days.filter { !$0.weekend }.map(\.total), weekends = days.filter { $0.weekend }.map(\.total)
            let value = OrdinaryDays(workday: limitedMean(workdays), weekend: limitedMean(weekends), basis: .weekdays)
            if value.workday + value.weekend > 0 {
                let workLimit = dayLimit(workdays), weekendLimit = dayLimit(weekends)
                return Ordinary(days: value, fullWorkday: average(workdays), fullWeekend: average(weekends),
                                shares: shares(days) { $0.weekend ? weekendLimit : workLimit })
            }
        }
        guard let days = window(28) else { return nil }
        let totals = days.map(\.total), value = limitedMean(totals), limit = dayLimit(totals)
        guard value > 0 else { return nil }
        let full = average(totals)
        return Ordinary(days: .init(workday: value, weekend: value, basis: .days), fullWorkday: full, fullWeekend: full, shares: shares(days) { _ in limit })
    }
    /// nil when the history is too short or after a cancellation, so the caller has to check the cancellation too.
    /// excluding: payments that a schedule already contains, so they are not counted twice.
    static func ordinarySpending(_ operations: [Operation], excluding: Set<String>, now: Date, calendar: Calendar = .current,
                                 isCancelled: () -> Bool = { false }) -> FinamiOrdinarySpending? {
        let recent = Recent(operations, now: now, calendar: calendar, excluding: excluding, isCancelled: isCancelled)
        guard let usual = ordinary(recent, now: now, calendar: calendar, isCancelled: isCancelled) else { return nil }
        return .init(workday: usual.days.workday, weekend: usual.days.weekend, fullWorkday: usual.fullWorkday, fullWeekend: usual.fullWeekend,
                     basis: usual.days.basis, shares: usual.shares)
    }
    static func ordinaryDays(_ operations: [Operation], now: Date, calendar: Calendar = .current) -> OrdinaryDays? {
        ordinary(Recent(operations, now: now, calendar: calendar), now: now, calendar: calendar)?.days
    }
    private static func categories(_ operations: [Operation], from start: Date, to end: Date) -> [String: Int64] {
        var result: [String: Int64] = [:]
        for row in operations where row.date >= start && row.date < end && row.expenseValue != 0 {
            row.eachShare { result[$0, default: 0] += $1 }
        }
        return result
    }
    /// A planned payment can be part of ordinary spending only within its own category, and only up to what that
    /// category usually takes. Planned rent does not replace food.
    private static func overlap(_ planned: [String: Int64], ordinary: Int64, shares: [String: Double]) -> Int64 {
        planned.reduce(Int64(0)) { sum, entry in
            sum + min(max(0, entry.value), Int64(Double(ordinary) * (shares[entry.key] ?? 0)))
        }
    }
    private static func forecast(_ recent: Recent, now: Date, calendar: Calendar) -> FinamiSpendingForecast? {
        guard let month = calendar.dateInterval(of: .month, for: now),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        let actual = expenses(recent.rows, from: month.start, to: tomorrow)
        let planned = max(0, expenses(recent.rows, from: tomorrow, to: month.end))
        var left: [Date] = []
        var date = tomorrow
        while date < month.end, left.count < 31, let next = calendar.date(byAdding: .day, value: 1, to: date) {
            left.append(date)
            date = next
        }
        let future = categories(recent.rows, from: tomorrow, to: month.end)
        if let usual = ordinary(recent, now: now, calendar: calendar) {
            let value = left.reduce(Int64(0)) { $0 + (calendar.isDateInWeekend($1) ? usual.days.weekend : usual.days.workday) }
            return .init(actual: actual, planned: planned, ordinary: value, overlap: overlap(future, ordinary: value, shares: usual.shares), basis: usual.days.basis)
        }
        // Without four weeks of records: the days since the first one. One rent on the first day is not a rent every day.
        let known = recent.firstExpense.flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: tomorrow).day } ?? 0
        let count = min(known, 28)
        guard count >= 7, let start = calendar.date(byAdding: .day, value: -count, to: tomorrow),
              let records = recent.days(from: start, count: count, until: tomorrow, calendar: calendar) else {
            return .init(actual: actual, planned: planned, ordinary: 0, overlap: 0, basis: .short)
        }
        let days = records.map { Day(weekend: false, total: max(0, $0.values.reduce(0, +)), categories: $0) }
        // The largest day counts only as much as the second largest.
        let limit = days.map(\.total).sorted().dropLast().last ?? 0
        let value = days.reduce(Int64(0)) { $0 + min($1.total, limit) } * Int64(left.count) / Int64(count)
        return .init(actual: actual, planned: planned, ordinary: value,
                     overlap: overlap(future, ordinary: value, shares: shares(days) { _ in limit }), basis: .month)
    }
    static func forecast(_ operations: [Operation], now: Date, calendar: Calendar = .current) -> FinamiSpendingForecast? {
        forecast(Recent(operations, now: now, calendar: calendar), now: now, calendar: calendar)
    }

    /// The forecast above with the payments of the schedules. Nothing counts twice: the history of a payment is taken out of
    /// ordinary spending, and a payment that the journal already has is not expected again.
    /// linked: operations that a payment record belongs to. nil: the sums do not fit, so there is no partial forecast.
    static func outlook(_ operations: [Operation], linked: Set<String>, payments: [FinamiKnownPayment], now: Date, calendar: Calendar = .current) -> FinamiMonthOutlook? {
        let today = calendar.startOfDay(for: now)
        guard let month = calendar.dateInterval(of: .month, for: now), let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let near = calendar.date(byAdding: .day, value: -3, to: today),
              let whole = forecast(Recent(operations, now: now, calendar: calendar), now: now, calendar: calendar) else { return nil }
        let due = payments.filter { $0.date >= today && $0.date < month.end && $0.amount > 0 }.sorted { $0.date < $1.date }
        func sameSum(_ row: Operation, _ payment: FinamiKnownPayment) -> Bool {
            row.amount == payment.amount || (row.originalCurrency == payment.currency && row.originalAmount?.magnitude == payment.original.magnitude)
        }
        // An equal sum alone proves nothing about a debit of the past.
        func named(_ row: Operation, _ payment: FinamiKnownPayment) -> Bool {
            payment.name.count >= 3 && row.note.localizedCaseInsensitiveContains(payment.name)
        }
        var history = linked, candidates: [Operation] = []
        for row in operations where row.expenseValue > 0 && !linked.contains(row.id) {
            if row.date >= near && row.date < month.end { candidates.append(row) }
            if row.date < tomorrow, payments.contains(where: { sameSum(row, $0) && named(row, $0) }) { history.insert(row.id) }
        }
        // Every operation covers one date only.
        var known = whole.planned
        for payment in due {
            let found = candidates.firstIndex { row in
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: row.date), to: calendar.startOfDay(for: payment.date)).day ?? .max
                return (-3...3).contains(days) && sameSum(row, payment) && (row.date >= tomorrow || named(row, payment))
            }
            if let found { candidates.remove(at: found); continue }
            let (sum, overflow) = known.addingReportingOverflow(payment.amount)
            guard !overflow else { return nil }
            known = sum
        }
        guard let usual = forecast(Recent(operations, now: now, calendar: calendar, excluding: history), now: now, calendar: calendar) else { return nil }
        let ordinary = usual.ordinary - usual.overlap
        let (first, one) = whole.actual.addingReportingOverflow(known), (_, two) = first.addingReportingOverflow(ordinary)
        guard !one, !two else { return nil }
        return .init(spent: whole.actual, known: known, ordinary: ordinary, basis: usual.basis)
    }

    static func insights(_ operations: [Operation], budget: Int64, now: Date, calendar: Calendar = .current, money: (Int64) -> String) -> [FinamiInsight] {
        let today = calendar.startOfDay(for: now)
        guard let month = calendar.dateInterval(of: .month, for: now), let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return [] }
        let recent = Recent(operations, now: now, calendar: calendar)
        var result: [FinamiInsight] = []
        if let estimate = forecast(recent, now: now, calendar: calendar),
           let limit = FinamiDailyLimit(budget: budget, spent: estimate.actual, spentToday: expenses(recent.rows, from: today, to: tomorrow), planned: estimate.planned, now: now, calendar: calendar) {
            result.append(dayInsight(limit, money: money))
            if estimate.total > budget, limit.remaining > 0 {
                let range = estimate.low < estimate.high ? " Можливо від " + money(estimate.low) + " до " + money(estimate.high) + "." : ""
                result.append(.init(id: "forecast", icon: "chart.line.uptrend.xyaxis", title: "Бюджету може не вистачити",
                                    detail: "Місяць може завершитися приблизно на " + money(estimate.total) + ". Це на " + money(estimate.total - budget) + " більше за бюджет." + range,
                                    basis: estimate.explanation, tone: .warning))
            } else if estimate.high > budget, limit.remaining > 0 {
                result.append(.init(id: "forecast-range", icon: "arrow.left.and.right", title: "Запас бюджету невеликий",
                                    detail: "Якщо заплановані витрати додаткові до звичайних, місяць завершиться на " + money(estimate.high) + ". Це на " + money(estimate.high - budget) + " більше за бюджет.",
                                    basis: "Верхня межа прогнозу: заплановані витрати не входять у звичайні", tone: .neutral))
            }
        }
        result += growth(recent.rows, month: month, until: tomorrow, calendar: calendar, money: money)
        if let purchase = Self.unusual(recent.rows, now: now, calendar: calendar, money: money) { result.append(purchase) }
        return result
    }
    private static func dayInsight(_ limit: FinamiDailyLimit, money: (Int64) -> String) -> FinamiInsight {
        let basis = "Залишок бюджету на ранок без запланованих витрат, поділений на дні до кінця місяця: \(limit.daysLeft)"
        if limit.overspent {
            return .init(id: "day", icon: "exclamationmark.triangle", title: "Місячний бюджет перевищено", detail: "Витрачено на " + money(limit.spent - limit.budget) + " більше за бюджет.", basis: "Фактичні витрати цього місяця та місячний бюджет", tone: .warning)
        }
        if limit.remaining < 0 {
            return .init(id: "day", icon: "calendar.badge.exclamationmark", title: "Заплановані витрати перевищать бюджет", detail: "Разом із запланованими " + money(limit.planned) + " бюджет буде перевищено на " + money(-limit.remaining) + ".", basis: "Фактичні витрати та операції з майбутньою датою цього місяця", tone: .warning)
        }
        if limit.left < 0 {
            return .init(id: "day", icon: "exclamationmark.circle", title: "Ліміт дня перевищено", detail: "Сьогодні витрачено на " + money(-limit.left) + " більше за денний ліміт " + money(limit.limit) + ".", basis: basis, tone: .warning)
        }
        let today = limit.returnedToday > 0 ? ", сьогодні повернено " + money(limit.returnedToday) + ": цю суму розподілено на всі дні до кінця місяця." : ", уже витрачено " + money(limit.spentToday) + "."
        return .init(id: "day", icon: "checkmark.circle", title: "Сьогодні можна витратити " + money(limit.left), detail: "Денний ліміт " + money(limit.limit) + today, basis: basis, tone: .good)
    }
    /// The same number of days in both months. Small changes and new categories are not reported.
    private static func growth(_ operations: [Operation], month: DateInterval, until end: Date, calendar: Calendar, money: (Int64) -> String) -> [FinamiInsight] {
        guard let previousStart = calendar.date(byAdding: .month, value: -1, to: month.start) else { return [] }
        let days = calendar.dateComponents([.day], from: month.start, to: end).day ?? 0
        // March can have more days than February.
        let before = min(days, calendar.dateComponents([.day], from: previousStart, to: month.start).day ?? days)
        let previousEnd = min(month.start, calendar.date(byAdding: .day, value: days, to: previousStart) ?? month.start)
        var current: [String: Int64] = [:], previous: [String: Int64] = [:]
        for operation in operations {
            if operation.date >= month.start && operation.date < end { operation.eachShare { current[$0, default: 0] += $1 } }
            else if operation.date >= previousStart && operation.date < previousEnd { operation.eachShare { previous[$0, default: 0] += $1 } }
        }
        let changes = current.compactMap { entry -> (category: String, before: Int64, now: Int64)? in
            guard entry.key != "Без категорії", let before = previous[entry.key], before > 0,
                  entry.value - before >= 30_000, entry.value * 10 >= before * 13 else { return nil }
            return (entry.key, before, entry.value)
        }.sorted { $0.now - $0.before == $1.now - $1.before ? $0.category < $1.category : $0.now - $0.before > $1.now - $1.before }
        return changes.prefix(2).map { change in
            FinamiInsight(id: "growth-" + change.category, icon: "arrow.up.right", title: change.category + ": більше на " + money(change.now - change.before),
                          detail: money(change.now) + " проти " + money(change.before) + (before == days ? " за такі самі дні минулого місяця." : " за весь минулий місяць."),
                          basis: before == days ? "Перші \(days) дн. обох місяців" : "\(days) дн. цього місяця та \(before) дн. минулого", tone: .neutral)
        }
    }
    /// Only a category with enough earlier purchases has a usual price.
    private static func unusual(_ operations: [Operation], now: Date, calendar: Calendar, money: (Int64) -> String) -> FinamiInsight? {
        guard let recent = calendar.date(byAdding: .day, value: -14, to: now), let history = calendar.date(byAdding: .day, value: -180, to: now) else { return nil }
        let purchases = operations.filter { $0.kind == .expense && $0.amount > 0 && $0.date >= history && $0.date <= now && $0.category != "Без категорії" && $0.splitParts.isEmpty }
        var best: (operation: Operation, usual: Int64)?
        for (_, group) in Dictionary(grouping: purchases, by: \.category) where group.contains(where: { $0.date >= recent && $0.amount >= 50_000 }) {
            // Earlier amounts stay sorted, so the usual price is read directly instead of filtering and sorting every time.
            let rows = group.sorted { $0.date < $1.date }
            var earlier: [Int64] = [], index = 0
            while index < rows.count {
                var next = index
                while next < rows.count, rows[next].date == rows[index].date { next += 1 }
                for operation in rows[index..<next] where operation.date >= recent && operation.amount >= 50_000 && earlier.count >= 8 {
                    let usual = middle(earlier)
                    guard usual > 0, operation.amount / 3 >= usual else { continue }
                    if best.map({ operation.amount > $0.operation.amount || (operation.amount == $0.operation.amount && operation.id < $0.operation.id) }) ?? true { best = (operation, usual) }
                }
                // Purchases with the same time are not earlier than each other.
                for operation in rows[index..<next] { insert(operation.amount, into: &earlier) }
                index = next
            }
        }
        return best.map { found in
            let name = found.operation.note.isEmpty ? found.operation.category : finamiMerchantDisplay(found.operation.note)
            return FinamiInsight(id: "unusual-" + found.operation.id, icon: "magnifyingglass", title: "Незвично велика покупка", detail: name + ": " + money(found.operation.amount) + ". Звично в цій категорії близько " + money(found.usual) + ".",
                                 basis: found.operation.category + ", покупки за останні 180 днів. Перевір суму, якщо не пам’ятаєш цієї оплати", tone: .neutral)
        }
    }
}
