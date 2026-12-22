import Foundation

// Unpaid payments, their confirmation and its undo. Everything uses one copy of the database and never Store, so a
// command checks it with the newest data.

// Move by local calendar days so a clock change does not shift the reminder by an hour.
func finamiRenewedReminder(_ reminder: Date, from payment: Date, to next: Date, calendar: Calendar = .current) -> Date {
    if next == payment { return reminder }
    if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: payment), to: calendar.startOfDay(for: next)).day,
       let shifted = calendar.date(byAdding: .day, value: days, to: reminder) {
        return shifted
    }
    return next.addingTimeInterval(reminder.timeIntervalSince(payment))
}

struct FinamiPayment: Identifiable {
    var id:String; var name:String; var kind:String; var date:Date; var amount:Int64; var currency:String; var remaining:Int64?; var subscription:Bool; var recurringAmount:Int64? = nil
    var confirmedSchedule: [FinamiScheduleRow]? = nil
    var agreedDay: Int? = nil
    // Monthly unless a subscription has another period.
    var component: Calendar.Component = .month
    var step = 1
    /// The earliest unpaid date. It may be overdue.
    var firstDate: Date { min(date, confirmedSchedule?.first?.date ?? date) }
    /// Every unpaid date in the interval. nil: the schedule cannot be calculated completely, so no total may use it.
    func occurrences(in interval: DateInterval) -> [FinamiPlannedOccurrence]? {
        if let rows = confirmedSchedule {
            return rows.enumerated().compactMap { index, row in
                guard row.date >= interval.start, row.date < interval.end else { return nil }
                return .init(id: id + "|" + String(row.date.timeIntervalSinceReferenceDate), paymentID: id, date: row.date, amount: row.amount, projected: index > 0)
            }
        }
        return finamiPlannedOccurrences(id:id,start:date,amount:amount,remaining:remaining,subsequentAmount:recurringAmount,component:component,step:step,interval:interval,day:agreedDay)
    }
    /// The date of the last unpaid payment, from the same dates as the calendar: a partly paid payment, the agreed day and a
    /// bank schedule all count. nil for a payment without an end, or when its dates do not reach the whole remainder.
    var lastDate: Date? {
        guard remaining != nil || confirmedSchedule != nil, FinamiRecurrence.valid(firstDate),
              let end = Calendar.current.date(byAdding: .year, value: 60, to: firstDate),
              let rows = occurrences(in: DateInterval(start: firstDate, end: end)), let last = rows.last else { return nil }
        // A bank schedule ends on its own last date, however far that is.
        if let schedule = confirmedSchedule { return schedule.map(\.date).max() }
        var total: Int64 = 0
        for row in rows {
            let (next, overflow) = total.addingReportingOverflow(row.amount)
            guard !overflow else { return nil }
            total = next
        }
        return total >= (remaining ?? 0) ? last.date : nil
    }
    var overdue:Bool { Calendar.current.startOfDay(for:date) < Calendar.current.startOfDay(for:Date()) }
}
/// Reference-home tile: unpaid subscription occurrences before the horizon, including overdue dates.
/// Never add different currencies, and never return a partial sum as a complete one.
func finamiReferenceSubscriptionTotals(_ payments: [FinamiPayment], before end: Date) -> [String: Int64]? {
    guard FinamiRecurrence.valid(end) else { return nil }
    var totals: [String: Int64] = [:]
    var count = 0
    for payment in payments where payment.subscription {
        guard FinamiRecurrence.valid(payment.firstDate), payment.amount > 0 else { return nil }
        guard payment.firstDate < end else { continue }
        guard let rows = payment.occurrences(in: DateInterval(start: payment.firstDate, end: end)) else { return nil }
        guard rows.count <= 100_000 - count else { return nil }
        count += rows.count
        for row in rows {
            guard row.amount > 0 else { return nil }
            let (sum, overflow) = (totals[payment.currency] ?? 0).addingReportingOverflow(row.amount)
            guard !overflow else { return nil }
            totals[payment.currency] = sum
        }
    }
    return totals
}

