import SwiftUI

/// One place to choose which accounts are visible. Hiding changes only what is shown, never the ledger.
struct FinamiAccountVisibilityView: View {
    @EnvironmentObject private var s: Store
    var body: some View {
        if s.usesNewLook { FinamiLookAccountVisibility() } else { FinamiClassicAccountVisibility() }
    }
}
private struct FinamiClassicAccountVisibility: View {
    private enum Place {
        case home, accounts
        var title: String { self == .home ? "Головна" : "Рахунки" }
        var path: WritableKeyPath<Account, Bool?> { self == .home ? \.hiddenInOverview : \.hiddenInAccounts }
    }
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    private var accounts: [Account] { finamiOrderedAccounts(s.db.accounts) }
    private var hasHidden: Bool { s.db.accounts.contains { $0.hiddenInOverview == true || $0.hiddenInAccounts == true } }

    private func visible(_ account: Account, _ place: Place) -> Binding<Bool> {
        Binding(get: { s.db.accounts.first { $0.id == account.id }?[keyPath: place.path] != true }, set: { shown in
            s.change { d in
                if let index = d.accounts.firstIndex(where: { $0.id == account.id }) { d.accounts[index][keyPath: place.path] = !shown }
            }
        })
    }
    private func subtitle(_ account: Account) -> String {
        [account.typeName, account.lastFour.map { "•• " + $0 }, account.excludedFromTotals == true ? "не враховується в сумах" : nil].compactMap { $0 }.joined(separator: " · ")
    }
    private func name(_ account: Account) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(account.name).font(.body.weight(.medium))
            Text(subtitle(account)).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func eye(_ account: Account, _ place: Place) -> some View {
        let shown = visible(account, place)
        return Button { shown.wrappedValue.toggle() } label: {
            Image(systemName: shown.wrappedValue ? "eye.fill" : "eye.slash")
                .foregroundStyle(shown.wrappedValue ? Color.accentColor : Color.secondary)
                .frame(width: 64, height: 44).contentShape(Rectangle())
        }.buttonStyle(.borderless)
            .accessibilityLabel(account.name + ", " + place.title)
            .accessibilityValue(shown.wrappedValue ? "Показано" : "Приховано")
            .accessibilityIdentifier("qa.visibility." + (place == .home ? "home." : "accounts.") + account.id)
    }
    private var columns: some View {
        HStack(spacing: 0) {
            Text("Рахунок").frame(maxWidth: .infinity, alignment: .leading)
            Text(Place.home.title).frame(width: 64)
            Text(Place.accounts.title).frame(width: 64)
        }.font(.caption2).lineLimit(1).minimumScaleFactor(0.8).textCase(nil).accessibilityHidden(true)
    }
    @ViewBuilder private func row(_ account: Account) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                name(account)
                Toggle(Place.home.title, isOn: visible(account, .home))
                Toggle(Place.accounts.title, isOn: visible(account, .accounts))
            }
        } else {
            HStack(spacing: 0) { name(account); eye(account, .home); eye(account, .accounts) }
        }
    }
    var body: some View {
        FinamiList {
            Section { Text("Натисни око, щоб показати або приховати рахунок на головній чи у вкладці «Рахунки». Операції, баланс і загальні суми не змінюються. Віджет показує ту саму суму власних коштів, що й головна: туди входять усі рахунки, які враховано в загальних сумах.").font(.caption) }
            Section {
                ForEach(accounts) { row($0) }
            } header: {
                if !typeSize.isAccessibilitySize { columns }
            }
            Section {
                if hasHidden {
                    Button("Показати всі рахунки") {
                        s.change { d in
                            for index in d.accounts.indices { d.accounts[index].hiddenInOverview = false; d.accounts[index].hiddenInAccounts = false }
                        }
                    }.accessibilityIdentifier("qa.visibility.all")
                }
                NavigationLink("Змінити порядок рахунків") { FinamiOrderEditor(target: .accounts, closeButton: false) }
            }
        }.finamiPage().navigationTitle("Видимість рахунків").navigationBarTitleDisplayMode(.inline)
    }
}
