import Foundation

/// WCAG contrast of two colours, and a darker shade of a colour for text in the light theme.
enum FinamiContrast {
    static func luminance(_ red: Double, _ green: Double, _ blue: Double) -> Double {
        func linear(_ value: Double) -> Double { value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
    static func ratio(_ first: Double, _ second: Double) -> Double { (max(first, second) + 0.05) / (min(first, second) + 0.05) }
    /// The same hue, darkened only as much as text on a light page (F2F2F7) needs.
    static func readable(_ red: Double, _ green: Double, _ blue: Double) -> (red: Double, green: Double, blue: Double) {
        let page = luminance(242.0 / 255, 242.0 / 255, 247.0 / 255)
        var scale = 1.0
        while scale > 0, ratio(page, luminance(red * scale, green * scale, blue * scale)) < 4.55 { scale -= 0.01 }
        return (red * max(0, scale), green * max(0, scale), blue * max(0, scale))
    }
}
/// Text of a warning and of an income or a good result in the light theme. The dark theme keeps the system colours.
let finamiWarningHex: UInt32 = 0x9C4F0A
let finamiPositiveHex: UInt32 = 0x0B6E48
