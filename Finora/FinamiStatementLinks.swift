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
        guard o.remaining > 0, amount <= o.remaining || o.canAdjustLast(amount) else { return nil }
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
    let last = o.confirmedSchedule == nil && o.estimatedTerms == 1 && (amount == o.remaining || o.canAdjustLast(amount))
    if modes.isEmpty || last, o.remaining > 0, amount <= o.nextCharge || amount == o.remaining || last,
       date < o.due.addingTimeInterval(-15 * 86400), date >= o.due.addingTimeInterval(-28 * 86400) { modes.append(.early) }
    return modes
}
/// One transition for both preview and saving. Invalid or unanswered rows remain ledger debits only.
func finamiStatementAdvance(_ state: Obligation, choice: FinamiInstallmentChoice, amount: Int64, date: Date,
                            tracked: Int64, records: [FinamiPaidRecord]) -> Obligation? {
    guard choice.contract == state.id, choice.mode == .current || choice.mode == .early,
          choice.answerBasis == nil || choice.answerBasis == state,
          choice.answers(finamiInstallmentMarks(state, amount: amount, date: date, records: records)),
          !state.needsTermChoice(amount) || choice.wholeMonth != nil,
          finamiInstallmentModes(state, amount: amount, date: date, tracked: tracked).contains(choice.mode) else { return nil }
    var next = state
    guard finamiApplyInstallment(&next, scheduled: state.due, amount: amount,
                                 closesRounding: choice.closesRounding, wholeMonth: choice.wholeMonth) else { return nil }
    return next
}

/// Ties keep the original file order, even when the screen displays the rows in reverse.
func finamiPaymentRows(_ rows: [BankRow]) -> [BankRow] {
    rows.enumerated().sorted {
        $0.element.date == $1.element.date ? $0.offset < $1.offset : $0.element.date < $1.element.date
    }.map(\.element)
}

/// The history and balance of one contract immediately before the next row.
/// A failed decision must never reserve history or change the next payment.
struct FinamiInstallmentQueue {
    private(set) var state: Obligation
    private(set) var tracked: Int64
    private(set) var records: [FinamiPaidRecord]
    private(set) var lastPayment: Date?
    init(_ contract: Obligation, records: [FinamiPaidRecord]) {
        state = contract
        self.records = records.filter { $0.paymentID == contract.id }
        tracked = self.records.reduce(0) { $0 + $1.amount }
    }

    func modes(_ amount: Int64, date: Date) -> [FinamiInstallmentMode] {
        var options = finamiInstallmentModes(state, amount: amount, date: date, tracked: tracked)
        if lastPayment == date { options.removeAll { $0 == .early || $0 == .current } }
        return finamiInstallmentMarks(state, amount: amount, date: date, records: records).map { .marked($0.id) } + options
    }

    func applying(_ pick: FinamiInstallmentChoice, amount: Int64, date: Date) -> Self? {
        guard pick.contract == state.id, amount > 0 else { return nil }
        let marks = finamiInstallmentMarks(state, amount: amount, date: date, records: records)
        guard pick.answers(marks), modes(amount, date: date).contains(pick.mode) else { return nil }
        var next = self
        switch pick.mode {
        case .historical:
            guard tracked <= state.paid, amount <= state.paid - tracked else { return nil }
            next.tracked += amount
            if !marks.isEmpty {
                // Mirror the saved differentFrom decision only in this queue. The historical
                // debit has an operation, so it must never become a mark itself.
                next.records.append(FinamiPaidRecord(paymentID: state.id, scheduledDate: date, paidDate: date,
                    amount: amount, currency: "UAH", operationID: "preview", historicalOnly: true,
                    differentFrom: marks.map(\.id)))
            }
        case .marked(let id):
            next.records.removeAll { $0.id == id }
        case .current, .early:
            guard let result = finamiStatementAdvance(state, choice: pick, amount: amount, date: date,
                                                       tracked: tracked, records: records) else { return nil }
            next.tracked += result.paid - state.paid
            next.state = result
            next.lastPayment = date
        }
        return next
    }
}

/// Use the resulting operation, including a joined operation's own date. A transfer,
/// an unrelated expense and an already attached debit cannot become a new payment.
func finamiAvailableDebit(_ op: Operation, account: String, used: Set<String>) -> Bool {
    op.account == account && op.kind == .creditRepayment && op.amount > 0 && !used.contains(op.id)
}

func finamiQueueBefore(_ o: Obligation, row: BankRow, rows: [BankRow], choices: [String: FinamiInstallmentChoice],
                       records: [FinamiPaidRecord], debits: [String: Operation]? = nil) -> FinamiInstallmentQueue {
    var queue = FinamiInstallmentQueue(o, records: records)
    let selected = rows.filter { $0.id == row.id || choices[$0.id]?.contract == o.id }
    for other in finamiPaymentRows(selected) {
        if other.id == row.id { break }
        guard let pick = choices[other.id], debits == nil || debits?[other.id] != nil else { continue }
        let op = debits?[other.id]
        if let next = queue.applying(pick, amount: op?.amount ?? abs(other.signed), date: op?.date ?? other.date) {
            queue = next
        }
    }
    return queue
}

