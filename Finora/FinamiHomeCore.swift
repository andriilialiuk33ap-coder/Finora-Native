import Foundation

// Derived values of the «Потік» and «Модулі» home screens. Nothing here changes the ledger or needs Store or SwiftUI.

/// The calendar month of one day.
struct FinamiHomeMonth: Equatable {
    let start: Date
    let end: Date
    let today: Date
    let tomorrow: Date
    let day: Int
    let days: Int
    // Empty cells before the first day. Weeks start on Monday.
    let leading: Int

    init?(_ now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        guard let interval = calendar.dateInterval(of: .month, for: now), let days = calendar.range(of: .day, in: .month, for: now)?.count,
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        self.start = interval.start
        self.end = interval.end
        self.today = today
        self.tomorrow = tomorrow
        self.day = calendar.component(.day, from: now)
        self.days = days
        self.leading = (calendar.component(.weekday, from: interval.start) + 5) % 7
    }
    /// Today is included.
    var daysLeft: Int { max(1, days - day + 1) }
    var lastDay: Date { end.addingTimeInterval(-1) }
    func date(_ day: Int, calendar: Calendar = .current) -> Date? { calendar.date(byAdding: .day, value: day - 1, to: start) }
    /// The ends of all days until today. It is the same moment as in Cash Flow.
    func ends(calendar: Calendar = .current) -> [Date] {
        (1...max(1, day)).compactMap { date($0 + 1, calendar: calendar)?.addingTimeInterval(-0.001) }
    }
}

// MARK: Own money on every day

extension FinamiLedgerIndex {
    /// The same as balanceAt for each moment, but with one more pass instead of one for every moment.
    /// moments: the earliest first.
    func balances(_ account: Account, at moments: [Date]) -> [Int64] {
        guard let first = moments.first, let last = moments.last else { return [] }
        var changes = Array(repeating: Int64(0), count: moments.count)
        for operation in history(account.id) {
            let dates = [operation.date] + (operation.groupedBankParts ?? []).map(\.date)
            let places = Set(dates.filter { $0 > first && $0 <= last }.compactMap { date in moments.firstIndex { $0 >= date } })
            for place in places where place > 0 {
                changes[place] += Self.movement(operation, account: account.id, after: moments[place - 1], until: moments[place])
            }
        }
        var balance = balanceAt(account, date: first)
        return changes.map { change in
            balance += change
            return balance
        }
    }
}
struct FinamiOwnHistory: Equatable {
    // Own money in hryvnia at the end of every day until today.
    let values: [Int64]
    // Accounts without a known value in hryvnia. They are in none of the values, so the values must not be shown.
    let unknown: Int
    // Some values are in another currency. Earlier days use the current rate too.
    var converted = false
    var isComplete: Bool { unknown == 0 }
    /// nil: there is nothing to explain.
    var note: String? {
        if !isComplete { return "Залишки за минулі дні не показано: немає курсу для частини коштів." }
        return converted ? "Залишки за минулі дні перераховано за поточним курсом." : nil
    }
}
/// accounts: only those in the totals. Credit is never own money. nil only when it was cancelled.
func finamiOwnHistory(ledger: FinamiLedgerIndex, accounts: [Account], moments: [Date], rate: Decimal?, isCancelled: () -> Bool = { false }) -> FinamiOwnHistory? {
    var values = Array(repeating: Int64(0), count: moments.count), unknown = 0, converted = false
    for account in accounts {
        if isCancelled() { return nil }
        let own = ledger.balances(account, at: moments).map { finamiCashValue(max(0, $0), account.code, rate: rate) }
        let known = own.compactMap { $0 }
        guard known.count == own.count else { unknown += 1; continue }
        if account.code != "UAH" && known.contains(where: { $0 != 0 }) { converted = true }
        for (index, value) in known.enumerated() { values[index] += value }
    }
    return FinamiOwnHistory(values: values, unknown: unknown, converted: converted)
}

// MARK: Until the end of the month

/// Cash Flow until the end of the month with scheduled payments and recorded operations only. Daily spending and
/// expected income are not a part of it, and the screens say so.
func finamiMonthScenario(_ month: FinamiHomeMonth) -> ForecastPreferences {
    ForecastPreferences(days: month.daysLeft, daily: 0, includeSchedule: true, incomes: [], weekend: 0, spendingFromHistory: false)
}
struct FinamiHomePlan: Equatable {
    struct Row: Identifiable, Equatable {
        let event: FinamiCashEvent
        // Own money after this event.
        let balance: Int64
        var id: String { event.id }
        var isPayment: Bool { event.kind == .payment || event.kind == .overdue }
    }
    // At the end of today, before missed payments. Operations with a later date are not in it.
    let opening: Int64
    let closing: Int64
    let rows: [Row]
    // The ends of today and of all later days.
    let days: [Int64]
    // Unpaid dates without a known value in hryvnia. They are in no balance, but they stay in the list.
    let unpriced: Set<String>
    // Accounts and recorded operations without a known value. This has nothing to do with payments.
    let unknownMoney: Int
    var isComplete: Bool { unpriced.isEmpty && unknownMoney == 0 }

