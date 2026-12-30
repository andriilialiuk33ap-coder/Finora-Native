import Foundation

// Review 25.12, No. 5 and 7: an import is one write. The operations, the payments linked to them, new contracts and
// subscriptions and the learned categories are prepared together, so the end of the process never leaves only a part of them.

struct FinamiNewInstallment: Equatable {
    var name: String
    var total: Int
    var paidCount: Int
    var exactTarget: Int64? = nil
    var exactPaid: Int64? = nil
    var nextAmount: Int64? = nil
}
struct FinamiNewSubscription: Equatable { var name: String; var period: SubscriptionPeriod }

/// What the person chose for the rows of a statement, besides the operations themselves.
struct FinamiStatementChoices {
    let account: String
    let rows: [BankRow]
    var installments: [String: FinamiInstallmentChoice] = [:]
    var newInstallments: [String: FinamiNewInstallment] = [:]
    var subscriptions: [String: String] = [:]
    var newSubscriptions: [String: FinamiNewSubscription] = [:]
    // The answers for a payment written by hand and for another price.
    var unlinked: [String: FinamiUnlinkedAnswer] = [:]
    var prices: [String: FinamiPriceAnswer] = [:]
    var categories: [String: FinamiIncomingChoice] = [:]
    /// Rows whose subscription still waits for an answer: the key of the row and the name.
    var waiting: [(key: String, name: String)] = []
    /// Rows that a person joined with a recorded operation (row → operation). What the import joined itself is not here.
    var joined: [String: String] = [:]

