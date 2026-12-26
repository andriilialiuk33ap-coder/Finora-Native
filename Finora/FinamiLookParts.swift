import SwiftUI

// The new look (approved 2026-12-17): one structure, four skins. This file is the only place with its colours, cards and
// buttons. A screen asks for a role («overdue», «card of subscriptions»), never for a colour, so a new skin changes nothing
// in the screens. Only «Акцент» has tinted blocks. «Premium» and «Hybrid» (2026-12-22), «Нічний» and ChatGPT's four skins
// (mock-up v9) are flat: cards, rows and buttons come from the palette.

enum FinamiLookSkin: CaseIterable {
    case accent, premium, hybrid, night
    case gptAccent, gptPremium, gptHybrid, gptNight
    init(_ design: FinamiDesign) {
        switch design {
        case .finamiPremium: self = .premium
        case .finamiHybrid: self = .hybrid
        case .finamiNight: self = .night
        case .gptAccent: self = .gptAccent
        case .gptPremium: self = .gptPremium
        case .gptHybrid: self = .gptHybrid
        case .gptNight: self = .gptNight
        default: self = .accent
        }
    }
    var isGPT: Bool {
        switch self {
        case .gptAccent, .gptPremium, .gptHybrid, .gptNight: return true
        case .accent, .premium, .hybrid, .night: return false
        }
    }
    /// Cards, rows and buttons are painted from the palette instead of the tinted blocks of «Акцент».
    var flat: Bool { self != .accent }
    /// Every surface, also the rows and the windows, is a colour of the palette or its quiet fill.
    var painted: Bool { flat && self != .night }
    /// Mint on near-black: bars, today and income use the accent.
    var mint: Bool { self == .night || self == .gptNight }
    /// The corner of a card. ChatGPT's values are the radii of its mock-up.
    var corner: CGFloat {
        switch self {
        case .night, .premium: return 22
        case .gptAccent: return 19
        case .gptPremium: return 25
        case .gptHybrid: return 18
        case .gptNight: return 24
        case .accent, .hybrid: return 20
        }
    }
}

/// «Фон». The stored names; nil is the skin's own background.
enum FinamiLookBackground: String, CaseIterable, Identifiable {
    case blue, black, graphite
    var id: String { rawValue }
    var title: String {
        switch self {
        case .blue: return "Синій"
        case .black: return "Чорний"
        case .graphite: return "Графіт"
        }
    }
}

struct FinamiLook {
    /// What a card is about. Every skin decides how to show it.
    enum Tone { case balance, attention, reminders, subscriptions, toPay, withDebts, cashflow, plain }
    /// A round icon, a counter or a button that keeps its meaning in every skin.
    enum Mark { case blue, orange, violet, green, red }

    let skin: FinamiLookSkin
    let dark: Bool
    let background: FinamiLookBackground?
    let palette: FinamiHomePalette
    let accent: Color
    let onAccent: Color
    /// The accent as a filled button, chip or counter. On the light Premium it is real gold with dark text: as text on
    /// white the same gold would be too pale, so `accent` stays darker there. An accent chosen by the owner is used as it is.
    let filled: (fill: Color, ink: Color)
    /// The accent as a bar. No text on it.
    let bar: Color
    /// A paid day or payment: green in every skin, as the legend of the calendar says.
    var paid: (fill: Color, ink: Color) { skin.flat ? (incomeBar.opacity(dark ? 0.20 : 0.16), positive) : mark(.green) }
    /// The top of the page, under the clock.
    var pageTop: Color { isGradient ? shade(0x152F70, 0xDBE5F6) : background == nil && skin == .gptPremium ? shade(0x233C5D, 0xE1E9F1) : solid }

    init(design: FinamiDesign, preferences: AppearancePreferences, scheme: ColorScheme) {
        skin = FinamiLookSkin(design)
        dark = scheme == .dark
        background = preferences.lookBackground.flatMap(FinamiLookBackground.init(rawValue:))
        palette = FinamiHomePalette.of(design, scheme)
        accent = finamiResolvedAccent(preferences)
        onAccent = finamiOnAccent(preferences, scheme: scheme)
        let gold = skin == .premium && !dark && finamiDesignAccent(preferences.designAccent) == nil && preferences.theme == "Preset"
        filled = gold ? (finamiPaletteColor(0xE3C078), finamiPaletteColor(0x271B04)) : (accent, onAccent)
        bar = gold ? finamiPaletteColor(0xD9AE55) : accent
    }

    var ink: Color { palette.ink }
    var muted: Color { palette.muted }
    var corner: CGFloat { skin.corner }
    var cardPadding: CGFloat { skin.flat ? 16 : 14 }
    private func shade(_ onDark: UInt32, _ onLight: UInt32) -> Color { finamiPaletteColor(dark ? onDark : onLight) }

