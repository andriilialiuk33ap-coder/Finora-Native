import Foundation

extension Locale {
    /// The app's Ukrainian display locale, created once instead of for every formatted row.
    static let finamiUkrainian = Locale(identifier: "uk_UA")
}

/// Shared Ukrainian date styles for list rows and details.
/// A style is a plain value: calendar and time zone stay `.autoupdatingCurrent`,
/// so a time-zone change while the app runs is still respected.
enum FinamiDateText {
    /// «8 груд. 2026 р.»
    static let day = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: .finamiUkrainian)
    /// «8 груд. 2026 р., 14:05»
    static let dayTime = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: .finamiUkrainian)
    /// «8 груд. 2026 р., 14:05:31»
    static let dayTimeSeconds = Date.FormatStyle(date: .abbreviated, time: .standard, locale: .finamiUkrainian)
    /// «14:05»
    static let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: .finamiUkrainian)
}
