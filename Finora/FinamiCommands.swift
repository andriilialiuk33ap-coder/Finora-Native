import Foundation

// Every change that can wait for another save. An editor can stay open for a long time too. So each change is compared
// with the newest data in the same step in which it is applied. See FinamiEditConflictGuard.

/// What the bank showed at one moment. The opening balance is calculated from it when the command is applied.
struct FinamiBankBalance: Equatable {
    let net: Int64
    let date: Date
    let estimated: Bool
}

/// An operation that was just deleted, with its place in the list. It is offered for a few seconds only.
struct FinamiRemovedOperation: Identifiable, Equatable {
    let id = UUID()
    let operation: Operation
    let place: Int
}

/// A change that can safely wait for another save. It has the new values of its records and what its editor was given,
/// never a copy of the database. The same command can never be applied twice: after the first time, its record is different.
enum FinamiCommand {
    /// Returns an operation that was deleted a moment ago, exactly as it was.
    case restoreOperation(FinamiRemovedOperation)
    /// moveReminders: when its date changes, its reminders keep their distance from it.
    case saveSubscription(SubscriptionRecord, moveReminders: Bool = true, FinamiEditConflictGuard<SubscriptionRecord>)
    case removeSubscription(String, FinamiEditConflictGuard<SubscriptionRecord>)
    case saveAccount(Account, balance: FinamiBankBalance?, FinamiEditConflictGuard<Account>)
    /// payment: a payment entered in the editor of the contract, when its operation is recorded too.
    case saveObligation(Obligation, payment: FinamiEditorPayment?, moveReminders: Bool = true, FinamiEditConflictGuard<Obligation>)
    /// An installment moves to the archive.
    case removeObligation(String, FinamiEditConflictGuard<Obligation>)
    /// currencies: the accounts of the operation and the currencies its amounts were calculated for.
    case saveOperation(Operation, currencies: [String: String], learn: Bool, FinamiEditConflictGuard<Operation>)
    case saveManualExpense(Operation, currency: String, learn: Bool, separate: Set<FinamiSimilarRecord>)
    case removeOperation(String, FinamiEditConflictGuard<Operation>)
    case saveReminder(PersonalReminder, FinamiEditConflictGuard<PersonalReminder>)
    case removeReminders([PersonalReminder])
    case saveExchange(FinamiExchangeRecord, FinamiEditConflictGuard<FinamiExchangeRecord>)
    case removeExchange(String, FinamiEditConflictGuard<FinamiExchangeRecord>)
    case savePartnerGroup(FinamiPartnerGroup, FinamiEditConflictGuard<FinamiPartnerGroup>)
    case removePartnerGroup(String, FinamiEditConflictGuard<FinamiPartnerGroup>)
    case confirmPayment(FinamiPaymentRequest)
    /// Saves the operation of the request and makes it the payment.
    case linkPayment(FinamiPaymentRequest, currencies: [String: String], FinamiEditConflictGuard<Operation>)
    case undoPayment(String)
    /// The payment stays in the history without its debit. Nothing else changes.
    case unlinkPayment(String)
    case answerCapture(FinamiCaptureAnswer)
    /// From the archive, exactly as it was shown there.
    case restoreInstallment(Obligation)
    /// Delete only the archived contract, keeping recorded debits and paid history.
    case purgeInstallment(Obligation)
    /// available: what the bank showed as available. It is only kept for information.
    case reconcileAccount(Account, FinamiBankBalance, available: Int64?)
    /// The current balance from a screenshot. limit: nil keeps the credit limit.
    case correctBalance(Account, net: Int64, date: Date, limit: Int64?)
    /// New operations of one action, for example an exchange with its fee.
    case addOperations([Operation], currencies: [String: String])

