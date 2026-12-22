import Foundation

// The complete Cash Flow calculation without screens and without the database. It can run outside the main thread,
// and the tests call exactly the same function as the app.

/// The part that depends only on saved data and the calendar day.
struct FinamiCashBase: Equatable {
    let today: Date
    let tomorrow: Date
    // Own money at the end of today. Operations with a later date change it on their own days.
    let opening: Int64
    let recorded: [FinamiCashEvent]
    let expenses: [FinamiCashExpense]
    let debits: [FinamiCashRecord]
    let incomes: [FinamiCashRecord]
    let ordinary: FinamiOrdinarySpending?
    // The same without only the linked payments. For the cautious forecast.
    var careful: FinamiOrdinarySpending? = nil
    let spentToday: Int64
    // Balances and changes without a known value in hryvnia.
    let unknown: Int
    // Days on which such a change happens.
    var unknownDays: [Date] = []
}
/// One unpaid scheduled date.
struct FinamiCashDue: Equatable {
    var record: FinamiCashRecord
    let title: String
    // In hryvnia. nil: it cannot be converted.
    let value: Int64?
    // The obligation or subscription.
    var payment = ""
}
struct FinamiCashInput: Equatable {
    let base: FinamiCashBase
    // nil: at least one schedule could not be calculated completely.
    let due: [FinamiCashDue]?
    let settings: ForecastPreferences
}
/// A simulation only. It is never saved.
struct FinamiCashTrial: Equatable {
    var purchase: Int64 = 0
    var purchaseDate = Date()
    // The event of the payment that is moved, or an empty string.
    var payment = ""
    var movedTo = Date()
    var isActive: Bool { purchase > 0 || !payment.isEmpty }
}
struct FinamiCashSnapshot: Equatable {
    // missing: the history is too short. zero: nothing was entered by hand. Neither can be called a complete forecast.
    enum Spending: Equatable {
        case history(FinamiOrdinarySpending), manual, zero, missing
        var isIncomplete: Bool { self == .missing || self == .zero }
    }
    let end: Date
    let opening: Int64
    var flow: FinamiCashFlow? = nil
    var spending = Spending.missing
    // Scheduled payments of the usual forecast.
    var payments: Int64 = 0
    var overdue = 0
    // The journal says what was paid, so the usual forecast counts these payments once.
    var matched: [String] = []
    // Only the amount and the date agree. Both forecasts count these payments separately; it is a hint to check them.
    var similar: [String] = []
    // Expected income that looks like an operation in the journal, so it is not added.
    var arrived: Int { arrivals.count }
    struct Arrival: Equatable, Identifiable {
        // finamiCashPairKey, so the answer «this is another income» is about exactly this operation.
        let id: String
        let title: String
        let date: Date
        let operation: String
    }
    var arrivals: [Arrival] = []
    // One-time income dated today or earlier. It is not added either.
    var past = 0
    var unknown = 0
    // Scheduled payments that are a part of unknown. unpriced: the journal does not confirm them, so they are still to be paid.
    // unpricedRecorded: it does. Only the cautious forecast would count them again.
    var unpriced: [String] = []
    var unpricedRecorded = 0
    // false: a date could not be calculated, so there is no forecast at all.
    var complete = true
    var movable: [FinamiCashEvent] = []
    // Something is missing from the forecast, so it can never say that the money will be enough.
    var isIncomplete: Bool { spending.isIncomplete || unknown > 0 }
}
/// The result together with everything that "А якщо?" reuses. Only its events differ, so only the balance is calculated again.
struct FinamiCashPlan: Equatable {
    var snapshot: FinamiCashSnapshot
    var today = Date()
    var reserve: Int64 = 0
    var events: [FinamiCashEvent] = []
    var usual: [Int64] = []
    var cautious: [Int64] = []
    var assessment: FinamiCashAssessment? {
        snapshot.flow.flatMap { finamiCashAssessment($0, reserve: reserve, isIncomplete: snapshot.isIncomplete) }
    }
    /// nil: some values are unknown, so even a limit cannot be named.
    var daily: FinamiCashDaily? {
        guard let flow = snapshot.flow, snapshot.unknown == 0 else { return nil }
        return FinamiCashDaily(cautious: flow.cautious.result.safeDaily, usual: flow.usual.result.safeDaily, isRecommended: !snapshot.isIncomplete)
    }
    /// A simulation is never more complete than its forecast.
    func assessment(of trial: FinamiCashTrialResult) -> FinamiCashAssessment? {
        finamiCashAssessment(trial.flow, reserve: reserve, isIncomplete: snapshot.isIncomplete || trial.isPartial)
    }
}
/// What can be spent on a day instead of ordinary spending. The screen and the home block show only this.
struct FinamiCashDaily: Equatable {
    // Always the main value.
    let cautious: Int64
    let usual: Int64
    // false: only known payments and income are behind it. It is the highest possible limit, not advice.
    let isRecommended: Bool
    var title: String { isRecommended ? "Рекомендовано на день" : "Теоретична межа на день" }
}
struct FinamiCashTrialResult: Equatable {
    let flow: FinamiCashFlow
    // The chosen payment is no longer in the forecast, so nothing was moved.
    var paymentMissing = false
    // The payment or the purchase is after the period, so the result does not contain it.
    var outside = false
    var isPartial: Bool { paymentMissing || outside }
}