/// One unpaid date of one payment.
struct FinamiDuePayment {
    let payment: FinamiPayment
    let occurrence: FinamiPlannedOccurrence
    /// Only the earliest unpaid date opens the payment and can be paid: its details and its payment are about that date.
    var isFirstUnpaid: Bool { occurrence.date == payment.firstDate }
}

/// Unpaid payments of contracts and subscriptions, the earliest first.
func finamiUpcomingPayments(_ d: Database) -> [FinamiPayment] {
    let debts = d.obligations.filter { $0.remaining > 0 && [.installment,.owe,.recurring].contains($0.kind) }.map { o in FinamiPayment(id:o.id,name:o.name,kind:o.kind.title,date:o.due,amount:o.nextCharge,currency:"UAH",remaining:o.remaining,subscription:false,recurringAmount:o.monthly > 0 ? o.monthly : nil,confirmedSchedule:o.confirmedSchedule,agreedDay:o.dueDay) }
    let subs = (d.subscriptions ?? []).filter(\.active).map { r in FinamiPayment(id:r.id,name:r.name,kind:"Підписка",date:r.next,amount:r.amount,currency:r.currency,remaining:nil,subscription:true,agreedDay:r.billingDay,component:r.period.component,step:r.period.step) }
    return (debts+subs).sorted { $0.date < $1.date }
}

/// Entries that a person has written into the history of a subscription by hand: they have moved its next date, but no
/// recorded payment belongs to them. New links share the identifier. Older ones were saved with the same date, amount and
/// currency. One record explains one entry, so two real payments of one day stay two.
/// A payment that was only marked as paid has a record without an operation. Its period is closed as well, and it still
/// waits for its debit (ChatGPT, 16.12: marking it and then linking the debit closed a second period), so it is offered too.
func finamiUnlinkedPayments(of r: SubscriptionRecord, records: [FinamiPaidRecord]) -> [SubscriptionPayment] {
    var own = records.filter { $0.paymentID == r.id && $0.operationID != nil }
    var rest: [SubscriptionPayment] = []
    for entry in r.payments {
        if let i = own.firstIndex(where: { $0.id == entry.id }) { own.remove(at: i) } else { rest.append(entry) }
    }
    return rest.filter { entry in
        guard let i = own.firstIndex(where: { $0.paidDate == entry.date && $0.amount == entry.amount && $0.currency == entry.currency }) else { return true }
        own.remove(at: i)
        return false
    }
}
/// Those of them that can be this payment: the same sum within a week. Only a person can say whether they are.
func finamiUnlinkedPayments(subscription id: String, currency: String, amount: Int64, date: Date, in d: Database) -> [SubscriptionPayment] {
    guard let r = d.subscriptions?.first(where: { $0.id == id }) else { return [] }
    return finamiUnlinkedPayments(of: r, records: d.paidRecords ?? [])
        .filter { $0.currency == currency && $0.amount == amount && abs($0.date.timeIntervalSince(date)) <= 7 * 86400 }
        .sorted { $0.date > $1.date }
}
/// The record of an entry that was only marked as paid: no operation yet. Found by the shared identifier, or as older
/// links are, by the same date, amount and currency.
func finamiMarkedOnlyRecord(for entry: SubscriptionPayment, subscription id: String, records: [FinamiPaidRecord]) -> FinamiPaidRecord? {
    let waiting = records.filter { $0.paymentID == id && $0.operationID == nil }
    return waiting.first { $0.id == entry.id }
        ?? waiting.first { $0.paidDate == entry.date && $0.amount == entry.amount && $0.currency == entry.currency }
}
/// Records only marked as paid that the question about these entries covers. The «Це інша, окрема оплата» switch leaves
/// them out, so nobody has to call a payment different before the question lets them call it the same (ChatGPT, 16.12).
func finamiAskedMarkedRecords(subscription id: String, currency: String, amount: Int64, date: Date, in d: Database) -> Set<String> {
    let records = d.paidRecords ?? []
    return Set(finamiUnlinkedPayments(subscription: id, currency: currency, amount: amount, date: date, in: d)
        .compactMap { finamiMarkedOnlyRecord(for: $0, subscription: id, records: records)?.id })
}
/// The answer about these entries, exactly as they were on the screen.
enum FinamiUnlinkedAnswer: Equatable {
    /// This entry is the payment. Its period is closed already, so only the record and its link are missing.
    case same(SubscriptionPayment)
    /// None of these entries is the payment. It closes one more period.
    case different([SubscriptionPayment])
    func settles(_ found: [SubscriptionPayment]) -> Bool {
        switch self {
        case .same(let entry): return found.contains(entry)
        case .different(let seen): return found.allSatisfy { seen.contains($0) }
        }
    }
}

