import Foundation

// Step B (2026-12-09, owner-approved mockup): suggestions on the statement review screen.
// Everything here is pure. A suggestion changes nothing until the owner taps it, and nothing is ever deleted:
// a pair becomes one transfer that keeps both bank keys, and a payment is linked through the usual payment path.

/// Four digits after asterisks or dots, as banks print a card: «***4821», «5168 **** 4821», «5168****4821», «••4821». Next to
/// the first digits of the card at least two signs are needed: «2*1234» is a product.
func finamiCardMasks(in note: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: #"(?:(?<![0-9*•])[*•]{1,4}|(?<=[0-9]{4})[*•]{2,8})\s?([0-9]{4})(?![0-9])"#) else { return [] }
    let range = NSRange(note.startIndex..., in: note)
    var result: [String] = []
    for m in re.matches(in: note, range: range) {
        if let r = Range(m.range(at: 1), in: note), !result.contains(String(note[r])) { result.append(String(note[r])) }
    }
    return result
}

struct FinamiTransferSuggestion: Equatable {
    /// The other own account: where the money went, or where it came from.
    let otherAccount: String
    /// The operation already recorded on the other account (from its own statement); nil while that side is missing.
    let counterpart: String?
    /// A card number in a description belongs to the other account.
    let cardMatched: Bool
}

/// Only plain UAH legs without a fee or a currency conversion. Fees and rates are never guessed.
private func finamiPlainUAH(_ row: BankRow) -> Bool {
    row.signed != 0 && row.fee == 0 && row.currency.uppercased() == "UAH" && (row.original == nil || row.original == abs(row.signed))
}
func finamiPlainUAH(_ o: Operation) -> Bool {
    o.amount > 0 && (o.sourceMinor ?? o.amount) == o.amount && (o.destinationMinor ?? o.amount) == o.amount && (o.bankFee ?? 0) == 0 &&
    (o.originalCurrency ?? "UAH") == "UAH" && (o.originalAmount ?? o.amount) == o.amount && (o.entryCurrency ?? "UAH") == "UAH"
}

/// rows: new rows of the statement that have no other match (no duplicate candidate, no key on another account).
/// kinds: how the import classifies each row. Only rows the bank did not classify, and own-account movements, take part.
func finamiTransferSuggestions(rows: [BankRow], kinds: [String: Kind], account: String, accounts: [Account], operations: [Operation], records: [FinamiPaidRecord]) -> [String: FinamiTransferSuggestion] {
    guard let own = accounts.first(where: { $0.id == account }), own.code == "UAH" else { return [:] }
    let others = accounts.filter { $0.id != account && $0.code == "UAH" }
    guard !others.isEmpty else { return [:] }
    let otherIDs = Set(others.map(\.id))
    let linked = Set(records.compactMap(\.operationID))
    let ownMasks = finamiAccountMasks(own)
    func owner(of masks: [String]) -> String? {
        let found = others.filter { !finamiAccountMasks($0).isDisjoint(with: masks) }
        return found.count == 1 ? found.first?.id : nil
    }
    // Recorded legs that can still become one half of a transfer.
    let legs = operations.filter { o in
        otherIDs.contains(o.account) && o.bankKey != nil && o.destination.isEmpty && o.destinationBankKey == nil && o.groupedBankParts == nil &&
        o.scanImageID == nil && o.captureSource == nil && o.refundOriginalID == nil && !linked.contains(o.id) && finamiPlainUAH(o) &&
        ([.unclassifiedCredit, .unclassifiedDebit, .movementIn, .movementOut].contains(o.kind) ||
         (o.kind == .receipt && (o.receiptTreatment == nil || o.receiptTreatment == .pending)))
    }
    var used = Set<String>()
    var result: [String: FinamiTransferSuggestion] = [:]
    for row in rows.sorted(by: { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }) {
        guard finamiPlainUAH(row), let kind = kinds[row.id], [.unclassifiedCredit, .unclassifiedDebit, .movementIn, .movementOut].contains(kind) else { continue }
        let outgoing = row.signed < 0
        let rowOwner = owner(of: finamiCardMasks(in: row.note))
        func distance(_ o: Operation) -> TimeInterval { abs(o.date.timeIntervalSince(row.date)) }
        let candidates = legs.filter { o in
            !used.contains(o.id) && o.kind.incoming == outgoing && o.amount == abs(row.signed) && distance(o) <= 36 * 3600 &&
            (rowOwner == nil || rowOwner == o.account)
        }.sorted { a, b in distance(a) == distance(b) ? a.id < b.id : distance(a) < distance(b) }
        // A card number in either description names the pair; without one, only a single candidate is offered.
        let named = candidates.filter { o in rowOwner == o.account || !ownMasks.isDisjoint(with: finamiCardMasks(in: o.note)) }
        if let pick = named.first ?? (candidates.count == 1 ? candidates.first : nil) {
            used.insert(pick.id)
            result[row.id] = FinamiTransferSuggestion(otherAccount: pick.account, counterpart: pick.id, cardMatched: !named.isEmpty)
        } else if candidates.isEmpty, let other = rowOwner {
            result[row.id] = FinamiTransferSuggestion(otherAccount: other, counterpart: nil, cardMatched: true)
        }
    }
    return result
}