    // Text that keeps its meaning: at least 4.5:1 on every card of both themes.
    var positive: Color { skin.mint ? shade(0x2EE6C5, 0x00665A) : skin.isGPT ? shade(0x82E7BF, 0x07604A) : shade(0x8FF0C4, 0x0A6C46) }
    var warning: Color { shade(0xFFD2A6, 0x9C4F0A) }
    var danger: Color { shade(0xFFB0B4, 0xB3262E) }
    var today: Color { skin.flat ? accent : shade(0xFFD27A, 0x7D4F00) }
    // Bars and lines: no text on them.
    var incomeBar: Color { skin.mint ? accent : shade(0x4FDC9F, 0x13834F) }
    var expenseBar: Color { shade(0xFFB36B, 0xB9600F) }
    var dangerBar: Color { shade(0xFF6B72, 0xC62A33) }
    var dayBar: Color { skin == .premium ? accent : shade(0x8FB4FF, 0x2456C4) }
    var creditBar: Color { shade(0x60AAC0, 0x1F6F86) }
    var track: Color { skin.flat ? palette.track : dark ? .white.opacity(0.14) : finamiPaletteColor(0x102050).opacity(0.10) }
    var line: Color { skin.flat ? palette.line : dark ? .white.opacity(0.10) : finamiPaletteColor(0x102050).opacity(0.10) }

    /// The middle of the background, for places that need one opaque colour.
    var solid: Color {
        switch background {
        case .black: return shade(0x000000, 0xFFFFFF)
        case .graphite: return shade(0x15171C, 0xECEEF2)
        case .blue: return shade(0x0D1A40, 0xE9EFF8)
        case nil: return palette.background
        }
    }
    private var isGradient: Bool { background == .blue || (background == nil && skin == .accent) }
    /// The whole page, from the top to the bottom.
    @ViewBuilder var backdrop: some View {
        if isGradient {
            LinearGradient(stops: [.init(color: shade(0x152F70, 0xDBE5F6), location: 0), .init(color: shade(0x0D1A40, 0xE9EFF8), location: 0.45),
                                   .init(color: shade(0x090F24, 0xF3F6FB), location: 1)], startPoint: .init(x: 0.42, y: 0), endPoint: .init(x: 0.58, y: 1))
        } else if background == nil, skin == .gptPremium {
            // ChatGPT · Premium: a light of the accent at the top fading into the page.
            LinearGradient(stops: [.init(color: shade(0x233C5D, 0xE1E9F1), location: 0), .init(color: solid, location: 0.27)],
                           startPoint: .init(x: 0.3, y: 0), endPoint: .init(x: 0.7, y: 1))
        } else if background == nil, skin == .gptHybrid {
            // ChatGPT · Hybrid: two soft glows, violet at the top and teal at the bottom, over the page.
            ZStack {
                solid
                RadialGradient(colors: [finamiPaletteColor(0x9475CF).opacity(0.19), .clear], center: .init(x: 0.1, y: 0), startRadius: 0, endRadius: 380)
                RadialGradient(colors: [finamiPaletteColor(0x60AAC0).opacity(0.17), .clear], center: .init(x: 1, y: 0.8), startRadius: 0, endRadius: 380)
            }
        } else { solid }
    }
    /// Under the tab bar, where the page ends.
    var pageEnd: Color { isGradient ? shade(0x090F24, 0xF3F6FB) : solid }
    var sheet: Color {
        if skin.painted, background == nil { return palette.surface }
        return skin == .night || background == .black || background == .graphite ? shade(0x17181D, 0xF5F7FB) : shade(0x18234C, 0xF5F7FB)
    }
    var dock: Color { skin.flat ? palette.surface : shade(0x121C3E, 0xFFFFFF) }

