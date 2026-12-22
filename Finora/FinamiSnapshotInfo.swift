import Foundation

/// What is inside one local copy, so that a person can choose between them. nil: the copy cannot be read.
struct FinamiSnapshotInfo: Equatable, Sendable {
    let operations: Int
    let accounts: Int
    /// The last operation that had already happened when the copy was made.
    let last: Date?
}
extension FinamiSnapshotInfo {
    private struct Row: Decodable { let date: Date }
    private struct Item: Decodable {}
    private struct Content: Decodable { let accounts: [Item]; let operations: [Row] }
    init?(_ data: Data, made: Date) {
        guard let content = try? JSONDecoder().decode(Content.self, from: data) else { return nil }
        self.init(operations: content.operations.count, accounts: content.accounts.count,
                  last: content.operations.map(\.date).filter { $0 <= made }.max())
    }
}
