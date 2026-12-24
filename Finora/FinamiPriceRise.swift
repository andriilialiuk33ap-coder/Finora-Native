import Foundation

// 2026-12-23 (owner, idea 1): the app says by itself that a subscription costs more now. Only a suggestion: the debit becomes
// the payment, and the price changes, after a tap, through the usual payment path with all of its checks.

/// A debit of a subscription that is due, larger than its price.
struct FinamiPriceRise: Identifiable, Equatable {
    let subscription: String, name: String, currency: String
    let old: Int64, new: Int64
    /// What the rise adds in a year, nil when it does not fit.
    let yearly: Int64?
    let operation: Operation
    /// The history already has an entry that can be this payment, so the payment sheet has to ask about it.
    let needsSheet: Bool
    /// The debit: a dismissed one never hides the rise that comes later.
    var id: String { subscription + "|" + operation.id }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.old == b.old && a.new == b.new && a.operation == b.operation && a.needsSheet == b.needsSheet }

    func request(_ payment: FinamiPayment, price: FinamiPriceAnswer) -> FinamiPaymentRequest {
        FinamiPaymentRequest(payment: payment, mode: .existing, paidDate: operation.date, accountID: operation.account, existing: operation, amount: new, price: price)
    }
}

/// How many payments a year has: 52 weeks as in the monthly total of subscriptions.
func finamiPaymentsPerYear(_ component: Calendar.Component, step: Int) -> Int64? {
    guard step > 0 else { return nil }
    switch component {
    case .year: return step == 1 ? 1 : nil
    case .month: return 12 % step == 0 ? Int64(12 / step) : nil
    case .day: return step == 7 ? 52 : nil
    case .weekOfYear: return step == 1 ? 52 : nil
    default: return nil
    }
}

/// Subscriptions whose latest unlinked debit is larger than their price, the nearest payment first. With two subscriptions
/// of one seller nobody can tell which of them it is, and a debit of the usual price is the payment itself.
func finamiPriceRises(_ d: Database, payments: [FinamiPayment], now: Date = Date()) -> [FinamiPriceRise] {
    let due = payments.filter { $0.subscription && $0.amount > 0 }
    guard let first = due.map(\.date).min(), let last = due.map(\.date).max() else { return [] }
    // Only the debits near a payment: the whole ledger is read once.
    let week: TimeInterval = 7 * 86_400, records = d.paidRecords ?? []
    let near = d.operations.filter { $0.date <= now && $0.date >= first.addingTimeInterval(-week) && $0.date <= last.addingTimeInterval(week) && finamiPaymentDebitKind($0.kind) }
    guard !near.isEmpty else { return [] }
    return due.compactMap { payment -> FinamiPriceRise? in
        guard let r = d.subscriptions?.first(where: { $0.id == payment.id }) else { return nil }
        let named = near.filter { finamiNameMatches(payment.name, note: $0.note) }
        guard !named.isEmpty else { return nil }
        var found: [FinamiRepricedDebit] = []
        for account in d.accounts {
            let own = named.filter { $0.account == account.id }
            guard !own.isEmpty else { continue }
            // The usual price is there too: that debit is the payment.
            guard finamiPaymentCandidates(own, records: records, account: account, currency: payment.currency, amount: payment.amount, date: payment.date, name: payment.name, rate: nil)
                .allSatisfy({ finamiChargeNeedsAnswer($0, account: account, currency: payment.currency) }) else { return nil }
            found += finamiRepricedDebits(own, records: records, account: account, currency: payment.currency, amount: payment.amount, date: payment.date, name: payment.name)
        }
        guard let debit = found.max(by: { ($0.operation.date, $0.id) < ($1.operation.date, $1.id) }), debit.amount > payment.amount,
              finamiCanSetPrice(r, date: debit.operation.date),
              due.filter({ finamiNameMatches($0.name, note: debit.operation.note) }).count == 1 else { return nil }
        let entries = finamiUnlinkedPayments(subscription: payment.id, currency: payment.currency, amount: debit.amount, price: payment.amount, date: debit.operation.date, in: d)
        var yearly: Int64?
        if let times = finamiPaymentsPerYear(payment.component, step: payment.step) {
            let sum = (debit.amount - payment.amount).multipliedReportingOverflow(by: times)
            yearly = sum.overflow ? nil : sum.partialValue
        }
        return FinamiPriceRise(subscription: payment.id, name: payment.name, currency: payment.currency, old: payment.amount, new: debit.amount,
                               yearly: yearly, operation: debit.operation, needsSheet: !entries.isEmpty)
    }
}
