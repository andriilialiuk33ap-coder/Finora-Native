import SwiftUI

// B132: old identifiers remain readable; only eight Studio designs are selectable.
extension FinamiDesign {
    /// Only the eight B131/B132 layouts are available to users.
    var replacement: FinamiDesign? {
        if isStudio { return nil }
        return FinamiDesign(rawValue: FinamiDesignPolicy.currentDesign(rawValue)) ?? .ivoryLedger
    }
}

@MainActor extension Store {
    /// After a successful start. A QA launch that names a design keeps it, so the older screens can still be tested.
    @discardableResult func adoptNewDesignIfRetired() -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--finami-qa") && !arguments.contains("--finami-qa-adopt") {
            // Legacy fixtures remain runnable; never expose them in the release gallery.
            return false
        }
        #endif
        let old = db.preferences?.design
        let target = FinamiDesignPolicy.currentDesign(old)
        guard old != target else { return false }
        return changeAppearance { p in
            p.selectStudioLayout(target, keepSimple: true)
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
        text = (abs(value) / 1000).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "uk_UA"))) + " тис."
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
