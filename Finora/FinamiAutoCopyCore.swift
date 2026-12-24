import Foundation

// 2026-12-23 (owner, idea 8): a complete copy is saved by itself into a folder the person has chosen.

enum FinamiAutoCopyPeriod: String, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return "Щодня"
        case .week: return "Щотижня"
        case .month: return "Щомісяця"
        }
    }
}
/// Whether a copy is missing. It counts days, not hours, so an evening copy does not move the next one to the evening.
/// A last copy from the future means a changed clock, so it proves nothing.
func finamiAutoCopyDue(last: Date?, every period: FinamiAutoCopyPeriod, now: Date, calendar: Calendar = .current) -> Bool {
    guard let last, last <= now else { return true }
    let day = calendar.startOfDay(for: last)
    let next: Date?
    switch period {
    case .day: next = calendar.date(byAdding: .day, value: 1, to: day)
    case .week: next = calendar.date(byAdding: .day, value: 7, to: day)
    case .month: next = calendar.date(byAdding: .month, value: 1, to: day)
    }
    return next.map { now >= $0 } ?? true
}
/// Nothing recorded yet: such a copy would only push the useful ones out.
func finamiWorthCopying(_ d: Database) -> Bool {
    !d.operations.isEmpty || !d.obligations.isEmpty || !(d.subscriptions ?? []).isEmpty || !(d.exchangeDiary ?? []).isEmpty
}

/// The files of the copies. Everything else in the folder belongs to the person and is never touched.
enum FinamiAutoCopyFiles {
    static let prefix = "Finami-auto-"
    /// tag: this installation, so two iPhones with one folder never remove each other's copies.
    static func name(_ date: Date, tag: String) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        // Universal time in the name: the order stays right when the clocks change.
        let text = String(format: "%04d%02d%02d-%02d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        return prefix + tag + "-" + text + ".json"
    }
    static func isOwn(_ name: String, tag: String) -> Bool {
        let start = prefix + tag + "-", end = ".json"
        guard !tag.isEmpty, name.hasPrefix(start), name.hasSuffix(end), name.count == start.count + 15 + end.count else { return false }
        let date = Array(name.dropFirst(start.count).dropLast(end.count))
        return date.enumerated().allSatisfy { $0.offset == 8 ? $0.element == "-" : ("0"..."9").contains($0.element) }
    }
    /// The oldest own copies above the limit. The newest one always stays.
    static func extra(_ names: [String], tag: String, keep: Int) -> [String] {
        Array(names.filter { isOwn($0, tag: tag) }.sorted(by: >).dropFirst(max(1, keep)))
    }
    /// Writes the copy and reads it back. Older copies are removed only after that, and a failure to remove them is no
    /// failure of the copy.
    @discardableResult static func write(_ data: Data, to folder: URL, date: Date, tag: String, keep: Int) throws -> String {
        let name = Self.name(date, tag: tag), file = folder.appendingPathComponent(name)
        try data.write(to: file, options: .atomic)
        guard try Data(contentsOf: file) == data else { throw CocoaError(.fileWriteUnknown) }
        let manager = FileManager.default
        for old in extra((try? manager.contentsOfDirectory(atPath: folder.path)) ?? [], tag: tag, keep: keep) where old != name {
            try? manager.removeItem(at: folder.appendingPathComponent(old))
        }
        return name
    }
}