/// What a person has confirmed. The payment has the values that were on the screen.
struct FinamiPaymentRequest {
    /// Also the identifier of the record, so the same request can never be recorded twice.
    let id = UUID().uuidString
    let payment: FinamiPayment
    let mode: FinamiPaymentMode
    let paidDate: Date
    /// Not used when the payment is only marked as paid.
    var accountID = ""
    /// The recorded operation that becomes the payment, exactly as it was when the person chose it.
    var existing: Operation? = nil
    var kind = Kind.expense
    /// nil: the planned amount.
    var amount: Int64? = nil
    var searchDays = 7
    /// Similar operations and recorded payments that were on the screen when the person called this payment a different
    /// one. Anything similar that came or changed later still stops it.
    var separate: Set<FinamiSimilarRecord> = []
    /// The answer about entries that were written into the history of the subscription by hand.
    var unlinked: FinamiUnlinkedAnswer? = nil
    /// The complete operation from its editor. It becomes the payment.
    var draft: Operation? = nil
    var learnCategory = false
    var alreadyCounted = false
    /// The answer about payments of the contract that were only marked as paid.
    var marked: FinamiMarkedAnswer? = nil
}

/// The answer about payments of a contract that were only marked as paid, exactly as they were on the screen.
enum FinamiMarkedAnswer: Equatable {
    /// This debit belongs to the marked payment: only the link is missing.
    case same(FinamiSimilarRecord)
    /// It is none of them and closes one more payment.
    case different(Set<FinamiSimilarRecord>)
    func settles(_ found: [FinamiPaidRecord]) -> Bool {
        switch self {
        case .same(let record): return found.contains { FinamiSimilarRecord($0) == record }
        case .different(let seen): return found.allSatisfy { seen.contains(FinamiSimilarRecord($0)) }
        }
    }
}
/// No marks and no answer, or an answer about exactly these marks. A chosen mark that is gone needs a new answer.
func finamiMarkedSettled(_ answer: FinamiMarkedAnswer?, _ found: [FinamiPaidRecord]) -> Bool { answer?.settles(found) ?? found.isEmpty }
/// History of its own is only for a debit that is none of the marked payments, otherwise one payment gets two records.
private func finamiNotMarked(_ op: Operation, answer: FinamiMarkedAnswer?, payment: FinamiPayment, records: [FinamiPaidRecord]) -> Bool {
    let found = finamiMarkedPayments(payment.id, currency: payment.currency, amount: op.sourceMinor ?? op.amount, date: op.date, records: records)
    if case .same? = answer { return false }
    return finamiMarkedSettled(answer, found)
}
/// Adds the debit to a payment that was only marked as paid. The record keeps its identifier, dates and undo data; the
/// debt, the schedule and the reminders have already moved when it was marked.
func finamiAttachMarkedPayment(_ chosen: FinamiSimilarRecord, to operation: Operation, in d: inout Database) throws {
    var records = d.paidRecords ?? []
    guard let i = records.firstIndex(where: { $0.operationID == nil && FinamiSimilarRecord($0) == chosen }),
          !records.contains(where: { $0.operationID == operation.id }), d.operations.contains(where: { $0.id == operation.id }),
          finamiPaymentDebitKind(operation.kind), operation.date <= Date(), (operation.sourceMinor ?? operation.amount) == records[i].amount,
          d.accounts.contains(where: { $0.id == operation.account && $0.code == records[i].currency }) else {
        throw FinamiEditConflict.related("Позначену оплату або списання вже змінено. Відкрий платіж знову.")
    }
    records[i].operationID = operation.id
    records[i].accountID = operation.account
    d.paidRecords = records
}

