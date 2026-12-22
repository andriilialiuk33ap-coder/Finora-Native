import Foundation

// Step V (2026-12-09): subscriptions found in a statement, in the style of the approved step B cards.
// Pure suggestions. A payment is linked through the usual payment path, a new subscription is created, only after a tap.

/// Services that are billed as subscriptions. A first charge from one of them is enough for a suggestion.
let finamiKnownSubscriptionServices: [(match: String, name: String)] = [
    ("youtube", "YouTube Premium"), ("netflix", "Netflix"), ("spotify", "Spotify"), ("apple com bill", "Apple"), ("itunes", "Apple"),
    ("icloud", "iCloud+"), ("google one", "Google One"), ("megogo", "MEGOGO"), ("sweet tv", "SWEET.TV"), ("chatgpt", "ChatGPT"),
    ("openai", "ChatGPT"), ("deezer", "Deezer"), ("disney", "Disney+"), ("adobe", "Adobe"), ("microsoft 365", "Microsoft 365"),
    ("claude ai", "Claude"), ("anthropic", "Claude"), ("duolingo", "Duolingo"), ("telegram premium", "Telegram Premium")
]

/// The amount in the subscription's currency: the account amount for UAH, the original amount for a foreign charge.
func finamiSubscriptionCharge(_ row: BankRow) -> (amount: Int64, currency: String)? {
    guard row.signed < 0 else { return nil }
    let currency = row.currency.uppercased()
    if currency == "UAH" { return (abs(row.signed), "UAH") }
    // Subscriptions are kept in UAH or USD, like accounts.
    guard currency == "USD", let original = row.original, original > 0 else { return nil }
    return (original, currency)
}

/// An active subscription with the same name words and the same price whose next payment is close to this charge.
func finamiSubscriptionMatch(row: BankRow, subscriptions: [SubscriptionRecord], records: [FinamiPaidRecord]) -> SubscriptionRecord? {
    guard let charge = finamiSubscriptionCharge(row) else { return nil }
    return subscriptions.filter { r in
        guard r.active, finamiNameMatches(r.name, note: row.note), r.amount == charge.amount, r.currency == charge.currency,
              row.date >= r.next.addingTimeInterval(-10 * 86400), row.date <= r.next.addingTimeInterval(35 * 86400) else { return false }
        // A charge already recorded for this subscription near this date is history, not this payment.
        let near = Double(finamiRepeatDays(r.period.component, step: r.period.step)) * 86400
        return !records.contains { $0.paymentID == r.id && $0.currency == r.currency && $0.amount == r.amount && abs($0.paidDate.timeIntervalSince(row.date)) <= near }
    }.sorted { abs($0.next.timeIntervalSince(row.date)) < abs($1.next.timeIntervalSince(row.date)) }.first
}

/// An active subscription of this seller whose price can have changed: its payment is close and the amount is another one.
/// Only a suggestion. With two subscriptions of one seller nobody can tell which of them it is.
func finamiSubscriptionReprice(row: BankRow, subscriptions: [SubscriptionRecord], records: [FinamiPaidRecord]) -> SubscriptionRecord? {
    guard let charge = finamiSubscriptionCharge(row) else { return nil }
    let named = subscriptions.filter { $0.active && finamiNameMatches($0.name, note: row.note) }
    guard named.count == 1, let r = named.first, r.currency == charge.currency, finamiPriceCanBecome(charge.amount, from: r.amount),
          row.date >= r.next.addingTimeInterval(-10 * 86400), row.date <= r.next.addingTimeInterval(35 * 86400) else { return nil }
    let near = Double(finamiRepeatDays(r.period.component, step: r.period.step)) * 86400
    return records.contains { $0.paymentID == r.id && abs($0.paidDate.timeIntervalSince(row.date)) <= near } ? nil : r
}

/// Whether a payment of the subscription can be linked to this row: in the currency of the account, or when the bank has
/// named the amount in the currency of the subscription.
func finamiSubscriptionLinkable(_ r: SubscriptionRecord, accountCode: String, row: BankRow) -> Bool {
    r.currency == accountCode || (row.currency.uppercased() == r.currency && (row.original ?? 0) > 0)
}

struct FinamiSubscriptionProposal: Equatable {
    let name: String
    let amount: Int64
    let currency: String
    /// Earlier charges of the same merchant and amount about a month apart, this statement included.
    let repeats: Int
    let known: Bool
}