func finamiInstallmentAfter(_ o: Obligation, before row: BankRow, rows: [BankRow], choices: [String: FinamiInstallmentChoice],
                            records: [FinamiPaidRecord] = [], debits: [String: Operation]? = nil) -> Obligation? {
    finamiQueueBefore(o, row: row, rows: rows, choices: choices, records: records, debits: debits).state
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
    /// Without an answer the kopiykas stay a debt.
    var closesRounding = false
    var wholeMonth: Bool? = nil
    var answerBasis: Obligation? = nil
    /// A payment marked in another window after the choice is not «another payment» by itself.
    func answers(_ marks: [FinamiPaidRecord]) -> Bool { marks.allSatisfy { seen.contains(FinamiSimilarRecord($0)) } }
}
/// The ways left for this row, a payment that was only marked as paid first. The other rows of the statement count too:
/// the debit of the next month is compared with the contract after the earlier one, so a second debit of the same period
/// never closes another month; one marked payment takes one debit, and the part without records covers only as many debits as fit into it.
func finamiInstallmentModes(_ o: Obligation, row: BankRow, rows: [BankRow], choices: [String: FinamiInstallmentChoice], records: [FinamiPaidRecord], debits: [String: Operation]? = nil) -> [FinamiInstallmentMode] {
    let queue = finamiQueueBefore(o, row: row, rows: rows, choices: choices, records: records, debits: debits)
    let op = debits?[row.id]
    var modes = queue.modes(op?.amount ?? abs(row.signed), date: op?.date ?? row.date)
    // An earlier debit can be added after a later one only when the later
    // answer still applies. A simultaneous debit never displaces another.
    let date = op?.date ?? row.date, amount = op?.amount ?? abs(row.signed)
    let rest = finamiPaymentRows(rows.filter { other in
        other.id != row.id && choices[other.id]?.contract == o.id && (debits == nil || debits?[other.id] != nil)
    })
    let reserved = Set(rest.compactMap { other -> String? in
        guard case .marked(let id)? = choices[other.id]?.mode else { return nil }
        return id
    })
    let following = finamiPaymentRows(rows.filter { $0.id == row.id || choices[$0.id]?.contract == o.id }).drop(while: { $0.id != row.id }).dropFirst()
    modes.removeAll { mode in
        switch mode {
        case .marked(let id): return reserved.contains(id)
        case .historical: return false
        case .current, .early: break
        }
        guard choices[row.id] == nil, !following.isEmpty else { return false }
        let marks = finamiInstallmentMarks(queue.state, amount: amount, date: date, records: queue.records)
        var proposal = FinamiInstallmentChoice(contract: o.id, mode: mode, seen: Set(marks.map { FinamiSimilarRecord($0) }))
        proposal.closesRounding = amount > queue.state.remaining
        proposal.wholeMonth = false
        guard var proposed = queue.applying(proposal, amount: amount, date: date) else { return true }
        var previous = queue
        for other in following {
            guard debits == nil || debits?[other.id] != nil, let answer = choices[other.id] else { continue }
            let debit = debits?[other.id]
            let sum = debit?.amount ?? abs(other.signed), when = debit?.date ?? other.date
            let accepted = previous.applying(answer, amount: sum, date: when)
            let updated = proposed.applying(answer, amount: sum, date: when)
            if accepted != nil && (updated == nil || ((answer.mode == .current || answer.mode == .early) && when == date)) { return true }
            if let accepted { previous = accepted }
            if let updated { proposed = updated }
        }
        return false
    }
    return modes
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
        case .unknown: return amount == o.monthly || amount == o.nextCharge || exact || o.canAdjustLast(amount)
        }
    }.sorted { a, b in
        let da = abs(a.due.timeIntervalSince(row.date)), db = abs(b.due.timeIntervalSince(row.date))
        return da == db ? a.id < b.id : da < db
    }
}

struct FinamiInstallmentAmounts: Equatable {
    let target: Int64
    let paid: Int64
    var remaining: Int64 { target - paid }
    let terms: Int64
    var average: Int64 { terms > 0 ? (remaining + terms / 2) / terms : 0 }
    func unusual(amount: Int64, paidCount: Int) -> Bool {
        func differs(_ sum: Int64, _ count: Int64) -> Bool {
            count > 0 && (sum > amount * count * 2 || sum * 2 < amount * count)
        }
        return differs(remaining, terms) || differs(paid - amount, Int64(paidCount) - 1)
    }

    // Only confirmed amounts may override the estimate. The current debit is part of paid.
    init?(amount: Int64, total: Int, paidCount: Int, exactTarget: Int64? = nil, exactPaid: Int64? = nil) {
        guard amount > 0, (1...600).contains(total), (1...total).contains(paidCount) else { return nil }
        terms = Int64(total - paidCount)
        let limit: Int64 = 1_000_000_000_000
        switch (exactTarget, exactPaid) {
        case (nil, nil):
            guard amount <= limit / Int64(total) else { return nil }
            target = amount * Int64(total)
            paid = amount * Int64(paidCount)
        case let (.some(t), .some(p)):
            guard t > 0, t <= limit, p >= amount, p <= t,
                  paidCount == 1 ? p == amount : p - amount >= Int64(paidCount - 1), t - p >= terms,
                  (paidCount == total) == (p == t) else { return nil }
            target = t
            paid = p
        default: return nil
        }
    }
}

/// A new installment from one payment. paidCount includes this payment.
func finamiInstallmentFromPayment(name: String, amount: Int64, date: Date, total: Int, paidCount: Int, row: BankRow, calendar: Calendar = .current, exactTarget: Int64? = nil, exactPaid: Int64? = nil, nextAmount: Int64? = nil) -> Obligation? {
    let title = bankClean(name)
    guard !title.isEmpty, let sums = FinamiInstallmentAmounts(amount: amount, total: total, paidCount: paidCount, exactTarget: exactTarget, exactPaid: exactPaid) else { return nil }
    let monthly = sums.terms == 0 ? amount : finamiTermMonthly(target: sums.target, left: sums.remaining, count: sums.terms, entered: nextAmount)
    guard let monthly else { return nil }
    var o = Obligation(kind: .installment, name: title, target: sums.target, paid: sums.paid, monthly: monthly)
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
