import SwiftUI

// Parts of the operation editor in the new look (note 7, mock-ups 10–14, decisions 7 and 8). Only drawing: the draft, its
// checks and saving stay in OpEditor.

/// Т1: one button in the colour of its type. Every type of the ledger is in its list.
struct FinamiLookTypePicker: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.isEnabled) private var enabled
    let allowed: [FinamiOperationChoice]
    @Binding var selection: FinamiOperationChoice
    private static let main: [FinamiOperationChoice] = [.expense, .income, .transfer]
    private func mark(_ choice: FinamiOperationChoice) -> FinamiLook.Mark { choice == .expense ? .orange : choice == .income ? .green : .blue }
    private func title(_ choice: FinamiOperationChoice) -> String { choice == .transfer ? "Переказ" : choice.title }
    var body: some View {
        let main = Self.main.filter(allowed.contains), other = allowed.filter { !Self.main.contains($0) }
        let paint = look.action(mark(selection)), changes = enabled && allowed.count > 1
        Menu {
            Picker("Тип операції", selection: $selection) {
                ForEach(main + other) { choice in Text(title(choice)).tag(choice) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(title(selection)).font(.headline).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                if changes { Image(systemName: "chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true) }
            }.foregroundStyle(paint.ink).padding(.horizontal, 14).frame(minHeight: 48)
                .background(paint.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }.disabled(!changes).accessibilityLabel("Тип операції").accessibilityValue(title(selection)).accessibilityIdentifier("qa.look.type")
    }
}

/// Т1 (owner, 2026-12-23): the type on the left, the sum with its currency on the right. The number opens the pad, the
/// currency a short menu.
struct FinamiLookAmount<Leading: View>: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    let text: String
    let hidden: Bool
    @Binding var currency: String
    let canChooseCurrency: Bool
    let locked: Bool
    let openPad: () -> Void
    let openCalculator: () -> Void
    @ViewBuilder let leading: () -> Leading
    private var symbol: String { currency == "USD" ? "$" : "₴" }
    private func badge(_ arrow: Bool) -> some View {
        HStack(spacing: 4) {
            Text(symbol).font(.title3.weight(.medium))
            if arrow { Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true) }
        }.foregroundStyle(look.ink).padding(.horizontal, 11).frame(minHeight: 38).background(look.control, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
    private var sum: some View {
        HStack(spacing: 8) {
            Button(action: openPad) {
                Text(hidden ? "••••" : text.isEmpty ? "0" : text).font(.system(.largeTitle, design: .default).weight(.bold)).monospacedDigit()
                    .foregroundStyle(text.isEmpty && !hidden ? look.muted : look.ink).lineLimit(1).minimumScaleFactor(0.45)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .trailing).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(locked).accessibilityLabel("Сума").accessibilityValue((hidden ? "прихована" : text.isEmpty ? "0" : text) + " " + currency)
                .accessibilityIdentifier("qa.editor.amount.pad")
            if canChooseCurrency && !locked {
                Menu {
                    Picker("Валюта введення", selection: $currency) { Text("Гривня, ₴").tag("UAH"); Text("Долар, $").tag("USD") }
                } label: { badge(true) }.accessibilityLabel("Валюта введення").accessibilityValue(currency).accessibilityIdentifier("qa.editor.currency")
            } else { badge(false).accessibilityHidden(true) }
        }
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        VStack(alignment: .trailing, spacing: 4) {
            layout { leading(); sum }.padding(10).background(look.row, in: shape)
            if !locked {
                Button(action: openCalculator) {
                    Label("Калькулятор", systemImage: "plus.forwardslash.minus").font(.footnote.weight(.medium)).foregroundStyle(look.ink)
                        .padding(.horizontal, 14).frame(minHeight: 36).background(look.control, in: Capsule()).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("qa.look.calculator")
            }
        }.frame(maxWidth: .infinity)
    }
}

/// Equal tiles, three in a row. A long name ends with «…» inside its tile, VoiceOver reads it whole.
struct FinamiLookCategoryGrid: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    let categories: [String]
    let kind: Kind
    let selection: String
    let choose: (String) -> Void
    private func tile(_ category: String) -> some View {
        let chosen = category == selection, emoji = finamiLeadingEmoji(category), shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let name = emoji.map { String(category.trimmingCharacters(in: .whitespaces).dropFirst($0.count)).trimmingCharacters(in: .whitespaces) } ?? category
        return Button { choose(category) } label: {
            VStack(spacing: 6) {
                Group {
                    if let emoji { Text(emoji).font(.system(size: 18)) }
                    else { Image(systemName: finamiCategoryDisplayIcon(category, kind: kind)).font(.system(size: 15, weight: .semibold)).foregroundStyle(look.ink) }
                }.frame(width: 36, height: 36).background(finamiCategoryTint(category).opacity(look.dark ? 0.34 : 0.22), in: Circle())
                Text(name.isEmpty ? category : name).font(.footnote.weight(chosen ? .semibold : .regular)).foregroundStyle(look.ink).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            }.padding(.horizontal, 6).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 78)
                .background(chosen ? look.positive.opacity(0.16) : look.row, in: shape)
                .overlay { shape.strokeBorder(chosen ? look.positive : look.line, lineWidth: chosen ? 1.5 : 1).allowsHitTesting(false) }
                .contentShape(shape)
        }.buttonStyle(.plain).accessibilityLabel(category).accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier("qa.look.category." + category)
    }
    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 3)
        LazyVGrid(columns: columns, spacing: 8) { ForEach(categories, id: \.self) { tile($0) } }
    }
}

/// Decision 7: one row in the colour of the chosen bank. A tap opens the list of accounts.
struct FinamiLookAccountChoice: View {
    @Environment(\.finamiLook) private var look
    let title: String
    let account: Account?
    let name: String
    let balance: String?
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous), tint = account.flatMap(finamiBankCardColor) ?? look.accent
        HStack(spacing: 12) {
            FinamiLookAccountIcon(account: account, width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(look.muted)
                Text(name).font(.body.weight(.semibold)).foregroundStyle(look.ink)
                if let balance { Text(balance).font(.footnote).monospacedDigit().foregroundStyle(look.muted) }
            }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(look.ink).frame(width: 32, height: 32).background(look.control, in: Circle()).accessibilityHidden(true)
        }.multilineTextAlignment(.leading).padding(12).frame(maxWidth: .infinity, minHeight: 60)
            .background { ZStack { shape.fill(look.row); shape.fill(tint.opacity(look.dark ? 0.30 : 0.12)) } }
            .overlay { shape.strokeBorder(look.line, lineWidth: 1).allowsHitTesting(false) }.contentShape(shape)
    }
}

/// «Звідки → Куди»: two cards of one width with the button that swaps them.
struct FinamiLookTransferCards<From: View, To: View>: View {
    @Environment(\.finamiLook) private var look
    let swap: (() -> Void)?
    @ViewBuilder let from: () -> From
    @ViewBuilder let to: () -> To
    var body: some View {
        VStack(spacing: 6) {
            from()
            if let swap {
                Button(action: swap) { FinamiLookRound(symbol: "arrow.up.arrow.down", side: 36, mark: .blue) }.buttonStyle(.plain)
                    .accessibilityLabel("Поміняти рахунки місцями").accessibilityIdentifier("qa.look.transfer.swap")
            }
            to()
        }
    }
}