/// base: the operation the import would create for the row on `account`, with all its bank details.
/// counterpart: the recorded leg on the other account, or nil when that statement is not imported yet.
/// The result replaces the counterpart (same id) or is added as a new operation. nil when the pair is no longer valid.
func finamiStatementTransfer(base: Operation, row: BankRow, account: String, otherAccount: String, counterpart: Operation?) -> Operation? {
    let amount = abs(row.signed)
    guard amount > 0, base.amount == amount, base.account == account, otherAccount != account, finamiPlainUAH(row) else { return nil }
    if let c = counterpart {
        guard c.account == otherAccount, c.amount == amount, c.kind.incoming == (row.signed < 0), let otherKey = c.bankKey, otherKey != row.key,
              c.destination.isEmpty, c.destinationBankKey == nil, c.groupedBankParts == nil, finamiPlainUAH(c) else { return nil }
    }
    var transfer: Operation
    if row.signed < 0 {
        // The money left this account.
        transfer = base
        transfer.destination = otherAccount
        if let c = counterpart {
            transfer.id = c.id
            transfer.destinationBankKey = c.bankKey
            transfer.destinationBankNote = c.note
            transfer.mergedImportBatches = [base.importBatch, c.importBatch].compactMap { $0 }
        }
    } else if let c = counterpart {
        // The money came from the other account, whose statement is already recorded.
        transfer = c
        transfer.destination = account
        transfer.destinationBankKey = row.key
        transfer.destinationBankNote = row.note
        transfer.mergedImportBatches = [c.importBatch, base.importBatch].compactMap { $0 }
    } else {
        // Incoming, the other statement is missing: its leg gets its key when that statement is imported.
        transfer = Operation(amount: amount, date: row.date, note: row.note, account: otherAccount)
        transfer.destination = account
        transfer.destinationBankKey = row.key
        transfer.destinationBankNote = row.note
        transfer.importBatch = base.importBatch
    }
    transfer.kind = .transfer
    transfer.amount = amount
    transfer.sourceMinor = amount
    transfer.destinationMinor = amount
    transfer.entryCurrency = "UAH"
    transfer.category = "Без категорії"
    transfer.classificationReviewed = true
    transfer.receiptTreatment = nil
    transfer.receiptExpenseCategory = nil
    // Tags that a person has put on either side stay.
    var tags = counterpart?.tags ?? []
    for tag in base.tags ?? [] where !tags.contains(tag) { tags.append(tag) }
    transfer.tags = tags.isEmpty ? nil : tags
    transfer.receiptID = counterpart?.receiptID ?? base.receiptID
    return transfer
}

// MARK: - Installment payments

enum FinamiInstallmentMode: Hashable {
    /// The payment due now: the schedule moves on, as when the payment is confirmed by hand.
    case current
    /// An older payment the remaining debt already reflects: linked as history, the schedule stays.
    case historical
    /// A payment that was only marked as paid (the identifier of its record): it gets this debit, nothing else changes.
    case marked(String)
    /// More than fifteen days before the due date, but later than the previous one: a payment in advance if a person says so.
    case early
}

/// How a debit of `amount` on `date` fits the contract, or nil when it does not.
func finamiInstallmentMode(_ o: Obligation, amount: Int64, date: Date, tracked: Int64) -> FinamiInstallmentMode? {
    guard o.kind == .installment, amount > 0, o.remaining > 0 || o.paid > 0 else { return nil }
    if date >= o.due.addingTimeInterval(-15 * 86400) {
        guard o.remaining > 0, amount <= o.remaining else { return nil }
        if o.confirmedSchedule != nil { return amount <= o.nextCharge || amount == o.remaining ? .current : nil }
        return .current
    }
    guard tracked >= 0, tracked <= o.paid, amount <= o.paid - tracked else { return nil }
    return .historical
}

