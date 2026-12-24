import Foundation

/// A new operation that was not saved yet. Text fields stay as they were typed, so unfinished input comes back too.
struct FinamiOperationDraft: Codable, Equatable {
    let operation: Operation
    let amount: String
    let currency: String
    let rate: String
    let received: String
    let tags: String
    let payment: String
    let saved: Date
    var fee: String? = nil
    /// Only what was typed by hand. A scan or a bank row has its own source, which this file does not keep.
    static func kept(_ o: Operation) -> Bool {
        o.sourceBank == nil && o.bankKey == nil && o.captureSource == nil && o.scanImageID == nil && o.scanFingerprint == nil
    }
}

/// One file next to the ledger. It is a convenience: losing it never changes the ledger.
enum FinamiDraftFile {
    static let name = "FinamiOperationDraft.json"
    /// Readable only while the iPhone is unlocked.
    static func save(_ draft: FinamiOperationDraft, to file: URL) throws {
        try JSONEncoder().encode(draft).write(to: file, options: [.atomic, .completeFileProtection])
    }
    private static func read(_ file: URL) -> FinamiOperationDraft? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(FinamiOperationDraft.self, from: $0) }
    }
    static func load(_ file: URL, ledger: Database) -> FinamiOperationDraft? {
        guard let bytes = try? Data(contentsOf: file) else { return nil }
        let draft = try? JSONDecoder().decode(FinamiOperationDraft.self, from: bytes)
        // Saved just before the app was closed, or damaged: there is nothing to continue.
        guard let draft, !ledger.operations.contains(where: { $0.id == draft.operation.id }) else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        let accounts = Set(ledger.accounts.map(\.id)), destination = draft.operation.destination
        return accounts.contains(draft.operation.account) && (destination.isEmpty || accounts.contains(destination)) ? draft : nil
    }
    /// Only the draft of this operation: another editor can have its own.
    static func clear(_ file: URL, id: String) {
        if read(file)?.operation.id == id { try? FileManager.default.removeItem(at: file) }
    }
}
