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
    static let day = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: .finamiUkrainian, timeZone: .finami)
    /// «8 груд. 2026 р., 14:05»
    static let dayTime = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: .finamiUkrainian, timeZone: .finami)
    /// «8 груд. 2026 р., 14:05:31»
    static let dayTimeSeconds = Date.FormatStyle(date: .abbreviated, time: .standard, locale: .finamiUkrainian, timeZone: .finami)
    /// «14:05»
    static let time = Date.FormatStyle(date: .omitted, time: .shortened, locale: .finamiUkrainian, timeZone: .finami)
}

extension TimeZone {
    /// The time of the banks. Older systems know it only by its earlier name.
    static let finami = TimeZone(identifier: "Europe/Kyiv") ?? TimeZone(identifier: "Europe/Kiev") ?? .current
}
extension FormatStyle where Self == Date.FormatStyle {
    /// `.dateTime` of the system takes the time zone of the phone. This one shows the same day as the calendar of Finami.
    static var finamiDate: Date.FormatStyle { Date.FormatStyle(timeZone: .finami) }
}
/// Statements have days without a time. In the time of a phone abroad they became the day before, sometimes another month.
enum FinamiKyivTime {
    /// Calendar.current and DateFormatter of this app follow it. Called before anything reads a date.
    static func start() { NSTimeZone.default = .finami }
}
/// A reminder at 9:30 means 9:30 in Kyiv, the hour that the screen shows.
func finamiNotificationTime(_ parts: DateComponents) -> DateComponents {
    var parts = parts; parts.timeZone = .finami; return parts
}
