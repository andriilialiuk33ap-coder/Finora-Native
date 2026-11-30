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

struct FinamiOperationSelection<Value: Hashable>: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let identifier: String
    let groups: [FinamiSelectionGroup<Value>]
    @Binding var selection: Value
    var searchable = false
    var selectionLabel: String? = nil
    var emptyLabel = "Вибрати"
    @State private var showing = false
    @State private var query = ""

    private var selectedTitle: String {
        selectionLabel ?? groups.lazy.flatMap { $0.options }.first(where: { $0.id == selection })?.title ?? emptyLabel
    }
    private var filtered: [FinamiSelectionGroup<Value>] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return groups }
        return groups.compactMap { group in
            let rows = group.title.localizedCaseInsensitiveContains(term) ? group.options : group.options.filter { $0.matchesSearch.localizedCaseInsensitiveContains(term) }
            return rows.isEmpty ? nil : FinamiSelectionGroup(id: group.id, title: group.title, options: rows)
        }
    }
    var body: some View {
        Button { query = ""; showing = true } label: {
            HStack(spacing: 8) {
                Text(title).foregroundStyle(.primary)
                Spacer(minLength: 8)
                Text(selectedTitle).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title).accessibilityValue(selectedTitle).accessibilityIdentifier(identifier)
        .sheet(isPresented: $showing) {
            NavigationStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if searchable {
                            HStack {
                                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                                TextField("Пошук", text: $query).accessibilityIdentifier(identifier + ".search")
                                if !query.isEmpty {
                                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                                        .buttonStyle(.plain).accessibilityLabel("Очистити пошук")
                                }
                            }.padding(.horizontal, 12).frame(minHeight: 44)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                        }
                        let visible = filtered
                        if visible.allSatisfy({ $0.options.isEmpty }) {
                            Text(query.isEmpty ? "Немає доступних варіантів" : "Нічого не знайдено").foregroundStyle(.secondary).padding(.vertical, 20)
                        }
                        ForEach(visible) { group in
                            if !group.title.isEmpty { Text(group.title).font(.headline).padding(.top, 6).accessibilityAddTraits(.isHeader) }
                            ForEach(group.options) { option in
                                Button {
                                    if selection != option.id { selection = option.id }
                                    showing = false
                                } label: { optionRow(option) }
                                .buttonStyle(.plain)
                                .accessibilityLabel([option.title, option.detail, option.amount ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
                                .accessibilityAddTraits(selection == option.id ? .isSelected : [])
                                .accessibilityIdentifier(identifier + ".option." + String(describing: option.id))
                            }
                        }
                    }.padding()
                }
                .background(finamiScreenBackground(s.db.preferences))
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { showing = false }.accessibilityIdentifier(identifier + ".cancel") } }
            }
            .presentationDetents(typeSize.isAccessibilitySize || searchable ? [.large] : [.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
    private func optionRow(_ option: FinamiSelectionOption<Value>) -> some View {
        HStack(spacing: 10) {
            if option.cardThumbnail {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [option.tint.opacity(0.85), option.tint.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay { Image(systemName: option.icon).foregroundStyle(.primary).font(.caption.weight(.semibold)) }
                    .frame(width: 48, height: 32).accessibilityHidden(true)
            } else {
                FinamiIconTile(icon: option.icon, tint: option.tint, side: 40).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(option.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                if !option.detail.isEmpty { Text(option.detail).font(.caption).foregroundStyle(.secondary) }
                if let amount = option.amount { Text(amount).font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.primary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: selection == option.id ? "checkmark.circle.fill" : "circle").foregroundStyle(selection == option.id ? Color.accentColor : Color.secondary).accessibilityHidden(true)
        }.padding(12).frame(minHeight: 54).contentShape(Rectangle())
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(selection == option.id ? Color.accentColor : Color.primary.opacity(0.07), lineWidth: 1).allowsHitTesting(false) }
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
    private func option(_ account: Account) -> FinamiSelectionOption<String> {
        let p = s.db.preferences ?? .init()
        let hide = masked || s.privateAmounts || account.hideAmounts == true || account.hiddenInAccounts == true || (account.isCredit ? p.accountsHideCredit == true : p.accountsHideOwn == true)
        let fields = Set(account.cardOptions?.fields ?? p.homeAccountFields ?? ["own", "available"])
        let showBalance = fields.contains(account.isCredit ? "available" : "own")
        let balance: String? = showsBalances && showBalance ? (hide ? "••••" : s.visibleMoney(account.isCredit ? s.unusedCredit(account) : s.nativeBalance(account), account.code)) : nil
        let detail = ([account.typeName, account.code] + (account.lastFour.map { ["•• " + $0] } ?? [])).joined(separator: " · ")
        return FinamiSelectionOption(id: account.id, title: account.name, detail: detail, icon: account.accountType == "cash" || account.id == cash ? "banknote" : "creditcard.fill", tint: finamiResolvedAccent(p), amount: balance.map { (account.isCredit ? "Доступний кредит: " : "Баланс: ") + $0 }, cardThumbnail: true, searchText: ([account.bankName ?? ""] + (account.additionalCardMasks ?? [])).joined(separator: " "))
    }
    var body: some View {
        let ordered = finamiOrderedAccounts(accounts)
        let active = ordered.filter { $0.hiddenInAccounts != true }
        let hidden = ordered.filter { $0.hiddenInAccounts == true }
        let options = (allowEmpty ? [FinamiSelectionOption(id: "", title: emptyTitle, icon: "minus.circle")] : []) + active.map(option)
        let groups = [FinamiSelectionGroup(id: "active", title: "Рахунки", options: options)] + (hidden.isEmpty ? [] : [FinamiSelectionGroup(id: "hidden", title: "Приховані зі списку", options: hidden.map(option))])
        FinamiOperationSelection(title: title, identifier: identifier, groups: groups, selection: $selection, searchable: true, emptyLabel: selection.isEmpty ? "Вибрати" : "Рахунок недоступний")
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
