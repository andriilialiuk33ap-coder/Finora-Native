import Foundation

/// What the review of a statement knows from the journal alone. No tap changes it, so it is prepared once for a version of
/// the database and not on every redraw (review 25.12, No. 20). The import reads the same facts.
struct FinamiStatementFacts {
    let rows: [BankRow]
    let removed: Set<String>
    /// Records without a bank key that can be the row.
    let matches: [String: [Operation]]
    /// Records of an earlier import, or in another currency, that can be the row.
    let earlier: [String: [Operation]]
    let otherKeys: FinamiOtherAccountKeys
    let moves: [String: String]
    let enriched: (operations: [Operation], count: Int)

    init(_ batch: BankBatch, account: String, history: [Operation], in d: Database) {
        let index = FinamiStatementMatchIndex(operations: history, account: account)
        let older = FinamiEarlierImportIndex(operations: history, account: account, batch: batch)
        rows = index.newRows(batch.rows)
        removed = finamiRemovedRows(rows, keys: d.removedBankKeys?[account] ?? [])
        matches = Dictionary(rows.map { ($0.id, index.candidates($0)) }, uniquingKeysWith: { first, _ in first })
        earlier = Dictionary(rows.map { ($0.id, older.matches($0) + index.otherRate($0)) }, uniquingKeysWith: { first, _ in first })
        otherKeys = FinamiOtherAccountKeys(operations: d.operations, account: account)
        moves = d.accounts.first { $0.id == account }.map {
            finamiStatementReassignments(batch, operations: d.operations, target: $0, accounts: d.accounts, protected: Set((d.paidRecords ?? []).compactMap(\.operationID)))
        } ?? [:]
        enriched = finamiEnrichStatementMetadata(batch, operations: d.operations, account: account)
    }
    /// Everything that makes a row a question.
    func similar(_ row: BankRow) -> [Operation] { (matches[row.id] ?? []) + (earlier[row.id] ?? []) }
}

/// The last value of a calculation and what it was made of. A class, so a view can keep it without redrawing itself.
final class FinamiMemo<Key: Equatable, Value> {
    private var last: (key: Key, value: Value)?
    func value(for key: Key, _ make: () -> Value) -> Value {
        if let last, last.key == key { return last.value }
        let value = make()
        last = (key, value)
        return value
    }
}
