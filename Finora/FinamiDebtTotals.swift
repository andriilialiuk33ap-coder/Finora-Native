import Foundation

/// Money below zero, apart from own funds. The debt of credit cards is a loan of the bank; a minus on an ordinary card is an
/// overdraft or a missing entry, so it is never called a credit debt.
struct FinamiDebtTotals: Equatable {
    let credit: Int64
    let other: Int64
    init(_ accounts: [Account], balance: (Account) -> Int64, uah: (Int64, Account) -> Int64) {
        var credit: Int64 = 0, other: Int64 = 0
        for account in accounts {
            let owed = uah(max(0, -balance(account)), account)
            if account.isCredit { credit += owed } else { other += owed }
        }
        self.credit = credit
        self.other = other
    }
    /// nil when there is nothing to show or the amount is hidden or unknown.
    func otherText(masked: Bool, needsRate: Bool, money: (Int64) -> String) -> String? {
        guard !masked, !needsRate, other > 0 else { return nil }
        return "Мінус на інших рахунках: " + money(other)
    }
}
