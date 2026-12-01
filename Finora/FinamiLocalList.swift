import Foundation

/// A short list that is still there after the process ends. It stays on this iPhone and is never part of the database, its
/// copies or exports. It holds only random identifiers, never names or amounts.
struct FinamiLocalList {
    let file: URL
    /// Where a file that cannot be read is kept, so it is neither overwritten nor taken for an empty list.
    var damagedFile: URL { file.appendingPathExtension("damaged") }

    /// No file is an empty list. A file that cannot be read is an error.
    func read() throws -> [String] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([String].self, from: Data(contentsOf: file))
    }
    /// An empty list has no file.
    func write(_ items: [String]) throws {
        if !items.isEmpty {
            try JSONEncoder().encode(items).write(to: file, options: .atomic)
        } else if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
    }
    func setAside() throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else { return }
        // An older damaged file already means the same: something is not known.
        if manager.fileExists(atPath: damagedFile.path) { try manager.removeItem(at: damagedFile) }
        try manager.moveItem(at: file, to: damagedFile)
    }
}

/// A list together with its errors. The items in memory are the newest ones, so every write saves all of them and the next
/// successful write repairs an earlier failure.
final class FinamiServiceList {
    private let list: FinamiLocalList
    private(set) var items: [String] = []
    /// An earlier list could not be read, so it is not known what it had. It stays true until this process ends.
    private(set) var damaged = false
    /// The newest items are not in the file.
    private(set) var writeFailed = false
    // The unreadable file is still in its place and must not be overwritten.
    private var blocked = false

    init(file: URL) {
        list = FinamiLocalList(file: file)
        do { items = try list.read() } catch {
            damaged = true
            blocked = true
            unblock()
        }
        // The process could end before anybody was told about it.
        if FileManager.default.fileExists(atPath: list.damagedFile.path) { damaged = true }
    }
    private func unblock() {
        guard blocked else { return }
        do {
            try list.setAside()
            blocked = false
        } catch { writeFailed = true }
    }
    /// false: the items are only in memory. The next change or retry writes them again.
    @discardableResult func save(_ newItems: [String]) -> Bool {
        items = newItems
        unblock()
        guard !blocked else { return false }
        do {
            try list.write(items)
            writeFailed = false
        } catch { writeFailed = true }
        return !writeFailed
    }
    func retry() { if writeFailed { save(items) } }
    /// Only after the person was told or everything that could be lost was checked.
    func forgetDamagedFile() {
        if !blocked { try? FileManager.default.removeItem(at: list.damagedFile) }
    }
}

/// The changes that had started but are not in the file. A save that only could not remove its own mark is not one of them.
/// started: the revisions of these changes. saved: the revision in the file.
func finamiUnfinishedSaves(_ started: [String], saved: String?) -> [String] {
    started.filter { $0 != saved }
}