/// One forecast and its optional simulation.
struct FinamiCashAnswer: Equatable {
    let plan: FinamiCashPlan
    let trial: FinamiCashTrialResult?
}

// MARK: Assessment

/// The most important thing about a forecast. The Cash Flow screen, its home block and "А якщо?" show only this, so they
/// cannot disagree. Both lines are always checked, and the first matching level is the most serious one.
struct FinamiCashAssessment: Equatable {
    enum Level: Equatable { case shortage, possibleShortage, reserve, possibleReserve, incomplete, enough }
    let level: Level
    let reserve: Int64
    // The hardest day of each line, before its income.
    let usual: FinamiPlanningDay
    let cautious: FinamiPlanningDay
    let isIncomplete: Bool

    private func missing(_ day: FinamiPlanningDay, _ limit: Int64) -> Int64 {
        let (value, overflow) = limit.subtractingReportingOverflow(day.beforeIncome)
        return overflow ? Int64.max : max(0, value)
    }
    private func both(_ text: String, _ limit: Int64, _ money: (Int64) -> String) -> String {
        let less = missing(usual, limit), more = missing(cautious, limit)
        return text + money(less) + (more > less ? ", за обережним прогнозом — " + money(more) : "")
    }
    func title(_ money: (Int64) -> String) -> String {
        switch level {
        case .shortage: return both("Може не вистачити ", 0, money)
        case .possibleShortage: return "За обережним прогнозом може не вистачити " + money(missing(cautious, 0))
        case .reserve: return both("Резерв може зменшитися на ", reserve, money)
        case .possibleReserve: return "За обережним прогнозом резерв може зменшитися на " + money(missing(cautious, reserve))
        case .incomplete: return "За відомими даними нестачі не знайдено, але прогноз неповний"
        case .enough: return "За цим прогнозом коштів вистачить"
        }
    }
    func detail(_ money: (Int64) -> String, _ day: (Date) -> String) -> String {
        let incomplete = isIncomplete ? ". Прогноз неповний" : ""
        switch level {
        case .shortage, .reserve:
            let other = usual.date == cautious.date ? "" : ", за обережним прогнозом — " + day(cautious.date)
            return "Найскладніший день: " + day(usual.date) + other + incomplete
        case .possibleShortage, .possibleReserve: return "Найскладніший день: " + day(cautious.date) + incomplete
        case .incomplete: return "Перевір примітки в Грошовий потік."
        case .enough:
            let other = usual.beforeIncome == cautious.beforeIncome ? "" : ". За обережним прогнозом — " + money(cautious.beforeIncome) + ", " + day(cautious.date)
            return "Найменший залишок: " + money(usual.beforeIncome) + ", " + day(usual.date) + other
        }
    }
}
func finamiCashAssessment(_ flow: FinamiCashFlow, reserve: Int64, isIncomplete: Bool) -> FinamiCashAssessment? {
    guard let usual = flow.usual.lowest, let cautious = flow.cautious.lowest else { return nil }
    let level: FinamiCashAssessment.Level
    if usual.beforeIncome < 0 { level = .shortage }
    else if cautious.beforeIncome < 0 { level = .possibleShortage }
    else if usual.beforeIncome < reserve { level = .reserve }
    else if cautious.beforeIncome < reserve { level = .possibleReserve }
    else { level = isIncomplete ? .incomplete : .enough }
    return FinamiCashAssessment(level: level, reserve: reserve, usual: usual, cautious: cautious, isIncomplete: isIncomplete)
}

