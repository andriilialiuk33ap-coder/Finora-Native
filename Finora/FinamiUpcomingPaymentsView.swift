import SwiftUI

// Full live list, not a truncated snapshot of the dashboard. Archived contracts
// are removed from future planning while preserving ledger and paid history.
struct FinamiAllUpcomingPayments: View {
    var filter: String = "all"
    var maskAmounts = false
    var body: some View {
        FinamiLookAllPayments(filter: filter, maskAmounts: maskAmounts)
    }
}
struct FinamiAllPaymentsLink: View {
    var count: Int
    var filter: String = "all"
    var masked = false
    var body: some View {
        NavigationLink { FinamiAllUpcomingPayments(filter: filter, maskAmounts: masked) } label: {
            HStack { Text("Усього: \(count)").font(.subheadline.weight(.medium)); Spacer(); Text("Відкрити всі").font(.caption); Image(systemName: "chevron.right").font(.caption.weight(.semibold)) }
                .foregroundStyle(Color.accentColor).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.upcoming.all." + filter)
    }
}
