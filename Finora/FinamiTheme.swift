import SwiftUI

// The chosen design on every page and in every sheet: the background, list rows and cards, the accent and the light or
// dark mode. The look also chooses page and section geometry.

struct FinamiTheme {
    let design: FinamiDesign
    let preferences: AppearancePreferences
    static func of(_ preferences: AppearancePreferences) -> FinamiTheme {
        FinamiTheme(design: .shown(preferences.design), preferences: preferences)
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
    @ViewBuilder func body(content: Content) -> some View {
        if theme != nil {
            // A gradient of its own. The bar stays clear until something scrolls under it.
            content.scrollContentBackground(.hidden)
                .background { FinamiLookBackdrop().ignoresSafeArea() }
                .navigationBarTitleDisplayMode(.inline)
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
            let palette = FinamiHomePalette.of(theme.design, scheme), profile = FinamiDesignPolicy.interfaceProfile(theme.design.rawValue)
            Group { content }
                .listRowBackground(palette.surface)
                .listRowSeparatorTint(palette.line)
                .listRowInsets(EdgeInsets(top: profile.rowSpacing, leading: profile.panelPadding, bottom: profile.rowSpacing, trailing: profile.panelPadding))
        } else {
            content
        }
    }
}
/// A card on a page: the surface of the design, or the system one without a theme.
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
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        List { FinamiRows(content: content) }.listStyle(.insetGrouped).finamiPageBackground()
    }
}


/// Screen introduction, using the same palette and geometry as the active dashboard.
/// The value is supplied by the screen after applying its own privacy policy.
struct FinamiScreenIntro: View {
    @Environment(\.finamiTheme) private var theme
    @Environment(\.colorScheme) private var scheme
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
    @ViewBuilder var body: some View {
        if let theme {
            let d = theme.design, p = FinamiHomePalette.of(theme.design, scheme)
            text(d, p).padding(FinamiDesignPolicy.interfaceProfile(d.rawValue).panelPadding).frame(maxWidth: .infinity, alignment: .leading)
                .background(p.surface, in: RoundedRectangle(cornerRadius: d.corner))
                .overlay { RoundedRectangle(cornerRadius: d.corner).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
                .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8))
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                .accessibilityIdentifier("qa.b139.intro." + icon)
        }
    }
}