    func card(_ tone: Tone) -> (fill: Color, border: Color?) {
        if skin == .night { return (tone == .balance ? .clear : palette.surface, nil) }
        if skin.painted {
            switch skin {
            case .premium, .hybrid: return (palette.surface, palette.line)
            case .gptPremium where tone == .balance: return (palette.fill(1).color, nil)
            case .gptHybrid: return (palette.surface.opacity(dark ? 0.92 : 0.81), dark ? finamiPaletteColor(0xAAA7E5).opacity(0.22) : .white.opacity(0.85))
            default: return (palette.surface, nil)
            }
        }
        let fill: (UInt32, Double), border: (UInt32, Double)
        switch tone {
        case .balance: fill = (0x5A8CFF, 0.16); border = (0x8CB4FF, 0.38)
        case .attention: fill = (0xFFAA3C, 0.11); border = (0xFFBE6E, 0.32)
        case .reminders: fill = (0x3CBED2, 0.10); border = (0x6ED2E1, 0.32)
        case .subscriptions: fill = (0x966EFF, 0.12); border = (0xB496FF, 0.34)
        case .toPay: fill = (0x6E78FF, 0.13); border = (0x96A0FF, 0.36)
        case .withDebts: fill = (0x28BEC8, 0.11); border = (0x5AD2DC, 0.32)
        case .cashflow: fill = (0x3CAAE6, 0.11); border = (0x6EBEF0, 0.32)
        case .plain: return dark ? (.white.opacity(0.07), .white.opacity(0.12)) : (.white, finamiPaletteColor(0x102050).opacity(0.08))
        }
        return (finamiPaletteColor(fill.0).opacity(fill.1), finamiPaletteColor(border.0).opacity(dark ? border.1 : 0.75))
    }
    /// A row inside a card.
    var row: Color { skin.painted ? wash : skin == .night ? (dark ? finamiPaletteColor(0x1F2026) : finamiPaletteColor(0xF1F4F7)) : dark ? .white.opacity(0.07) : .white.opacity(0.92) }
    /// A round button, a chip or a secondary button.
    var control: Color { skin == .premium && !dark ? finamiPaletteColor(0xF0EFEC) : skin.painted ? wash : skin == .night ? (dark ? finamiPaletteColor(0x26272E) : finamiPaletteColor(0xE6EBF0)) : dark ? .white.opacity(0.10) : finamiPaletteColor(0x102050).opacity(0.07) }
    /// The quiet fill for rows and buttons (ChatGPT's «wash»).
    private var wash: Color {
        switch skin {
        case .premium: return shade(0x28272C, 0xF7F7F6)
        case .hybrid: return shade(0x2B323F, 0xE9EEF6)
        case .gptPremium: return shade(0x1B3355, 0xD5E5F6)
        case .gptHybrid: return shade(0x302F49, 0xE3E3F2)
        case .gptNight: return shade(0x24262D, 0xE4E9EF)
        default: return shade(0x202E40, 0xE1E9F4)
        }
    }
    var overdueStrip: Color { finamiPaletteColor(0xFFA046).opacity(dark ? 0.18 : 0.20) }

    /// Fill and glyph of a mark; every pair keeps 4.5:1 for the numbers on it.
    func mark(_ mark: Mark) -> (fill: Color, ink: Color) {
        if skin.flat, mark != .red { return (palette.fill(1).color, palette.fill(1).ink) }
        switch mark {
        case .blue: return (finamiPaletteColor(0x3A68D8), .white)
        case .orange: return (finamiPaletteColor(0x9A5A08), .white)
        case .violet: return (finamiPaletteColor(0x6B4EF0), .white)
        case .green: return (finamiPaletteColor(0x14805A), .white)
        case .red: return (finamiPaletteColor(0xC9373E), .white)
        }
    }
    /// A number beside a row. The night skin puts it on the bright accent.
    func counter(_ mark: Mark) -> (fill: Color, ink: Color) { skin.flat && mark != .red ? filled : self.mark(mark) }
    /// The main button of a card or a window.
    func action(_ mark: Mark = .violet) -> (fill: Color, ink: Color) { skin.flat && mark != .red ? filled : self.mark(mark) }
}

extension EnvironmentValues {
    /// The current look. Without a theme it answers with «Акцент», so a shared part never fails.
    var finamiLook: FinamiLook {
        let theme = finamiTheme
        return FinamiLook(design: theme?.design ?? .finamiAccent, preferences: theme?.preferences ?? .init(), scheme: colorScheme)
    }
}

struct FinamiLookBackdrop: View {
    @Environment(\.finamiLook) private var look
    var body: some View { look.backdrop }
}

// MARK: - Cards

