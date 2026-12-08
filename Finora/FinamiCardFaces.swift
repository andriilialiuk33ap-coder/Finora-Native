import SwiftUI

/// Account card faces approved in December 2026. Stored as strings, so older data and later faces still decode.
/// Redesign 2026-12: card M1 «Сітка + кільце» in «Сяйво» and «Папір»; «Авто» picks one by the theme and is the default.
/// An explicit choice, including the compact row, is stored by name from now on.
enum FinamiCardFace: String, CaseIterable, Identifiable {
    case auto, aurora, paper, row, classic, bank, minimal, pattern, metal
    var id: String { rawValue }
    /// The faces drawn as card M1: numbers in a grid, a ring of the used limit for credit cards.
    var isGrid: Bool { self == .auto || self == .aurora || self == .paper }
    /// «Авто» becomes «Папір» in a light theme and «Сяйво» in a dark one; every other face stays as it is.
    func resolved(_ scheme: ColorScheme) -> FinamiCardFace {
        self == .auto ? (scheme == .dark ? .aurora : .paper) : self
    }
    var title: String {
        switch self {
        case .auto: return "Авто за темою"
        case .aurora: return "Сяйво"
        case .paper: return "Папір"
        case .row: return "Компактний рядок"
        case .classic: return "Класична"
        case .bank: return "Кольори банку"
        case .minimal: return "Мінімал"
        case .pattern: return "Візерунок"
        case .metal: return "Металік"
        }
    }
    var detail: String {
        switch self {
        case .auto: return "Папір у світлій темі, Сяйво в темній"
        case .aurora: return "Перехід у кольорі стилю, сітка й кільце ліміту"
        case .paper: return "Світла картка з темним текстом, сітка й кільце"
        case .row: return "Міні-картка в рядку списку"
        case .classic: return "Картка кольору акценту стилю"
        case .bank: return "Колір банку: моно, Приват, ПУМБ"
        case .minimal: return "Світла картка з кольоровою смужкою"
        case .pattern: return "Колір акценту з колами"
        case .metal: return "Сріблясто-сіра, для валютних і преміум"
        }
    }
    /// The one place that decides how an account looks: its own choice, then the general one, then «Авто» (card M1).
    static func resolve(_ account: Account, preferences: AppearancePreferences?) -> FinamiCardFace {
        if let own = account.cardOptions?.face, let face = FinamiCardFace(rawValue: own) { return face }
        return FinamiCardFace(rawValue: preferences?.accountCardFace ?? "") ?? .auto
    }
}

/// Fill and text colours of a face. Text on every fill keeps at least 4.5:1.
struct FinamiCardPaint {
    let fill: Color
    let ink: Color
    let stripe: Color?
    /// A two-colour fill drawn instead of `fill`; `fill` stays the flat stand-in (samples, strips of other faces).
    var gradient: [Color]? = nil
    /// The main amount; nil keeps the ink.
    var accent: Color? = nil
    /// Ring of the used credit limit and its track.
    var ring: Color = Color(red: 0.984, green: 0.573, blue: 0.235)
    var track: Color = Color.white.opacity(0.25)
    var border: Color? = nil
    static func make(_ face: FinamiCardFace, account: Account, preferences: AppearancePreferences, scheme: ColorScheme) -> FinamiCardPaint {
        let accent = finamiResolvedAccent(preferences)
        let onAccent = finamiOnAccent(preferences, scheme: scheme)
        switch face {
        case .auto: return make(face.resolved(scheme), account: account, preferences: preferences, scheme: scheme)
        case .aurora:
            // Darkened enough that white text keeps 4.5:1 even on the light end with gold or silver accents.
            let deep = accent.finamiMixed(with: .black, 0.70)
            let light = accent.finamiMixed(with: .black, 0.45)
            return .init(fill: deep, ink: .white, stripe: nil, gradient: [deep, light], accent: .white)
        case .paper:
            let paper = finamiPaletteColor(0xF4F1EA)
            let ink = finamiPaletteColor(0x2C2C2A)
            let tone = accent.finamiMixed(with: .black, 0.45)
            // The darker amber of the status colours: the orange ring of «Сяйво» is too faint on paper.
            return .init(fill: paper, ink: ink, stripe: nil, accent: finamiContrast(tone, paper) >= 4.5 ? tone : ink,
                         ring: finamiPaletteColor(0xB45309), track: Color.black.opacity(0.12), border: Color.black.opacity(0.14))
        case .classic, .pattern, .row: return .init(fill: accent, ink: onAccent, stripe: nil)
        case .bank:
            if let bank = finamiBankCardColor(account) { return .init(fill: bank, ink: .white, stripe: nil) }
            return .init(fill: accent, ink: onAccent, stripe: nil)
        case .minimal: return .init(fill: Color(uiColor: .secondarySystemGroupedBackground), ink: .primary, stripe: finamiBankCardColor(account) ?? accent)
        case .metal: return .init(fill: Color(red: 0.80, green: 0.80, blue: 0.78), ink: Color(red: 0.11, green: 0.11, blue: 0.12), stripe: nil)
        }
    }
}