/// Every way this debit can belong to the contract. It can be an earlier payment whenever it fits completely into the part
/// of the paid amount without a record, also near the due date and after the last payment (Codex, 21.12). When it can be
/// the current payment as well, only a person can say which.
func finamiInstallmentModes(_ o: Obligation, amount: Int64, date: Date, tracked: Int64) -> [FinamiInstallmentMode] {
    guard o.kind == .installment, amount > 0 else { return [] }
    var modes: [FinamiInstallmentMode] = []
    if finamiInstallmentMode(o, amount: amount, date: date, tracked: tracked) == .current { modes.append(.current) }
    if tracked >= 0, tracked <= o.paid, amount <= o.paid - tracked { modes.append(.historical) }
    if modes.isEmpty, o.remaining > 0, amount <= o.nextCharge || amount == o.remaining,
       date < o.due.addingTimeInterval(-15 * 86400), date >= o.due.addingTimeInterval(-28 * 86400) { modes.append(.early) }
    return modes
}
/// The contract as it will be after the payments chosen in the earlier rows of the statement. nil: they cannot be
/// followed by one more payment in this row, for example when one of them has a later date or only a part was paid.
func finamiInstallmentAfter(_ o: Obligation, before row: BankRow, rows: [BankRow], choices: [String: FinamiInstallmentChoice]) -> Obligation? {
    let chosen = rows.filter { other in
        guard other.id != row.id, let choice = choices[other.id], choice.contract == o.id else { return false }
        return choice.mode == .current || choice.mode == .early
    }.sorted { $0.date < $1.date }
    var after = o
    for other in chosen {
        guard other.date < row.date else { return nil }
        let due = after.due
        guard finamiApplyInstallment(&after, scheduled: due, amount: abs(other.signed)), after.due > due || after.remaining == 0 else { return nil }
    }
    return after
}
/// Contracts worth naming when the row has none to offer: the date is too far away, or the contract is in the archive.
/// Nothing is chosen and nothing is restored, but the person does not create the same contract once more.
struct FinamiInstallmentNear: Equatable { var far: [Obligation] = []; var archived: [Obligation] = [] }
func finamiInstallmentNear(row: BankRow, kind: Kind, obligations: [Obligation], archived: [Obligation], records: [FinamiPaidRecord]) -> FinamiInstallmentNear {
    guard kind == .creditRepayment, row.signed < 0, finamiPlainUAH(row) else { return .init() }
    let amount = abs(row.signed), found = FinamiContractIdentity(bank: row.source, suffix: row.creditContractSuffix)
    func fits(_ o: Obligation) -> Bool {
        guard o.kind == .installment else { return false }
        switch FinamiContractIdentity(bank: o.creditBank, suffix: o.creditContractSuffix).relation(to: found) {
        case .same: return true
        case .different: return false
        case .unknown: return amount == o.monthly
        }
    }
    let offered = Set(finamiInstallmentCandidates(row: row, kind: kind, obligations: obligations, records: records).map(\.id))
    let active = Set(obligations.map(\.id))
    return .init(far: obligations.filter { $0.remaining > 0 && !offered.contains($0.id) && fits($0) },
                 archived: archived.filter { !active.contains($0.id) || !obligations.contains($0) }.filter(fits))
}
/// Payments of the installment that were only marked as paid and can be this debit.
func finamiInstallmentMarks(_ o: Obligation, amount: Int64, date: Date, records: [FinamiPaidRecord]) -> [FinamiPaidRecord] {
    o.kind == .installment ? finamiMarkedPayments(o.id, currency: "UAH", amount: amount, date: date, records: records) : []
}
/// The contract of a statement row and what the person has said about it.
struct FinamiInstallmentChoice: Equatable {
    let contract: String
    let mode: FinamiInstallmentMode
    /// Marked payments that were on the screen together with this answer.
    var seen: Set<FinamiSimilarRecord> = []
    /// A payment marked in another window after the choice is not «another payment» by itself.
    func answers(_ marks: [FinamiPaidRecord]) -> Bool { marks.allSatisfy { seen.contains(FinamiSimilarRecord($0)) } }
}
/// The ways left for this row, a payment that was only marked as paid first. The other rows of the statement count too:
/// the debit of the next month is compared with the contract after the earlier one, so a second debit of the same period
/// never closes another month; one marked payment takes one debit, and the part without records covers only as many debits as fit into it.
func finamiInstallmentModes(_ o: Obligation, row: BankRow, rows: [BankRow], choices: [String: FinamiInstallmentChoice], records: [FinamiPaidRecord]) -> [FinamiInstallmentMode] {
    var tracked = records.filter { $0.paymentID == o.id }.reduce(Int64(0)) { $0 + $1.amount }
    var taken = false, used = Set<String>()
    for other in rows where other.id != row.id {
        guard let choice = choices[other.id], choice.contract == o.id else { continue }
        switch choice.mode {
        case .current, .early: taken = true
        case .historical: tracked += abs(other.signed)
        // Its record is a part of tracked already.
        case .marked(let id): used.insert(id)
        }
    }
    var modes = finamiInstallmentModes(o, amount: abs(row.signed), date: row.date, tracked: tracked)
    if taken {
        modes.removeAll { $0 == .current || $0 == .early }
        if let after = finamiInstallmentAfter(o, before: row, rows: rows, choices: choices), after.remaining > 0,
           finamiInstallmentMode(after, amount: abs(row.signed), date: row.date, tracked: 0) == .current { modes.insert(.current, at: 0) }
    }
    return finamiInstallmentMarks(o, amount: abs(row.signed), date: row.date, records: records).filter { !used.contains($0.id) }.map { .marked($0.id) }
        + modes
}

