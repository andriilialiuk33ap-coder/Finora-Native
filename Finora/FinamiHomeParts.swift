import SwiftUI

// MARK: - Colours

/// Flat colours. Every text colour has a contrast of at least 4.5:1 on its background in both modes.
struct FinamiHomePalette {
    struct Fill {
        let color: Color
        let ink: Color
    }
    let background: Color
    let surface: Color
    let ink: Color
    let muted: Color
    let line: Color
    let track: Color
    let fills: [Fill]

    // background, surface, ink, muted, line, track. Then pairs of a fill and its text.
    private init(_ base: [UInt32], _ pairs: [(UInt32, UInt32)]) {
        background = finamiPaletteColor(base[0])
        surface = finamiPaletteColor(base[1])
        ink = finamiPaletteColor(base[2])
        muted = finamiPaletteColor(base[3])
        line = finamiPaletteColor(base[4])
        track = finamiPaletteColor(base[5])
        fills = pairs.map { Fill(color: finamiPaletteColor($0.0), ink: finamiPaletteColor($0.1)) }
    }
    func fill(_ index: Int) -> Fill { fills[index % fills.count] }

    static func of(_ design: FinamiDesign, _ scheme: ColorScheme) -> Self {
        let tokens = FinamiStudioTokens.shown(design.rawValue, dark: scheme == .dark)
        return Self([tokens.background, tokens.surface, tokens.ink, tokens.muted, tokens.line, tokens.track],
                    [(tokens.accent, tokens.onAccent), (tokens.soft, tokens.onSoft)])
    }
}

// MARK: - Data

@MainActor extension Store {
    var homeAccounts: [Account] { finamiOrderedAccounts(db.accounts).filter { $0.hiddenInOverview != true } }
}