    /// d: a copy of the newest database. After an error it can be half changed and must be dropped. The complete check of
    /// the database still follows.
    func apply(to d: inout Database) throws {
        switch self {
        case .saveSubscription(var record, let moveReminders, let conflicts):
            if conflicts.opened?.next != record.next { record.next = FinamiRecurrence.clearOfClockChange(record.next) }
            var list = d.subscriptions ?? []
            try conflicts.save(record, in: &list)
            // Also after an entry written into the history by hand: it books no debit, but it moves the date.
            if moveReminders, let old = conflicts.opened { finamiMoveReminders(of: record.id, from: old.next, to: record.next, in: &d) }
            d.subscriptions = list
        case .removeSubscription(let id, let conflicts):
            var list = d.subscriptions ?? []
            try conflicts.remove(id, from: &list)
            d.subscriptions = list
            d.reminders?.removeAll { $0.linkedID == id }
        case .saveAccount(let account, let balance, let conflicts):
            try Self.save(account, balance: balance, conflicts, in: &d)
        case .saveObligation(var obligation, let payment, let moveReminders, let conflicts):
            // With a payment the date is already part of its history.
            if payment == nil, conflicts.opened?.due != obligation.due { obligation.due = FinamiRecurrence.clearOfClockChange(obligation.due) }
            try conflicts.save(obligation, in: &d.obligations)
            // First the date chosen by the person, then the payment. Cancelling the payment returns only the second step.
            let planned = payment?.before.due ?? obligation.due
            if moveReminders, let old = conflicts.opened { finamiMoveReminders(of: obligation.id, from: old.due, to: planned, in: &d) }
            guard let entered = payment else { return }
            let payment = entered.operation
            guard d.accounts.contains(where: { $0.id == payment.account && $0.code == "UAH" }) else {
                throw FinamiEditConflict.related("Гривневого рахунку для операції вже немає. Вибери інший рахунок.")
            }
            guard !d.operations.contains(where: { $0.id == payment.id }) else { throw FinamiEditConflict.changed }
            d.operations.append(payment)
            // The same link as in the payment sheet: one debit is never offered as another payment.
            let prior = (d.reminders ?? []).filter { $0.linkedID == obligation.id }
            finamiMoveReminders(of: obligation.id, from: planned, to: obligation.due, in: &d)
            let renewed = (d.reminders ?? []).filter { $0.linkedID == obligation.id }
            if let record = try finamiEditorPaymentRecord(entered, after: obligation, prior: prior, renewed: renewed) {
                d.paidRecords = (d.paidRecords ?? []) + [record]
            }
        case .removeObligation(let id, let conflicts):
            guard let index = try conflicts.place(of: id, in: d.obligations) else { throw FinamiEditConflict.removed }
            if d.obligations[index].kind == .installment {
                guard finamiRemoveInstallment(id, from: &d) else { throw FinamiEditConflict.changed }
            } else {
                d.obligations.remove(at: index)
                d.reminders?.removeAll { $0.linkedID == id }
            }
        case .saveOperation(let operation, let currencies, let learn, let conflicts):
            try Self.save(operation, currencies: currencies, learn: learn, conflicts, in: &d)
        case .saveManualExpense(let draft, let currency, let learn, let separate):
            let similar = FinamiCaptureBatch.index(d).manualMatches(draft)
            guard draft.kind == .expense, similar.allSatisfy({ separate.contains(FinamiSimilarRecord($0)) }) else {
                throw FinamiEditConflict.related("З’явилося схоже списання. Перевір його перед збереженням.")
            }
            try Self.save(draft, currencies: [draft.account: currency], learn: learn,
                          FinamiEditConflictGuard<Operation>(.new(draft)), in: &d)
        case .removeOperation(let id, let conflicts):
            let removed = d.operations.first { $0.id == id }
            try conflicts.remove(id, from: &d.operations)
            if let removed { d.rememberRemoved(removed) }
        case .restoreOperation(let removed):
            let operation = removed.operation
            guard !d.operations.contains(where: { $0.id == operation.id }) else { throw FinamiEditConflict.related("Цю операцію вже повернуто.") }
            guard d.forgetRemoved(operation) else { throw FinamiEditConflict.related("Цей рядок виписки вже записано знову. Операцію не повернуто, щоб вона не повторилася.") }
            d.operations.insert(operation, at: min(max(removed.place, 0), d.operations.count))
        case .saveReminder(let reminder, let conflicts):
            try Self.save(reminder, conflicts, in: &d)
        case .removeReminders(let reminders):
            var list = d.reminders ?? []
            for reminder in reminders { try FinamiEditConflictGuard(saved: reminder).remove(reminder.id, from: &list) }
            d.reminders = list
        case .saveExchange(let record, let conflicts):
            try Self.save(record, conflicts, in: &d)
        case .removeExchange(let id, let conflicts):
            var list = d.exchangeDiary ?? []
            try conflicts.remove(id, from: &list)
            guard finamiExchangeBalance(list) != nil else {
                throw FinamiEditConflict.related("Видалення призведе до від’ємного залишку USDT.")
            }
            d.exchangeDiary = list
        case .savePartnerGroup(let group, let conflicts):
            try Self.save(group, conflicts, in: &d)
        case .removePartnerGroup(let id, let conflicts):
            var list = d.partnerGroups ?? []
            try conflicts.remove(id, from: &list)
            d.partnerGroups = list
        case .confirmPayment(let request):
            try finamiConfirmPayment(request, in: &d)
        case .linkPayment(let request, let currencies, let conflicts):
            guard let draft = request.draft else { throw FinamiEditConflict.changed }
            try Self.check(currencies, in: d)
            try conflicts.place(of: draft.id, in: d.operations)
            try finamiConfirmPayment(request, in: &d)
        case .undoPayment(let id):
            try finamiUndoPayment(id, in: &d)
        case .unlinkPayment(let id):
            try finamiUnlinkPayment(id, in: &d)
        case .answerCapture(let answer):
            try answer.apply(to: &d)
        case .restoreInstallment(let contract):
            try FinamiEditConflictGuard(saved: contract).place(of: contract.id, in: d.removedInstallments ?? [])
            guard finamiRestoreInstallment(contract.id, into: &d) else { throw FinamiEditConflict.changed }
        case .purgeInstallment(let contract):
            var archive = d.removedInstallments ?? []
            guard contract.kind == .installment, !d.obligations.contains(where: { $0.id == contract.id }) else { throw FinamiEditConflict.changed }
            try FinamiEditConflictGuard(saved: contract).remove(contract.id, from: &archive)
            d.removedInstallments = archive
        case .reconcileAccount(let account, let balance, let available):
            let updated = try Self.anchored(account, balance, in: d)
            try FinamiEditConflictGuard(saved: account).save(updated, in: &d.accounts)
            guard let available else { return }
            var observations = d.balanceObservations ?? [:]
            if observations[account.id].map({ $0.date <= balance.date }) ?? true {
                observations[account.id] = FinamiBalanceObservation(accountID: account.id, date: balance.date, available: available, currency: account.code)
            }
            d.balanceObservations = observations
        case .correctBalance(let account, let net, let date, let limit):
            var updated = try Self.corrected(account, net: net, date: date, in: d)
            if let limit { updated.creditLimit = limit }
            try FinamiEditConflictGuard(saved: account).save(updated, in: &d.accounts)
        case .addOperations(let operations, let currencies):
            try Self.check(currencies, in: d)
            let ids = Set(operations.map(\.id))
            guard !d.operations.contains(where: { ids.contains($0.id) }) else { throw FinamiEditConflict.changed }
            d.operations.append(contentsOf: operations)
        }
    }

