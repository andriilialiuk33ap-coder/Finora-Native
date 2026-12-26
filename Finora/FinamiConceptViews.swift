import SwiftUI

private struct FinamiPanelFillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    // Panels side by side share the height of the taller one.
    var finamiPanelFill: Bool {
        get { self[FinamiPanelFillKey.self] }
        set { self[FinamiPanelFillKey.self] = newValue }
    }
}

// Presentation only. The existing Store remains the sole financial authority.
struct FinamiConceptPanel: ViewModifier {
    let design: FinamiDesign
    @EnvironmentObject private var s: Store
    @Environment(\.finamiPanelFill) private var fillsRow
    @Environment(\.colorScheme) private var scheme
    private var radius: CGFloat { s.db.preferences?.designRadius.map { CGFloat(FinamiDesignPolicy.radius($0)) } ?? design.corner }
    func body(content: Content) -> some View {
        let palette = FinamiHomePalette.of(design, scheme)
        return content.padding(FinamiDesignPolicy.interfaceProfile(design.rawValue).panelPadding)
            .frame(maxWidth: .infinity, maxHeight: fillsRow ? .infinity : nil, alignment: fillsRow ? .topLeading : .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(palette.line, lineWidth: 1).allowsHitTesting(false) }
    }
}

struct FinamiAdaptiveConceptPanel: ViewModifier {
    @EnvironmentObject private var s: Store
    let tint: Color
    let padding: CGFloat
    var template: String? = nil
    @ViewBuilder func body(content: Content) -> some View {
        if template == nil {
            content.modifier(FinamiConceptPanel(design: .shown(s.db.preferences?.design)))
        } else {
            content.padding(padding).frame(maxWidth:.infinity,alignment:.leading).modifier(FinamiCardStyle(tint:tint,template:template))
        }
    }
}

