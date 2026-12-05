import SwiftUI

// The chosen design on every page and in every sheet: the background, list rows and cards, the accent and the light or
// dark mode. Layouts do not change. Original and the older designs keep the look of the system.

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
        if let theme, theme.design.isStudio, let palette = FinamiHomePalette.of(theme.design, scheme) {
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
    func finamiPage() -> some View { modifier(FinamiPageModifier()) }
}

/// Rows in the colour of the design's cards. A modifier of Group reaches every section and row inside it.
private struct FinamiRows<Content: View>: View {
    @Environment(\.finamiTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    let content: Content
    var body: some View {
        if let theme {
            Group { content }.listRowBackground(finamiDesignSurface(theme.design, scheme: scheme))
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
        Form { FinamiRows(content: content) }.finamiPage()
    }
}
/// List in the colours of the design.
struct FinamiList<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        List { FinamiRows(content: content) }.finamiPage()
    }
}
