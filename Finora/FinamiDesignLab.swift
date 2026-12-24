import SwiftUI
import UIKit

func finamiPaletteColor(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
}

func finamiAdaptivePaletteColor(light: UInt32, dark: UInt32) -> Color {
    Color(uiColor: UIColor { traits in
        let hex = traits.userInterfaceStyle == .dark ? dark : light
        return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    })
}

extension Color {
    static let finamiWarning = finamiTextColor(finamiWarningHex, dark: .systemOrange)
    static let finamiPositive = finamiTextColor(finamiPositiveHex, dark: .systemGreen)
}
private func finamiTextColor(_ light: UInt32, dark: UIColor) -> Color {
    Color(uiColor: UIColor { traits in
        guard traits.userInterfaceStyle != .dark else { return dark.resolvedColor(with: traits) }
        return UIColor(red: CGFloat((light >> 16) & 255) / 255, green: CGFloat((light >> 8) & 255) / 255, blue: CGFloat(light & 255) / 255, alpha: 1)
    })
}
/// The chosen accent for links and text buttons: a darker shade in the light theme, where gold or silver is hard to read.
/// Cards and icons take the accent itself.
func finamiAccentText(_ p: AppearancePreferences) -> Color {
    guard finamiDesignAccent(p.designAccent) != nil else { return finamiResolvedAccent(p) }
    let accent = UIColor(finamiResolvedAccent(p))
    return Color(uiColor: UIColor { traits in
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        guard traits.userInterfaceStyle != .dark, accent.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return accent }
        let shade = FinamiContrast.readable(Double(red), Double(green), Double(blue))
        return UIColor(red: shade.red, green: shade.green, blue: shade.blue, alpha: 1)
    })
}

func finamiOriginalBackground(_ design: FinamiDesign, scheme: ColorScheme) -> Color {
    switch design {
    case .neoClassic: return finamiPaletteColor(scheme == .dark ? 0x211B17 : 0xFAF6F1)
    case .graphitePro: return finamiPaletteColor(scheme == .dark ? 0x0B0B0D : 0xF4F2EE)
    case .softGlass: return finamiPaletteColor(scheme == .dark ? 0x24151F : 0xFFF2F3)
    case .sapphireBlue: return finamiPaletteColor(scheme == .dark ? 0x081529 : 0xEAF2FF)
    case .obsidianBlack: return finamiPaletteColor(scheme == .dark ? 0x000000 : 0xF2F3F5)
    default: return Color(uiColor: .systemGroupedBackground)
    }
}

// Stable stored keys: palette changes do not require a database migration.
private struct FinamiAccentOption: Identifiable {
    let key: String
    let title: String
    let detail: String
    let color: Color
    var id: String { key }
    static let all: [Self] = [
        .init(key: "gold", title: "Золотий", detail: "Теплий металевий", color: Color(red: 0.86, green: 0.71, blue: 0.40)),
        .init(key: "blue", title: "Синій", detail: "Кобальтовий", color: Color(red: 0.23, green: 0.46, blue: 0.95)),
        .init(key: "emerald", title: "Смарагдовий", detail: "Насичений зелений", color: Color(red: 0.10, green: 0.73, blue: 0.56)),
        .init(key: "rose", title: "Рожевий", detail: "Ягідний", color: Color(red: 0.95, green: 0.33, blue: 0.55)),
        .init(key: "violet", title: "Фіолетовий", detail: "Аметистовий", color: Color(red: 0.57, green: 0.39, blue: 0.94)),
        .init(key: "silver", title: "Срібний", detail: "Холодний нейтральний", color: Color(red: 0.64, green: 0.67, blue: 0.74)),
        .init(key: "red", title: "Червоний", detail: "Рубіновий", color: Color(red: 0.90, green: 0.24, blue: 0.24)),
        .init(key: "cyan", title: "Бірюзовий", detail: "Морська хвиля", color: Color(red: 0.12, green: 0.74, blue: 0.76))
    ]
    static let byKey = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })
}
func finamiDesignAccent(_ key: String?) -> Color? {
    guard let key else { return nil }
    return FinamiAccentOption.byKey[key]?.color
}

// Shared by the root tint and the appearance sheet. Legacy overrides remain readable.
func finamiResolvedAccent(_ p: AppearancePreferences) -> Color {
    let preset = FinamiDesign(rawValue: p.design ?? "Dark Classic") ?? .darkClassic
    if let custom = finamiDesignAccent(p.designAccent) { return custom }
    if (p.design == nil && p.theme == "Crimson") || p.theme == "Preset" { return preset.tint }
    return IzanamiTheme.all.first(where: { $0.name == p.theme })?.color ?? preset.tint
}

