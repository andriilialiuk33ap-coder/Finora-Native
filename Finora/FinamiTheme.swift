import SwiftUI

// The chosen design on every page and in every sheet: the background, list rows and cards, the accent and the light or
// dark mode. Active designs also choose page and section geometry. Legacy identifiers remain readable.

struct FinamiTheme {
    let design: FinamiDesign
    let preferences: AppearancePreferences
    /// nil: the look of the system.
    static func of(_ preferences: AppearancePreferences) -> FinamiTheme? {
        let design = FinamiDesign(rawValue: preferences.design ?? "Dark Classic") ?? .darkClassic
        return design.usesConceptLayout ? FinamiTheme(design: design, preferences: preferences) : nil
    }
}
private struct FinamiThemeKey: EnvironmentKey { static let defaultValue: FinamiTheme? = nil }
extension EnvironmentValues {
    /// Set once for the whole app. The environment also reaches sheets, so they look the same.
    var finamiTheme: FinamiTheme? {
        get { self[FinamiThemeKey.self] }
        set { self[FinamiThemeKey.self] = newValue }
    }
}

/// The background of the design behind a page, also behind its lists, forms and text fields.
private struct FinamiPageModifier: ViewModifier {
    @Environment(\.finamiTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder func body(content: Content) -> some View {
        if let theme, theme.design.isLook {
            // The new look: a gradient of its own. The bar stays clear until something scrolls under it.
            content.scrollContentBackground(.hidden)
                .background { FinamiLookBackdrop().ignoresSafeArea() }
                .navigationBarTitleDisplayMode(.inline)
        } else if let theme, theme.design.isStudio, let palette = FinamiHomePalette.of(theme.design, scheme) {
            content.scrollContentBackground(.hidden)
                .background(palette.background.ignoresSafeArea())
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(palette.background, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
        } else if let theme {
            content
                .scrollContentBackground(.hidden)
                .background { FinamiScreenBackground(preferences: theme.preferences).ignoresSafeArea() }
        } else {
            content
        }
    }
}
extension View {
    /// The background of a page alone, for the list or form inside it.
    fileprivate func finamiPageBackground() -> some View { modifier(FinamiPageModifier()) }
    /// A whole screen, once and right before its title: the background and «Готово» above a number pad.
    func finamiPage() -> some View { finamiPageBackground().finamiNumberPadDone() }
}

/// Rows in the colour of the design's cards. A modifier of Group reaches every section and row inside it.
private struct FinamiRows<Content: View>: View {
    @Environment(\.finamiTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    let content: Content
    var body: some View {
        if let theme {
            if theme.design.isStudio, let palette = FinamiHomePalette.of(theme.design, scheme) {
                let profile = FinamiDesignPolicy.interfaceProfile(theme.design.rawValue)
                Group { content }
                    .listRowBackground(palette.surface)
                    .listRowSeparatorTint(palette.line)
                    .listRowInsets(EdgeInsets(top: profile.rowSpacing, leading: profile.panelPadding, bottom: profile.rowSpacing, trailing: profile.panelPadding))
            } else {
                Group { content }.listRowBackground(finamiDesignSurface(theme.design, scheme: scheme))
            }
        } else {
            content
        }
    }
}
/// A card on a page: the surface of the design, or the system one of Original.
struct FinamiSurfaceShape: View {
    @Environment(\.finamiTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        if let theme { shape.fill(finamiDesignSurface(theme.design, scheme: scheme)) }
        else { shape.fill(Color(uiColor: .secondarySystemGroupedBackground)) }
    }
}
/// Form in the colours of the design.
struct FinamiForm<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        Form { FinamiRows(content: content) }.finamiPageBackground()
    }
}
/// List in the colours of the design.
struct FinamiList<Content: View>: View {
    @Environment(\.finamiTheme) private var theme
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        if let theme, theme.design.isStudio, theme.design == .inkBalance || theme.design == .studioAtlas {
            List { FinamiRows(content: content) }.listStyle(.plain).finamiPageBackground()
        } else if let theme, theme.design.isStudio {
            List { FinamiRows(content: content) }.listStyle(.insetGrouped).finamiPageBackground()
        } else {
            List { FinamiRows(content: content) }.finamiPageBackground()
        }
    }
}


/// Screen introduction, using the same palette and geometry as the active dashboard.
/// The value is supplied by the screen after applying its own privacy policy.
struct FinamiScreenIntro: View {
    @Environment(\.finamiTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let detail: String
    let icon: String
    var value: String? = nil

    private func text(_ design: FinamiDesign, _ palette: FinamiHomePalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(.title2, design: design.font).weight(.semibold)).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader)
            if let value {
                Text(value).font(.system(.title, design: design.font).weight(.semibold)).monospacedDigit().foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(detail).font(.subheadline).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func symbol(_ p: FinamiHomePalette, size: CGFloat, rounded: CGFloat) -> some View {
        Image(systemName: icon).font(.system(size: size, weight: .medium)).foregroundStyle(p.fill(0).ink)
            .frame(width: 48, height: 48).background(p.fill(0).color, in: RoundedRectangle(cornerRadius: rounded)).accessibilityHidden(true)
    }
    @ViewBuilder private func composition(_ d: FinamiDesign, _ p: FinamiHomePalette) -> some View {
        switch d {
        case .ivoryLedger:
            VStack(alignment: .leading, spacing: 12) {
                Capsule().fill(p.fill(0).color).frame(width: 38, height: 3).accessibilityHidden(true)
                text(d, p)
            }
        case .nordicSlate:
            HStack(alignment: .top, spacing: 12) { symbol(p, size: 22, rounded: 8); text(d, p) }
        case .metroGlass:
            VStack(alignment: .leading, spacing: 12) { symbol(p, size: 24, rounded: 22); text(d, p) }
        case .inkBalance:
            VStack(alignment: .leading, spacing: 12) { text(d, p); Rectangle().fill(p.line).frame(height: 1).accessibilityHidden(true) }
        case .studioOrbit:
            VStack(alignment: .leading, spacing: 12) { text(d, p); HStack { symbol(p, size: 24, rounded: 24); Spacer(minLength: 0); Capsule().fill(p.fill(0).color.opacity(0.65)).frame(width: 42, height: 4).accessibilityHidden(true) } }
        case .studioPulse:
            VStack(alignment: .leading, spacing: 12) { symbol(p, size: 22, rounded: 24); text(d, p) }
        case .studioAtlas:
            HStack(alignment: .top, spacing: 12) { symbol(p, size: 22, rounded: 12); text(d, p) }
        case .studioPrism:
            VStack(alignment: .leading, spacing: 10) { text(d, p); HStack(spacing: 4) { Rectangle().fill(p.fill(0).color).frame(height: 3); Rectangle().fill(p.line).frame(height: 3) }.accessibilityHidden(true) }
        default: text(d, p)
        }
    }
    @ViewBuilder var body: some View {
        if let theme, theme.design.isStudio, let p = FinamiHomePalette.of(theme.design, scheme) {
            let d = theme.design
            let profile = FinamiDesignPolicy.interfaceProfile(d.rawValue)
            Group {
                if typeSize.isAccessibilitySize { text(d, p) }
                else { composition(d, p) }
            }.padding(profile.panelPadding).frame(maxWidth: .infinity, alignment: .leading)
                .background(d == .inkBalance ? p.background : p.surface, in: RoundedRectangle(cornerRadius: d.corner))
                .overlay { RoundedRectangle(cornerRadius: d.corner).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
                .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8))
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                .accessibilityIdentifier("qa.b139.intro." + icon)
        }
    }
}
