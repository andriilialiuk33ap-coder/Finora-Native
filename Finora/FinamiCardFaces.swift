import SwiftUI

/// Account card faces approved in December 2026. Stored as strings, so older data and later faces still decode.
/// `row` is the compact row every Studio design already used, so nothing changes until a face is chosen.
enum FinamiCardFace: String, CaseIterable, Identifiable {
    case row, classic, bank, minimal, pattern, metal
    var id: String { rawValue }
    var title: String {
        switch self {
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
        case .row: return "Міні-картка в рядку списку"
        case .classic: return "Картка кольору акценту стилю"
        case .bank: return "Колір банку: моно, Приват, ПУМБ"
        case .minimal: return "Світла картка з кольоровою смужкою"
        case .pattern: return "Колір акценту з колами"
        case .metal: return "Сріблясто-сіра, для валютних і преміум"
        }
    }
    /// The one place that decides how an account looks: its own choice, then the general one, then the compact row.
    static func resolve(_ account: Account, preferences: AppearancePreferences?) -> FinamiCardFace {
        if let own = account.cardOptions?.face, let face = FinamiCardFace(rawValue: own) { return face }
        return FinamiCardFace(rawValue: preferences?.accountCardFace ?? "") ?? .row
    }
}

/// Fill and text colours of a face. Text on every fill keeps at least 4.5:1.
struct FinamiCardPaint {
    let fill: Color
    let ink: Color
    let stripe: Color?
    static func make(_ face: FinamiCardFace, account: Account, preferences: AppearancePreferences, scheme: ColorScheme) -> FinamiCardPaint {
        let accent = finamiResolvedAccent(preferences)
        let onAccent = finamiOnAccent(preferences, scheme: scheme)
        switch face {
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
    private var icon: String { account.accountType == "cash" || account.id == cash ? "banknote" : account.isCredit ? "creditcard" : "wave.3.right" }
    var body: some View {
        let paint = FinamiCardPaint.make(face, account: account, preferences: s.db.preferences ?? .init(), scheme: scheme)
        VStack(alignment: .leading, spacing: 0) {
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
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { if face == .minimal { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1) } }
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(paint.fill)
                if let stripe = paint.stripe { stripe.frame(width: 3) }
                if face == .pattern { Circle().fill(Color.white.opacity(0.18)).frame(width: 20, height: 20).offset(x: 26, y: -8) }
            }
            .frame(width: 44, height: 28).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: face == .minimal || face == .row ? 1 : 0) }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(face.title)
                Text(face.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
