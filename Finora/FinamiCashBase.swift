import Foundation

// Collecting the data for Cash Flow. It used to be a part of Store, so it blocked the main thread, could not be cancelled
// and had no tests. Store now only passes the data, and everything else happens here.

/// A scheduled purchase whose earlier dates can be recognized in the journal. Loan payments are not expenses of the journal.
struct FinamiCashRegular {
    let id: String
    let name: String
    // The first unpaid date.
    let date: Date
    let amount: Int64
    let currency: String
    let component: Calendar.Component
    let step: Int
    let day: Int?
    let purpose: FinamiCashRecord.Purpose
}
/// The dates of its schedule in the given time, before and after the first unpaid one.
func finamiRegularDates(_ payment: FinamiCashRegular, from start: Date, until end: Date, calendar: Calendar = .current) -> [Date] {
    guard payment.step > 0, FinamiRecurrence.valid(payment.date), FinamiRecurrence.valid(start), FinamiRecurrence.valid(end) else { return [] }
    func date(_ index: Int) -> Date? {
        FinamiRecurrence.period(index, from: payment.date, adding: payment.component, step: payment.step, day: payment.day, calendar: calendar)
    }
    var result: [Date] = [], earlier = -1
    while earlier > -1_000, let moment = date(earlier), moment >= start {
        if moment < end { result.append(moment) }
        earlier -= 1
    }
    if var later = FinamiRecurrence.firstPeriod(from: payment.date, adding: payment.component, step: payment.step, day: payment.day, notBefore: start, calendar: calendar) {
        while result.count < 1_000, let moment = date(later), moment < end {
            result.append(moment)
            later += 1
        }
    }
    return result
}
/// Copied once on the main thread. Arrays share their storage with the database.
struct FinamiCashSource {
    let accounts: [Account]
    let operations: [Operation]
    let ledger: FinamiLedgerIndex
    // Operations that are already linked to payments.
    let linked: Set<String>
    let regular: [FinamiCashRegular]
    let rate: Decimal?
    let schedule: Bool
    let now: Date
}
/// nil: it cannot be converted. Nothing is nothing in any currency, so an empty account never makes a forecast incomplete.
func finamiCashValue(_ amount: Int64, _ code: String, rate: Decimal?) -> Int64? {
    if code == "UAH" || amount == 0 { return amount }
    return code == "USD" ? rate.flatMap { fxMinor(amount, rate: $0) } : nil
}
/// "Оплата", "переказ" and similar words do not say what was paid.
func finamiCashName(_ key: String) -> String { finamiLearnableMerchant(key) ? key : "" }
/// Only an exact type says what an operation was for. A transfer or an unclassified debit can be anything.
func finamiCashPurpose(_ kind: Kind) -> FinamiCashRecord.Purpose {
    switch kind {
    case .expense: return .purchase
    case .creditRepayment: return .repayment
    default: return .unknown
    }
}
/// nil only when it was cancelled.
func finamiCashBase(_ source: FinamiCashSource, calendar: Calendar = .current, isCancelled: () -> Bool = { false }) -> FinamiCashBase? {
    let rate = source.rate, linked = source.linked
    let today = calendar.startOfDay(for: source.now)
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
    let end = calendar.date(byAdding: .day, value: 366, to: today) ?? tomorrow
    let cutoff = tomorrow.addingTimeInterval(-0.001)

    var accounts: [Account] = [], balances: [String: Int64] = [:], opening: Int64 = 0, unknown = 0
    for account in source.accounts where account.excludedFromTotals != true {
        if isCancelled() { return nil }
        let net = source.ledger.balanceAt(account, date: cutoff)
        guard let value = finamiCashValue(max(0, net), account.code, rate: rate) else {
            unknown += 1
            continue
        }
        accounts.append(account)
        balances[account.id] = net
        opening += value
    }
    let ids = Set(accounts.map(\.id))
    let codes = Dictionary(accounts.map { ($0.id, $0.code) }, uniquingKeysWith: { first, _ in first })
    func later(_ date: Date) -> Bool { date > cutoff && date < end }

    var own: [Operation] = [], future: [Operation] = []
    for (number, operation) in source.operations.enumerated() {
        if number % 1_024 == 0, isCancelled() { return nil }
        let outgoing = ids.contains(operation.account)
        if outgoing { own.append(operation) }
        guard outgoing || (operation.kind == .transfer && ids.contains(operation.destination)) else { continue }
        if later(operation.date) || (operation.groupedBankParts ?? []).contains(where: { later($0.date) }) { future.append(operation) }
    }
    let recorded = finamiRecordedEvents(accounts: accounts, balances: balances, operations: future, after: cutoff, calendar: calendar, isCancelled: isCancelled,
                                        title: { $0.note.isEmpty ? $0.displayKindTitle : finamiMerchantDisplay($0.note) },
                                        own: { finamiCashValue($0, $1.code, rate: rate) })
    if isCancelled() { return nil }

    let start = calendar.date(byAdding: .day, value: -181, to: today) ?? today
    var keys: [String: String] = [:]
    func key(_ note: String) -> String {
        if let known = keys[note] { return known }
        let value = finamiMerchantKey(note)
        keys[note] = value
        return value
    }
    // The forecast adds scheduled payments separately, so they are not a part of ordinary spending. A linked operation
    // certainly is such a payment. Another one needs the same whole name, amount and currency and a date near the
    // schedule, and every date takes one operation. The shop alone says nothing: it also sells ordinary things.
    var certain = Set<String>(), excluded = Set<String>(), steps = 0
    if source.schedule {
        struct Price: Hashable { let currency: String; let amount: Int64 }
        var items: [FinamiCashRecord] = [], prices = Set<Price>()
        for payment in source.regular where payment.amount > 0 && (payment.purpose == .purchase || payment.purpose == .either) {
            if isCancelled() { return nil }
            let name = finamiCashName(key(payment.name))
            guard !name.isEmpty else { continue }
            prices.insert(Price(currency: payment.currency, amount: payment.amount))
            let from = start.addingTimeInterval(-4 * 86_400), until = tomorrow.addingTimeInterval(4 * 86_400)
            for (number, date) in finamiRegularDates(payment, from: from, until: until, calendar: calendar).enumerated() {
                items.append(.init(id: payment.id + "|" + String(number), date: date, amount: payment.amount, currency: payment.currency, name: name, purpose: payment.purpose))
            }
        }
        var records: [FinamiCashRecord] = []
        for operation in own where operation.kind == .expense {
            steps += 1
            if steps % 64 == 0, isCancelled() { return nil }
            if linked.contains(operation.id) { certain.insert(operation.id); continue }
            let amount = operation.sourceMinor ?? operation.amount
            // Only a possible payment needs its name, which takes several regular expressions.
            guard operation.date >= start, operation.date < tomorrow, let code = codes[operation.account] else { continue }
            let foreign = FinamiForeignAmount(operation, account: code)
            guard prices.contains(Price(currency: code, amount: amount)) || foreign.map({ prices.contains(Price(currency: $0.currency, amount: $0.amount)) }) == true else { continue }
            records.append(.init(id: operation.id, date: operation.date, amount: amount, currency: code, name: finamiCashName(key(operation.note)), purpose: .purchase, foreign: foreign))
        }
        guard let pairs = finamiCashPairs(items, in: records, days: 3, calendar: calendar, isCancelled: isCancelled) else { return nil }
        excluded = certain.union(pairs.filter(\.confirmed).map(\.record))
    }
    let live = Dictionary(future.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    // Only the part that really leaves own money can replace ordinary spending.
    let expenses = recorded.events.flatMap { event -> [FinamiCashExpense] in
        guard event.amount < 0, let id = event.operation, !excluded.contains(id), let operation = live[id], operation.expenseValue > 0 else { return [] }
        return operation.shares(upTo: -event.amount).map { FinamiCashExpense(date: event.date, category: $0.category, amount: $0.amount, operation: id) }
    }
    let spentToday = own.reduce(Int64(0)) { $1.date >= today && $1.date < tomorrow && !excluded.contains($1.id) ? $0 + $1.expenseValue : $0 }

    let recent = calendar.date(byAdding: .day, value: -62, to: today) ?? today
    let arrivedFrom = calendar.date(byAdding: .day, value: -5, to: today) ?? today
    var debits: [FinamiCashRecord] = [], incomes: [FinamiCashRecord] = []
    // Moving money between own accounts pays for nothing, also when an account is outside the totals.
    let inner = Set(source.accounts.filter { !$0.isCredit }.map(\.id))
    for operation in own where operation.date >= recent && operation.date < end {
        steps += 1
        if steps % 64 == 0, isCancelled() { return nil }
        if operation.kind == .transfer && inner.contains(operation.destination) { continue }
        if finamiPaymentDebitKind(operation.kind), !linked.contains(operation.id), let code = codes[operation.account] {
            debits.append(.init(id: operation.id, date: operation.date, amount: operation.sourceMinor ?? operation.amount, currency: code,
                                name: finamiCashName(key(operation.note)),
                                contract: FinamiContractIdentity(bank: operation.sourceBank, suffix: operation.creditContractSuffix),
                                purpose: finamiCashPurpose(operation.kind), foreign: FinamiForeignAmount(operation, account: code)))
        } else if [.income, .receipt, .unclassifiedCredit].contains(operation.kind), operation.date >= arrivedFrom {
            incomes.append(.init(id: operation.id, date: operation.date, amount: operation.amount, currency: "UAH"))
        }
    }
    if isCancelled() { return nil }
    let ordinary = FinamiAssistant.ordinarySpending(own, excluding: excluded, now: source.now, calendar: calendar, isCancelled: isCancelled)
    if isCancelled() { return nil }
    // Without certainty, the cautious forecast keeps an operation in ordinary spending and also counts its scheduled payment.
    let careful = certain == excluded ? ordinary
        : FinamiAssistant.ordinarySpending(own, excluding: certain, now: source.now, calendar: calendar, isCancelled: isCancelled)
    if isCancelled() { return nil }
    return FinamiCashBase(today: today, tomorrow: tomorrow, opening: opening, recorded: recorded.events, expenses: expenses, debits: debits, incomes: incomes,
                          ordinary: ordinary, careful: careful, spentToday: max(0, spentToday), unknown: unknown, unknownDays: recorded.unknown)
}

/// What is known about contracts: the typed bank and digits, and the operations that are already linked to payments.
struct FinamiCashContracts {
    let typed: [(id: String, identity: FinamiContractIdentity)]
    // The payment of every linked operation.
    let payments: [String: String]
    let operations: [Operation]
    func resolved() -> [String: FinamiContractIdentity] {
        let links = operations.compactMap { operation -> (id: String, identity: FinamiContractIdentity)? in
            guard operation.creditContractSuffix != nil, let payment = payments[operation.id] else { return nil }
            return (id: payment, identity: FinamiContractIdentity(bank: operation.sourceBank, suffix: operation.creditContractSuffix))
        }
        return finamiDistinctContracts(typed, links: links)
    }
}

/// One complete calculation. It can run anywhere and stop at any moment.
struct FinamiCashWork {
    enum Start {
        case base(FinamiCashBase)
        case source(FinamiCashSource)
    }
    struct Result {
        let base: FinamiCashBase
        let plan: FinamiCashPlan
    }
    let start: Start
    // nil: at least one schedule could not be calculated completely.
    let due: [FinamiCashDue]?
    let settings: ForecastPreferences
    // nil: the payments already have their contracts.
    var contracts: FinamiCashContracts? = nil

    private var prepared: [FinamiCashDue]? {
        guard let due, !due.isEmpty, let contracts else { return due }
        let known = contracts.resolved()
        return due.map { item in
            var item = item
            item.record.contract = known[item.payment] ?? .empty
            return item
        }
    }
    /// nil only when it was cancelled.
    func run(calendar: Calendar = .current, isCancelled: () -> Bool = { false }) -> Result? {
        let base: FinamiCashBase
        switch start {
        case .base(let value): base = value
        case .source(let source):
            guard let value = finamiCashBase(source, calendar: calendar, isCancelled: isCancelled) else { return nil }
            base = value
        }
        guard let plan = finamiCashPlan(.init(base: base, due: prepared, settings: settings), calendar: calendar, isCancelled: isCancelled) else { return nil }
        return Result(base: base, plan: plan)
    }
}
