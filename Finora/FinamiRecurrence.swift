import Foundation

/// Payment dates that keep the agreed day of the month. Adding one month at a time turns
/// 31 January into 28 February and then stays on the 28th.
enum FinamiRecurrence {
    /// The stored day applies only while the date is the last day of a shorter month.
    /// Any other date was chosen by the user or the bank and is the agreed day itself.
    static func agreedDay(_ stored: Int?, for date: Date, calendar: Calendar = .current) -> Int {
        let day = calendar.component(.day, from: date)
        guard let stored, stored > day, stored <= 31,
              calendar.range(of: .day, in: .month, for: date)?.count == day else { return day }
        return stored
    }
    /// The value to store with the next date. Only days 29...31 can be lost in a shorter month.
    static func dayToKeep(_ stored: Int?, for date: Date, calendar: Calendar = .current) -> Int? {
        let day = agreedDay(stored, for: date, calendar: calendar)
        return day > 28 ? day : nil
    }
    /// For a series, pass a multiple of the step and the same start. A date that a short month
    /// has already moved is not a reliable base without its stored day.
    static func date(from start: Date, adding component: Calendar.Component, value: Int, day stored: Int? = nil, calendar: Calendar = .current) -> Date? {
        guard let moved = calendar.date(byAdding: component, value: value, to: start) else { return nil }
        guard component == .month || component == .year,
              let length = calendar.range(of: .day, in: .month, for: moved)?.count else { return moved }
        let missing = min(agreedDay(stored, for: start, calendar: calendar), length) - calendar.component(.day, from: moved)
        return missing > 0 ? calendar.date(byAdding: .day, value: missing, to: moved) : moved
    }
    /// The one rule for every payment: it closes exactly one period, however late it is.
    /// A skipped period stays overdue instead of disappearing, and the cycle never moves.
    static func nextDue(after due: Date, adding component: Calendar.Component, step: Int, day stored: Int? = nil, calendar: Calendar = .current) -> Date? {
        guard step > 0, let next = Self.date(from: due, adding: component, value: step, day: stored, calendar: calendar), next > due else { return nil }
        return next
    }
    /// The hour from three to four in the morning is skipped once a year. A payment inside it moved to the next hour on that day
    /// and stayed there. So a new due date never lies in it: it becomes four o'clock of the same day.
    static func clearOfClockChange(_ date: Date, calendar: Calendar = .current) -> Date {
        guard calendar.component(.hour, from: date) == 3 else { return date }
        return calendar.date(bySettingHour: 4, minute: 0, second: 0, of: date) ?? date
    }
    /// How many due dates are already before today. nil when this cannot be calculated.
    static func overduePeriods(from due: Date, adding component: Calendar.Component, step: Int, day stored: Int? = nil, today: Date = Date(), calendar: Calendar = .current) -> Int? {
        firstPeriod(from: due, adding: component, step: step, day: stored, notBefore: calendar.startOfDay(for: today), calendar: calendar)
    }
    /// The date of one period, counted from the start of the series.
    static func period(_ index: Int, from start: Date, adding component: Calendar.Component, step: Int, day stored: Int? = nil, calendar: Calendar = .current) -> Date? {
        let (value, overflow) = step.multipliedReportingOverflow(by: index)
        return overflow ? nil : Self.date(from: start, adding: component, value: value, day: stored, calendar: calendar)
    }
    /// Dates outside these limits are damaged data. The calendar must not even be asked about them.
    static func valid(_ date: Date) -> Bool { date >= .distantPast && date <= .distantFuture }
    // Only for an estimate. The exact date always comes from the calendar.
    private static func averageDays(_ component: Calendar.Component) -> Double? {
        switch component {
        case .day: return 1
        case .month: return 365.2425 / 12
        case .year: return 365.2425
        default: return nil
        }
    }
    /// The first period that is not before a moment. It is found directly, so a start long ago costs the same as a recent
    /// one and there is no limit to reach. nil, never a guess, when the calendar does not confirm the result.
    static func firstPeriod(from start: Date, adding component: Calendar.Component, step: Int, day stored: Int? = nil, notBefore moment: Date, calendar: Calendar = .current) -> Int? {
        guard step > 0, let length = averageDays(component), valid(start), valid(moment) else { return nil }
        if start >= moment { return 0 }
        let estimate = moment.timeIntervalSince(start) / (length * 86_400 * Double(step))
        guard estimate < 10_000_000 else { return nil }
        // Two periods earlier is always before the moment: short months and clock changes move a date by less.
        var index = max(0, Int(estimate) - 2)
        guard let first = period(index, from: start, adding: component, step: step, day: stored, calendar: calendar), first < moment else { return nil }
        for _ in 0..<8 {
            index += 1
            guard let date = period(index, from: start, adding: component, step: step, day: stored, calendar: calendar) else { return nil }
            if date >= moment { return index }
        }
        return nil
    }
}