/// A payment entered in the editor of a contract together with its operation.
struct FinamiEditorPayment {
    /// The contract with everything changed in the editor except this payment. A cancelled payment returns to it.
    let before: Obligation
    let operation: Operation
}
/// The record that keeps this operation from being offered as one more payment. Someone else's debt and a goal are never
/// paid with a linked debit, so they have none.
func finamiEditorPaymentRecord(_ payment: FinamiEditorPayment, after: Obligation, reminders: [PersonalReminder]) throws -> FinamiPaidRecord? {
    let before = payment.before, operation = payment.operation
    let amount = operation.sourceMinor ?? operation.amount
    let (paid, overflow) = before.paid.addingReportingOverflow(amount)
    guard before.id == after.id, before.kind == after.kind, amount > 0, !overflow, after.paid == paid else { throw FinamiEditConflict.changed }
    guard [.installment, .owe, .recurring].contains(after.kind) else { return nil }
    // The editor leaves the reminders of a contract as they are.
    let linked = reminders.filter { $0.linkedID == after.id }
    return FinamiPaidRecord(paymentID: after.id, scheduledDate: before.due, paidDate: operation.date, amount: amount, currency: "UAH",
                            accountID: operation.account, operationID: operation.id,
                            obligationUndo: .init(beforePaid: before.paid, beforeDue: before.due, beforeProgress: before.currentDuePaid,
                                                  afterPaid: after.paid, afterDue: after.due, afterProgress: after.currentDuePaid,
                                                  target: after.target, monthly: after.monthly, priorReminders: linked, renewedReminders: linked,
                                                  beforeSchedule: before.confirmedSchedule, afterSchedule: after.confirmedSchedule,
                                                  dueDay: .init(before: before.dueDay, after: after.dueDay)))
}
/// A manual repayment from an older editor can keep the previous contract name.
func finamiMaybeCounted(_ operation: Operation, for payment: FinamiPayment, in db: Database) -> Bool {
    // A name or category cannot indicate a previously counted debit on an unpaid contract.
    guard !payment.subscription,
          let contract = db.obligations.first(where: { $0.id == payment.id }),
          contract.paid > 0 else { return false }
    if finamiCanAttachHistory(operation, for: payment, in: db) { return true }
    guard operation.category == "Інше", operation.kind == .creditRepayment || operation.kind == .expense else { return false }
    // The contract editor requires a name and copies it into the note. An empty
    // note with the default category alone cannot identify a renamed contract.
    guard !operation.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    if operation.note == payment.name { return true }
    return operation.kind == .creditRepayment && operation.sourceBank == nil && operation.bankKey == nil
        && operation.captureSource == nil && operation.importBatch == nil
}

/// Only the part of the paid total without a record can absorb an existing debit.
func finamiCanAttachHistory(_ op: Operation, for payment: FinamiPayment, in db: Database) -> Bool {
    guard !payment.subscription, payment.currency == "UAH",
          let contract = db.obligations.first(where: { $0.id == payment.id }),
          [.owe, .recurring, .installment].contains(contract.kind) else { return false }
    let amount = op.sourceMinor ?? op.amount
    var available = contract.paid
    guard amount > 0, available >= amount else { return false }
    for record in db.paidRecords ?? [] {
        if record.operationID == op.id { return false }
        if record.paymentID == contract.id {
            guard record.amount >= 0, record.amount <= available else { return false }
            available -= record.amount
        }
    }
    return amount <= available
}