// MARK: Scenario

func finamiExpectedIncomes(_ forecast: ForecastPreferences?) -> [FinamiExpectedIncome] {
    finamiExpectedIncomes(saved: forecast?.incomes, amount: forecast?.expected ?? 0, date: forecast?.incomeDate)
}
/// Clearing removes the scenario and all its incomes, so both must still be exactly what the screen was opened with.
func finamiCanClearScenario(_ forecast: ForecastPreferences?, original: ForecastPreferences, incomes: [FinamiExpectedIncome]) -> Bool {
    finamiCashScenario(forecast) == original && finamiExpectedIncomes(forecast) == incomes
}
/// The fields of the screen from one scenario and the incomes, in either of their formats, from another one.
func finamiCashScenario(_ scenario: ForecastPreferences?, incomesOf other: ForecastPreferences? = nil) -> ForecastPreferences {
    var value = scenario ?? ForecastPreferences()
    value.incomes = other?.incomes
    value.otherIncomes = other?.otherIncomes
    value.expected = other?.expected ?? 0
    value.incomeDate = other?.incomeDate
    return value
}

/// Operations that a person has called another income than the expected one. Old answers are about past dates, so only the
/// latest ones are kept.
func finamiIncomeAnswers(_ saved: [String], adding key: String) -> [String] {
    var seen = Set<String>()
    return Array((saved.filter { $0 != key } + [key]).filter { seen.insert($0).inserted }.suffix(200))
}

// MARK: Calculation