/// Contracts whose payment this debit can be: the same contract digits when both are known, the planned amount otherwise.
/// Sorted by how close the due date is.
func finamiInstallmentCandidates(row: BankRow, kind: Kind, obligations: [Obligation], records: [FinamiPaidRecord]) -> [Obligation] {
    guard kind == .creditRepayment, row.signed < 0, finamiPlainUAH(row) else { return [] }
    let amount = abs(row.signed)
    let found = FinamiContractIdentity(bank: row.source, suffix: row.creditContractSuffix)
    return obligations.filter { o in
        let tracked = records.filter { $0.paymentID == o.id }.reduce(Int64(0)) { $0 + $1.amount }
        let marks = finamiInstallmentMarks(o, amount: amount, date: row.date, records: records)
        // Without the digits of the contract only the same sum names it.
        let exact = marks.contains { $0.amount == amount }
        guard !marks.isEmpty || !finamiInstallmentModes(o, amount: amount, date: row.date, tracked: tracked).isEmpty else { return false }
        let expected = FinamiContractIdentity(bank: o.creditBank, suffix: o.creditContractSuffix)
        switch expected.relation(to: found) {
        case .same: return true
        case .different: return false
        case .unknown: return amount == o.monthly || amount == o.nextCharge || exact
        }
    }.sorted { a, b in
        let da = abs(a.due.timeIntervalSince(row.date)), db = abs(b.due.timeIntervalSince(row.date))
        return da == db ? a.id < b.id : da < db
    }
}

/// A new installment from one payment. paidCount includes this payment. The payment itself becomes history of the contract.
func finamiInstallmentFromPayment(name: String, amount: Int64, date: Date, total: Int, paidCount: Int, row: BankRow, calendar: Calendar = .current) -> Obligation? {
    let title = bankClean(name)
    guard !title.isEmpty, amount > 0, total >= 1, total <= 600, paidCount >= 1, paidCount <= total else { return nil }
    let (target, overflow) = amount.multipliedReportingOverflow(by: Int64(total))
    guard !overflow, target <= 1_000_000_000_000 else { return nil }
    var o = Obligation(kind: .installment, name: title, target: target, paid: amount * Int64(paidCount), monthly: amount)
    o.creditContractSuffix = FinamiContractIdentity(bank: row.source, suffix: row.creditContractSuffix).suffix.isEmpty ? nil : row.creditContractSuffix
    o.creditBank = o.creditContractSuffix == nil ? nil : bankCanonicalName(row.source)
    if o.remaining > 0 {
        guard let next = FinamiRecurrence.nextDue(after: date, adding: .month, step: 1, calendar: calendar) else { return nil }
        o.dueDay = FinamiRecurrence.dayToKeep(nil, for: date, calendar: calendar)
        o.due = FinamiRecurrence.clearOfClockChange(next, calendar: calendar)
    } else {
        o.due = date
    }
    return o
}