    /// The amounts were calculated for these accounts and currencies.
    private static func check(_ currencies: [String: String], in d: Database) throws {
        for (id, code) in currencies {
            guard d.accounts.contains(where: { $0.id == id && $0.code == code }) else {
                throw FinamiEditConflict.related("Рахунок операції тим часом змінився. Перевір рахунок і суму.")
            }
        }
    }
    /// Every operation that was saved before this command belongs to the calculation.
    private static func anchored(_ account: Account, _ balance: FinamiBankBalance, in d: Database) throws -> Account {
        guard let result = finamiAnchoredAccount(account, operations: d.operations, net: balance.net, at: balance.date,
                                                 estimated: balance.estimated, now: balance.date) else {
            throw FinamiEditConflict.related("Не вдалося звірити баланс із поточним журналом. Перевір суму.")
        }
        return result
    }
    private static func corrected(_ account: Account, net: Int64, date: Date, in d: Database) throws -> Account {
        // The balance of such an account starts from its control balance, so another opening balance would change nothing.
        if account.reconciliationDate != nil && account.reconciliationNet != nil {
            return try anchored(account, FinamiBankBalance(net: net, date: date, estimated: false), in: d)
        }
        guard let ledger = FinamiLedgerIndex(checking: d.operations, accounts: [account]) else {
            throw FinamiEditConflict.related("Не вдалося звірити баланс із поточним журналом. Перевір суму.")
        }
        // Only up to this moment. A later operation is not part of what the bank shows now.
        let (opening, overflow) = net.subtractingReportingOverflow(ledger.balanceAt(account, date: date) - account.opening)
        guard !overflow, (-1_000_000_000_000...1_000_000_000_000).contains(opening) else {
            throw FinamiEditConflict.related("Сума завелика для цього рахунку. Перевір її.")
        }
        var updated = account
        updated.opening = opening
        return updated
    }

