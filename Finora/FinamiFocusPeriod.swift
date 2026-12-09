import SwiftUI

// Redesign 2026-12 · C1 (approved: H1, O3, L2).
// One month and one account are shared by the tabs, so a choice made on one tab is the same on the others.
// - Month: Reports and category limits follow it. Operations use it only while «Обмежити період» is on (O3).
//   Home always shows the current month (H1).
// - Account: Home, Operations and Reports. It is the existing `reportsAccount` preference, so older files keep their choice.
// - Both are remembered between launches (L2). The month is stored as "yyyy-MM". An empty value means "the current month",
//   so a choice of the current month still follows the calendar after midnight on the last day.

/// The shared month. Pure helpers only: reading never writes, and every invalid value means the current month.
enum FinamiFocusMonth {
    static let key = "finami.focus.month"

    /// The value to store for `date`. The current month is stored as "", so it keeps following today.
    static func stored(_ date: Date, today: Date = Date(), calendar: Calendar = .current) -> String {
        if calendar.isDate(date, equalTo: today, toGranularity: .month) { return "" }
        let parts = calendar.dateComponents([.year, .month], from: date)
        guard let year = parts.year, let month = parts.month, (1...9999).contains(year), (1...12).contains(month) else { return "" }
        return String(format: "%04d-%02d", year, month)
    }

    /// The date a screen should show for the stored value: today in the current month, otherwise the same day of
    /// the chosen month, clamped to its length (31 → 28/29/30). Empty, damaged or out-of-range values give today.
    static func resolve(_ raw: String, today: Date = Date(), calendar: Calendar = .current) -> Date {
        let parts = raw.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, parts[1].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]),
              (1...9999).contains(year), (1...12).contains(month) else { return today }
        let now = calendar.dateComponents([.year, .month, .day], from: today)
        if now.year == year && now.month == month { return today }
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let length = calendar.range(of: .day, in: .month, for: first)?.count, length > 0 else { return today }
        let day = min(max(now.day ?? 1, 1), length)
        return calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? first
    }

    /// The whole month of `date`, for a period filter. nil only when the calendar cannot build it.
    static func bounds(_ date: Date, calendar: Calendar = .current) -> (from: Date, to: Date)? {
        guard let interval = calendar.dateInterval(of: .month, for: date),
              let last = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return nil }
        return (interval.start, last)
    }
}

extension Store {
    /// The shared account: an account id, or "all" when none is chosen or the chosen account no longer exists.
    var focusAccount: String {
        let id = db.preferences?.reportsAccount ?? "all"
        return db.accounts.contains(where: { $0.id == id }) ? id : "all"
    }
    /// Changes the shared account. An unknown id means "all"; an unchanged value writes nothing.
    func setFocusAccount(_ id: String) {
        let value = db.accounts.contains(where: { $0.id == id }) ? id : "all"
        guard value != focusAccount else { return }
        changeAppearance { $0.reportsAccount = value }
    }
}
