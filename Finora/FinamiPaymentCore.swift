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
    func recent(paymentID: String, currency: String, amount: Int64, date: Date) -> [FinamiPaidRecord] {
        finamiRecentSubscriptionPayments(recordsByPayment[paymentID] ?? [], paymentID: paymentID, currency: currency, amount: amount, date: date)
    }
    func matches(account: String, currency: String, amount: Int64, date: Date, used: Bool, searchDays: Int = 7) -> [Operation] {
        let rows = (byAmount[Key(account: account, amount: amount)] ?? []).compactMap { i -> Operation? in
            let o = operations[i]
            return (recordsByOperation[o.id] != nil) == used ? o : nil
        }
        return finamiEligiblePaymentOperations(rows, records: [], account: account, currency: currency, amount: amount, date: date, searchDays: searchDays)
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
func finamiRecentSubscriptionPayments(_ records: [FinamiPaidRecord], paymentID: String, currency: String, amount: Int64, date: Date) -> [FinamiPaidRecord] {
    records.filter { $0.paymentID == paymentID && $0.currency == currency && $0.amount == amount && abs($0.paidDate.timeIntervalSince(date)) <= 7 * 86400 }
        .sorted { $0.paidDate > $1.paidDate }
}
func finamiUsedPaymentOperations(_ operations: [Operation], records: [FinamiPaidRecord], account: String, currency: String, amount: Int64, date: Date) -> [Operation] {
    let used = Set(records.compactMap(\.operationID))
    return finamiEligiblePaymentOperations(operations.filter { used.contains($0.id) }, records: [], account: account, currency: currency, amount: amount, date: date)
}
func finamiNewPaymentOperation(name: String, account: Account, currency: String, amount: Int64, date: Date, kind: Kind, rate: Decimal?, categories: [String], preferredCategory: String = "💳 Розстрочка") -> Operation? {
    guard amount > 0, amount <= 1_000_000_000_000, account.code == currency, kind == .expense || kind == .creditRepayment else { return nil }
    let converted: Int64
    if currency == "USD" { guard let rate, let value = fxMinor(amount, rate: rate), value > 0 else { return nil }; converted = value }
    else { guard currency == "UAH" else { return nil }; converted = amount }
    let category = kind == .expense && categories.contains(preferredCategory) ? preferredCategory : "Без категорії"
    var operation = Operation(kind: kind, amount: converted, date: date, category: category, note: name, account: account.id)
    operation.sourceMinor = amount; operation.entryCurrency = currency
    if currency == "USD" { operation.exchangeRate = rate.map(fxString) }
    return operation
}
func finamiAdvanceObligation(_ o: inout Obligation, scheduled: Date, amount: Int64, calendar: Calendar = .current) -> Bool {
    guard o.due == scheduled, amount > 0, o.remaining >= amount else { return false }
    let expected = o.monthly > 0 ? min(o.monthly, o.remaining) : o.remaining
    guard expected == amount else { return false }
    let remainder = o.remaining - amount
    if remainder > 0 {
        guard let next = FinamiRecurrence.nextDue(after: o.due, adding: .month, step: 1, day: o.dueDay, calendar: calendar) else { return false }
        o.dueDay = FinamiRecurrence.dayToKeep(o.dueDay, for: o.due, calendar: calendar)
        o.due = next
    }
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
        guard let id = record.operationID else { continue } // mark-only payment
        if !seenLinks.insert(id).inserted { add(.duplicateLink, reference: id) }
        guard let debit = rows[id] else { add(.missingDebit); continue }
        if !finamiPaymentDebitKind(debit.kind) { add(.wrongDebit) }
        if record.accountID != debit.account { add(.wrongAccount) }
        if (debit.sourceMinor ?? debit.amount) != record.amount { add(.wrongAmount) }
        if accountCodes[debit.account] != record.currency { add(.wrongCurrency) }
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

// The first occurrence can be partially paid. Extra principal reduces remaining debt,
// but never pretends that the bank waived or moved multiple due dates.
func finamiApplyInstallment(_ o: inout Obligation, scheduled: Date, amount: Int64, calendar: Calendar = .current) -> Bool {
    guard o.kind == .installment, o.due == scheduled, amount > 0, amount <= o.remaining, o.nextCharge > 0 else { return false }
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
    if amount < due { o.currentDuePaid = max(0,o.currentDuePaid ?? 0) + amount }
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
func finamiReminderFingerprint(_ values: [PersonalReminder]) -> Data? {
    let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys];return try? encoder.encode(values.sorted{$0.id<$1.id})
}

func finamiSafeProgressFraction(paid: Int64, target: Int64, masked: Bool) -> Double {
    guard !masked, paid > 0, target > 0 else { return 0 }
    return min(1, Double(paid) / Double(target))
}