    /// d: the database with the imported operations. Each choice is checked by itself, like a change of its own: one that
    /// does not fit leaves an ordinary operation and says so, and never stops the import. Returns one line for each.
    func apply(to d: inout Database) -> [String] {
        remember(in: &d)
        rememberShops(in: &d)
        // Payments are confirmed after everything else, in the order in which they were prepared.
        var queue: [FinamiStatementLink<FinamiPaymentRequest>] = []
        var notes = linkInstallments(in: &d, queue: &queue)
        notes += linkSubscriptions(in: &d, queue: &queue)
        for item in waiting where d.operations.contains(where: { $0.account == account && $0.bankKey == item.key && $0.importBatch != nil }) {
            notes.append("Оплата «\(item.name)» чекає на твоє рішення: витрату записано, підписку не змінено. Відкрий її деталі й прив’яжи списання.")
        }
        var failedContracts = Set<String>()
        for item in queue {
            let request = item.request, payment = request.payment
            let dependent = !payment.subscription && failedContracts.contains(payment.id)
            if Self.change(&d, { try FinamiCommand.confirmPayment(request).apply(to: &$0) }) {
                notes.append(item.success)
            } else {
                if !payment.subscription { failedContracts.insert(payment.id) }
                notes.append(dependent ? "Попередній внесок не зараховано. Цей платіж також записано лише як операцію." : item.failure)
            }
        }
        return notes
    }
    private func rememberShops(in d: inout Database) {
        for row in rows {
            guard let id = joined[row.id], let o = d.operations.first(where: { $0.id == id }), o.bankKey == row.key, o.account == account,
                  let key = FinamiShopAliases.key(o.note, row.note) else { continue }
            var answers = d.shopPairs?[key] ?? []
            if !answers.contains(id) { answers.append(id) }
            // Two are enough; the newest stay.
            d.shopPairs = (d.shopPairs ?? [:]).merging([key: Array(answers.suffix(5))]) { _, new in new }
        }
    }
    private static func change(_ d: inout Database, _ update: (inout Database) throws -> Void) -> Bool {
        var copy = d
        do {
            try update(&copy)
            d = try FinamiMutationPreparation.prepare(before: d, candidate: copy).0
            return true
        } catch { return false }
    }
    /// I4: the owner's choices become merchant rules, but only those that were really recorded.
    private func remember(in d: inout Database) {
        var rules = d.merchantRules ?? [:], learned = false
        for row in rows {
            guard let chosen = categories[row.id], chosen.kind.isReportCategory,
                  d.operations.contains(where: { $0.bankKey == row.key && $0.kind == chosen.kind && $0.category == chosen.category }) else { continue }
            finamiRememberMerchant(row.note, kind: chosen.kind, category: chosen.category, rules: &rules)
            learned = true
        }
        if learned { d.merchantRules = rules }
    }
    /// Step B: each chosen payment is linked by the same rules as a payment confirmed by hand.
    /// A payment that cannot be linked stays an ordinary credit repayment; the summary says so.
    private func linkInstallments(in d: inout Database, queue: inout [FinamiStatementLink<FinamiPaymentRequest>]) -> [String] {
        var notes: [String] = []
        // What each contract will be after the payments that already wait in the queue. A later debit is prepared for that
        // state, so it is refused, not applied to another month, when the earlier one could not be linked.
        var plans: [String: FinamiInstallmentQueue] = [:]
        var used = Set((d.paidRecords ?? []).compactMap { $0.operationID })
        let selected = rows.filter { installments[$0.id] != nil || newInstallments[$0.id] != nil }
        for row in finamiPaymentRows(selected) {
            guard let op = d.operations.first(where: { $0.account == account && $0.bankKey == row.key && $0.kind == .creditRepayment }),
                  finamiAvailableDebit(op, account: account, used: used) else { continue }
            used.insert(op.id)
            if let draft = newInstallments[row.id] {
                guard let contract = finamiInstallmentFromPayment(name: draft.name, amount: op.amount, date: op.date, total: draft.total, paidCount: draft.paidCount, row: row, exactTarget: draft.exactTarget, exactPaid: draft.exactPaid, nextAmount: draft.nextAmount),
                      let record = finamiHistoricalPaymentRecord(obligation: contract, operation: op, accounts: d.accounts, records: d.paidRecords ?? []),
                      Self.change(&d, { $0.obligations.append(contract); $0.paidRecords = ($0.paidRecords ?? []) + [record] }) else {
                    notes.append("Розстрочку «\(draft.name)» не створено. Створи її вручну в розділі розстрочок."); continue
                }
                notes.append("Створено розстрочку «\(contract.name)».")
            } else if let choice = installments[row.id], let contract = d.obligations.first(where: { $0.id == choice.contract }) {
                let id = contract.id, failed = "Платіж не прив’язано до «\(contract.name)»."
                let plan = plans[id] ?? FinamiInstallmentQueue(contract, records: d.paidRecords ?? [])
                // Checked again with what the earlier rows have just written. The answer itself is never replaced by another one.
                let marks = finamiInstallmentMarks(contract, amount: op.amount, date: op.date, records: d.paidRecords ?? [])
                guard choice.answers(marks) else {
                    notes.append("Платіж не прив’язано до «\(contract.name)»: тим часом його позначено сплаченим. Операцію записано, відкрий розстрочку й вибери, чи це та сама оплата."); continue
                }
                guard let advanced = plan.applying(choice, amount: op.amount, date: op.date) else {
                    notes.append(failed + " План змінився. Записано лише операцію. Перевір платіж у розстрочці.")
                    continue
                }
                switch choice.mode {
                case .marked(let id):
                    guard let record = marks.first(where: { $0.id == id }),
                          Self.change(&d, { try finamiAttachMarkedPayment(FinamiSimilarRecord(record), to: op, in: &$0) }) else { notes.append(failed); continue }
                    notes.append("Списання додано до позначеної оплати «\(contract.name)», борг не змінився.")
                case .historical:
                    guard var record = finamiHistoricalPaymentRecord(obligation: contract, operation: op, accounts: d.accounts, records: d.paidRecords ?? []) else { notes.append(failed); continue }
                    record.differentFrom = marks.isEmpty ? nil : marks.map(\.id)
                    guard Self.change(&d, { $0.paidRecords = ($0.paidRecords ?? []) + [record] }) else { notes.append(failed); continue }
                    notes.append("Платіж прив’язано до «\(contract.name)» як уже врахований.")
                case .current, .early:
                    let state = plan.state
                    var planned = d
                    if let i = planned.obligations.firstIndex(where: { $0.id == id }) { planned.obligations[i] = state }
                    guard let payment = finamiUpcomingPayments(planned).first(where: { $0.id == id && !$0.subscription }) else { notes.append(failed); continue }
                    let request = FinamiPaymentRequest(payment: payment, mode: .existing, paidDate: op.date, accountID: account, existing: op, kind: .creditRepayment, amount: op.amount, closesRounding: choice.closesRounding, wholeMonth: choice.wholeMonth,
                                                       separate: [FinamiSimilarRecord(op)], marked: .different(choice.seen))
                    queue.append(.init(request: request, success: "Платіж зараховано до «\(contract.name)».",
                                       failure: "Платіж не зараховано до «\(contract.name)». Операцію записано, прив’яжи її в розстрочці вручну."))
                }
                plans[id] = advanced
            }
        }
        return notes
    }
    /// Step V: the same order as for installments. A failed link leaves an ordinary expense.
    private func linkSubscriptions(in d: inout Database, queue: inout [FinamiStatementLink<FinamiPaymentRequest>]) -> [String] {
        var notes: [String] = []
        let code = d.accounts.first(where: { $0.id == account })?.code ?? "UAH"
        for row in rows where subscriptions[row.id] != nil || newSubscriptions[row.id] != nil {
            guard let op = d.operations.first(where: { $0.account == account && $0.bankKey == row.key && $0.kind == .expense }) else { continue }
            if let draft = newSubscriptions[row.id] {
                let failed = "Підписку «\(draft.name)» не створено. Створи її вручну."
                guard let charge = finamiSubscriptionCharge(row),
                      let record = finamiSubscriptionFromCharge(name: draft.name, amount: charge.amount, currency: charge.currency, period: draft.period, date: op.date) else { notes.append(failed); continue }
                // The charge is the first payment. In another currency it is linked when the bank has named the amount.
                let taken = op.sourceMinor ?? op.amount, foreign = FinamiForeignAmount(op, account: code)
                let exact = record.currency == code ? taken == record.amount : foreign?.currency == record.currency && foreign?.amount == record.amount
                let paid = exact && !(d.paidRecords ?? []).contains(where: { $0.operationID == op.id })
                    ? FinamiPaidRecord(paymentID: record.id, scheduledDate: op.date, paidDate: op.date, amount: record.amount, currency: record.currency, accountID: account, operationID: op.id,
                                       chargedAmount: record.currency == code ? nil : taken, chargedCurrency: record.currency == code ? nil : code) : nil
                guard Self.change(&d, {
                    $0.subscriptions = ($0.subscriptions ?? []) + [record]
                    if let paid { $0.paidRecords = ($0.paidRecords ?? []) + [paid] }
                }) else { notes.append(failed); continue }
                notes.append("Створено підписку «\(record.name)».")
            } else if let id = subscriptions[row.id], let r = d.subscriptions?.first(where: { $0.id == id }), finamiSubscriptionLinkable(r, accountCode: code, row: row) {
                guard let payment = finamiUpcomingPayments(d).first(where: { $0.id == id && $0.subscription }) else { notes.append("Оплату не прив’язано до «\(r.name)»."); continue }
                let request = FinamiPaymentRequest(payment: payment, mode: .existing, paidDate: op.date, accountID: account, existing: op, kind: .expense,
                                                   amount: prices[row.id] == nil ? nil : finamiSubscriptionCharge(row)?.amount, unlinked: unlinked[row.id], price: prices[row.id])
                var done = "Оплату зараховано до «\(r.name)»."
                if case .same? = unlinked[row.id] { done = "Списання прив’язано до записаної оплати «\(r.name)», наступна дата не змінилася." }
                queue.append(.init(request: request, success: done, failure: "Оплату не зараховано до «\(r.name)». Витрату записано, прив’яжи її в деталях підписки."))
            }
        }
        return notes
    }
}

extension FinamiImportPreparation {
    /// The import and everything that belongs to it, in one database and one file.
    static func prepare(before: Database, operations: [Operation], recordUndo: Bool, choices: FinamiStatementChoices) throws -> (database: Database, bytes: Data, notes: [String]) {
        let imported = try prepared(before: before, operations: operations, recordUndo: recordUndo)
        var linked = imported
        let notes = choices.apply(to: &linked)
        let database = try FinamiMutationPreparation.prepare(before: imported, candidate: linked).0
        return (database, try JSONEncoder().encode(database), notes)
    }
}
