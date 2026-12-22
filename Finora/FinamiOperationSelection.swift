import SwiftUI

// Presentation only: the caller owns the draft and all financial validation.
struct FinamiSelectionOption<Value: Hashable>: Identifiable {
    let id: Value
    let title: String
    var detail = ""
    var icon = "circle"
    var tint: Color = .accentColor
    var amount: String? = nil
    var cardThumbnail = false
    // Do not include displayed balances in search or accessibility identifiers.
    var searchText = ""
    var matchesSearch: String { [title, detail, searchText].joined(separator: " ") }
}

struct FinamiSelectionGroup<Value: Hashable>: Identifiable {
    let id: String
    let title: String
    let options: [FinamiSelectionOption<Value>]
}

// Review editors already live in a NavigationStack inside a modal. Use a push there
// rather than asking a lazy Form row to present a second sheet.
struct FinamiOperationSelection<Value: Hashable>: View {
    let title: String
    let identifier: String
    let groups: [FinamiSelectionGroup<Value>]
    @Binding var selection: Value
    var searchable = false
    var selectionLabel: String? = nil
    var emptyLabel = "Вибрати"
    var navigate = false
    var compactGrid = false
    /// Another face of the same button; the list behind it stays.
    var face: AnyView? = nil
    @State private var showing = false

    private var selectedTitle: String {
        selectionLabel ?? groups.lazy.flatMap { $0.options }.first(where: { $0.id == selection })?.title ?? emptyLabel
    }
    @ViewBuilder var body: some View {
        if navigate {
            NavigationLink { page } label: { triggerLabel(showChevron: false) }
                .accessibilityLabel(title)
                .accessibilityValue(selectedTitle)
                .accessibilityIdentifier(identifier)
        } else {
            Button { showing = true } label: { if let face { face } else { triggerLabel(showChevron: true) } }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityValue(selectedTitle)
                .accessibilityIdentifier(identifier)
                .sheet(isPresented: $showing) {
                    NavigationStack { page }.finamiSheetStyle(large: searchable)
                }
        }
    }
    private func triggerLabel(showChevron: Bool) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(.primary)
            Spacer(minLength: 8)
            Text(selectedTitle).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            if showChevron {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    private var page: some View {
        FinamiSelectionPage(title: title, identifier: identifier, groups: groups,
                            selection: $selection, searchable: searchable, compactGrid: compactGrid, pushed: navigate,
                            closeSheet: navigate ? nil : { showing = false })
    }
}

// The destination owns search and dismiss, not the row underneath it. Popping a
// category page returns to the same draft; cancellation never writes its binding.
private struct FinamiSelectionPage<Value: Hashable>: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let title: String
    let identifier: String
    let groups: [FinamiSelectionGroup<Value>]
    @Binding var selection: Value
    let searchable: Bool
    let compactGrid: Bool
    @Environment(\.dynamicTypeSize) private var dynamicType
    let pushed: Bool
    let closeSheet: (() -> Void)?
    @State private var query = ""