    private static func save(_ account: Account, balance: FinamiBankBalance?, _ conflicts: FinamiEditConflictGuard<Account>, in d: inout Database) throws {
        // The editor allows another currency only without operations, and an operation could be added in the meantime.
        if let opened = conflicts.opened, opened.code != account.code,
           d.operations.contains(where: { $0.account == account.id || $0.destination == account.id }) {
            throw FinamiEditConflict.related("Рахунок уже має операції, тому його валюту змінити не можна.")
        }
        guard let balance else { return try conflicts.save(account, in: &d.accounts) }
        let updated = try anchored(account, balance, in: d)
        try conflicts.save(updated, in: &d.accounts)
    }

    private static func save(_ operation: Operation, currencies: [String: String], learn: Bool,
                             _ conflicts: FinamiEditConflictGuard<Operation>, in d: inout Database) throws {
        try check(currencies, in: d)
        // An edited operation moves to the end of the journal, as before.
        if let index = try conflicts.place(of: operation.id, in: d.operations) { d.operations.remove(at: index) }
        d.operations.append(operation)
        guard learn else { return }
        var rules = d.merchantRules ?? [:]
        finamiRememberMerchant(operation.note, kind: operation.kind, category: operation.category, rules: &rules)
        d.merchantRules = rules
    }

    private static func save(_ reminder: PersonalReminder, _ conflicts: FinamiEditConflictGuard<PersonalReminder>, in d: inout Database) throws {
        // Older reminders without their payment can still be edited, but a new one must not appear for a removed payment.
        if conflicts.opened == nil, let id = reminder.linkedID,
           !d.obligations.contains(where: { $0.id == id }), !(d.subscriptions ?? []).contains(where: { $0.id == id }) {
            throw FinamiEditConflict.related("Платіж для цього нагадування вже видалено.")
        }
        var list = d.reminders ?? []
        try conflicts.save(reminder, in: &list)
        d.reminders = list
    }

    private static func save(_ record: FinamiExchangeRecord, _ conflicts: FinamiEditConflictGuard<FinamiExchangeRecord>, in d: inout Database) throws {
        var list = d.exchangeDiary ?? []
        try conflicts.save(record, in: &list)
        let receipts = record.linkedReceiptIDs ?? []
        let matched = receipts.isEmpty
            || finamiExchangeReceiptTotal(ids: receipts, operations: d.operations, accounts: d.accounts, date: record.date) == record.receivedUAH
        guard matched, finamiExchangeBalance(list) != nil else {
            throw FinamiEditConflict.related("Журнал USDT або вибрані зарахування тим часом змінилися. Перевір суми та залишок.")
        }
        d.exchangeDiary = list
    }

    private static func save(_ group: FinamiPartnerGroup, _ conflicts: FinamiEditConflictGuard<FinamiPartnerGroup>, in d: inout Database) throws {
        var list = d.partnerGroups ?? []
        try conflicts.save(group, in: &list)
        let contracts = Set(d.obligations.filter { $0.kind == .installment }.map(\.id))
        guard group.obligationIDs.allSatisfy({ contracts.contains($0) }), finamiValidPartnerGroups(list) else {
            throw FinamiEditConflict.related("Договори або групи тим часом змінилися. Перевір вибрані договори.")
        }
        d.partnerGroups = list
    }
}