/// Dark enough for white text. Nil when the bank has no colour of its own.
func finamiBankCardColor(_ account: Account) -> Color? {
    let name = ((account.bankName ?? "") + " " + account.name).lowercased()
    if name.contains("mono") || name.contains("моно") { return Color(red: 0.11, green: 0.11, blue: 0.12) }
    if name.contains("приват") || name.contains("privat") { return Color(red: 0.10, green: 0.40, blue: 0.20) }
    if name.contains("пумб") || name.contains("pumb") { return Color(red: 0.60, green: 0.09, blue: 0.20) }
    if name.contains("а-банк") || name.contains("а банк") || name.contains("abank") { return Color(red: 0.05, green: 0.38, blue: 0.30) }
    if name.contains("ощад") || name.contains("oschad") { return Color(red: 0.05, green: 0.36, blue: 0.24) }
    if name.contains("райф") || name.contains("raif") { return Color(red: 0.25, green: 0.24, blue: 0.10) }
    if account.id == cash || account.accountType == "cash" { return Color(red: 0.13, green: 0.36, blue: 0.22) }
    return nil
}

/// A whole card in the chosen face. Amounts follow the same figure and masking as the row.
struct FinamiAccountFaceCard: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let account: Account
    let figure: FinamiAccountFigure?
    let subtitle: String
    let face: FinamiCardFace
    /// The block or list hides amounts; credit numbers and the ring follow it as well.
    var masked = false
    private var icon: String { account.accountType == "cash" || account.id == cash ? "banknote" : account.isCredit ? "creditcard" : "wave.3.right" }
    var body: some View {
        if face.isGrid { FinamiGridCardFace(account: account, figure: figure, face: face, masked: masked) }
        else { legacyFace }
    }
    /// The faces approved before the redesign; the corner now follows the chosen style.
    private var legacyFace: some View {
        let paint = FinamiCardPaint.make(face, account: account, preferences: s.db.preferences ?? .init(), scheme: scheme)
        let corner = finamiCardCorner(s.db.preferences)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(account.name).font(.subheadline.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                Spacer(minLength: 4)
                Image(systemName: icon).font(.subheadline).accessibilityHidden(true)
            }
            Spacer(minLength: 12)
            if let figure {
                Text(figure.title).font(.caption).opacity(0.8)
                Text(figure.hidden ? "••••" : finamiShortMoney(figure.amount, account.code))
                    .font(.title2.weight(.semibold)).monospacedDigit()
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                if !subtitle.isEmpty { Text(subtitle).font(.caption).opacity(0.8) }
                Spacer(minLength: 4)
                Text(account.code).font(.caption.weight(.semibold)).opacity(0.8)
            }
        }
        .padding(.vertical, 14).padding(.leading, paint.stripe == nil ? 16 : 20).padding(.trailing, 16)
        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? nil : 150, alignment: .leading)
        .foregroundStyle(paint.ink)
        .background { background(paint) }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay { if face == .minimal { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1) } }
        .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("qa.account.face." + account.id)
    }
    @ViewBuilder private func background(_ paint: FinamiCardPaint) -> some View {
        ZStack(alignment: .leading) {
            paint.fill
            switch face {
            case .pattern:
                GeometryReader { box in
                    Circle().fill(Color.white.opacity(0.14)).frame(width: box.size.height * 1.1, height: box.size.height * 1.1).offset(x: box.size.width * 0.62, y: -box.size.height * 0.35)
                    Circle().fill(Color.white.opacity(0.10)).frame(width: box.size.height * 0.7, height: box.size.height * 0.7).offset(x: box.size.width * 0.80, y: box.size.height * 0.55)
                }.accessibilityHidden(true)
            case .metal:
                LinearGradient(colors: [Color.white.opacity(0.45), .clear, Color.white.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing).accessibilityHidden(true)
            default: EmptyView()
            }
            if let stripe = paint.stripe { stripe.frame(width: 5).accessibilityHidden(true) }
        }
    }
}

/// Picker rows with a small sample of each face; used in the general and the per-account settings.
struct FinamiCardFaceSample: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    let face: FinamiCardFace
    var account: Account?
    var body: some View {
        let sampleAccount = account ?? Account(name: "Рахунок")
        let paint = FinamiCardPaint.make(face, account: sampleAccount, preferences: s.db.preferences ?? .init(), scheme: scheme)
        HStack(spacing: 12) {
            ZStack(alignment: .leading) {
                FinamiCardBackground(paint: paint)
                if let stripe = paint.stripe { stripe.frame(width: 3) }
                if face == .pattern { Circle().fill(Color.white.opacity(0.18)).frame(width: 20, height: 20).offset(x: 26, y: -8) }
            }
            .frame(width: 44, height: 28).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: face == .minimal || face == .row || face.resolved(scheme) == .paper ? 1 : 0) }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(face.title)
                Text(face.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
