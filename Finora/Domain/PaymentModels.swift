import Foundation

enum ObligationKind: String, Codable, CaseIterable, Identifiable {
  case installment, owe, owed, recurring, goal
  var id: String { rawValue }
  var title: String {
    switch self {
    case .installment: return "Розстрочка"
    case .owe: return "Я винен"
    case .owed: return "Мені винні"
    case .recurring: return "Регулярний платіж"
    case .goal: return "Ціль"
    }
  }
}
// Read-only bank facts captured when the contract was reviewed. These fields
// never alter the ledger, outstanding principal or payment schedule on their own.
struct FinamiBankContractSnapshot: Codable, Equatable {
  var capturedAt: Date
  var firstContribution: Int64?
  var totalBankFee: Int64?
  var monthlyBankFee: Int64?
  var paymentCount: Int?
  var paidCount: Int?
  var nextAmount: Int64?
  var bankNextDue: Date?
  var opened: Date?
  var finalDue: Date?
}
struct Obligation: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var kind: ObligationKind = .goal
  var name = ""
  var target: Int64 = 0
  var paid: Int64 = 0
  var monthly: Int64 = 0
  var due = Date()
  var creditContractSuffix: String? = nil
  // See FinamiContractIdentity. nil = not known, so the digits alone confirm nothing.
  var creditBank: String? = nil
  var scanFingerprint: String? = nil
  var scanImageID: String? = nil
  var scanSourceIDs: [String]? = nil
  var importedSchedule: [FinamiScheduleRow]? = nil
  var confirmedSchedule: [FinamiScheduleRow]? = nil
  var currentDuePaid: Int64? = nil
  var bankContractSnapshot: FinamiBankContractSnapshot? = nil
  // Agreed payment day (29...31) while a shorter month shows an earlier date. nil = the day of due.
  var dueDay: Int? = nil
  var remaining: Int64 { max(0, target - paid) }
  var roundingPayments: Int64 { finamiRoundingPayments(target: target, monthly: monthly, known: bankContractSnapshot?.paymentCount) }
  var nextCharge: Int64 {
    if let rows = confirmedSchedule { return rows.first?.amount ?? 0 }
    guard monthly > 0 else { return remaining }
    let charge = min(max(0, monthly - max(0, currentDuePaid ?? 0)), remaining)
    return finamiRoundingTail(remaining - charge, monthly: monthly, payments: roundingPayments) ? remaining : charge
  }
  /// The usual amount was paid and only the rounding is left: the contract is settled.
  func settles(_ amount: Int64) -> Bool {
    confirmedSchedule == nil && monthly > 0 && amount <= remaining && max(0, currentDuePaid ?? 0) >= monthly - amount
      && finamiRoundingTail(remaining - amount, monthly: monthly, payments: roundingPayments)
  }
  /// The kopiykas that rounding leaves after this payment. nil: there is nothing to ask about.
  func roundingRest(after amount: Int64) -> Int64? { settles(amount) ? remaining - amount : nil }
  func debt(after amount: Int64, closesRounding: Bool) -> Int64 { closesRounding && settles(amount) ? 0 : remaining - amount }
  // nil = legacy projection; empty = confirmed schedule fully settled.
  var confirmedScheduleValid: Bool {
    guard let rows = confirmedSchedule else { return true }
    guard kind == .installment, target >= 0, target <= 1_000_000_000_000,
          paid >= 0, paid <= target, currentDuePaid == nil, rows.count <= 600 else { return false }
    if rows.isEmpty { return remaining == 0 }
    guard rows.first?.date == due else { return false }
    var left = remaining
    var previous: Date?
    for row in rows {
      guard row.date.timeIntervalSinceReferenceDate.isFinite, row.amount > 0, row.amount <= 1_000_000_000_000, row.amount <= left,
            previous.map({ $0 < row.date }) ?? true else { return false }
      left -= row.amount; previous = row.date
    }
    return left == 0
  }
  // The user selects the first unpaid date; earlier rows are not inferred to be paid.
  static func outstandingSchedule(from rows: [FinamiScheduleRow], remaining: Int64, firstDue: Date, calendar: Calendar = .current) -> [FinamiScheduleRow]? {
    guard remaining > 0, remaining <= 1_000_000_000_000, rows.count <= 600,
          firstDue.timeIntervalSinceReferenceDate.isFinite,
          rows.allSatisfy({ $0.amount >= 0 && $0.amount <= 1_000_000_000_000 && $0.date.timeIntervalSinceReferenceDate.isFinite }) else { return nil }
    let firstDay = calendar.startOfDay(for: firstDue)
    var result = rows.filter { $0.amount > 0 && calendar.startOfDay(for: $0.date) >= firstDay }.sorted { $0.date < $1.date }
    guard let first = result.first, calendar.isDate(first.date, inSameDayAs: firstDue),
          Set(result.map { calendar.startOfDay(for: $0.date) }).count == result.count else { return nil }
    var left = remaining
    for row in result { guard row.amount <= left else { return nil }; left -= row.amount }
    guard left == 0 else { return nil }
    result[0].date = firstDue
    return result
  }
}
// Optional history keeps older Finora.json files compatible.
struct FinamiPaidRecord: Codable, Identifiable {
  var id = UUID().uuidString
  var paymentID: String
  var scheduledDate: Date
  var paidDate: Date
  var amount: Int64
  var currency: String
  var accountID: String?
  var operationID: String?
  // What the bank took when it is not the sum of the payment: an account in another currency, or a marked payment whose
  // debit was a little different (№97). Both are nil when the sums are the same.
  var chargedAmount: Int64? = nil
  var chargedCurrency: String? = nil
  var obligationUndo: FinamiObligationUndo? = nil
  // Missing in records saved before 22.12.2026 and in those that did not move the date.
  var subscriptionUndo: FinamiSubscriptionUndo? = nil
  var historicalOnly: Bool? = nil
  // Marked payments that a person has called different from the debit of this record. See finamiCalledDifferent.
  var differentFrom: [String]? = nil
}
/// The account this contract was paid from last time, when it is still there. The latest saved record wins on the same day.
func finamiLastPaymentAccount(_ paymentID: String, records: [FinamiPaidRecord], accounts: Set<String>) -> String? {
  var last: (date: Date, account: String)?
  for r in records where r.paymentID == paymentID {
    guard let account = r.accountID, accounts.contains(account) else { continue }
    if last.map({ r.paidDate >= $0.date }) ?? true { last = (r.paidDate, account) }
  }
  return last?.account
}
/// «Another payment» stays true for every debit farther from the mark, so an old mark does not ask each month. A nearer
/// one still asks: it can be the debit of the mark. The answer goes away together with its payment.
func finamiCalledDifferent(_ id: String, marked: Date, debit: Date, records: [FinamiPaidRecord]) -> Bool {
  records.contains { r in
    guard r.differentFrom?.contains(id) == true else { return false }
    return r.paidDate >= marked ? debit > r.paidDate : debit < r.paidDate
  }
}
/// A marked sum and a debit can be one payment also when the bank took a little more or less, e.g. with a commission
/// (№97). A completely different sum is not asked about: under a third or over three times, as for a subscription price.
func finamiMarkedSumFits(_ marked: Int64, debit: Int64) -> Bool { marked > 0 && debit > 0 && marked >= debit / 3 && marked / 3 <= debit }
/// Payments of this contract that were only marked as paid and can be this debit: no operation yet and a sum that fits.
/// The same sum first, then the nearest to the debit, by the day they were marked or planned for. The distance only
/// sorts: without an answer an old mark would be counted twice (Codex, 22.12). Only a person can say whether it is the
/// same payment.
func finamiMarkedPayments(_ paymentID: String, currency: String, amount: Int64, date: Date, records: [FinamiPaidRecord]) -> [FinamiPaidRecord] {
  func distance(_ r: FinamiPaidRecord) -> TimeInterval { min(abs(r.paidDate.timeIntervalSince(date)), abs(r.scheduledDate.timeIntervalSince(date))) }
  return records.filter { r in
    r.paymentID == paymentID && r.operationID == nil && r.currency == currency && finamiMarkedSumFits(r.amount, debit: amount)
      && !finamiCalledDifferent(r.id, marked: r.paidDate, debit: date, records: records)
  }.sorted { a, b in
    if (a.amount == amount) != (b.amount == amount) { return a.amount == amount }
    return distance(a) == distance(b) ? a.id < b.id : distance(a) < distance(b)
  }
}
struct FinamiObligationUndo: Codable {
  var beforePaid: Int64; var beforeDue: Date; var beforeProgress: Int64?
  var afterPaid: Int64; var afterDue: Date; var afterProgress: Int64?
  var target: Int64; var monthly: Int64
  var priorReminders: [PersonalReminder]
  var renewedReminders: [PersonalReminder]
  var afterMonthly: Int64? = nil
  var afterTarget: Int64? = nil
  var beforeSchedule: [FinamiScheduleRow]? = nil
  var afterSchedule: [FinamiScheduleRow]? = nil
  // Missing in records saved before Build 108. Present even when both days are nil.
  var dueDay: FinamiDueDayUndo? = nil
}
/// What a payment has changed in its subscription.
struct FinamiSubscriptionUndo: Codable {
  var beforeNext: Date; var afterNext: Date
  var beforeDay: Int?; var afterDay: Int?
  var priorReminders: [PersonalReminder]
  var renewedReminders: [PersonalReminder]
  // The price, when this payment has changed it.
  var beforeAmount: Int64? = nil
  var afterAmount: Int64? = nil
}
struct FinamiDueDayUndo: Codable, Equatable {
  var before: Int?
  var after: Int?
}
