import SwiftUI

/// Operations dated after today (owner-approved 4, 2026-12-09): how many and what they will change, nil when unknown.
struct FinamiPlanned: Equatable {
    let count: Int
    let change: Int64?
    /// The operations themselves, so their privacy is checked when the sum is shown.
    var operations: [Operation] = []
}
struct FinamiConceptAccountDetails: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let account: Account
    let date: Date
    let masked: Bool
    var mode = "all"
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    FinamiHomeAccountCard(accountID: account.id, date: date, fallbackTint: .teal, mode: mode, onAccountsScreen: true)
                    NavigationLink { FinamiCardMarkPage(accountID: account.id) } label: {
                        HStack(spacing: 12) {
                            FinamiLookAccountIcon(account: s.db.accounts.first { $0.id == account.id })
                            Text("Іконка картки").frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
                        }.font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("qa.card.open")
                    FinamiInlineAccountHistory(accountID: account.id, blockMasked: masked || (FinamiDesignPolicy.masksAccountType(credit: account.isCredit, hideOwn: s.db.preferences?.accountsHideOwn, hideCredit: s.db.preferences?.accountsHideCredit)))
                }.environment(\.finamiMask, masked).padding()
            }.finamiPage().navigationTitle("Деталі рахунку").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}