struct FinamiLookCard<Content: View>: View {
    @Environment(\.finamiLook) private var look
    private let tone: FinamiLook.Tone
    private let padding: CGFloat?
    private let content: Content
    init(_ tone: FinamiLook.Tone = .plain, padding: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.tone = tone; self.padding = padding; self.content = content()
    }
    var body: some View {
        let paint = look.card(tone), shape = RoundedRectangle(cornerRadius: look.corner, style: .continuous)
        content.foregroundStyle(look.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding ?? look.cardPadding)
            .background(paint.fill, in: shape)
            .overlay { if let border = paint.border { shape.strokeBorder(border, lineWidth: 1).allowsHitTesting(false) } }
            .contentShape(shape)
    }
}
/// A title on the left and a short value on the right. A long text moves the value under the title instead of cutting it.
struct FinamiLookHeading: View {
    @Environment(\.finamiLook) private var look
    let title: String
    var value: String? = nil
    var strong = false
    private var titleText: some View { Text(title).font(.headline).accessibilityAddTraits(.isHeader) }
    @ViewBuilder private var valueText: some View {
        if let value { Text(value).font(strong ? .headline : .footnote).monospacedDigit().foregroundStyle(strong ? look.ink : look.muted) }
    }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { titleText.lineLimit(1); Spacer(minLength: 8); valueText.lineLimit(1) }
            VStack(alignment: .leading, spacing: 3) { titleText; valueText }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
/// «label … value» that never cuts a long sum.
struct FinamiLookPair<Label: View>: View {
    private let value: String
    private let color: Color?
    private let weight: Font.Weight
    private let label: Label
    @Environment(\.finamiLook) private var look
    init(_ value: String, color: Color? = nil, weight: Font.Weight = .regular, @ViewBuilder label: () -> Label) {
        self.value = value; self.color = color; self.weight = weight; self.label = label()
    }
    private var amount: some View { Text(value).fontWeight(weight).monospacedDigit().foregroundStyle(color ?? look.ink) }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { label.fixedSize(horizontal: true, vertical: false); Spacer(minLength: 8); amount.lineLimit(1) }
            HStack(alignment: .top, spacing: 8) { label.frame(maxWidth: .infinity, alignment: .leading); amount.lineLimit(1).layoutPriority(1) }
            VStack(alignment: .leading, spacing: 2) { label; amount }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Small parts

struct FinamiLookIcon: View {
    @Environment(\.finamiLook) private var look
    let symbol: String
    var mark: FinamiLook.Mark = .blue
    var side: CGFloat = 34
    var rounded = false
    var paid = false
    var body: some View {
        let paint = paid ? look.paid : look.mark(mark)
        Image(systemName: symbol).font(.system(size: side * 0.46, weight: .semibold)).foregroundStyle(paint.ink)
            .frame(width: side, height: side)
            .background(paint.fill, in: RoundedRectangle(cornerRadius: rounded ? side * 0.3 : side / 2, style: .continuous))
            .accessibilityHidden(true)
    }
}
struct FinamiLookCounter: View {
    @Environment(\.finamiLook) private var look
    let count: Int
    var mark: FinamiLook.Mark = .blue
    var body: some View {
        let paint = look.counter(mark)
        Text(count > 999 ? "999+" : String(count)).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(paint.ink)
            .padding(.horizontal, 8).padding(.vertical, 3).frame(minWidth: 28).background(paint.fill, in: Capsule())
    }
}
/// The face of a round button. The visible circle can be smaller, the tap area is always 44 pt.
struct FinamiLookRound: View {
    @Environment(\.finamiLook) private var look
    let symbol: String
    var side: CGFloat = 44
    var mark: FinamiLook.Mark? = nil
    var body: some View {
        let paint = mark.map { look.action($0) } ?? (look.control, look.ink)
        Image(systemName: symbol).font(.system(size: side * 0.4, weight: .semibold)).foregroundStyle(paint.1)
            .frame(width: side, height: side).background(paint.0, in: Circle())
            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}
struct FinamiLookButtonStyle: ButtonStyle {
    enum Role { case main(FinamiLook.Mark), soft, danger }
    var role: Role = .soft
    var height: CGFloat = 44
    func makeBody(configuration: Configuration) -> some View { Face(role: role, height: height, configuration: configuration) }
    private struct Face: View {
        @Environment(\.finamiLook) private var look
        @Environment(\.isEnabled) private var enabled
        let role: Role
        let height: CGFloat
        let configuration: Configuration
        private var paint: (fill: Color, ink: Color) {
            switch role {
            case .main(let mark): return look.action(mark)
            case .soft: return (look.control, look.ink)
            case .danger: return (look.dangerBar.opacity(look.dark ? 0.28 : 0.14), look.danger)
            }
        }
        var body: some View {
            configuration.label.font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                .foregroundStyle(paint.ink).padding(.horizontal, 10).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(paint.fill, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
                .contentShape(Rectangle())
        }
    }
}
/// A row of choices that scrolls sideways when large text makes it wider than the screen.
struct FinamiLookChips<Value: Hashable>: View {
    @Environment(\.finamiLook) private var look
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var mark: FinamiLook.Mark = .violet
    var identifier = ""
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index], chosen = option.value == selection, paint = look.action(mark)
                    Button { selection = option.value } label: {
                        Text(option.title).font(.subheadline.weight(chosen ? .semibold : .regular)).lineLimit(1)
                            .foregroundStyle(chosen ? paint.ink : look.ink)
                            .padding(.horizontal, 13).frame(minHeight: 34).background(chosen ? paint.fill : look.control, in: Capsule())
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                        .accessibilityIdentifier(identifier.isEmpty ? "" : identifier + "." + String(index))
                }
            }
        }
    }
}
/// Equal segments. Accessibility sizes get a column, because four words do not fit in one line.
struct FinamiLookSegments<Value: Hashable>: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var identifier = ""
    private func segment(_ index: Int) -> some View {
        let option = options[index], chosen = option.value == selection
        return Button { selection = option.value } label: {
            Text(option.title).font(.subheadline.weight(chosen ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(look.ink).padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(chosen ? (look.dark ? Color.white.opacity(0.22) : Color.white) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
            .accessibilityIdentifier(identifier.isEmpty ? "" : identifier + "." + String(index))
    }
    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))
        layout { ForEach(options.indices, id: \.self) { segment($0) } }
            .padding(.horizontal, 3).background(look.control, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
/// З3 (owner, 2026-12-23): «Зберегти» at the bottom of a window, above the keyboard. Beside it stands what is saved,
/// or what is still missing. The caller masks the sum.
struct FinamiSaveBar: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    let sum: String
    let detail: String
    var ready = true
    var missing: String? = nil
    var saving = false
    var identifier = "qa.save.bottom"
    let action: () -> Void
    var body: some View {
        let need = finamiSaveLine(ready: ready, missing: missing), off = !ready || saving, paint = look.action(.blue)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(need ?? sum).font(need == nil ? .title3.weight(.bold) : .subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(need == nil ? look.ink : look.warning).lineLimit(2).minimumScaleFactor(0.7)
                if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(look.muted).lineLimit(1) }
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).accessibilityIdentifier("qa.save.summary")
            Button(action: action) {
                Text("Зберегти").font(.headline).lineLimit(1).foregroundStyle(off ? look.muted : paint.ink).padding(.horizontal, 24).frame(minHeight: 50)
                    .background(off ? look.control : paint.fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(off).accessibilityIdentifier(identifier)
        }.padding(.horizontal, 16).padding(.vertical, 10).background(look.sheet)
            .overlay(alignment: .top) { Rectangle().fill(look.line).frame(height: 1) }
    }
}
/// The one place of «Зберегти» for a window: at the bottom.
private struct FinamiSavePlace: ViewModifier {
    let sum: String
    let detail: String
    let ready: Bool
    let missing: String?
    let saving: Bool
    let identifier: String
    let action: () -> Void
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                FinamiSaveBar(sum: sum, detail: detail, ready: ready, missing: missing, saving: saving, identifier: identifier, action: action)
            }
    }
}
extension View {
    func finamiSave(_ sum: String, _ detail: String, ready: Bool, missing: String?, saving: Bool = false, identifier: String = "qa.save.bottom", action: @escaping () -> Void) -> some View {
        modifier(FinamiSavePlace(sum: sum, detail: detail, ready: ready, missing: missing, saving: saving, identifier: identifier, action: action))
    }
}
/// A bar for a share from 0 to 1. The number is always written beside it.
struct FinamiLookBar: View {
    @Environment(\.finamiLook) private var look
    let share: Double
    var color: Color? = nil
    var height: CGFloat = 8
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(look.track)
                Capsule().fill(color ?? look.bar).frame(width: share > 0 ? max(height, box.size.width * CGFloat(min(1, share))) : 0)
            }
        }.frame(height: height).accessibilityHidden(true)
    }
}
/// Payments of a contract as a row of equal parts; a long plan gets a smooth bar. The number is always written beside it.
struct FinamiLookSteps: View {
    @Environment(\.finamiLook) private var look
    let paid: Int
    let total: Int
    var body: some View {
        if total > 1 && total <= 24 {
            HStack(spacing: total > 12 ? 2 : 4) {
                ForEach(0..<total, id: \.self) { Capsule().fill($0 < paid ? look.incomeBar : look.track).frame(maxWidth: .infinity) }
            }.frame(height: 7).accessibilityHidden(true)
        } else { FinamiLookBar(share: finamiShare(Int64(paid), of: Int64(total)), color: look.incomeBar, height: 7) }
    }
}
/// A leaf of a calendar: the day over its month. A near date is filled with the accent, a missed one is red.
struct FinamiLookDateLeaf: View {
    @Environment(\.finamiLook) private var look
    let date: Date
    var soon = false
    var late = false
    var body: some View {
        let fill: Color = late ? look.mark(.red).fill : soon ? look.filled.fill : look.palette.fill(1).color
        let ink: Color = late ? look.mark(.red).ink : soon ? look.filled.ink : look.palette.fill(1).ink
        VStack(spacing: 0) {
            Text(date.formatted(.finamiDate.day().locale(Locale(identifier: "uk_UA")))).font(.headline.weight(.bold)).monospacedDigit()
            Text(finamiLookMonthShort(date)).font(.caption2)
        }.lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(ink).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, 4).frame(width: 46, height: 48).background(fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .ignore).accessibilityLabel(finamiLookDay(date))
    }
}
/// A ring filled by a share, with a short text inside.
struct FinamiLookShareRing: View {
    @Environment(\.finamiLook) private var look
    let share: Double
    let text: String
    let color: Color
    var side: CGFloat = 58
    /// The end of the ring in a second colour: what came from the month before.
    var extra: Double = 0
    var body: some View {
        ZStack {
            Circle().stroke(look.track, lineWidth: 6)
            if extra > 0 { Circle().trim(from: 1 - min(1, extra), to: 1).stroke(look.incomeBar, style: .init(lineWidth: 6, lineCap: .butt)).rotationEffect(.degrees(-90)) }
            Circle().trim(from: 0, to: min(1, max(0, share))).stroke(color, style: .init(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
            Text(text).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 8)
        }.padding(3).frame(width: side, height: side).accessibilityHidden(true)
    }
}
/// «3/6» inside a ring of equal parts; a long plan gets a smooth ring.
struct FinamiLookRing: View {
    @Environment(\.finamiLook) private var look
    let paid: Int
    let total: Int
    var side: CGFloat = 76
    private var width: CGFloat { side >= 60 ? 8 : 5 }
    var body: some View {
        let share = total > 0 ? min(1, max(0, Double(paid) / Double(total))) : 0
        ZStack {
            if total > 1 && total <= 24 {
                let gap = 0.022 * (76 / Double(side)), part = 1 / Double(total)
                ForEach(0..<total, id: \.self) { index in
                    Circle().trim(from: Double(index) * part + gap / 2, to: Double(index + 1) * part - gap / 2)
                        .stroke(index < paid ? look.incomeBar : look.track, style: .init(lineWidth: width, lineCap: .butt))
                }
            } else {
                Circle().stroke(look.track, lineWidth: width)
                Circle().trim(from: 0, to: share).stroke(look.incomeBar, style: .init(lineWidth: width, lineCap: .round))
            }
        }.rotationEffect(.degrees(-90)).padding(width / 2).frame(width: side, height: side)
            .overlay {
                // A contract paid off early may have fewer real payments than planned, so it says «Погашено», not a count.
                if total > 0 && paid >= total { Image(systemName: "checkmark").font(.system(size: side * 0.26, weight: .bold)).foregroundStyle(look.ink) }
                else { Text("\(paid)/\(total)").font(.system(size: side * (side >= 60 ? 0.22 : 0.25), weight: .bold)).monospacedDigit().foregroundStyle(look.ink).minimumScaleFactor(0.6).lineLimit(1) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(total > 0 && paid >= total ? "Погашено" : "Сплачено \(paid) з \(total)")
    }
}
/// Shares of the month's spending with the sum inside. The rows beside it say the same, so VoiceOver skips the ring.
struct FinamiLookCategoryRing: View {
    @Environment(\.finamiLook) private var look
    let shares: [FinamiLookCategoryShare]
    let colors: [Color]
    let total: String
    var side: CGFloat = 124
    private var width: CGFloat { side * 0.13 }
    var body: some View {
        let gap = shares.count > 1 ? 0.008 : 0
        ZStack {
            Circle().stroke(look.track, lineWidth: width)
            ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                // A tiny share still leaves a thin line instead of an arc turned inside out.
                Circle().trim(from: share.start, to: max(share.start + 0.002, share.end - gap))
                    .stroke(colors.indices.contains(index) ? colors[index] : look.muted, style: .init(lineWidth: width, lineCap: .butt))
            }
        }.rotationEffect(.degrees(-90)).padding(width / 2).frame(width: side, height: side)
            .overlay {
                Text(total).font(.system(size: side * 0.13, weight: .semibold)).monospacedDigit().foregroundStyle(look.ink)
                    .lineLimit(1).minimumScaleFactor(0.5).frame(width: max(0, side - 2 * width - 12))
            }
            .accessibilityHidden(true)
    }
}
/// Decision 8: the same small card for an account everywhere. Credit is black with a gold edge, cash is green with «₴».
struct FinamiLookAccountIcon: View {
    let account: Account?
    var width: CGFloat = 38
    /// A card that is only being shown as a choice.
    var sample: FinamiCardMark? = nil
    private var mark: FinamiCardMark? {
        sample ?? account.map { FinamiCardMark.resolve(stored: $0.cardOptions?.mark, id: $0.id, credit: $0.isCredit) }
    }
    /// Cash keeps its «₴» until the user chooses a card for it.
    private var isCash: Bool { sample == nil && account?.cardOptions?.mark == nil && (account.map { $0.id == cash || $0.accountType == "cash" } ?? false) }
    private var gold: Color { finamiPaletteColor(0xE3C378) }
    private var paint: (base: Color, light: Color) {
        if let own = mark?.tint.colours { return (finamiPaletteColor(own.base), finamiPaletteColor(own.light)) }
        guard let account else { return (finamiPaletteColor(0x4A5572), finamiPaletteColor(0x8D97B3)) }
        if account.isCredit { return (finamiPaletteColor(0x16171B), gold) }
        guard let bank = finamiBankCardColor(account) else { return (finamiPaletteColor(0x2F5FD0), finamiPaletteColor(0x7FA6FF)) }
        return (bank, bank.finamiMixed(with: .white, 0.45))
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.13, style: .continuous), paint = self.paint
        ZStack(alignment: .topLeading) {
            shape.fill(paint.base)
            if isCash {
                Text("₴").font(.system(size: width * 0.42, weight: .bold)).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // On the tiny card of an operation row a pattern would only be noise.
                if width >= 24, let mark { FinamiCardPattern(pattern: mark.pattern, color: paint.light) }
                RoundedRectangle(cornerRadius: 1.5).fill(gold).frame(width: width * 0.2, height: width * 0.15)
                    .padding(.leading, width * 0.13).padding(.top, width * 0.15)
            }
        }.frame(width: width, height: width * 0.66).clipShape(shape)
            .overlay { shape.strokeBorder(account?.isCredit == true ? gold : .white.opacity(0.28), lineWidth: 1) }
            .rotationEffect(.degrees(-8)).frame(width: width + 2, height: width * 0.82).accessibilityHidden(true)
    }
}
/// The pattern of the small card, drawn in shares of its size.
struct FinamiCardPattern: View {
    let pattern: FinamiCardMark.Pattern
    let color: Color
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * h) }
            func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: x * w - radius * w, y: y * h - radius * w, width: radius * w * 2, height: radius * w * 2))
            }
            switch pattern {
            case .wave:
                var wave = Path()
                wave.move(to: point(0, 0.73))
                wave.addQuadCurve(to: point(0.5, 0.73), control: point(0.25, 0.45))
                wave.addQuadCurve(to: point(1, 0.73), control: point(0.75, 1.0))
                wave.addLine(to: point(1, 1)); wave.addLine(to: point(0, 1)); wave.closeSubpath()
                context.fill(wave, with: .color(color))
            case .stripes:
                for x in [CGFloat(0.56), 0.84] {
                    var stripe = Path()
                    stripe.move(to: point(x, 0)); stripe.addLine(to: point(x + 0.18, 0))
                    stripe.addLine(to: point(x + 0.06, 1)); stripe.addLine(to: point(x - 0.12, 1)); stripe.closeSubpath()
                    context.fill(stripe, with: .color(color))
                }
            case .dots:
                for x in [CGFloat(0.48), 0.64, 0.80] { for y in [CGFloat(0.30), 0.55, 0.80] { context.fill(circle(x, y, 0.034), with: .color(color)) } }
            case .rings:
                for radius in [CGFloat(0.14), 0.07] { context.stroke(circle(0.72, 0.67, radius), with: .color(color), lineWidth: max(1, w * 0.025)) }
            }
        }.accessibilityHidden(true)
    }
}
/// One list of a line of filters: the name of what is chosen and an arrow. The calendar and «Операції» share it.
/// The value may be cut, never the arrow; VoiceOver reads it whole.
struct FinamiLookFilterMenu<Options: View>: View {
    @Environment(\.finamiLook) private var look
    let name: String
    let title: String
    let active: Bool
    let id: String
    var font: Font = .footnote
    @ViewBuilder let options: () -> Options
    var body: some View {
        Menu(content: options) {
            HStack(spacing: 4) {
                Text(title).lineLimit(1).minimumScaleFactor(0.8).truncationMode(.tail)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }.font(font.weight(active ? .semibold : .regular)).foregroundStyle(active ? look.filled.ink : look.ink)
                .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 36).background(active ? look.filled.fill : look.control, in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }.accessibilityLabel(name).accessibilityValue(title).accessibilityIdentifier(id)
    }
}
/// Empty and finished states have a text of their own, so an empty card never looks like a broken one.
struct FinamiLookEmpty: View {
    @Environment(\.finamiLook) private var look
    let text: String
    var icon = "checkmark.circle"
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }.font(.subheadline).foregroundStyle(look.muted).frame(minHeight: 44)
    }
}
/// «label … value ›» of an opened row. The whole row opens the place where the value is changed.
struct FinamiLookField: View {
    @Environment(\.finamiLook) private var look
    let label: String
    let value: String
    var last = false
    var chevron = true
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { title.lineLimit(1); Spacer(minLength: 8); text.lineLimit(1); arrow }
            HStack(spacing: 8) { VStack(alignment: .leading, spacing: 2) { title; text }.frame(maxWidth: .infinity, alignment: .leading); arrow }
        }.font(.subheadline).padding(.vertical, 6).frame(minHeight: 44).contentShape(Rectangle())
            .overlay(alignment: .bottom) { if !last { Rectangle().fill(look.line).frame(height: 1).allowsHitTesting(false) } }
            .accessibilityElement(children: .combine)
    }
    private var title: some View { Text(label).foregroundStyle(look.muted) }
    private var text: some View { Text(value).monospacedDigit().foregroundStyle(look.ink) }
    @ViewBuilder private var arrow: some View {
        if chevron { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true) }
    }
}
/// Two figures of equal weight at the top of a window.
struct FinamiLookFigure: View {
    @Environment(\.finamiLook) private var look
    let label: String
    let value: String
    var color: Color? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.footnote).foregroundStyle(look.muted)
            Text(value).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(color ?? look.ink).lineLimit(1).minimumScaleFactor(0.55)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(look.row, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement(children: .combine)
    }
}