private func finamiPlacePaymentOperation(_ added: Operation, learn: Bool, in d: inout Database) {
    d.operations.removeAll { $0.id == added.id }
    d.operations.append(added)
    if learn && (added.kind == .expense || added.kind == .income) && !added.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        var rules = d.merchantRules ?? [:]
        finamiRememberMerchant(added.note, kind: added.kind, category: added.category, rules: &rules)
        d.merchantRules = rules
    }
}

/// Moves the schedule and changes the operation, the history and the reminders together. d: a copy of the newest
/// database. After an error it can be half changed and must be dropped.
func finamiConfirmPayment(_ request: FinamiPaymentRequest, in d: inout Database) throws {
    let payment = request.payment, records = d.paidRecords ?? []
    let changed = FinamiEditConflict.related("Платіж уже змінено. Відкрий його знову.")
    guard !records.contains(where: { $0.id == request.id }), request.paidDate <= Date(),
          let live = finamiUpcomingPayments(d).first(where: { $0.id == payment.id && $0.subscription == payment.subscription }),
          live.date == payment.date, live.amount == payment.amount, live.amount > 0, live.currency == payment.currency,
          // A new operation gets this name.
          live.name == payment.name,
          live.kind == payment.kind, live.remaining == payment.remaining, live.confirmedSchedule == payment.confirmedSchedule,
          live.recurringAmount == payment.recurringAmount, live.agreedDay == payment.agreedDay,
          live.component == payment.component, live.step == payment.step else { throw changed }
    let amount = request.amount ?? payment.amount
    let partial = payment.kind == ObligationKind.installment.title && !payment.subscription
    guard amount > 0, partial ? amount <= (live.remaining ?? 0) : amount == live.amount else {
        throw FinamiEditConflict.related("Сума не відповідає залишку або плановому платежу.")
    }
    if live.confirmedSchedule != nil, amount > live.amount, amount != live.remaining {
        throw FinamiEditConflict.related("Для дострокової часткової оплати потрібен оновлений графік банку. Можна сплатити поточний внесок або весь залишок.")
    }
    // A payment that was only marked as paid and now gets its debit is not another similar payment.
    var marked: FinamiPaidRecord?
    if payment.subscription, case .same(let chosen)? = request.unlinked {
        marked = finamiMarkedOnlyRecord(for: chosen, subscription: payment.id, records: records)
    }
    if payment.subscription && request.mode != .existing {
        // A marked payment is answered by the question below (same or different), not by this switch.
        let asked = finamiAskedMarkedRecords(subscription: payment.id, currency: payment.currency, amount: amount, date: request.paidDate, in: d)
        let recent = finamiRecentSubscriptionPayments(records, paymentID: payment.id, currency: payment.currency, amount: amount, date: request.paidDate)
            .filter { $0.id != marked?.id && !asked.contains($0.id) }
        guard recent.allSatisfy({ request.separate.contains(FinamiSimilarRecord($0)) }) else {
            throw FinamiEditConflict.related("Схожу оплату цієї підписки вже записано. Перевір історію або підтвердь, що це інший платіж.")
        }
    }

    // The operation: a new one, one from its editor or one that is already recorded.
    let account = d.accounts.first { $0.id == request.accountID && $0.code == payment.currency }
    let candidates = finamiEligiblePaymentOperations(d.operations, records: records, account: request.accountID, currency: payment.currency, amount: amount,
                                                     date: request.paidDate, searchDays: request.mode == .existing ? request.searchDays : 7)
    let seen = candidates.allSatisfy { request.separate.contains(FinamiSimilarRecord($0)) }
    var existing: Operation?
    if request.mode == .existing {
        guard let chosen = request.existing else { throw FinamiEditConflict.related("Обери списання, яке потрібно прив’язати.") }
        // The same rule as in the editors: not only the amount, the account and the date have to match.
        try FinamiEditConflictGuard(saved: chosen).place(of: chosen.id, in: d.operations)
        existing = candidates.first { $0.id == chosen.id }
    }
    var added: Operation?
    if let draft = request.draft {
        guard request.mode == .newOperation, let account,
              finamiPaymentDraftMatches(draft, account: account, currency: payment.currency, amount: amount),
              draft.date == request.paidDate, !records.contains(where: { $0.operationID == draft.id }),
              draft.kind != .transfer || (draft.destination != draft.account && d.accounts.contains(where: { $0.id == draft.destination }) && (draft.destinationMinor ?? draft.amount) > 0) else {
            throw FinamiEditConflict.related("Операція не відповідає вибраному платежу або вже прив’язана.")
        }
        guard seen || d.operations.contains(where: { $0.id == draft.id }) else {
            throw FinamiEditConflict.related("Є схоже списання. Відкрий наявну операцію або підтвердь окрему оплату.")
        }
        added = draft
    } else if request.mode == .newOperation {
        guard seen else { throw FinamiEditConflict.related("Є схоже списання. Прив’яжи його або підтвердь, що це інша оплата.") }
        let category = payment.subscription ? "📺 Підписки" : partial ? "💳 Розстрочка" : "Без категорії"
        guard let account, let operation = finamiNewPaymentOperation(name: payment.name, account: account, currency: payment.currency, amount: amount, date: request.paidDate,
                                                                     kind: request.kind, rate: fxRate(d.currencyPreferences?.usdRate ?? ""),
                                                                     categories: d.expenseCategories, preferredCategory: category) else {
            throw FinamiEditConflict.related("Перевір рахунок, валюту та курс.")
        }
        added = operation
    } else if request.mode == .existing {
        guard account != nil, existing != nil else {
            throw FinamiEditConflict.related("Операцію вже використано або вона не відповідає платежу.")
        }
    }
    if request.alreadyCounted {
        guard let op = existing, request.mode == .existing, request.separate.isEmpty,
              finamiCanAttachHistory(op, for: payment, in: d), finamiNotMarked(op, answer: request.marked, payment: payment, records: records),
              let o = d.obligations.first(where: { $0.id == payment.id }) else { throw changed }
        // Undo removes just this link. Neither action advances the schedule or changes the balance.
        let reminders = (d.reminders ?? []).filter { $0.linkedID == o.id }
        let undo = FinamiObligationUndo(beforePaid: o.paid, beforeDue: o.due, beforeProgress: o.currentDuePaid,
                                        afterPaid: o.paid, afterDue: o.due, afterProgress: o.currentDuePaid,
                                        target: o.target, monthly: o.monthly, priorReminders: reminders, renewedReminders: reminders,
                                        beforeSchedule: o.confirmedSchedule, afterSchedule: o.confirmedSchedule,
                                        dueDay: .init(before: o.dueDay, after: o.dueDay))
        d.paidRecords = records + [FinamiPaidRecord(id: request.id, paymentID: o.id, scheduledDate: op.date, paidDate: op.date,
                                                   amount: amount, currency: payment.currency, accountID: op.account,
                                                   operationID: op.id, obligationUndo: undo, historicalOnly: true)]
        return
    }
    let linked = added ?? existing
    // A payment that was only marked as paid has moved the schedule already. Its debit must not move it once more.
    if !payment.subscription, let linked {
        let found = finamiMarkedPayments(payment.id, currency: payment.currency, amount: amount, date: linked.date, records: records)
        if case .same(let chosen)? = request.marked {
            guard request.marked?.settles(found) == true else { throw changed }
            if let added { finamiPlacePaymentOperation(added, learn: request.learnCategory, in: &d) }
            try finamiAttachMarkedPayment(chosen, to: linked, in: &d)
            return
        }
        guard finamiMarkedSettled(request.marked, found) else {
            throw FinamiEditConflict.related("Таку оплату вже позначено сплаченою. Відкрий платіж і вибери, чи це та сама оплата.")
        }
    } else if case .same? = request.marked { throw changed }
    // The operation as it is saved now: the person has answered about this one.
    if let saved = linked.flatMap({ operation in d.operations.first { $0.id == operation.id } }), finamiMaybeCounted(saved, for: payment, in: d),
       !request.separate.contains(FinamiSimilarRecord(saved)) {
        throw FinamiEditConflict.related("Можливо, це списання вже враховано в сплаченій сумі. Перевір її та підтвердь, що це ще не врахована оплата.")
    }
    let paidDate = existing?.date ?? request.paidDate

    // An entry written by hand has already closed its period. Without an answer the same payment would close another one.
    var entry: SubscriptionPayment?
    if payment.subscription {
        let found = finamiUnlinkedPayments(subscription: payment.id, currency: payment.currency, amount: amount, date: paidDate, in: d)
        if case .same(let chosen)? = request.unlinked {
            guard found.contains(chosen) else { throw FinamiEditConflict.related("Записану раніше оплату вже змінено або прив’язано. Відкрий платіж знову.") }
            guard request.mode != .markOnly else { throw FinamiEditConflict.related("Цю оплату вже записано. Позначати її ще раз не потрібно.") }
            entry = chosen
        } else if !found.isEmpty {
            guard request.unlinked?.settles(found) == true else {
                throw FinamiEditConflict.related("В історії підписки вже є така оплата. Відкрий платіж і вибери, чи це та сама оплата.")
            }
        }
    }
    if entry != nil, let marked {
        // It was only marked as paid: its record gets the operation. The date, the history and the reminders stay.
        guard let linked, let i = records.firstIndex(where: { $0.id == marked.id && $0.operationID == nil }) else { throw changed }
        if let added { finamiPlacePaymentOperation(added, learn: request.learnCategory, in: &d) }
        var updated = records
        updated[i].operationID = linked.id
        updated[i].accountID = request.accountID
        d.paidRecords = updated
        return
    }
    if let entry {
        // The next date, the reminders and the history stay as they are.
        guard !records.contains(where: { $0.id == entry.id }), let r = d.subscriptions?.first(where: { $0.id == payment.id }) else { throw changed }
        let scheduled = FinamiRecurrence.date(from: entry.through, adding: r.period.component, value: -r.period.step, day: r.billingDay) ?? entry.date
        if let added { finamiPlacePaymentOperation(added, learn: request.learnCategory, in: &d) }
        d.paidRecords = records + [FinamiPaidRecord(id: entry.id, paymentID: payment.id, scheduledDate: scheduled, paidDate: paidDate, amount: amount,
                                                    currency: payment.currency, accountID: request.accountID, operationID: linked?.id)]
        return
    }
    var record = FinamiPaidRecord(id: request.id, paymentID: payment.id, scheduledDate: payment.date, paidDate: paidDate,
                                  amount: amount, currency: payment.currency, accountID: request.mode == .markOnly ? nil : request.accountID, operationID: linked?.id)

    // The schedule.
    var next: Date?
    var before: Obligation?
    if payment.subscription {
        guard let i = d.subscriptions?.firstIndex(where: { $0.id == payment.id }), var r = d.subscriptions?[i] else { throw changed }
        guard let end = FinamiRecurrence.nextDue(after: r.next, adding: r.period.component, step: r.period.step, day: r.billingDay) else {
            throw FinamiEditConflict.related("Не вдалося порахувати дату наступної оплати. Перевір дату підписки.")
        }
        r.billingDay = FinamiRecurrence.dayToKeep(r.billingDay, for: r.next)
        // The same identifier as the record, so later nobody has to guess which entry belongs to it.
        r.payments.append(.init(id: record.id, date: record.paidDate, amount: amount, currency: payment.currency, through: end))
        r.next = end
        d.subscriptions?[i] = r
        next = end
    } else {
        guard let i = d.obligations.firstIndex(where: { $0.id == payment.id }) else { throw changed }
        before = d.obligations[i]
        let advanced = d.obligations[i].kind == .installment ? finamiApplyInstallment(&d.obligations[i], scheduled: payment.date, amount: amount)
            : finamiAdvanceObligation(&d.obligations[i], scheduled: payment.date, amount: amount)
        guard advanced else { throw FinamiEditConflict.related("Не вдалося оновити графік. Перевір дату та суму платежу.") }
        if d.obligations[i].remaining > 0 { next = d.obligations[i].due }
    }
    if let added { finamiPlacePaymentOperation(added, learn: request.learnCategory, in: &d) }

    // Reminders keep their distance from the payment. FinamiReminderSync changes their notifications after the write.
    let previous = (d.reminders ?? []).filter { $0.linkedID == payment.id }
    var renewed: [PersonalReminder] = []
    d.reminders?.removeAll { $0.linkedID == payment.id }
    if let next {
        for reminder in previous {
            var copy = reminder
            copy.date = finamiRenewedReminder(reminder.date, from: payment.date, to: next)
            if copy.date > Date() || next == payment.date { renewed.append(copy) }
        }
        d.reminders = (d.reminders ?? []) + renewed
    }
    if let before, let after = d.obligations.first(where: { $0.id == before.id }) {
        record.obligationUndo = .init(beforePaid: before.paid, beforeDue: before.due, beforeProgress: before.currentDuePaid,
                                      afterPaid: after.paid, afterDue: after.due, afterProgress: after.currentDuePaid,
                                      target: before.target, monthly: before.monthly, priorReminders: previous, renewedReminders: renewed,
                                      beforeSchedule: before.confirmedSchedule, afterSchedule: after.confirmedSchedule,
                                      dueDay: .init(before: before.dueDay, after: after.dueDay))
    }
    d.paidRecords = records + [record]
}

