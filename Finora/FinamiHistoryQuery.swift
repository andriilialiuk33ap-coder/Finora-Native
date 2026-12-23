import Foundation

/// Immutable privacy snapshot used by search, CSV and presentation. Financial values are never mutated.
struct FinamiPrivacyPolicy {
    let global: Bool
    let maskedAccounts: Set<String>
    let maskedOperations: Set<String>
    let hiddenSubscriptions: Bool
    var masksAggregates: Bool { global || !maskedAccounts.isEmpty || hiddenSubscriptions || !maskedOperations.isEmpty }
    /// 9 (2026-12-09, owner-approved): a total of account balances or limits. Every included account that is not hidden
    /// already shows its own balance, so their sum reveals nothing new, also with a hidden subscription or a hidden
    /// operation. Only a hidden account (or the global switch) still hides it: the sum minus the shown rows would give it away.
    var masksBalanceTotals: Bool { global || !maskedAccounts.isEmpty }
    func masks(_ operation: Operation) -> Bool {
        global || maskedOperations.contains(operation.id) || maskedAccounts.contains(operation.account)
            || (operation.kind == .transfer && maskedAccounts.contains(operation.destination))
    }
    /// 4 (owner-approved) shows what an account's operations dated after today will change. When one of them is hidden
    /// (a transfer to or from a hidden account, a payment of a hidden subscription), that sum would show its amount on a
    /// visible card while the history hides it (ChatGPT, 16.12). Checked with today's privacy, never cached with the sum.
    func masksPlanned(_ operations: [Operation]) -> Bool { global || operations.contains(where: masks) }
}

struct FinamiHistoryQuery: Hashable {
    /// «Перекази» of the new look: own transfers and the transfers that a statement recorded on one side.
    static let movements = "movements"
    private static let movementKinds: Set<Kind> = [.transfer, .movementIn, .movementOut, .creditRepayment, .creditRepaymentIncoming]
    let kind: String
    let account: String
    let category: String
    let search: String
    let sort: OperationSort
    let hideAmounts: Bool
    var from: Date? = nil
    var until: Date? = nil
    var minimum: Int64? = nil
    var maximum: Int64? = nil
    var reviewOnly: Bool = false
    var sourceBank: String? = nil
    func apply(to operations: [Operation], names: [String: String], maskedAccounts: Set<String> = [], maskedOperations: Set<String> = [], forceMask: Bool = false, isCancelled: () -> Bool = { false }) -> [Operation] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        // Match both Ukrainian decimal notation and the existing dot notation.
        let normalizedAmountTerm = term.filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        let isAmountTerm = !normalizedAmountTerm.isEmpty && normalizedAmountTerm.utf8.allSatisfy { (48...57).contains($0) || $0 == 46 }
        let containsDigit = term.utf8.contains { (48...57).contains($0) }
        let privacy = FinamiPrivacyPolicy(global: forceMask || hideAmounts, maskedAccounts: maskedAccounts, maskedOperations: maskedOperations, hiddenSubscriptions: false)
        let filtered = operations.filter { o in
            if isCancelled() { return false }
            if reviewOnly && !o.requiresReview { return false }
            if let sourceBank, o.sourceBank != sourceBank { return false }
            if let from, o.date < from { return false }
            if let until, o.date >= until { return false }
            let masked = privacy.masks(o)
            if !hideAmounts && !forceMask && (minimum != nil || maximum != nil) {
                if masked { return false }
                if let minimum, o.amount < minimum { return false }
                if let maximum, o.amount > maximum { return false }
            }
            if kind == "cashWithdrawal" {
                if o.cashWithdrawal != true || ![Kind.transfer, .movementOut].contains(o.kind) { return false }
            } else if kind == Self.movements {
                if !Self.movementKinds.contains(o.kind) { return false }
            } else if kind == Kind.income.rawValue {
                // The same income as in Reports: also a receipt that the person counts as income.
                if !o.countsAsIncome { return false }
            } else if kind != "all" && o.kind.rawValue != kind { return false }
            if account != "all" && o.account != account && !(o.kind == .transfer && o.destination == account) { return false }
            if category != "all" && o.category != category && !o.splitParts.contains(where: { $0.category == category }) { return false }
            if term.isEmpty { return true }
            let destination = o.kind == .transfer ? (names[o.destination] ?? "") : ""
            let content = [o.note,o.categoryText(nil),names[o.account] ?? "Рахунок",destination,(o.tags ?? []).joined(separator:" ")].joined(separator:" ")
            if content.localizedCaseInsensitiveContains(term) { return true }
            guard !masked, isAmountTerm || containsDigit else { return false }
            let amount = finamiMinorText(o.amount)
            if isAmountTerm && amount.contains(normalizedAmountTerm) { return true }
            // Keep the original combined-text matching for older search habits.
            let legacy = [o.note, o.category, amount, names[o.account] ?? "Рахунок", (o.tags ?? []).joined(separator: " ")].joined(separator: " ")
            return legacy.localizedCaseInsensitiveContains(term)
        }
        guard !isCancelled() else { return [] }
        // If any amounts are private, amount ordering would disclose relative values.
        let privateSort = privacy.global || filtered.contains { privacy.masks($0) }
        let effectiveSort: OperationSort = privateSort && (sort == .largest || sort == .smallest) ? .newest : sort
        return filtered.sorted { effectiveSort.orders($0,$1) }
    }
}
