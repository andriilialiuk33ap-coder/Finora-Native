import Foundation

extension Obligation {
    /// Paid in full. It leaves the list of installments and is shown in their archive; the saved record itself is not moved.
    var isClosedInstallment: Bool { kind == .installment && target > 0 && remaining == 0 }
}

/// «Архів розстрочок» (owner's choice А2, 2026-12-26): contracts paid in full and contracts taken off the plan by hand, by the
/// year of the last payment. It only reads: the dates come from the recorded payments, nothing is guessed.
struct FinamiInstallmentArchive {
    struct Entry: Identifiable {
        let contract: Obligation
        /// Taken off the plan by hand, so it can be brought back while something is left to pay.
        let removed: Bool
        /// The newest payment first.
        let records: [FinamiPaidRecord]
        var id: String { contract.id }
        var first: Date? { records.last?.paidDate }
        var last: Date? { records.first?.paidDate }
        var restorable: Bool { removed && contract.remaining > 0 }
        /// The last payment was at least two usual ones and closed the contract.
        var early: Bool {
            guard contract.remaining == 0, contract.monthly > 0, let amount = records.first?.amount else { return false }
            return amount / 2 >= contract.monthly
        }
    }
    struct Year: Identifiable {
        /// nil: no payment of these contracts was recorded, so the year is unknown.
        let year: Int?
        let entries: [Entry]
        var id: Int { year ?? 0 }
        /// nil when the sum does not fit.
        var paid: Int64? { finamiSafeSum(entries.map(\.contract.paid)) }
    }
    let years: [Year]
    var count: Int { years.reduce(0) { $0 + $1.entries.count } }
    func entry(_ id: String) -> Entry? { years.lazy.flatMap(\.entries).first { $0.id == id } }

    init(obligations: [Obligation], removed: [Obligation], records: [FinamiPaidRecord], calendar: Calendar = .current) {
        let closed = obligations.filter(\.isClosedInstallment), ids = Set((closed + removed).map(\.id))
        let byContract = Dictionary(grouping: records.filter { ids.contains($0.paymentID) }, by: \.paymentID)
        func entry(_ contract: Obligation, removed: Bool) -> Entry {
            Entry(contract: contract, removed: removed, records: (byContract[contract.id] ?? []).sorted { ($0.paidDate, $0.id) > ($1.paidDate, $1.id) })
        }
        let entries = closed.map { entry($0, removed: false) } + removed.map { entry($0, removed: true) }
        let groups = Dictionary(grouping: entries) { $0.last.map { calendar.component(.year, from: $0) } }
        years = groups.map { year, entries in
            Year(year: year, entries: entries.sorted { a, b in
                let left = a.last ?? .distantPast, right = b.last ?? .distantPast
                return left != right ? left > right : (a.contract.name, a.id) < (b.contract.name, b.id)
            })
        }.sorted { ($0.year ?? Int.min) > ($1.year ?? Int.min) }
    }
}
/// Deletes the contract for good, never its operations or recorded payments. A contract that is still on the plan goes through
/// the archive in the same step, so both cases have the same checks and nothing is left half done.
func finamiDeleteArchived(_ entry: FinamiInstallmentArchive.Entry) -> FinamiCommand {
    let contract = entry.contract
    if entry.removed { return .purgeInstallment(contract) }
    return .group([.removeObligation(contract.id, FinamiEditConflictGuard(saved: contract)), .purgeInstallment(contract)])
}
