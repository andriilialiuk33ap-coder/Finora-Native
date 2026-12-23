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

/// "148 520,00 ₴": an exact amount with kopiykas.
func finamiExactMoney(_ minor: Int64, _ code: String = "UAH") -> String {
    finamiRealMinus((Decimal(minor) / 100).formatted(.currency(code: code).precision(.fractionLength(2)).locale(Locale(identifier: "uk_UA"))))
}
/// The system can answer «середу» for a day inside a date, so the names are written here.
func finamiWeekdayName(_ date: Date) -> String {
    let names = ["Неділя", "Понеділок", "Вівторок", "Середа", "Четвер", "П’ятниця", "Субота"]
    let day = Calendar.current.component(.weekday, from: date)
    return names.indices.contains(day - 1) ? names[day - 1] : ""
}
/// «Лютий 2027 р.»: only the first letter is a capital one.
func finamiSentenceCase(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
/// The system writes a hyphen before a negative sum, the app writes a minus.
func finamiRealMinus(_ text: String) -> String { text.replacingOccurrences(of: "-", with: "−") }
/// The month in the nominative case, as on a calendar: «Грудень».
func finamiMonthName(_ date: Date) -> String {
    let names = ["Січень", "Лютий", "Березень", "Квітень", "Травень", "Червень", "Липень", "Серпень", "Вересень", "Жовтень", "Листопад", "Грудень"]
    let month = Calendar.current.component(.month, from: date)
    return names.indices.contains(month - 1) ? names[month - 1] : ""
}
