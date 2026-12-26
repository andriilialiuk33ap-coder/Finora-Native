import SwiftUI

// 2026-12-23: every earlier design was removed from the choice; 2026-12-26: their drawings too. Old names remain readable.
extension FinamiDesign {
    /// The look of a stored name. A name that is no longer a look, or none, is «Акцент».
    static func shown(_ name: String?) -> FinamiDesign { FinamiDesign(rawValue: FinamiDesignPolicy.currentDesign(name)) ?? .finamiAccent }
}

@MainActor extension Store {
    /// After a successful start: a stored name that is no longer a look becomes «Акцент».
    @discardableResult func adoptNewDesignIfRetired() -> Bool {
        let old = db.preferences?.design
        let target = FinamiDesignPolicy.currentDesign(old)
        guard old != target else { return false }
        return changeAppearance { $0.adoptLook(target) }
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