func finamiDesignSurface(_ design: FinamiDesign, scheme: ColorScheme) -> Color {
    if let palette = FinamiHomePalette.of(design, scheme) { return palette.surface }
    if design.isOriginalNext {
        switch design {
        case .neoClassic: return finamiPaletteColor(scheme == .dark ? 0x342B25 : 0xFFFDF9)
        case .graphitePro: return finamiPaletteColor(scheme == .dark ? 0x1A1C20 : 0xFFFFFF)
        case .softGlass: return finamiPaletteColor(scheme == .dark ? 0x38232F : 0xFFF9F8)
        case .sapphireBlue: return finamiPaletteColor(scheme == .dark ? 0x142B49 : 0xF8FBFF)
        case .obsidianBlack: return finamiPaletteColor(scheme == .dark ? 0x151518 : 0xFFFFFF)
        default: break
        }
    }
    guard scheme == .dark else {
        switch design {
        case .dailyLimit: return finamiPaletteColor(0xF6FAF7)
        case .walletStack: return .white
        case .finamiCrimson: return .white
        case .auroraGlass: return Color(red:0.92,green:0.94,blue:0.99)
        case .bentoFocus: return Color(red:0.92,green:0.97,blue:0.94)
        case .warmSand: return Color(red:0.99,green:0.96,blue:0.91)
        case .nordicWhite: return .white
        default: return Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
    switch design {
    case .dailyLimit: return finamiPaletteColor(0x1A261F)
    case .walletStack: return finamiPaletteColor(0x302C39)
    case .bentoFocus: return Color(red:0.07,green:0.15,blue:0.14)
    case .auroraGlass: return Color(red:0.13,green:0.17,blue:0.28)
    case .finamiCrimson: return Color(red:0.17,green:0.12,blue:0.15)
    case .midnightBlue: return Color(red:0.09,green:0.15,blue:0.25)
    case .amethyst: return Color(red:0.16,green:0.12,blue:0.21)
    case .carbonRed: return Color(red:0.125,green:0.12,blue:0.13)
    case .blackTitanium,.compactPro,.darkClassic,.obsidian,.graphite: return Color(red:0.105,green:0.105,blue:0.115)
    case .liquidGlass: return Color(red:0.14,green:0.20,blue:0.29)
    case .digitalBank: return Color(red:0.12,green:0.15,blue:0.21)
    case .emeraldAnalytics: return Color(red:0.10,green:0.19,blue:0.15)
    default: return Color(uiColor:.secondarySystemGroupedBackground)
    }
}
struct FinamiScreenBackground: View {
    @Environment(\.colorScheme) private var scheme
    var preferences: AppearancePreferences?
    var body: some View {
        let theme = FinamiDesign(rawValue:preferences?.design ?? "Dark Classic") ?? .darkClassic
        if let palette = FinamiHomePalette.of(theme, scheme) {
            palette.background
        } else if theme.isOriginalNext {
            finamiOriginalBackground(theme, scheme: scheme)
        } else if theme == .dailyLimit {
            FinamiSignaturePalette.dailyLimit(scheme).background
        } else if theme == .walletStack {
            FinamiSignaturePalette.wallet(scheme).background
        } else if scheme == .dark {
            switch theme {
            case .bentoFocus: Color(red:0.035,green:0.08,blue:0.075)
            case .auroraGlass: Color(red:0.06,green:0.09,blue:0.17)
            case .finamiCrimson: Color(red:0.09,green:0.06,blue:0.08)
            case .midnightBlue: Color(red:0.035,green:0.055,blue:0.105)
            case .amethyst: Color(red:0.065,green:0.04,blue:0.10)
            case .carbonRed,.blackTitanium,.compactPro: Color.black
            case .liquidGlass,.digitalBank: Color(red:0.055,green:0.08,blue:0.12)
            case .emeraldAnalytics: Color(red:0.04,green:0.09,blue:0.07)
            default: Color(uiColor:.systemGroupedBackground)
            }
        } else {
            switch theme {
            case .auroraGlass: LinearGradient(colors:[Color(red:0.76,green:0.93,blue:0.98),Color(red:0.88,green:0.83,blue:0.98)],startPoint:.topLeading,endPoint:.bottomTrailing)
            case .finamiCrimson: Color(red:0.98,green:0.95,blue:0.96)
            case .bentoFocus: Color(red:0.91,green:0.95,blue:0.93)
            case .warmSand: Color(red:0.92,green:0.89,blue:0.84)
            case .nordicWhite: Color(red:0.94,green:0.95,blue:0.97)
            default: Color(uiColor:.systemGroupedBackground)
            }
        }
    }
}
func finamiScreenBackground(_ preferences: AppearancePreferences?) -> some View { FinamiScreenBackground(preferences:preferences) }

struct FinamiOriginalListSurface: ViewModifier {
    @EnvironmentObject private var s: Store
    @ViewBuilder func body(content: Content) -> some View {
        if let design = FinamiDesign(rawValue: s.db.preferences?.design ?? ""), design.isOriginalNext || design.hasOwnHome {
            content.scrollContentBackground(.hidden).background(finamiScreenBackground(s.db.preferences))
        } else { content }
    }
}

// Reusable picker; all writes are appearance-only.
struct FinamiComponentStylePicker: View {
    @EnvironmentObject private var s: Store
    var component: String
    var title: String
    var accountID: String? = nil
    private var p: AppearancePreferences { s.db.preferences ?? .init() }
    var body: some View {
        Picker(title, selection: Binding(get: {
            if let id = accountID { return FinamiDesignPolicy.validatedStyle(p.individualCardStyles?[id], component: component) ?? "" }
            return p.designStyle(for: component) ?? (FinamiDesignPolicy.componentOptions[component]?.first ?? "")
        }, set: { value in
            s.changeAppearance { prefs in
                if let id = accountID { prefs.setDesignAccountStyle(value.isEmpty ? nil : value, for: id) }
                else {
                    if component == "accounts" { prefs.selectGlobalAccountVariant(value) }
                    else { prefs.setDesignStyle(value.isEmpty ? nil : value, for: component) }
                }
            }
        })) {
            if accountID != nil { Text("Загальний стиль").tag("") }
            ForEach(FinamiDesignPolicy.componentOptions[component] ?? [], id: \.self) { key in
                Text(FinamiDesignPolicy.styleTitle(key)).tag(key)
            }
        }.accessibilityIdentifier("qa.design.style." + component + (accountID.map { "." + $0 } ?? ""))
    }
}
