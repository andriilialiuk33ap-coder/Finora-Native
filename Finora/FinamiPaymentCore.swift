import Foundation

// Removing an installment changes future planning only. Keep its original ID and paid history.
@discardableResult func finamiRemoveInstallment(_ id: String, from db: inout Database) -> Bool {
    guard let o = db.obligations.first(where: { $0.id == id && $0.kind == .installment }),
          !(db.removedInstallments ?? []).contains(where: { $0.id == id }) else {return false}
    db.removedInstallments = (db.removedInstallments ?? []) + [o]
    db.obligations.removeAll { $0.id == id }
    db.reminders?.removeAll { $0.linkedID == id }
    if var groups = db.partnerGroups {
        for index in groups.indices { groups[index].obligationIDs.removeAll { $0 == id } }
        db.partnerGroups = groups
    }
    return true
}
@discardableResult func finamiRestoreInstallment(_ id: String, into db: inout Database) -> Bool {
    guard let o = db.removedInstallments?.first(where: { $0.id == id && $0.kind == .installment }),
          !db.obligations.contains(where: { $0.id == id }) else {return false}
    db.obligations.append(o); db.removedInstallments?.removeAll { $0.id == id }
    return true
}
// Explicit matching: no amount-only automatic linkage, one recorded payment per operation.
enum FinamiPaymentMode: String, CaseIterable, Identifiable {
    case newOperation = "Створити списання", existing = "Вже є в операціях", markOnly = "Лише позначити сплаченим"
    var id: String { rawValue }
}
/// A read-only index for checkout; invalidated with the database revision.
/// It keeps the same eligibility policy as the commit path.
struct FinamiPaymentLookup {
    private struct Key: Hashable { let account: String; let amount: Int64 }
    private let operations: [Operation]
    private var byAmount: [Key: [Int]] = [:]
    private var recordsByPayment: [String: [FinamiPaidRecord]] = [:]
    private var recordsByOperation: [String: FinamiPaidRecord] = [:]
    init(operations: [Operation], records: [FinamiPaidRecord]) {
        self.operations = operations
        for i in operations.indices where finamiPaymentDebitKind(operations[i].kind) {
            let o = operations[i]
            byAmount[Key(account: o.account, amount: o.sourceMinor ?? o.amount), default: []].append(i)
        }
        for r in records {
            recordsByPayment[r.paymentID, default: []].append(r)
            if let id = r.operationID, recordsByOperation[id] == nil { recordsByOperation[id] = r }
        }
    }
    func record(for operationID: String) -> FinamiPaidRecord? { recordsByOperation[operationID] }
    func recent(paymentID: String, currency: String, amount: Int64, date: Date, days: Int = 7) -> [FinamiPaidRecord] {
        finamiRecentSubscriptionPayments(recordsByPayment[paymentID] ?? [], paymentID: paymentID, currency: currency, amount: amount, date: date, days: days)
    }
    func matches(account: String, currency: String, amount: Int64, date: Date, used: Bool, searchDays: Int = 7) -> [Operation] {
        let rows = (byAmount[Key(account: account, amount: amount)] ?? []).compactMap { i -> Operation? in
            let o = operations[i]
            return (recordsByOperation[o.id] != nil) == used ? o : nil
        }
        return finamiEligiblePaymentOperations(rows, records: [], account: account, currency: currency, amount: amount, date: date, searchDays: searchDays)
    }
    /// Unused debits of one account around a day, for the rules that need more than one amount.
    func unused(account: String, date: Date, searchDays: Int) -> [Operation] {
        let window = Double(max(7, min(90, searchDays))) * 86400
        return operations.filter { $0.account == account && recordsByOperation[$0.id] == nil && abs($0.date.timeIntervalSince(date)) <= window }
    }
}
func finamiEligiblePaymentOperations(_ operations: [Operation], records: [FinamiPaidRecord], account: String, currency: String, amount: Int64, date: Date, searchDays: Int = 7) -> [Operation] {
    let used = Set(records.compactMap(\.operationID))
    let window = Double(max(7, min(90, searchDays))) * 86400
    return operations.filter { o in
        o.account == account && finamiPaymentDebitKind(o.kind) && (currency == "UAH" || o.entryCurrency == currency) && (o.sourceMinor ?? o.amount) == amount && !used.contains(o.id) && o.date <= Date() && abs(o.date.timeIntervalSince(date)) <= window
    }.sorted { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
}
// Recently recorded subscription charges are history, not selectable debits for another cycle.
// A nearby charge is a warning, never proof that two actual payments are identical.
func finamiRecentSubscriptionPayments(_ records: [FinamiPaidRecord], paymentID: String, currency: String, amount: Int64, date: Date, days: Int = 7) -> [FinamiPaidRecord] {
    records.filter { $0.paymentID == paymentID && $0.currency == currency && $0.amount == amount && abs($0.paidDate.timeIntervalSince(date)) <= Double(days) * 86400 }
        .sorted { $0.paidDate > $1.paidDate }
}
func finamiUsedPaymentOperations(_ operations: [Operation], records: [FinamiPaidRecord], account: String, currency: String, amount: Int64, date: Date) -> [Operation] {
    let used = Set(records.compactMap(\.operationID))
    return finamiEligiblePaymentOperations(operations.filter { used.contains($0.id) }, records: [], account: account, currency: currency, amount: amount, date: date)
}
func finamiNewPaymentOperation(name: String, account: Account, currency: String, amount: Int64, date: Date, kind: Kind, rate: Decimal?, categories: [String], preferredCategory: String = "💳 Розстрочка", charged: Int64? = nil) -> Operation? {
    guard amount > 0, amount <= 1_000_000_000_000, kind == .expense || kind == .creditRepayment, ["UAH", "USD"].contains(currency), ["UAH", "USD"].contains(account.code) else { return nil }
    if account.code != currency { return finamiForeignPaymentOperation(name: name, account: account, currency: currency, amount: amount, charged: charged, date: date, kind: kind, categories: categories, preferredCategory: preferredCategory) }
    let converted: Int64
    if currency == "USD" { guard let rate, let value = fxMinor(amount, rate: rate), value > 0 else { return nil }; converted = value }
    else { guard currency == "UAH" else { return nil }; converted = amount }
    let category = kind == .expense && categories.contains(preferredCategory) ? preferredCategory : "Без категорії"
    var operation = Operation(kind: kind, amount: converted, date: date, category: category, note: name, account: account.id)
    operation.sourceMinor = amount; operation.entryCurrency = currency
    if currency == "USD" { operation.exchangeRate = rate.map(fxString) }
    return operation
}
/// A payment from an account in another currency. charged: what the bank took from it, as the person has typed it.
private func finamiForeignPaymentOperation(name: String, account: Account, currency: String, amount: Int64, charged: Int64?, date: Date, kind: Kind, categories: [String], preferredCategory: String) -> Operation? {
    guard let charged, charged > 0, charged <= 1_000_000_000_000 else { return nil }
    let category = kind == .expense && categories.contains(preferredCategory) ? preferredCategory : "Без категорії"
    var operation = Operation(kind: kind, amount: account.code == "UAH" ? charged : amount, date: date, category: category, note: name, account: account.id)
    operation.sourceMinor = charged; operation.entryCurrency = account.code
    operation.originalAmount = amount; operation.originalCurrency = currency
    if account.code == "USD" {
        // The rate of this very payment, with as many digits as the app reads.
        var exact = Decimal(amount) / Decimal(charged), rate = Decimal()
        NSDecimalRound(&rate, &exact, 8, .plain)
        guard rate > 0 else { return nil }
        operation.exchangeRate = fxString(rate)
    }
    return operation
}
func finamiAdvanceObligation(_ o: inout Obligation, scheduled: Date, amount: Int64, calendar: Calendar = .current) -> Bool {
    guard o.due == scheduled, amount > 0, o.remaining >= amount else { return false }
    // A part of this month can be paid already, then only its rest closes the month.
    guard o.nextCharge == amount else { return false }
    let remainder = o.remaining - amount
    if remainder > 0 {
        guard let next = FinamiRecurrence.nextDue(after: o.due, adding: .month, step: 1, day: o.dueDay, calendar: calendar) else { return false }
        o.dueDay = FinamiRecurrence.dayToKeep(o.dueDay, for: o.due, calendar: calendar)
        o.due = next
    }
    o.currentDuePaid = nil
    o.paid += amount
    return true
}

// A payment can only be linked to a real outgoing ledger entry. Native amounts
// are compared in the currency of the debited account, not the reporting currency.
func finamiPaymentDebitKind(_ kind: Kind) -> Bool {
    [.expense, .creditRepayment, .transfer, .movementOut, .unclassifiedDebit].contains(kind)
}
func finamiPaymentDraftMatches(_ operation: Operation, account: Account, currency: String, amount: Int64, now: Date = Date()) -> Bool {
    operation.account == account.id && account.code == currency && amount > 0 &&
    (operation.sourceMinor ?? operation.amount) == amount && operation.amount > 0 &&
    operation.date <= now && finamiPaymentDebitKind(operation.kind)
}
// Linked debits are not silently removed or changed by editing or batch deletion.
// Notes, categories and statement metadata can still be updated.
func finamiLinkedOperationsPreserved(before: Database, after: Database) -> Bool {
    let ids = Set((before.paidRecords ?? []).compactMap(\.operationID))
    guard !ids.isEmpty else { return true }
    let afterByID = Dictionary(after.operations.filter { ids.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return before.operations.filter { ids.contains($0.id) }.allSatisfy { old in
        guard let new = afterByID[old.id] else { return false }
        return old.kind == new.kind && old.account == new.account && old.destination == new.destination &&
            old.amount == new.amount && (old.sourceMinor ?? old.amount) == (new.sourceMinor ?? new.amount) &&
            (old.destinationMinor ?? old.amount) == (new.destinationMinor ?? new.amount) && old.date == new.date
    }
}

// Read-only integrity diagnostics. A deleted subscription may intentionally retain
// its payment history; only validate actual ledger links, never require a live schedule.
struct FinamiPaymentIntegrityIssue: Hashable {
    enum Kind: String { case duplicateRecord, duplicateLink, missingDebit, wrongDebit, wrongAccount, wrongAmount, wrongCurrency, invalidRecord }
    let kind: Kind
    let reference: String
    let operationID: String?
}
func finamiPaymentIntegrityIssues(operations: [Operation], accounts: [Account], records: [FinamiPaidRecord]) -> [FinamiPaymentIntegrityIssue] {
    guard !records.isEmpty else { return [] }
    let linkedIDs = Set(records.compactMap(\.operationID))
    let rows = Dictionary(operations.lazy.filter { linkedIDs.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let accountCodes = Dictionary(accounts.map { ($0.id, $0.code) }, uniquingKeysWith: { first, _ in first })
    var issues: [FinamiPaymentIntegrityIssue] = []
    var seenRecords = Set<String>(), seenLinks = Set<String>()
    for record in records {
        func add(_ kind: FinamiPaymentIntegrityIssue.Kind, reference: String? = nil) {
            issues.append(.init(kind: kind, reference: reference ?? record.id, operationID: record.operationID))
        }
        if !seenRecords.insert(record.id).inserted { add(.duplicateRecord) }
        if record.amount <= 0 || record.amount > 1_000_000_000_000 || !["UAH", "USD"].contains(record.currency) { add(.invalidRecord) }
        else if (record.chargedAmount == nil) != (record.chargedCurrency == nil) || (record.chargedAmount ?? 1) <= 0 || (record.chargedCurrency == record.currency && record.chargedAmount == record.amount) { add(.invalidRecord) }
        guard let id = record.operationID else { continue } // mark-only payment
        if !seenLinks.insert(id).inserted { add(.duplicateLink, reference: id) }
        guard let debit = rows[id] else { add(.missingDebit); continue }
        if !finamiPaymentDebitKind(debit.kind) { add(.wrongDebit) }
        if record.accountID != debit.account { add(.wrongAccount) }
        if (debit.sourceMinor ?? debit.amount) != (record.chargedAmount ?? record.amount) { add(.wrongAmount) }
        if accountCodes[debit.account] != (record.chargedCurrency ?? record.currency) { add(.wrongCurrency) }
    }
    return issues
}
// Allow old inconsistencies to remain visible and repairable; reject newly introduced
// problems, including an increase in repeated links. Do not silently rewrite history.
func finamiPaymentIntegrityPreserved(beforeOperations: [Operation], beforeAccounts: [Account], beforeRecords: [FinamiPaidRecord], afterOperations: [Operation], afterAccounts: [Account], afterRecords: [FinamiPaidRecord]) -> Bool {
    let after = finamiPaymentIntegrityIssues(operations: afterOperations, accounts: afterAccounts, records: afterRecords)
    guard !after.isEmpty else { return true }
    let before = finamiPaymentIntegrityIssues(operations: beforeOperations, accounts: beforeAccounts, records: beforeRecords)
    var allowance: [FinamiPaymentIntegrityIssue: Int] = [:]
    for issue in before { allowance[issue, default: 0] += 1 }
    for issue in after {
        guard let count = allowance[issue], count > 0 else { return false }
        allowance[issue] = count - 1
    }
    return true
}

// Count the same last charge as finamiPlannedOccurrences, without constructing up to 600 dates in a view.
func finamiTermCount(_ remaining: Int64, first: Int64, monthly: Int64, payments: Int64) -> Int64 {
    guard remaining > 0, first > 0, monthly > 0 else { return 0 }
    guard remaining > first else { return 1 }
    let rest = remaining - first, tail = rest % monthly
    return 1 + rest / monthly + (tail == 0 || finamiRoundingTail(tail, monthly: monthly, payments: payments) ? 0 : 1)
}

func finamiTermMonthly(target: Int64, left: Int64, count: Int64, entered: Int64? = nil, known: Int? = nil) -> Int64? {
    guard count > 0, count <= 600, left >= count, left <= target, target <= 1_000_000_000_000 else { return nil }
    let lower = left / count
    for m in entered.map({ [$0] }) ?? [lower, lower + 1] where m > 0 && m <= left && (count != 1 || m == left) {
        let n = finamiRoundingPayments(target: target, monthly: m, known: known)
        if finamiTermCount(left, first: m, monthly: m, payments: n) == count { return m }
    }
    return nil
}

extension Obligation {
    var estimatedTerms: Int64 {
        finamiTermCount(remaining, first: nextCharge, monthly: monthly, payments: roundingPayments)
    }
    func canAdjustLast(_ sum: Int64) -> Bool {
        guard kind == .installment, confirmedSchedule == nil, remaining > 0, sum > 0, sum != remaining,
              sum <= 1_000_000_000_000 - paid, estimatedTerms == 1 else { return false }
        return finamiRoundingTail(abs(remaining - sum), monthly: monthly, payments: roundingPayments)
    }
    func smallMonthlyGap(_ sum: Int64) -> Bool {
        guard kind == .installment, confirmedSchedule == nil, sum > 0, sum < nextCharge, estimatedTerms > 1 else { return false }
        return finamiRoundingTail(nextCharge - sum, monthly: monthly, payments: estimatedTerms)
            && finamiTermCount(remaining - sum, first: monthly, monthly: monthly, payments: roundingPayments) == estimatedTerms - 1
    }
    func needsTermChoice(_ sum: Int64) -> Bool {
        kind == .installment && confirmedSchedule == nil && sum > 0 && sum < nextCharge
            && estimatedTerms > 1 && !smallMonthlyGap(sum)
    }
    func revisedMonthly(_ sum: Int64) -> Int64? {
        guard sum > 0, sum < remaining, confirmedSchedule == nil else { return nil }
        return finamiTermMonthly(target: target, left: remaining - sum, count: estimatedTerms - 1, known: bankContractSnapshot?.paymentCount)
    }
}

// The first occurrence can be partially paid. Extra principal reduces remaining debt,
// but never pretends that the bank waived or moved multiple due dates.
func finamiApplyInstallment(_ o: inout Obligation, scheduled: Date, amount: Int64, closesRounding: Bool = false, wholeMonth: Bool? = nil, calendar: Calendar = .current) -> Bool {
    guard o.kind == .installment, o.due == scheduled, amount > 0, o.nextCharge > 0 else { return false }
    if closesRounding && o.canAdjustLast(amount) {
        o.target = o.paid + amount; o.paid = o.target; o.currentDuePaid = nil
        return true
    }
    guard amount <= o.remaining else { return false }
    let keepPlan = o.smallMonthlyGap(amount)
    if keepPlan || (wholeMonth == true && o.needsTermChoice(amount)) {
        guard let monthly = keepPlan ? Optional(o.monthly) : o.revisedMonthly(amount),
              let next = FinamiRecurrence.nextDue(after: o.due, adding: .month, step: 1, day: o.dueDay, calendar: calendar) else { return false }
        o.dueDay = FinamiRecurrence.dayToKeep(o.dueDay, for: o.due, calendar: calendar)
        o.monthly = monthly; o.due = next; o.paid += amount; o.currentDuePaid = nil
        return true
    }
    let due = o.nextCharge
    if var rows = o.confirmedSchedule {
        guard o.confirmedScheduleValid, !rows.isEmpty, amount <= due || amount == o.remaining else { return false }
        // Other excess payments need a new bank schedule; never invent an allocation.
        if amount == o.remaining { rows.removeAll() }
        else if amount == due { rows.removeFirst() }
        else { rows[0].amount -= amount }
        o.paid += amount
        o.confirmedSchedule = rows
        if let first = rows.first { o.due = first.date }
        return true
    }
    let settled = o.settles(amount)
    if settled, closesRounding { o.paid = o.target; o.currentDuePaid = nil; return true }
    // Without a monthly amount there is no part of a month to remember: the debt is smaller and its date stays.
    if amount < due, !settled { o.currentDuePaid = o.monthly > 0 ? max(0,o.currentDuePaid ?? 0) + amount : nil }
    else {
        if o.remaining > amount {
            guard let next = FinamiRecurrence.nextDue(after: o.due, adding: .month, step: 1, day: o.dueDay, calendar: calendar) else { return false }
            o.dueDay = FinamiRecurrence.dayToKeep(o.dueDay, for: o.due, calendar: calendar)
            o.due = next
        }
        o.currentDuePaid=nil
    }
    o.paid += amount; return true
}
/// The paid part of an installment in its editor, where the debt that is left is typed. Only a new installment can leave
/// it empty: nothing is paid yet. A typed zero means a settled one. nil: it cannot be saved.
func finamiInstallmentPaid(target: Int64?, remaining: Int64?, isEmpty: Bool, isNew: Bool) -> Int64? {
    guard let target, target >= 0 else { return nil }
    if isEmpty { return isNew ? 0 : nil }
    guard let remaining, remaining >= 0, remaining <= target else { return nil }
    return target - remaining
}
/// A payment entered in the editor of a contract. A part of the monthly amount keeps the date and is remembered; the
/// whole amount, or more, closes one month.
func finamiApplyEditorPayment(_ o: inout Obligation, amount: Int64, closesRounding: Bool = false, wholeMonth: Bool? = nil, calendar: Calendar = .current) -> Bool {
    if o.kind == .installment, o.confirmedSchedule == nil,
       o.canAdjustLast(amount) || o.needsTermChoice(amount) || o.smallMonthlyGap(amount) {
        return finamiApplyInstallment(&o, scheduled: o.due, amount: amount, closesRounding: closesRounding, wholeMonth: wholeMonth, calendar: calendar)
    }
    guard amount > 0, amount <= o.remaining, o.confirmedSchedule == nil else { return false }
    let scheduled = [.owe, .recurring, .installment].contains(o.kind)
    let settled = o.settles(amount)
    if scheduled, settled, closesRounding { o.paid = o.target; o.currentDuePaid = nil; return true }
    if scheduled, o.monthly > 0, amount < o.nextCharge, !settled {
        o.currentDuePaid = max(0, o.currentDuePaid ?? 0) + amount
    } else {
        // A debt without a monthly amount has one date for the whole sum.
        if scheduled, amount < o.remaining, o.monthly > 0 || o.kind != .owe {
            guard let next = FinamiRecurrence.nextDue(after: o.due, adding: .month, step: 1, day: o.dueDay, calendar: calendar) else { return false }
            o.dueDay = FinamiRecurrence.dayToKeep(o.dueDay, for: o.due, calendar: calendar)
            o.due = next
        }
        o.currentDuePaid = nil
    }
    o.paid += amount
    return true
}
func finamiSafeProgressFraction(paid: Int64, target: Int64, masked: Bool) -> Double {
    guard !masked, paid > 0, target > 0 else { return 0 }
    return min(1, Double(paid) / Double(target))
}
