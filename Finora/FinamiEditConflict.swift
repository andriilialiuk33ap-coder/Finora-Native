import Foundation

/// Why a change was refused. Nothing was saved.
enum FinamiEditConflict: LocalizedError, Equatable {
    case changed
    case removed
    /// Something else that the change needs.
    case related(String)
    var errorDescription: String? {
        switch self {
        case .changed: return "Цей запис тим часом змінився. Новіші дані не перезаписано. Відкрий його знову й повтори зміну."
        case .removed: return "Цей запис тим часом видалено. Зміну не збережено, щоб не повернути його випадково."
        case .related(let text): return text
        }
    }
}

/// What an editor was opened for. Its caller always says it: a record that is missing in the database can be new or
/// already removed, so the database cannot tell them apart.
struct FinamiEdit<Record: Identifiable & Equatable>: Identifiable {
    let record: Record
    let isNew: Bool
    var id: Record.ID { record.id }
    static func new(_ record: Record) -> FinamiEdit { FinamiEdit(record: record, isNew: true) }
    /// Also a copy that is already old or removed. Then it cannot be saved.
    static func saved(_ record: Record) -> FinamiEdit { FinamiEdit(record: record, isNew: false) }
}

/// The one rule for old drafts. It compares one record, never the whole database, so an unrelated change stops nobody.
struct FinamiEditConflictGuard<Record: Identifiable & Equatable> {
    /// The values that the editor was given, or nil only for a new record.
    let opened: Record?

    init(_ edit: FinamiEdit<Record>) { opened = edit.isNew ? nil : edit.record }
    /// For a button next to a saved record.
    init(saved record: Record) { opened = record }
    /// The place of the unchanged record, or nil for a new one.
    @discardableResult func place(of id: Record.ID, in records: [Record]) throws -> Int? {
        let index = records.firstIndex { $0.id == id }
        let live = index.map { records[$0] }
        guard live == opened else { throw live == nil ? FinamiEditConflict.removed : FinamiEditConflict.changed }
        return index
    }
    func save(_ record: Record, in records: inout [Record]) throws {
        if let index = try place(of: record.id, in: records) { records[index] = record } else { records.append(record) }
    }
    func remove(_ id: Record.ID, from records: inout [Record]) throws {
        guard let index = try place(of: id, in: records) else { throw FinamiEditConflict.removed }
        records.remove(at: index)
    }
}
