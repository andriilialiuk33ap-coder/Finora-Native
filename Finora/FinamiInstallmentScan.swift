import Foundation

/// РО4 (owner, 2026-12-23): a new screenshot of a known installment. Pure rules: which contract it is, what was paid since
/// the last time and which expense that was. Nothing here saves; the person confirms in the window.
struct FinamiInstallmentMatch: Equatable {
    /// nil: a new contract, or more than one fits.
    var id: String?
    var others: [String]
}
func finamiInstallmentMatch(_ draft: ScanInstallmentDraft, bank: String?, photoIDs: Set<String>, obligations: [Obligation]) -> FinamiInstallmentMatch {
    let contracts = obligations.filter { $0.kind == .installment }
    func plain(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    let seen = contracts.filter { o in !photoIDs.isDisjoint(with: Set((o.scanSourceIDs ?? []) + [o.scanFingerprint].compactMap { $0 })) }
    if seen.count == 1 { return FinamiInstallmentMatch(id: seen[0].id, others: []) }
    let name = plain(draft.name)
    let fits = contracts.filter { o in
        if let bank, let own = o.creditBank, bankCanonicalName(bank) != bankCanonicalName(own) { return false }
        if let monthly = draft.monthly, !draft.monthlyEstimated, monthly != o.monthly { return false }
        if let total = draft.total { return total == o.target }
        return !name.isEmpty && plain(o.name) == name
    }
    if fits.count == 1 { return FinamiInstallmentMatch(id: fits[0].id, others: []) }
    let named = name.isEmpty ? [] : fits.filter { plain($0.name) == name }
    if named.count == 1 { return FinamiInstallmentMatch(id: named[0].id, others: []) }
    return FinamiInstallmentMatch(id: nil, others: fits.map(\.id))
}

enum FinamiInstallmentNews: Equatable {
    case same
    /// The count is nil when the difference is not a whole number of payments.
    case paid(Int64, count: Int?)
    /// The debt on the screenshot is larger than the one in the app.
    case more(Int64)
}
func finamiInstallmentNews(_ old: Obligation, remaining: Int64) -> FinamiInstallmentNews {
    let paid = old.remaining - remaining
    if paid == 0 { return .same }
    guard paid > 0 else { return .more(-paid) }
    if paid == old.nextCharge { return .paid(paid, count: 1) }
    let (sum, overflow) = paid.addingReportingOverflow(max(0, old.currentDuePaid ?? 0))
    guard old.monthly > 0, !overflow, sum % old.monthly == 0 else { return .paid(paid, count: nil) }
    return .paid(paid, count: Int(sum / old.monthly))
}
/// The debt on the screenshot, or the one counted from «7 із 12» when it fits the contract. nil: the person types it.
func finamiInstallmentRemaining(_ draft: ScanInstallmentDraft, contract: Obligation) -> Int64? {
    if let remaining = draft.remaining { return remaining }
    guard let paid = draft.paidCount, let count = draft.paymentCount, count > 0, count <= 600, paid >= 0, paid <= count, contract.monthly > 0 else { return nil }
    let (whole, overflow) = contract.monthly.multipliedReportingOverflow(by: Int64(count))
    // Kopecks of rounding are fine, another number of payments is not.
    guard !overflow, abs(whole - contract.target) < Int64(count) else { return nil }
    return paid == count ? 0 : max(0, contract.target - contract.monthly * Int64(paid))
}
/// The rows of a confirmed schedule that are left when exactly the first ones were paid. nil: the bank's new schedule is needed.
func finamiScheduleLeft(_ old: Obligation, remaining: Int64) -> [FinamiScheduleRow]? {
    guard var rows = old.confirmedSchedule, old.confirmedScheduleValid, remaining >= 0, remaining <= old.remaining else { return nil }
    if remaining == 0 { return [] }
    var left = old.remaining
    while left > remaining, let first = rows.first { left -= first.amount; rows.removeFirst() }
    return left == remaining ? rows : nil
}

/// An expense that can be this payment. `covers` is the part of the debt it pays; `extra` is what the bank took above it.
struct FinamiScanDebit: Identifiable {
    let operation: Operation
    let covers: Int64
    var extra: Int64 = 0
    var dollars = false
    /// The exact sum, or the fee that the person has confirmed for this contract before.
    var sure = false
    var id: String { operation.id }
}
/// Fees confirmed for this contract before: the difference between what the bank took and the payment.
func finamiInstallmentFees(_ contract: String, records: [FinamiPaidRecord]) -> Set<Int64> {
    Set(records.compactMap { r in
        guard r.paymentID == contract, r.currency == "UAH", r.chargedCurrency == "UAH", let charged = r.chargedAmount, charged > r.amount else { return nil }
        return charged - r.amount
    })
}
/// Free expenses that can be this payment, near its date: the sum of one payment or of all of them, the same with a bank
/// fee, or dollars that are close by their rate. The exact ones stand first; only they and a known fee are sure.
func finamiInstallmentDebits(_ old: Obligation, paid: Int64, operations: [Operation], records: [FinamiPaidRecord], accounts: [Account], fees: Set<Int64> = [], now: Date = Date()) -> [FinamiScanDebit] {
    let used = Set(records.compactMap(\.operationID)), known = fees.union(finamiInstallmentFees(old.id, records: records))
    let codes = Dictionary(accounts.map { ($0.id, $0.code) }, uniquingKeysWith: { first, _ in first })
    let sums = Set([paid, old.monthly, old.nextCharge].filter { $0 > 0 && $0 <= paid }).sorted(by: >)
    func debit(_ o: Operation) -> FinamiScanDebit? {
        guard finamiPaymentDebitKind(o.kind), !used.contains(o.id), let code = codes[o.account], o.date <= now, o.amount > 0,
              o.date >= old.due.addingTimeInterval(-28 * 86400) else { return nil }
        // A sum that is not exact has to be closer to the date.
        let near = o.date >= old.due.addingTimeInterval(-15 * 86400)
        if code == "USD" {
            guard near, let sum = sums.min(by: { abs($0 - o.amount) < abs($1 - o.amount) }), abs(sum - o.amount) <= sum / 20 else { return nil }
            return FinamiScanDebit(operation: o, covers: sum, dollars: true)
        }
        guard code == "UAH" else { return nil }
        let taken = o.sourceMinor ?? o.amount
        if sums.contains(taken) { return FinamiScanDebit(operation: o, covers: taken, sure: true) }
        guard near else { return nil }
        if let sum = sums.first(where: { known.contains(taken - $0) }) { return FinamiScanDebit(operation: o, covers: sum, extra: taken - sum, sure: true) }
        guard let sum = sums.first(where: { taken > $0 && taken - $0 <= $0 * 15 / 100 }) else { return nil }
        return FinamiScanDebit(operation: o, covers: sum, extra: taken - sum)
    }
    func order(_ d: FinamiScanDebit) -> Int { d.sure && d.extra == 0 ? 0 : d.sure ? 1 : d.dollars ? 3 : 2 }
    let found = operations.compactMap(debit).sorted { a, b in
        if order(a) != order(b) { return order(a) < order(b) }
        return abs(a.operation.date.timeIntervalSince(old.due)) < abs(b.operation.date.timeIntervalSince(old.due))
    }
    // Every purchase of a similar sum is not worth a line.
    return found.filter(\.sure) + found.filter { !$0.sure }.prefix(5)
}
/// The answer offered first: only when the near sure expenses make exactly the paid sum.
func finamiInstallmentLikely(_ debits: [FinamiScanDebit], contract: Obligation, paid: Int64) -> Set<String> {
    let near = debits.filter { $0.sure && $0.operation.date >= contract.due.addingTimeInterval(-15 * 86400) }
    return near.reduce(Int64(0)) { $0 + $1.covers } == paid ? Set(near.map(\.id)) : []
}

/// Links the expenses to a contract whose debt already follows the screenshot. The debt is not lowered once more, and
/// cancelling such a payment frees its expense only. linked: the part of the debt that each expense pays; what the bank
/// took above it, or in dollars, is kept beside.
func finamiRecordScanned(before: Obligation, after: Obligation, linked: [String: Int64], added: Operation?, in d: inout Database) throws {
    guard !linked.isEmpty || added != nil else { return }
    guard d.obligations.contains(after), before.id == after.id else { throw FinamiEditConflict.changed }
    var records = d.paidRecords ?? []
    let used = Set(records.compactMap(\.operationID)), saved = linked.keys.sorted().compactMap { id in d.operations.first { $0.id == id } }
    let debits = saved + [added].compactMap { $0 }
    let codes = Dictionary(d.accounts.map { ($0.id, $0.code) }, uniquingKeysWith: { first, _ in first })
    func covers(_ o: Operation) -> Int64 { linked[o.id] ?? o.sourceMinor ?? o.amount }
    guard saved.count == linked.count, Set(debits.map(\.id)).count == debits.count,
          debits.allSatisfy({ finamiPaymentDebitKind($0.kind) && !used.contains($0.id) && covers($0) > 0 && $0.amount > 0 && (codes[$0.account] == "USD" || (codes[$0.account] == "UAH" && covers($0) <= ($0.sourceMinor ?? $0.amount))) }) else {
        throw FinamiEditConflict.related("Витрату вже використано або змінено. Вибери її ще раз.")
    }
    guard debits.reduce(Int64(0), { $0 + covers($1) }) <= before.remaining - after.remaining else {
        throw FinamiEditConflict.related("Витрати більші за оплачену суму.")
    }
    let reminders = (d.reminders ?? []).filter { $0.linkedID == after.id }
    let undo = FinamiObligationUndo(beforePaid: after.paid, beforeDue: after.due, beforeProgress: after.currentDuePaid,
                                    afterPaid: after.paid, afterDue: after.due, afterProgress: after.currentDuePaid,
                                    target: after.target, monthly: after.monthly, priorReminders: reminders, renewedReminders: reminders,
                                    beforeSchedule: after.confirmedSchedule, afterSchedule: after.confirmedSchedule,
                                    dueDay: .init(before: after.dueDay, after: after.dueDay))
    for debit in debits {
        let amount = covers(debit), taken = debit.sourceMinor ?? debit.amount, code = codes[debit.account] ?? "UAH"
        let other = code != "UAH" || taken != amount
        let marks = finamiMarkedPayments(after.id, currency: "UAH", amount: amount, date: debit.date, records: records)
        records.append(FinamiPaidRecord(paymentID: after.id, scheduledDate: before.due, paidDate: debit.date, amount: amount, currency: "UAH",
                                        accountID: debit.account, operationID: debit.id, chargedAmount: other ? taken : nil, chargedCurrency: other ? code : nil, obligationUndo: undo, historicalOnly: true,
                                        differentFrom: marks.isEmpty ? nil : marks.map(\.id)))
    }
    if let added { d.operations.append(added) }
    d.paidRecords = records
}