/// The last payment of a contract, only while the contract and its reminders are exactly as they were after it.
func finamiUndoablePayment(_ id: String, in d: Database) -> (record: FinamiPaidRecord, undo: FinamiObligationUndo)? {
    guard let record = d.paidRecords?.first(where: { $0.id == id }), let u = record.obligationUndo,
          d.paidRecords?.last(where: { $0.paymentID == record.paymentID })?.id == id,
          let o = d.obligations.first(where: { $0.id == record.paymentID }),
          o.paid == u.afterPaid, o.due == u.afterDue, o.currentDuePaid == u.afterProgress, o.target == u.target, o.monthly == u.monthly,
          o.confirmedSchedule == u.afterSchedule, u.dueDay.map({ $0.after == o.dueDay }) ?? true,
          let reminders = finamiReminderFingerprint((d.reminders ?? []).filter { $0.linkedID == o.id }),
          reminders == finamiReminderFingerprint(u.renewedReminders) else { return nil }
    return (record, u)
}
/// Only the schedule, the history and the reminders. The bank operation stays.
func finamiUndoPayment(_ id: String, in d: inout Database) throws {
    guard let (record, u) = finamiUndoablePayment(id, in: d), let i = d.obligations.firstIndex(where: { $0.id == record.paymentID }) else {
        throw FinamiEditConflict.related("Графік змінився або ця оплата не підтримує безпечне скасування.")
    }
    d.obligations[i].paid = u.beforePaid
    d.obligations[i].due = u.beforeDue
    d.obligations[i].currentDuePaid = u.beforeProgress
    d.obligations[i].confirmedSchedule = u.beforeSchedule
    // Older records did not keep the day. It stays as it is and applies only to the last day of a short month.
    if let day = u.dueDay { d.obligations[i].dueDay = day.before }
    d.paidRecords?.removeAll { $0.id == id }
    d.reminders?.removeAll { $0.linkedID == record.paymentID }
    d.reminders = (d.reminders ?? []) + u.priorReminders
}
