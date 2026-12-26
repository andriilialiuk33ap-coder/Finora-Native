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
    let preset = FinamiDesign.shown(p.design)
    if let custom = finamiDesignAccent(p.designAccent) { return custom }
    if (p.design == nil && p.theme == "Crimson") || p.theme == "Preset" { return preset.tint }
    return IzanamiTheme.all.first(where: { $0.name == p.theme })?.color ?? preset.tint
}

func finamiDesignSurface(_ design: FinamiDesign, scheme: ColorScheme) -> Color { FinamiHomePalette.of(design, scheme).surface }
struct FinamiScreenBackground: View {
    @Environment(\.colorScheme) private var scheme
    var preferences: AppearancePreferences?
    var body: some View {
        FinamiHomePalette.of(.shown(preferences?.design), scheme).background
    }
}
func finamiScreenBackground(_ preferences: AppearancePreferences?) -> some View { FinamiScreenBackground(preferences:preferences) }

struct FinamiOriginalListSurface: ViewModifier {
    @EnvironmentObject private var s: Store
    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden).background(finamiScreenBackground(s.db.preferences))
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
