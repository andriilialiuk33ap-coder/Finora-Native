import SwiftUI

struct FinamiOrderEditor: View {
    enum Target { case accounts, dashboard }
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) private var dismiss
    var target: Target
    var closeButton = true
    private var accounts: [Account] { finamiOrderedAccounts(s.db.accounts) }
    private var blocks: [DashboardItem] { DashboardItem.merged(s.db.dashboard) }
    /// The retired «Загальний баланс» and the collapsed blocks are not listed as visible.
    private var visibleBlocks: [DashboardItem] {
        let collapsed = Set(s.db.preferences?.collapsedDashboard ?? [])
        return blocks.filter { $0.enabled && !DashboardItem.retiredOnStudio.contains($0.kind) && !collapsed.contains($0.id) }
    }
    var body: some View {
        FinamiList {
            if target == .accounts {
                Section("Закріплені") { accountRows(accounts.filter { $0.cardOptions?.pinned == true }) }
                Section("Інші рахунки") { accountRows(accounts.filter { $0.cardOptions?.pinned != true }) }
                Section { Text("Порядок спільний для головної та рахунків. Закріплені залишаються зверху. Перетягни рядок або натисни стрілку.").font(.caption).foregroundStyle(.secondary) }
            } else {
                Section("Видимі блоки") { blockRows(visibleBlocks) }
                Section { Text("Перетягни блок або скористайся стрілками. Приховані блоки та їхні налаштування зберігаються.").font(.caption).foregroundStyle(.secondary) }
            }
        }.finamiPage().navigationTitle(target == .accounts ? "Порядок рахунків" : "Порядок блоків")
        .environment(\.editMode, .constant(.active))
        .toolbar { if closeButton { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } } }
    }
    private func move(_ ids: [String], _ index: Int, _ offset: Int, save: ([String]) -> Void) {
        let destination = index + offset
        guard ids.indices.contains(destination) else { return }
        var copy = ids; copy.swapAt(index, destination); save(copy)
    }
    private func arrows(_ ids: [String], _ index: Int, save: @escaping ([String]) -> Void) -> some View {
        HStack(spacing: 0) {
            Button { move(ids, index, -1, save: save) } label: { Image(systemName: "chevron.up").frame(width: 44, height: 44) }.disabled(index == 0).accessibilityLabel("Перемістити вище")
            Button { move(ids, index, 1, save: save) } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }.disabled(index == ids.count-1).accessibilityLabel("Перемістити нижче")
        }.buttonStyle(.borderless)
    }
    private func saveAccounts(_ ids: [String]) {
        let order = finamiReorderSubset(accounts.map(\.id), orderedSubset: ids)
        s.change { d in
            let ranks = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) })
            for i in d.accounts.indices { var opts = d.accounts[i].cardOptions ?? .init(); opts.order = ranks[d.accounts[i].id]; d.accounts[i].cardOptions = opts }
        }
    }
    private func saveBlocks(_ ids: [String]) {
        s.change { d in
            let all = DashboardItem.merged(d.dashboard)
            let lookup = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
            d.dashboard = finamiReorderSubset(all.map(\.id), orderedSubset: ids).compactMap { lookup[$0] }
        }
    }
    @ViewBuilder private func accountRows(_ values: [Account]) -> some View {
        let ids = values.map(\.id)
        if values.isEmpty { Text("Немає рахунків").foregroundStyle(.secondary) }
        ForEach(Array(values.enumerated()), id: \.element.id) { index, a in
            HStack { VStack(alignment: .leading) { Text(a.name); Text(a.typeName).font(.caption).foregroundStyle(.secondary) }; Spacer(minLength: 0); arrows(ids, index, save: saveAccounts) }
        }.onMove { from, to in var copy = ids; copy.move(fromOffsets: from, toOffset: to); saveAccounts(copy) }
    }
    @ViewBuilder private func blockRows(_ values: [DashboardItem]) -> some View {
        let ids = values.map(\.id)
        if values.isEmpty { Text("Немає видимих блоків").foregroundStyle(.secondary) }
        ForEach(Array(values.enumerated()), id: \.element.id) { index, item in
            HStack { Label(item.kind.title, systemImage: item.kind.icon); Spacer(minLength: 0); arrows(ids, index, save: saveBlocks) }
        }.onMove { from, to in var copy = ids; copy.move(fromOffsets: from, toOffset: to); saveBlocks(copy) }
    }
}
