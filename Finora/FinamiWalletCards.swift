import SwiftUI
import UIKit

// Colour arithmetic and the background of an account card. Nothing here writes to the database.

// MARK: Colour helpers

extension Color {
    /// Mixes two colours in sRGB. `amount` 0 keeps this colour, 1 gives `other`. A colour UIKit cannot read stays as it is.
    func finamiMixed(with other: Color, _ amount: CGFloat) -> Color {
        let t = min(max(amount, 0), 1)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return self }
        return Color(red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t), blue: Double(b1 + (b2 - b1) * t), opacity: Double(a1 + (a2 - a1) * t))
    }
    /// WCAG relative luminance, nil when UIKit cannot read the colour.
    var finamiLuminance: CGFloat? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        func channel(_ c: CGFloat) -> CGFloat {
            let v = min(max(c, 0), 1)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}

/// WCAG contrast ratio from 1 to 21. An unreadable colour counts as 1, so callers fall back to the safe ink.
func finamiContrast(_ a: Color, _ b: Color) -> CGFloat {
    guard let la = a.finamiLuminance, let lb = b.finamiLuminance else { return 1 }
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}


// MARK: Views

/// Fill of a card face: a gradient when the face has one, otherwise the flat fill.
struct FinamiCardBackground: View {
    let paint: FinamiCardPaint
    var body: some View {
        if let colors = paint.gradient {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing).accessibilityHidden(true)
        } else {
            paint.fill.accessibilityHidden(true)
        }
    }
}