/// A page without a bar: its content no longer runs under the clock.
extension View {
    func finamiUnderClock() -> some View { modifier(FinamiLookTopEdge()) }
}
private struct FinamiLookTopEdge: ViewModifier {
    @Environment(\.finamiLook) private var look
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) { look.pageTop.ignoresSafeArea(edges: .top).frame(height: 0).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

// MARK: - Window

/// The frame of every window of «Ще»: a title, «＋», «✕» and one scrolling column. The window never saves anything itself.
struct FinamiLookWindow<Content: View>: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.dismiss) private var dismiss
    private let title: String
    private let mark: FinamiLook.Mark
    private let addLabel: String?
    private let add: () -> Void
    private let cards: Bool
    private let content: Content
    /// `cards`: the content is cards, so the window takes the colour of a page and the cards are seen on it.
    init(_ title: String, cards: Bool = false, mark: FinamiLook.Mark = .violet, addLabel: String? = nil, add: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.title = title; self.mark = mark; self.addLabel = addLabel; self.add = add; self.cards = cards; self.content = content()
    }
    private var paint: Color { cards ? look.solid : look.sheet }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { content }
                    .foregroundStyle(look.ink).padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 2) {
                    Text(title).font(.title3.weight(.bold)).foregroundStyle(look.ink).lineLimit(2).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                    if let addLabel {
                        Button(action: add) { FinamiLookRound(symbol: "plus", side: 36, mark: mark) }.accessibilityLabel(addLabel).accessibilityIdentifier("qa.look.window.add")
                    }
                    Button { dismiss() } label: { FinamiLookRound(symbol: "xmark", side: 36) }.accessibilityLabel("Закрити").accessibilityIdentifier("qa.look.window.close")
                }.buttonStyle(.plain).padding(.leading, 16).padding(.trailing, 12).padding(.top, 16).padding(.bottom, 6).background(paint)
            }
            .background(paint.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }.finamiSheetStyle(large: true)
    }
}
/// One line of a window that opens in place. Only its header is a button, so the fields inside keep their own taps.
struct FinamiLookExpandable<Header: View, Details: View>: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let id: String
    private let card: Bool
    @Binding private var opened: String?
    private let header: Header
    private let details: Details
    /// `card`: a card also while closed. Otherwise a closed row ends with a line.
    init(_ id: String, opened: Binding<String?>, card: Bool = false, @ViewBuilder header: () -> Header, @ViewBuilder details: () -> Details) {
        self.id = id; self.card = card; _opened = opened; self.header = header(); self.details = details()
    }
    private var isOpen: Bool { opened == id }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous), paint = look.card(.plain)
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { opened = isOpen ? nil : id }
            } label: { header.frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityValue(isOpen ? "Розгорнуто" : "Згорнуто").accessibilityIdentifier("qa.look.row." + id)
            if isOpen { details }
        }
        // The same insets open and closed: the icon stays in its column and never touches the line below.
        .padding(.horizontal, 12).padding(.vertical, isOpen || card ? 12 : 4)
        .background { if isOpen || card { shape.fill(paint.fill) } }
        .overlay { if isOpen || card { shape.strokeBorder(paint.border ?? (card ? .clear : look.line), lineWidth: 1).allowsHitTesting(false) } }
        .overlay(alignment: .bottom) { if !isOpen && !card { Rectangle().fill(look.line).frame(height: 1).allowsHitTesting(false) } }
    }
}
/// Icon, name and a short line on the left, the sum on the right: the closed state of every row.
struct FinamiLookLine<Icon: View>: View {
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    private let title: String
    private let detail: String
    private let value: String
    private let valueColor: Color?
    private let detailColor: Color?
    private let icon: Icon
    init(_ title: String, detail: String = "", value: String = "", valueColor: Color? = nil, detailColor: Color? = nil, @ViewBuilder icon: () -> Icon) {
        self.title = title; self.detail = detail; self.value = value; self.valueColor = valueColor; self.detailColor = detailColor; self.icon = icon()
    }
    private var texts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(look.ink)
            if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(detailColor ?? look.muted) }
        }.fixedSize(horizontal: false, vertical: true)
    }
    private var sum: some View { Text(value).font(.subheadline).monospacedDigit().foregroundStyle(valueColor ?? look.ink) }
    var body: some View {
        HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 12) {
            icon
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { texts; if !value.isEmpty { sum } }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                texts.frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty { sum.lineLimit(1).layoutPriority(1) }
            }
        }.multilineTextAlignment(.leading)
    }
}

// MARK: - Texts

/// «20 груд.»
func finamiLookDay(_ date: Date) -> String {
    date.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))
}
/// «груд.», for a leaf of a calendar.
func finamiLookMonthShort(_ date: Date) -> String {
    finamiLookDay(date).filter { !$0.isNumber }.trimmingCharacters(in: .whitespaces)
}
/// «грудня», for «до кінця грудня».
func finamiLookMonthGenitive(_ date: Date) -> String {
    date.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))).filter { !$0.isNumber }.trimmingCharacters(in: .whitespaces)
}
