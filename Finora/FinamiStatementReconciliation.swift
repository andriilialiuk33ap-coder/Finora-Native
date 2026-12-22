import Foundation

// Comparison only. Never adjusts an opening balance or creates a balancing entry.
// Bank periods are interpreted in the same time zone as the statement parser.
struct FinamiStatementPeriod: Equatable {
    let first: Date
    let last: Date
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
        return calendar
    }
    init?(first: Date, last: Date) {
        let calendar = Self.calendar
        let start = calendar.startOfDay(for: first), end = calendar.startOfDay(for: last)
        guard start <= end, let next = calendar.date(byAdding: .day, value: 1, to: end) else { return nil }
        self.first = Date(timeIntervalSinceReferenceDate: start.timeIntervalSinceReferenceDate.nextDown)
        self.last = Date(timeIntervalSinceReferenceDate: next.timeIntervalSinceReferenceDate.nextDown)
    }
    func contains(_ date: Date) -> Bool { date > first && date <= last }
}

struct FinamiStatementReconciliation {
    let bankOpening: Int64?
    let bankClosing: Int64?
    let bankMovement: Int64
    let opening: Int64
    let before: Int64
    let afterOpening: Int64
    let after: Int64
    let movementBefore: Int64
    let movementAfter: Int64
    let unresolved: Int
    let incomplete: Bool
    /// Every row has its operation, but the file holds no balances of the bank to compare with.
    let onlyBalancesMissing: Bool
    var beforeDifference: Int64? { bankClosing.map { before - $0 } }
    var afterDifference: Int64? { bankClosing.map { after - $0 } }
    var movementDifference: Int64 { movementAfter - bankMovement }
    var matchesBalances: Bool {
        !incomplete && unresolved == 0 && bankOpening == afterOpening && bankClosing == after && bankOpening != nil && bankClosing != nil && movementDifference == 0
    }
    enum DiagnosticStatus: Equatable {
        case ready
        case warning(String)
        case error(String)
    }
    var diagnosticStatus: DiagnosticStatus {
        if onlyBalancesMissing { return .warning("Рухи збігаються, але залишків банку у файлі немає") }
        if incomplete { return .error("Неповне зіставлення виписки з рухами рахунку") }
        if unresolved > 0 { return .warning("Невирішених рядків: \(unresolved)") }
        if !matchesBalances { return .warning("Є розбіжності між випискою та балансом") }
        return .ready
    }

    static func compare(batch: BankBatch, account: Account, before: [Operation], proposed: [Operation], period: FinamiStatementPeriod, unresolved: Int) -> Self? {
        guard account.code == "UAH", !batch.rows.isEmpty,
              let old = FinamiLedgerIndex(checking: before, accounts: [account]),
              let new = FinamiLedgerIndex(checking: proposed, accounts: [account]) else { return nil }
        let limit = FinamiLedgerBounds.aggregateLimit
        // Keep differences in a safe envelope; reject externally supplied absurd sums.
        func bounded(_ value: Int64) -> Bool { value >= -limit && value <= limit }
        guard [batch.opening, batch.closing].compactMap({ $0 }).allSatisfy(bounded) else { return nil }
        var sum: Int64 = 0
        let noBalances = batch.opening == nil && batch.closing == nil && batch.reconciliation?.hasPrefix("Увага") != true
        let totalsMissing = !(batch.reconciliation?.hasPrefix("Суми") ?? false) || batch.opening == nil || batch.closing == nil
        var incomplete = batch.rejected != 0
        var references = Set<String>()
        for row in batch.rows {
            guard row.signed != 0, bounded(row.signed) else { return nil }
            let (next, overflow) = sum.addingReportingOverflow(row.signed)
            guard !overflow, bounded(next) else { return nil }
            sum = next
            if !period.contains(row.date) || (row.postingKnown == true && row.postingDate == nil) || row.warning != nil { incomplete = true }
            if let posting = row.postingDate, !Self.sameDay(posting, row.date) { incomplete = true }
            if row.reference != nil && !references.insert(row.key).inserted { incomplete = true }
        }
        if let opening = batch.opening, let closing = batch.closing, closing - opening != sum { incomplete = true }
        // Equality of sums alone is not reconciliation: two wrong amounts may cancel.
        // Require each bank leg to match an actual native amount within the period,
        // and flag extra local movements, even when their net sum is zero.
        struct Leg: Hashable { let key: String; let amount: Int64 }
        var legs: [Leg: Int] = [:]
        func record(_ key: String?, _ amount: Int64, _ date: Date) {
            guard period.contains(date) else { return }
            guard let key, !key.isEmpty else { incomplete = true; return }
            legs[Leg(key: key, amount: amount), default: 0] += 1
        }
        for op in proposed {
            if op.account == account.id { record(op.bankKey, op.signedNative, op.date) }
            if op.kind == .transfer, op.destination == account.id {
                if let parts = op.groupedBankParts {
                    for part in parts { record(part.key, part.amount, part.date) }
                } else { record(op.destinationBankKey, op.destinationMinor ?? op.amount, op.date) }
            }
        }
        for row in batch.rows {
            let leg = Leg(key: row.key, amount: row.signed)
            guard let count = legs[leg], count > 0 else { incomplete = true; continue }
            if count == 1 { legs.removeValue(forKey: leg) } else { legs[leg] = count - 1 }
        }
        if !legs.isEmpty { incomplete = true }
        let a = old.balanceAt(account, date: period.first), b = old.balanceAt(account, date: period.last)
        let c = new.balanceAt(account, date: period.first), d = new.balanceAt(account, date: period.last)
        guard [a,b,c,d].allSatisfy(bounded) else { return nil }
        return .init(bankOpening: batch.opening, bankClosing: batch.closing, bankMovement: sum,
                     opening: a, before: b, afterOpening: c, after: d, movementBefore: b-a, movementAfter: d-c,
                     unresolved: unresolved, incomplete: incomplete || totalsMissing,
                     onlyBalancesMissing: noBalances && !incomplete && unresolved == 0)
    }
    private static func sameDay(_ a: Date, _ b: Date) -> Bool { FinamiStatementPeriod.calendar.isDate(a, inSameDayAs: b) }
}