    private var filtered: [FinamiSelectionGroup<Value>] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return groups }
        return groups.compactMap { group in
            let rows = group.title.localizedCaseInsensitiveContains(term) ? group.options : group.options.filter { $0.matchesSearch.localizedCaseInsensitiveContains(term) }
            return rows.isEmpty ? nil : FinamiSelectionGroup(id: group.id, title: group.title, options: rows)
        }
    }
    private func close() {
        if let closeSheet { closeSheet() } else { dismiss() }
    }
    var body: some View {
        ScrollView { results }
            .accessibilityIdentifier(identifier + ".scroll")
            .background(finamiScreenBackground(s.db.preferences))
            .finamiPage().navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(pushed)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати", action: close).accessibilityIdentifier(identifier + ".cancel")
                }
            }
    }
    private var results: some View {
        let visible = filtered
        let isEmpty = visible.allSatisfy { $0.options.isEmpty }
        return LazyVStack(alignment: .leading, spacing: 10) {
            if searchable { FinamiSelectionSearch(query: $query, identifier: identifier + ".search") }
            if isEmpty {
                Text(query.isEmpty ? "Немає доступних варіантів" : "Нічого не знайдено")
                    .foregroundStyle(.secondary).padding(.vertical, 20)
            }
            ForEach(visible) { group in groupRows(group) }
        }.padding()
    }
    @ViewBuilder private func groupRows(_ group: FinamiSelectionGroup<Value>) -> some View {
        if !group.title.isEmpty {
            Text(group.title).font(.headline).padding(.top, 6).accessibilityAddTraits(.isHeader)
        }
        if compactGrid && !dynamicType.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType >= .xxLarge ? 145 : 98), spacing: 8)], spacing: 8) {
                ForEach(group.options) { option in gridButton(option) }
            }
        } else {
            ForEach(group.options) { option in optionButton(option) }
        }
    }
    private func gridButton(_ option: FinamiSelectionOption<Value>) -> some View {
        FinamiCategoryGridButton(title: option.title, icon: option.icon, tint: option.tint,
            selected: selection == option.id, identifier: identifier + ".option." + String(describing: option.id)) {
            if selection != option.id { selection = option.id }
            close()
        }
    }
    private func optionButton(_ option: FinamiSelectionOption<Value>) -> some View {
        let selected: Bool = selection == option.id
        let rowID: String = identifier + ".option." + String(describing: option.id)
        return FinamiSelectionButton(title: option.title, detail: option.detail, icon: option.icon,
                                     tint: option.tint, amount: option.amount, cardThumbnail: option.cardThumbnail,
                                     selected: selected, identifier: rowID) {
            if selection != option.id { selection = option.id }
            close()
        }
    }
}

private struct FinamiCategoryGridButton: View {
    let title: String
    let icon: String
    let tint: Color
    let selected: Bool
    let identifier: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                FinamiIconTile(icon: icon, tint: tint, side: 28).accessibilityHidden(true)
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.primary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.padding(6).frame(maxWidth: .infinity, minHeight: 72)
                .background { FinamiSurfaceShape(cornerRadius: 12) }
                .overlay(alignment: .topTrailing) {
                    if selected { Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(Color.accentColor).padding(4).accessibilityHidden(true) }
                }
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: 1).allowsHitTesting(false) }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(Text(title))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(identifier)
    }
}

// Concrete views keep the generic selection binding outside the SwiftUI row solver.
private struct FinamiSelectionSearch: View {
    @Binding var query: String
    let identifier: String
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Пошук", text: $query).accessibilityIdentifier(identifier)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel("Очистити пошук")
            }
        }.padding(.horizontal, 12).frame(minHeight: 44)
            .background { FinamiSurfaceShape(cornerRadius: 12) }
    }
}

private struct FinamiSelectionButton: View {
    let title: String
    let detail: String
    let icon: String
    let tint: Color
    let amount: String?
    let cardThumbnail: Bool
    let selected: Bool
    let identifier: String
    let action: () -> Void

    private var spokenLabel: String {
        let parts: [String] = [title, detail, amount ?? ""]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
    var body: some View {
        let traits: AccessibilityTraits = selected ? .isSelected : []
        return Button(action: action) { row }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(spokenLabel))
            .accessibilityAddTraits(traits)
            .accessibilityIdentifier(identifier)
    }