/// nil only when it was cancelled.
func finamiCashPlan(_ input: FinamiCashInput, calendar: Calendar = .current, isCancelled: () -> Bool = { false }) -> FinamiCashPlan? {
    let base = input.base, settings = input.settings
    let horizon = max(1, min(365, settings.days))
    let end = calendar.date(byAdding: .day, value: horizon, to: base.today) ?? base.tomorrow
    var result = FinamiCashSnapshot(end: end, opening: base.opening)
    result.unknown = base.unknown + base.unknownDays.filter { $0 < end }.count
    var events = base.recorded, expenses = base.expenses

    if settings.includeSchedule != false {
        if let due = input.due?.filter({ $0.record.date < end }) {
            // Only operations inside the period are part of this forecast. A later one cannot stand for a payment inside it.
            let records = base.debits.filter { $0.date < end }
            guard let pairs = finamiCashPairs(due.map(\.record), in: records, days: 3, calendar: calendar, isCancelled: isCancelled) else { return nil }
            let confirmed = Set(pairs.filter(\.confirmed).map(\.item)), similar = Set(pairs.filter { !$0.confirmed }.map(\.item))
            // A recorded scheduled payment does not replace ordinary spending.
            let recorded = Set(pairs.filter(\.confirmed).map(\.record))
            expenses.removeAll { $0.operation.map { recorded.contains($0) } ?? false }
            for item in due {
                let late = item.record.date < base.today, known = confirmed.contains(item.record.id)
                guard let value = item.value else {
                    result.unknown += 1
                    if known { result.unpricedRecorded += 1 } else { result.unpriced.append(item.record.id) }
                    continue
                }
                if known { result.matched.append(item.title) } else {
                    if similar.contains(item.record.id) { result.similar.append(item.title) }
                    let (sum, overflow) = result.payments.addingReportingOverflow(value)
                    guard !overflow else { result.complete = false; break }
                    result.payments = sum
                    if late { result.overdue += 1 }
                }
                // A missed payment is expected today. Its own date is not changed anywhere.
                events.append(.init(id: "payment-" + item.record.id, kind: late ? .overdue : .payment, title: item.title,
                                    date: late ? base.today : item.record.date, amount: -value, cautiousOnly: known))
            }
        } else { result.complete = false }
    }
    if settings.planned > 0 { events.append(.init(id: "extra", kind: .extra, title: "Інші обов’язкові платежі", date: base.today, amount: -settings.planned)) }

    var expected: [FinamiCashEvent] = []
    for income in finamiExpectedIncomes(saved: settings.incomes, amount: settings.expected, date: settings.incomeDate) {
        guard let dates = finamiIncomeDates(income, from: base.tomorrow, until: end, calendar: calendar) else { result.complete = false; continue }
        if !income.monthly && income.amount > 0 && income.date < base.tomorrow { result.past += 1 }
        for date in dates {
            expected.append(.init(id: "income-" + income.id + "-" + String(date.timeIntervalSinceReferenceDate), kind: .income,
                                  title: income.name.isEmpty ? "Очікуваний дохід" : income.name, date: date, amount: income.amount))
        }
    }
    // Counting the same income twice would be too optimistic, so a similar one is left out of both lines. Unlike payments,
    // an income recorded just after the period also counts: its recorded date says that the money comes later.
    let wanted = expected.map { FinamiCashRecord(id: $0.id, date: $0.date, amount: $0.amount, currency: "UAH") }
    guard let incomes = finamiCashPairs(wanted, in: base.incomes, days: 5, percent: 10, except: Set(settings.otherIncomes ?? []), calendar: calendar, isCancelled: isCancelled) else { return nil }
    let arrived = Set(incomes.map(\.item))
    result.arrivals = expected.compactMap { event in
        incomes.first { $0.item == event.id }.map { .init(id: finamiCashPairKey($0.item, $0.record), title: event.title, date: event.date, operation: $0.record) }
    }
    events += expected.filter { !arrived.contains($0.id) }
    result.movable = events.filter { ($0.kind == .payment || $0.kind == .overdue) && !$0.cautiousOnly }.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }

    var usual: (workday: Int64, weekend: Int64) = (0, 0), cautious: (workday: Int64, weekend: Int64) = (0, 0)
    // A scenario saved by an older build has its own daily amount and keeps it.
    if settings.spendingFromHistory ?? (settings.daily == nil) {
        if let ordinary = base.ordinary {
            usual = (ordinary.workday, ordinary.weekend)
            cautious = (max(ordinary.workday, ordinary.fullWorkday, base.careful?.fullWorkday ?? 0),
                        max(ordinary.weekend, ordinary.fullWeekend, base.careful?.fullWeekend ?? 0))
            result.spending = .history(ordinary)
        }
    } else {
        usual = (settings.daily ?? 0, settings.weekend ?? settings.daily ?? 0)
        cautious = usual
        result.spending = usual.workday == 0 && usual.weekend == 0 ? .zero : .manual
    }
    func days(_ value: (workday: Int64, weekend: Int64)) -> [Int64]? {
        finamiCashSpending(start: base.today, horizon: horizon, workday: value.workday, weekend: value.weekend, spentToday: base.spentToday, calendar: calendar)
    }
    guard result.complete, let full = days(cautious), let plain = days(usual),
          let reduced = finamiCashWithoutOverlap(plain, start: base.today, expenses: expenses, shares: base.ordinary?.shares ?? [:], calendar: calendar) else { return FinamiCashPlan(snapshot: result) }
    if isCancelled() { return nil }
    result.flow = finamiCashFlow(start: base.today, opening: base.opening, reserve: settings.reserve, usual: reduced, cautious: full, events: events, calendar: calendar)
    return FinamiCashPlan(snapshot: result, today: base.today, reserve: settings.reserve, events: events, usual: reduced, cautious: full)
}

/// nil when there is no forecast to compare with.
func finamiCashTrial(_ plan: FinamiCashPlan, _ trial: FinamiCashTrial, calendar: Calendar = .current) -> FinamiCashTrialResult? {
    guard plan.snapshot.flow != nil else { return nil }
    var events = plan.events, missing = false, outside = false
    if !trial.payment.isEmpty {
        // Only a payment that the screen offers can be moved.
        if plan.snapshot.movable.contains(where: { $0.id == trial.payment }), let index = events.firstIndex(where: { $0.id == trial.payment }) {
            let old = events[index], date = max(plan.today, trial.movedTo)
            events[index] = .init(id: old.id, kind: old.kind, title: old.title, date: date, amount: old.amount, operation: old.operation, cautiousOnly: old.cautiousOnly)
            outside = date >= plan.snapshot.end
        } else { missing = true }
    }
    if trial.purchase > 0 {
        let date = max(plan.today, trial.purchaseDate)
        events.append(.init(id: "trial", kind: .trial, title: "Покупка для перевірки", date: date, amount: -trial.purchase))
        outside = outside || date >= plan.snapshot.end
    }
    guard let flow = finamiCashFlow(start: plan.today, opening: plan.snapshot.opening, reserve: plan.reserve, usual: plan.usual, cautious: plan.cautious,
                                    events: events, calendar: calendar) else { return nil }
    return FinamiCashTrialResult(flow: flow, paymentMissing: missing, outside: outside)
}