struct FinamiCharge: Equatable { let date: Date; let amount: Int64; let currency: String }
/// Earlier debits by merchant key, built once per screen: operations of every account and the rows of the statement.
func finamiChargeHistory(operations: [Operation], rows: [BankRow]) -> [String: [FinamiCharge]] {
    var result: [String: [FinamiCharge]] = [:]
    for o in operations where o.kind == .expense && !o.note.isEmpty {
        let usd = (o.originalCurrency ?? "UAH").uppercased() == "USD"
        let value: Int64? = usd ? o.originalAmount.map { abs($0) } : (o.sourceMinor ?? o.amount)
        guard let amount = value, amount > 0 else { continue }
        result[finamiMerchantKey(o.note), default: []].append(FinamiCharge(date: o.date, amount: amount, currency: usd ? "USD" : "UAH"))
    }
    for row in rows {
        guard let charge = finamiSubscriptionCharge(row) else { continue }
        result[finamiMerchantKey(row.note), default: []].append(FinamiCharge(date: row.date, amount: charge.amount, currency: charge.currency))
    }
    return result
}

/// A new subscription for a charge that is a known service, or that repeats monthly with the same amount.
func finamiSubscriptionProposal(row: BankRow, history: [String: [FinamiCharge]], subscriptions: [SubscriptionRecord]) -> FinamiSubscriptionProposal? {
    guard let charge = finamiSubscriptionCharge(row) else { return nil }
    let key = finamiMerchantKey(row.note)
    guard !key.isEmpty, !finamiWords(row.note).isEmpty else { return nil }
    // A subscription with this name already exists: its own card or its editor handles it.
    guard !subscriptions.contains(where: { finamiNameMatches($0.name, note: row.note) }) else { return nil }
    let known = finamiKnownSubscriptionServices.first { key.contains($0.match) }
    let calendar = Calendar(identifier: .gregorian)
    let earlier = (history[key] ?? []).filter { o in
        guard o.amount == charge.amount, o.currency == charge.currency, o.date < row.date else { return false }
        let days = calendar.dateComponents([.day], from: o.date, to: row.date).day ?? 0
        // Monthly within a few days, up to a year back.
        return (1...12).contains { months in abs(days - months * 30 - months / 2) <= 4 + months }
    }
    // The same charge can be both a recorded operation and a row of this statement: it counts once.
    let repeats = Set(earlier.map { calendar.startOfDay(for: $0.date) }).count
    guard known != nil || repeats >= 1 else { return nil }
    let name = known?.name ?? String(bankClean(row.note).prefix(40))
    return FinamiSubscriptionProposal(name: name, amount: charge.amount, currency: charge.currency, repeats: repeats, known: known != nil)
}

/// The new subscription: this charge is its first recorded payment, the next one a period later.
func finamiSubscriptionFromCharge(name: String, amount: Int64, currency: String, period: SubscriptionPeriod, date: Date, calendar: Calendar = .current) -> SubscriptionRecord? {
    let title = bankClean(name)
    guard !title.isEmpty, amount > 0, amount <= 1_000_000_000_000, ["UAH", "USD"].contains(currency),
          let next = FinamiRecurrence.nextDue(after: date, adding: period.component, step: period.step, calendar: calendar).map({ FinamiRecurrence.clearOfClockChange($0, calendar: calendar) }) else { return nil }
    var r = SubscriptionRecord(name: title, amount: amount, currency: currency, period: period, next: next)
    r.billingDay = period == .week ? nil : FinamiRecurrence.dayToKeep(nil, for: date, calendar: calendar)
    r.payments = [SubscriptionPayment(date: date, amount: amount, currency: currency, through: next)]
    return r
}

/// A payment that is linked after the import. Its result is known only when the store has written or refused it.
struct FinamiStatementLink<Request> {
    let request: Request
    let success: String
    let failure: String
}
/// Runs the links one after another and returns one honest line for each. perform: false means that it was refused at once
/// and never calls back, true means that it calls back exactly once. The imported expenses are saved already, so a refused
/// link never repeats the import.
@MainActor func finamiStatementLinkNotes<Request>(_ links: [FinamiStatementLink<Request>], perform: (Request, @escaping @MainActor (Bool) -> Void) -> Bool) async -> [String] {
    var notes: [String] = []
    for link in links {
        let saved = await withCheckedContinuation { (result: CheckedContinuation<Bool, Never>) in
            if !perform(link.request, { result.resume(returning: $0) }) { result.resume(returning: false) }
        }
        notes.append(saved ? link.success : link.failure)
    }
    return notes
}
