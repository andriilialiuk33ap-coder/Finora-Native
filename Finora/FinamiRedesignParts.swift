import SwiftUI

// December 2026 redesign (docs/FINAMI-REDESIGN-2026-12-UK.md): counts of the payments of a contract.
// Nothing here writes to the database.

/// Paid and total payments of a contract when its numbers give them exactly; nil instead of a guess.
/// A confirmed bank schedule may have unequal payments, so it never yields a count here.
func finamiPaymentCount(target: Int64, paid: Int64, monthly: Int64, confirmedSchedule: Bool, payments: Int64? = nil) -> (paid: Int, total: Int)? {
    guard !confirmedSchedule, target > 0, monthly > 0, paid >= 0, paid <= target else { return nil }
    let (whole, rest) = target.quotientAndRemainder(dividingBy: monthly)
    var total = whole + (rest == 0 || (whole > 0 && finamiRoundingTail(rest, monthly: monthly, payments: payments ?? whole)) ? 0 : 1)
    // The rounding was kept as a debt, so one more payment is left.
    if paid < target, paid / monthly >= total { total += 1 }
    guard total >= 1, total <= 600 else { return nil }
    // A contract paid in full has every payment done, even when the last one was smaller or it was closed early.
    let done = paid >= target ? total : min(total, paid / monthly)
    return (Int(done), Int(total))
}

@MainActor extension Store {
    /// The count of a contract payment; subscriptions and unknown contracts have none.
    func paymentCount(_ payment: FinamiPayment) -> (paid: Int, total: Int)? {
        guard !payment.subscription, let contract = db.obligations.first(where: { $0.id == payment.id }) else { return nil }
        return finamiPaymentCount(target: contract.target, paid: contract.paid, monthly: contract.monthly, confirmedSchedule: contract.confirmedSchedule != nil, payments: contract.roundingPayments)
    }
}

