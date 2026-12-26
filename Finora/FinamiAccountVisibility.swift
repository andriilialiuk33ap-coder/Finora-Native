import SwiftUI

/// One place to choose which accounts are visible. Hiding changes only what is shown, never the ledger.
struct FinamiAccountVisibilityView: View {
    var body: some View {
        FinamiLookAccountVisibility()
    }
}