    /// nil: another day or month, or no complete forecast. A part of it would look like a correct balance.
    init?(_ plan: FinamiCashPlan, month: FinamiHomeMonth) {
        guard plan.today == month.today, plan.snapshot.end == month.end, let line = plan.snapshot.flow?.usual,
              line.result.days.count == month.daysLeft else { return nil }
        var balance = plan.snapshot.opening, rows: [Row] = []
        for step in line.steps {
            for event in step.events {
                let (next, overflow) = balance.addingReportingOverflow(event.amount)
                guard !overflow else { return nil }
                balance = next
                rows.append(Row(event: event, balance: next))
            }
        }
        guard balance == line.result.closing else { return nil }
        self.opening = plan.snapshot.opening
        self.closing = balance
        self.rows = rows
        self.days = line.result.days.map(\.balance)
        self.unpriced = Set(plan.snapshot.unpriced)
        self.unknownMoney = max(0, plan.snapshot.unknown - plan.snapshot.unpriced.count - plan.snapshot.unpricedRecorded)
    }
    /// What the closing balance includes. An empty text: nothing changes.
    var reason: String {
        if rows.isEmpty { return "" }
        let payments = rows.filter { $0.isPayment }.count
        return payments == rows.count ? finamiAfterPayments(payments) : "після платежів і записаних операцій"
    }
    /// What the closing balance does not include. Payments and other money are named separately.
    var missing: String? {
        var parts: [String] = []
        if !unpriced.isEmpty { parts.append("Без курсу не враховано платежів: \(unpriced.count).") }
        if unknownMoney > 0 { parts.append("Частину рахунків або операцій не переведено в гривні.") }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}
/// "після 1 платежу", "після 3 платежів".
func finamiAfterPayments(_ count: Int) -> String {
    "після \(count) " + (count % 10 == 1 && count % 100 != 11 ? "платежу" : "платежів")
}

/// One unpaid date of a payment, in its own currency.
struct FinamiHomeDue: Equatable {
    let id: String
    let title: String
    let date: Date
    let amount: Int64
    let currency: String
}
/// A payment or a recorded operation until the end of the month.
struct FinamiHomeItem: Identifiable, Equatable {
    let id: String
    let title: String
    // A missed payment is expected today.
    let date: Date
    // Already signed.
    let amount: Int64
    let currency: String
    // From another currency at the current rate.
    let converted: Bool
    // Own money after it. nil: something before it or the item itself has no known value.
    let balance: Int64?
    let late: Bool
    // Exactly one of them, except for a payment that is not in the schedule any more.
    let due: String?
    let operation: String?
    let isPayment: Bool
}
/// due: every unpaid date until the end of the month, not only the nearest one of each payment. Without a plan, for example
/// with hidden amounts, the result is all these dates. A plan leaves out the payments that the journal confirms and adds
/// balances and recorded operations. A payment without a rate is never lost.
func finamiHomeItems(_ plan: FinamiHomePlan?, due: [FinamiHomeDue], today: Date, calendar: Calendar = .current) -> [FinamiHomeItem] {
    let dates = due.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
    func item(_ due: FinamiHomeDue) -> FinamiHomeItem {
        let late = due.date < today
        return FinamiHomeItem(id: "payment-" + due.id, title: due.title, date: late ? today : due.date, amount: -due.amount, currency: due.currency,
                              converted: false, balance: nil, late: late, due: due.id, operation: nil, isPayment: true)
    }
    guard let plan else { return dates.map { item($0) } }
    let known = Dictionary(dates.map { ("payment-" + $0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var waiting = dates.filter { plan.unpriced.contains($0.id) }.map { item($0) }[...]
    var result: [FinamiHomeItem] = [], complete = plan.unknownMoney == 0
    for row in plan.rows {
        let event = row.event, day = calendar.startOfDay(for: event.date)
        // Before everything else of its day, so no later balance looks complete.
        while let next = waiting.first, calendar.startOfDay(for: next.date) <= day {
            result.append(next)
            waiting.removeFirst()
            complete = false
        }
        let source = row.isPayment ? known[event.id] : nil
        let foreign = source.map { $0.currency != "UAH" } ?? false
        result.append(FinamiHomeItem(id: event.id, title: event.title, date: event.date, amount: event.amount, currency: "UAH", converted: foreign,
                                     balance: complete ? row.balance : nil, late: event.kind == .overdue, due: source?.id,
                                     operation: event.operation, isPayment: row.isPayment))
    }
    result.append(contentsOf: waiting)
    return result
}
/// Everything that is still to be paid. Amounts without a rate stay in their own currency. nil: a sum would overflow.
func finamiPaymentTotals(_ items: [FinamiHomeItem]) -> [String: Int64]? {
    var result: [String: Int64] = [:]
    for item in items where item.isPayment {
        let (sum, overflow) = (result[item.currency] ?? 0).subtractingReportingOverflow(item.amount)
        guard !overflow else { return nil }
        result[item.currency] = sum
    }
    return result
}
/// "300 ₴ + 20 USD". Hryvnia is first.
func finamiTotalsText(_ totals: [String: Int64], money: (Int64, String) -> String) -> String {
    let codes = totals.keys.sorted { first, second in
        if first == "UAH" || second == "UAH" { return first == "UAH" && second != "UAH" }
        return first < second
    }
    return codes.isEmpty ? money(0, "UAH") : codes.map { money(totals[$0] ?? 0, $0) }.joined(separator: " + ")
}

// MARK: Hidden amounts

/// The order of categories is also information about amounts.
let finamiHiddenCategoriesText = "Частину сум приховано, тому категорії не порівнюються."

/// What is left of the monthly budget, in words and as an amount.
struct FinamiBudgetFigure: Equatable {
    let title: String
    let amount: Int64
    let budget: Int64
    let fraction: Double
    private init(title: String, amount: Int64, budget: Int64, fraction: Double) {
        self.title = title
        self.amount = amount
        self.budget = budget
        self.fraction = fraction
    }
    /// For hidden amounts. All other titles say something about them.
    static let hidden = FinamiBudgetFigure(title: "Місячний бюджет", amount: 0, budget: 0, fraction: 0)
    /// Only for visible amounts. nil: there is no budget.
    init?(_ limit: FinamiDailyLimit?) {
        guard let limit else { return nil }
        let title: String, amount: Int64
        if limit.remaining >= 0 {
            title = "Лишилося в бюджеті"
            amount = limit.remaining
        } else if limit.overspent {
            title = "Бюджет перевищено"
            amount = limit.spent - limit.budget
        } else {
            title = "Із запланованим не вистачить"
            amount = -limit.remaining
        }
        self.init(title: title, amount: amount, budget: limit.budget, fraction: min(1, max(0, Double(limit.remaining) / Double(limit.budget))))
    }
}

// MARK: Spending of the month

/// Net spending of every day until today. Refunds can make a day negative. Later operations are only planned.
func finamiDaySpending(_ operations: [Operation], month: FinamiHomeMonth, calendar: Calendar = .current) -> [Int64] {
    var result = Array(repeating: Int64(0), count: max(1, month.day))
    for operation in operations where operation.date >= month.start && operation.date < month.tomorrow {
        let index = calendar.component(.day, from: operation.date) - 1
        if result.indices.contains(index) { result[index] += operation.expenseValue }
    }
    return result
}
/// Four rounded limits between five colours. They follow the usual day of this month, so the map is useful with any
/// amounts. Empty: nothing was spent.
func finamiHeatLimits(_ days: [Int64]) -> [Int64] {
    let spent = days.filter { $0 > 0 }
    guard !spent.isEmpty else { return [] }
    let average = spent.reduce(0, +) / Int64(spent.count)
    var unit: Int64 = 1
    while unit <= average / 100 { unit *= 10 }
    var result: [Int64] = []
    for share: Int64 in [4, 8, 12, 20] {
        let value = (average * share / 10 + unit / 2) / unit * unit
        result.append(max(value, (result.last ?? 0) + 1))
    }
    return result
}
/// 0: nothing was spent. 1...5: the colours.
func finamiHeatLevel(_ amount: Int64, limits: [Int64]) -> Int {
    guard amount > 0, !limits.isEmpty else { return 0 }
    return 1 + limits.filter { amount >= $0 }.count
}

/// Where the money of the month went.
struct FinamiMonthParts: Equatable {
    struct Part: Identifiable, Equatable {
        let title: String
        let amount: Int64
        // More than one: the rest of the categories together.
        let categories: Int
        // A category can have any name, so every kind of part has its own prefix.
        var id: String { categories == 1 ? "category|" + title : "rest|" }
    }
    static let remainderID = "remainder|"
    let income: Int64
    let spent: Int64
    let parts: [Part]

    /// operations: until the end of today.
    init(_ operations: [Operation], shown: Int = 2) {
        let metrics = FinamiDashboardMetrics(operations: operations)
        let all = metrics.categories
        // One more category never becomes "the rest" alone.
        let count = all.count <= shown + 1 ? all.count : shown
        var parts = all.prefix(count).map { Part(title: $0.key, amount: $0.value, categories: 1) }
        let rest = all.dropFirst(count)
        if !rest.isEmpty { parts.append(Part(title: "Решта", amount: rest.reduce(0) { $0 + $1.value }, categories: rest.count)) }
        self.income = metrics.income
        self.spent = metrics.expense
        self.parts = parts
    }
    var remainder: Int64 { income - spent }
    /// A refund from an earlier month can make the categories larger than all spending. Then nothing can be drawn.
    var isExact: Bool { spent > 0 && parts.reduce(0) { $0 + $1.amount } == spent }
}
