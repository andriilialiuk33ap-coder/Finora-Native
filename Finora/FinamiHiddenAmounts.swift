import SwiftUI

// Amounts can be hidden in several places. If one amount is hidden, every total that contains it is hidden too, because it
// could be calculated from the total. So an eye that shows only one kind cannot always show a total again. It says why,
// and shows each reason or all of them.

/// One row per persisted privacy key. Legacy databases can retain keys after deletion.
struct FinamiHiddenPayment: Identifiable {
    let id: String
    let name: String
    let kind: String

    static func rows(in db: Database) -> [Self] {
        let ids = Set(db.preferences?.designHiddenSubscriptions ?? [])
        guard !ids.isEmpty else { return [] }
        var rows: [Self] = []
        for item in db.obligations where ids.contains(item.id) {
            rows.append(Self(id: item.id, name: item.name, kind: item.kind.title))
        }
        for item in db.removedInstallments ?? [] where ids.contains(item.id) {
            rows.append(Self(id: item.id, name: item.name, kind: "Розстрочка в архіві"))
        }
        for item in db.subscriptions ?? [] where ids.contains(item.id) {
            rows.append(Self(id: item.id, name: item.name, kind: "Підписка"))
        }
        let groups = Dictionary(grouping: rows, by: \.id)
        return ids.sorted().map { id in
            guard let group = groups[id], let item = group.first else {
                return Self(id: id, name: "Збережена історія оплат", kind: "Запису вже немає")
            }
            if group.count == 1 { return item }
            return Self(id: id, name: group.map(\.name).joined(separator: " / "), kind: "Спільне налаштування сум")
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func reveal(in preferences: inout AppearancePreferences) {
        guard preferences.hideAmounts != true else { return }
        let remaining = (preferences.designHiddenSubscriptions ?? []).filter { $0 != id }
        preferences.designHiddenSubscriptions = remaining.isEmpty ? nil : remaining
    }
}

/// Everything that hides amounts now.
struct FinamiHiddenAmounts {
    var all = false
    var accounts: [Account] = []
    var own = false
    var credit = false
    var payments: [FinamiHiddenPayment] = []
    var blocks: [DashboardItem] = []
    var reports = 0
    var isEmpty: Bool { !all && accounts.isEmpty && !own && !credit && payments.isEmpty && blocks.isEmpty && reports == 0 }
    /// Only the eye of the whole app. Then it shows everything again.
    var onlyAll: Bool { all && accounts.isEmpty && !own && !credit && payments.isEmpty && blocks.isEmpty && reports == 0 }
}

@MainActor extension Store {
    var hiddenAmounts: FinamiHiddenAmounts {
        let p = db.preferences ?? .init()
        return FinamiHiddenAmounts(all: p.hideAmounts == true, accounts: db.accounts.filter { $0.hideAmounts == true },
                                   own: p.accountsHideOwn == true, credit: p.accountsHideCredit == true,
                                   payments: FinamiHiddenPayment.rows(in: db),
                                   blocks: DashboardItem.merged(db.dashboard).filter { $0.hideAmounts == true },
                                   reports: (p.reportsHiddenSections ?? []).count)
    }
    /// One write, so nothing stays half hidden. The settings file of the old revision is not read any more.
    @discardableResult func showAllAmounts() -> Bool {
        change { d in
            for index in d.accounts.indices where d.accounts[index].hideAmounts == true { d.accounts[index].hideAmounts = nil }
            var blocks = DashboardItem.merged(d.dashboard)
            if blocks.contains(where: { $0.hideAmounts == true }) {
                for index in blocks.indices { blocks[index].hideAmounts = nil }
                d.dashboard = blocks
            }
            var p = d.preferences ?? .init()
            p.hideAmounts = false
            p.accountsHideOwn = nil
            p.accountsHideCredit = nil
            p.designHiddenSubscriptions = nil
            p.reportsHiddenSections = nil
            d.preferences = p
        }
    }
}

struct FinamiHiddenAmountsView: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss

    private func row(_ title: String, _ detail: String? = nil, identifier: String, show: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button("Показати", action: show).buttonStyle(.bordered).accessibilityIdentifier(identifier)
        }.frame(minHeight: 44)
    }
    private func showAccount(_ id: String) {
        s.change { d in if let index = d.accounts.firstIndex(where: { $0.id == id }) { d.accounts[index].hideAmounts = nil } }
    }
    private func showBlocks() {
        s.change { d in
            var blocks = DashboardItem.merged(d.dashboard)
            for index in blocks.indices { blocks[index].hideAmounts = nil }
            d.dashboard = blocks
        }
    }
    @ViewBuilder private func reasons(_ hidden: FinamiHiddenAmounts) -> some View {
        Section {
            Text("Якщо приховано хоча б одну суму, загальні суми, графіки й порівняння теж приховано: інакше її можна було б обчислити.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        if hidden.all {
            Section { row("Усі суми", "Приховано кнопкою з оком", identifier: "qa.privacy.show.all") { s.changeAppearance { $0.hideAmounts = false } } }
        }
        if !hidden.accounts.isEmpty || hidden.own || hidden.credit {
            Section("Рахунки") {
                ForEach(hidden.accounts) { account in
                    row(account.name, "Суми цього рахунку", identifier: "qa.privacy.show.account." + account.id) { showAccount(account.id) }
                }
                if hidden.own { row("Власні кошти", "На вкладці «Рахунки»", identifier: "qa.privacy.show.own") { s.changeAppearance { $0.accountsHideOwn = nil } } }
                if hidden.credit { row("Кредитні кошти", "На вкладці «Рахунки»", identifier: "qa.privacy.show.credit") { s.changeAppearance { $0.accountsHideCredit = nil } } }
            }
        }
        if !hidden.payments.isEmpty {
            Section("Договори й підписки") {
                if hidden.all {
                    Text("Спочатку вимкни загальне приховування в рядку «Усі суми».")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(hidden.payments) { item in
                    row(item.name, item.kind, identifier: "qa.privacy.show.payment." + item.id) {
                        s.changeAppearance { item.reveal(in: &$0) }
                    }
                    .disabled(hidden.all)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        if !hidden.blocks.isEmpty || hidden.reports > 0 {
            Section("Інше") {
                if !hidden.blocks.isEmpty {
                    row("Блоки головної", hidden.blocks.map { $0.kind.title }.joined(separator: ", "), identifier: "qa.privacy.show.blocks") { showBlocks() }
                }
                if hidden.reports > 0 {
                    row("Розділи звітів", "Приховано: \(hidden.reports)", identifier: "qa.privacy.show.reports") { s.changeAppearance { $0.reportsHiddenSections = nil } }
                }
            }
        }
        Section {
            Button { if s.showAllAmounts() { dismiss() } } label: {
                Label("Показати всі суми", systemImage: "eye").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }.accessibilityIdentifier("qa.privacy.showAll")
        }
    }
    var body: some View {
        let hidden = s.hiddenAmounts
        FinamiForm {
            if hidden.isEmpty {
                Section {
                    Text("Зараз видно всі суми.").accessibilityIdentifier("qa.privacy.nothing")
                    Button("Приховати всі суми") { if s.changeAppearance({ $0.hideAmounts = true }) { dismiss() } }.frame(minHeight: 44)
                }
            } else {
                reasons(hidden)
            }
        }
        .finamiPage().navigationTitle("Приховані суми")
        .accessibilityIdentifier("qa.privacy.sheet")
    }
}

private struct FinamiHiddenAmountsSheet: ViewModifier {
    @EnvironmentObject private var s: Store
    @Binding var isPresented: Bool
    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            FinamiHiddenAmountsView().finamiInSheet { isPresented = false }.environmentObject(s)
        }
    }
}
extension View {
    /// Says why amounts are hidden and shows them again.
    func finamiHiddenAmounts(_ isPresented: Binding<Bool>) -> some View { modifier(FinamiHiddenAmountsSheet(isPresented: isPresented)) }
}
