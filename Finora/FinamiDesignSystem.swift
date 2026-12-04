import SwiftUI

// Build 126: the designs start over with the owner's references. «1. Structured Ledger»: Grid Precision, Ledger Compact,
// Titanium Mono and Studio Crisp. «2. Expressive Flow»: Crimson Pulse, Aurora Surface, Bento Analytics and Bank Classic.
// A design is only presentation: every amount still comes from the Store and follows the privacy policy.
// Original stays the default and stays unchanged. Every other older design becomes the nearest new one, once, and the
// person's accent, mode and font stay as they were.

extension FinamiDesign {
    /// The new design for an older one. nil: Original and the new designs stay as they are.
    var replacement: FinamiDesign? {
        if isStudio { return nil }
        if self == .darkClassic || isReference { return nil }
        if [.finamiCrimson, .carbonRed, .rose, .softGlass, .heatMap].contains(self) { return .crimsonPulse }
        if [.walletStack, .digitalBank, .sapphireBlue, .cleanLight].contains(self) { return .bankClassic }
        if [.bentoFocus, .emeraldAnalytics, .compactPro].contains(self) { return .bentoAnalytics }
        if isModuleHome { return scheme == .dark ? .auroraSurface : .bentoAnalytics }
        if [.dailyLimit, .testMain, .monthStack, .accountBars].contains(self) { return .ledgerCompact }
        if [.canvas, .warmSand, .neoClassic, .whiteStudio, .nordicWhite, .pure].contains(self) { return .studioCrisp }
        return scheme == .dark ? .titaniumMono : .gridPrecision
    }
}

@MainActor extension Store {
    /// After a successful start. A QA launch that names a design keeps it, so the older screens can still be tested.
    @discardableResult func adoptNewDesignIfRetired() -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--finami-qa") && !arguments.contains("--finami-qa-adopt") {
            // Keep a retired screen on a genuine relaunch without recreating its fixture.
            if arguments.contains("--finami-qa-concept") || arguments.contains("--finami-qa-keep-retired-design") { return false }
        }
        #endif
        guard let name = db.preferences?.design, let old = FinamiDesign(rawValue: name), let new = old.replacement else { return false }
        return changeAppearance { p in
            let previousAccent = p.designAccent
            let previousMode = p.mode
            let previousFont = p.font
            p.applyFinamiDesign(new.rawValue)
            if let previousAccent { p.selectFinamiAccent(previousAccent) }
            if ["preset", "system", "light", "dark"].contains(previousMode) { p.mode = previousMode }
            if ["preset", "default", "rounded", "serif", "monospaced"].contains(previousFont) { p.font = previousFont }
        }
    }
}

/// "36%" of a shown total.
func finamiShare(_ amount: Int64, of total: Int64) -> String {
    guard total > 0 else { return "—" }
    return "\(Int((Double(amount) / Double(total) * 100).rounded()))%"
}
/// "148.5k ₴" and "+34k": short amounts of the tiles. Only for amounts that are shown.
func finamiThousands(_ minor: Int64, signed: Bool = false) -> String {
    let value = Double(minor) / 100
    let sign = signed ? (value > 0 ? "+" : value < 0 ? "−" : "") : (value < 0 ? "−" : "")
    let text: String
    if abs(value) >= 1000 {
        text = (abs(value) / 1000).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_US"))) + "k"
    } else {
        text = abs(value).formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "uk_UA")))
    }
    return sign + text + " ₴"
}
/// "148 520,00 ₴": an exact amount with kopiykas.
func finamiExactMoney(_ minor: Int64, _ code: String = "UAH") -> String {
    (Decimal(minor) / 100).formatted(.currency(code: code).precision(.fractionLength(2)).locale(Locale(identifier: "uk_UA")))
}
/// The month in the nominative case, as on a calendar: «Грудень».
func finamiMonthName(_ date: Date) -> String {
    let names = ["Січень", "Лютий", "Березень", "Квітень", "Травень", "Червень", "Липень", "Серпень", "Вересень", "Жовтень", "Листопад", "Грудень"]
    let month = Calendar.current.component(.month, from: date)
    return names.indices.contains(month - 1) ? names[month - 1] : ""
}