/// A new price or a discount, and not another purchase from the same seller.
func finamiPriceCanBecome(_ amount: Int64, from price: Int64) -> Bool { amount > 0 && price > 0 && amount != price && amount >= price / 3 && amount / 3 <= price }

struct FinamiPlannedOccurrence: Identifiable, Equatable {
    let id: String
    let paymentID: String
    let date: Date
    let amount: Int64
    let projected: Bool
}
/// What is left of a debt after a whole number of equal payments, when it is only rounding: 10 000 in three payments of
/// 3 333,33 leaves one kopiyka. The last payment takes it; it is not one more payment a month later.
func finamiRoundingTail(_ rest: Int64, monthly: Int64, payments: Int64) -> Bool { rest > 0 && rest < payments && rest <= monthly / 100 }
/// n equal payments rounded down to a kopiyka leave less than n kopiykas.
func finamiRoundingPayments(target: Int64, monthly: Int64, known: Int? = nil) -> Int64 {
    guard target > 0, monthly > 0 else { return 0 }
    let whole = target / monthly
    return known.map { min(Int64($0), whole) } ?? whole
}

/// The only calculation of planned payment dates. The calendar, monthly total, planning, obligations and export use it.
/// The result is complete, or nil: a partial list would look like a correct smaller total.
func finamiPlannedOccurrences(id: String, start: Date, amount: Int64, remaining: Int64?, subsequentAmount: Int64? = nil, component: Calendar.Component, step: Int, interval: DateInterval, calendar: Calendar = .current, day: Int? = nil, payments: Int64? = nil) -> [FinamiPlannedOccurrence]? {
    guard step > 0, FinamiRecurrence.valid(start), FinamiRecurrence.valid(interval.start), FinamiRecurrence.valid(interval.end) else { return nil }
    guard amount > 0, remaining.map({ $0 > 0 }) ?? true, start < interval.end else { return [] }
    guard var index = FinamiRecurrence.firstPeriod(from: start, adding: component, step: step, day: day, notBefore: interval.start, calendar: calendar) else { return nil }
    let following = subsequentAmount ?? amount
    let payments = payments ?? remaining.map { finamiRoundingPayments(target: $0, monthly: following) } ?? 0
    // Protects memory. More dates than this in one answer is an error in the dates, not a schedule.
    let limit = 10_000
    // An endless schedule is counted first, so a damaged date does not build thousands of dates only to discard them.
    if remaining == nil, following > 0,
       let last = FinamiRecurrence.firstPeriod(from: start, adding: component, step: step, day: day, notBefore: interval.end, calendar: calendar), last - index > limit { return nil }
    // What earlier periods have already taken from the debt is calculated, not walked through. 0: nothing is left to pay.
    func charge(_ index: Int) -> Int64 {
        let planned = index == 0 ? amount : following
        guard planned > 0 else { return 0 }
        guard let remaining else { return planned }
        guard index > 0 else { return min(planned, remaining) }
        let (repeated, first) = following.multipliedReportingOverflow(by: Int64(index - 1))
        let (taken, second) = amount.addingReportingOverflow(repeated)
        guard !first, !second, taken < remaining else { return 0 }
        let left = remaining - taken
        // The payment before this one has already taken the rounding.
        if finamiRoundingTail(left, monthly: following, payments: payments) { return 0 }
        return finamiRoundingTail(left - min(planned, left), monthly: following, payments: payments) ? left : min(planned, left)
    }
    var result: [FinamiPlannedOccurrence] = [], previous: Date?
    while true {
        let value = charge(index)
        guard value > 0 else { return result }
        guard let date = FinamiRecurrence.period(index, from: start, adding: component, step: step, day: day, calendar: calendar),
              previous.map({ $0 < date }) ?? true else { return nil }
        guard date < interval.end else { return result }
        guard result.count < limit else { return nil }
        result.append(.init(id: id + "|" + String(date.timeIntervalSinceReferenceDate), paymentID: id, date: date, amount: value, projected: index > 0))
        previous = date
        index += 1
    }
}
/// Missed and coming payments of one currency. nil when a sum would overflow.
struct FinamiDueTotals: Equatable {
    private(set) var overdue: Int64 = 0
    private(set) var overdueCount = 0
    private(set) var planned: Int64 = 0
    init?(_ occurrences: [FinamiPlannedOccurrence], today: Date) {
        for item in occurrences {
            let late = item.date < today
            let (sum, overflow) = (late ? overdue : planned).addingReportingOverflow(item.amount)
            guard !overflow else { return nil }
            if late { overdue = sum; overdueCount += 1 } else { planned = sum }
        }
    }
}

/// How near an equal payment has to be to look like the same one. A weekly payment comes again after seven days, so the
/// usual week around it would always find the one before.
func finamiRepeatDays(_ component: Calendar.Component, step: Int) -> Int { component == .day && step <= 7 ? max(0, step / 2) : 7 }