    private var row: some View {
        HStack(spacing: 10) {
            glyph
            labels
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .accessibilityHidden(true)
        }
        .padding(12).frame(minHeight: 54).contentShape(Rectangle())
        .background { FinamiSurfaceShape(cornerRadius: 16) }
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.07), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var glyph: some View {
        if cardThumbnail {
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(colors: [tint.opacity(0.85), tint.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { Image(systemName: icon).foregroundStyle(.primary).font(.caption.weight(.semibold)) }
                .frame(width: 48, height: 32).accessibilityHidden(true)
        } else {
            FinamiIconTile(icon: icon, tint: tint, side: 40).accessibilityHidden(true)
        }
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
            if let amount { Text(amount).font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.primary) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FinamiOperationAccountPicker: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiMask) private var masked
    let title: String
    let identifier: String
    let accounts: [Account]
    @Binding var selection: String
    var allowEmpty = false
    var showsBalances = true
    var emptyTitle = "Не вибрано"
    /// The coloured card of the new look instead of a plain row.
    var card = false
    private var cardFace: some View {
        let account = accounts.first { $0.id == selection }
        return FinamiLookAccountChoice(title: title, account: account, name: account?.name ?? (selection.isEmpty ? "Вибрати рахунок" : "Рахунок недоступний"), balance: account.flatMap { option($0).amount })
    }
    private func option(_ account: Account) -> FinamiSelectionOption<String> {
        let p = s.db.preferences ?? .init()
        let hide = masked || s.privateAmounts || account.hideAmounts == true || account.hiddenInAccounts == true || (account.isCredit ? p.accountsHideCredit == true : p.accountsHideOwn == true)
        let fields = Set(account.cardOptions?.fields ?? p.homeAccountFields ?? ["own", "available"])
        let showBalance = fields.contains(account.isCredit ? "available" : "own")
        let balance: String? = showsBalances && showBalance ? (hide ? "••••" : s.visibleMoney(account.isCredit ? s.unusedCredit(account) : s.todayBalance(account), account.code)) : nil
        let detail = ([account.typeName, account.code] + (account.lastFour.map { ["•• " + $0] } ?? [])).joined(separator: " · ")
        return FinamiSelectionOption(id: account.id, title: account.name, detail: detail, icon: account.accountType == "cash" || account.id == cash ? "banknote" : "creditcard.fill", tint: finamiResolvedAccent(p), amount: balance.map { (account.isCredit ? "Доступний кредит: " : "Баланс: ") + $0 }, cardThumbnail: true, searchText: ([account.bankName ?? ""] + (account.additionalCardMasks ?? [])).joined(separator: " "))
    }
    var body: some View {
        let ordered = finamiOrderedAccounts(accounts)
        let active = ordered.filter { $0.hiddenInAccounts != true }
        let hidden = ordered.filter { $0.hiddenInAccounts == true }
        let options = (allowEmpty ? [FinamiSelectionOption(id: "", title: emptyTitle, icon: "minus.circle")] : []) + active.map(option)
        let groups = [FinamiSelectionGroup(id: "active", title: "Рахунки", options: options)] + (hidden.isEmpty ? [] : [FinamiSelectionGroup(id: "hidden", title: "Приховані зі списку", options: hidden.map(option))])
        FinamiOperationSelection(title: title, identifier: identifier, groups: groups, selection: $selection, searchable: true, emptyLabel: selection.isEmpty ? "Вибрати" : "Рахунок недоступний",
            face: card ? AnyView(cardFace) : nil)
    }
}

extension FinamiOperationChoice {
    var selectionIcon: String {
        switch self {
        case .expense, .reviewDebit: return "arrow.up.right"
        case .income, .receipt, .reviewCredit: return "arrow.down.left"
        case .transfer: return "arrow.left.arrow.right"
        case .withdrawal: return "banknote"
        case .repayment: return "creditcard"
        case .refund: return "arrow.uturn.backward"
        case .legacy: return "archivebox"
        }
    }
    var selectionTint: Color {
        switch self {
        case .expense: return .red
        case .income, .receipt: return .green
        default: return .accentColor
        }
    }
}

// Convenience for simple stored keys. No new persistence or financial logic.
struct FinamiStringSelection: View {
    let title: String
    let identifier: String
    let options: [FinamiSelectionOption<String>]
    @Binding var selection: String
    var searchable = false
    var body: some View {
        FinamiOperationSelection(title: title, identifier: identifier,
            groups: [FinamiSelectionGroup(id: "choices", title: "", options: options)],
            selection: $selection, searchable: searchable)
    }
}
