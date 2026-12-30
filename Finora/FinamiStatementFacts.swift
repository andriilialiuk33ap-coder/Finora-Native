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
    /// Rows that are certainly one of `matches`: the same shop and sum at the same time.
    let certain: [String: String]
    /// Rows and purchases whose dates may be moved by the same number of days.
    let shift: FinamiDateShift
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
        let moved: [String: String] = d.accounts.first { $0.id == account }.map {
            finamiStatementReassignments(batch, operations: d.operations, target: $0, accounts: d.accounts, protected: Set((d.paidRecords ?? []).compactMap(\.operationID)))
        } ?? [:]
        moves = moved
        // A row with any other question keeps it.
        let aliases = FinamiShopAliases(d.shopPairs, operations: d.operations)
        var sure = finamiCertainRepeats(rows, account: account, matches: matches, aliases: aliases)
        for row in rows where !(earlier[row.id] ?? []).isEmpty || removed.contains(row.id) || otherKeys.check(row) != .none || moved[row.id] != nil { sure[row.id] = nil }
        let held = removed, keys = otherKeys
        let free = rows.filter { !held.contains($0.id) && keys.check($0) == .none && moved[$0.id] == nil && $0.warning == nil }
        let near = matches, paired = Set(rows.filter { !(near[$0.id] ?? []).isEmpty }.map(\.id))
        shift = FinamiDateShift(batch.rows, new: free, operations: history, account: account, certain: sure, paired: paired, aliases: aliases)
        for id in shift.doubtful { sure[id] = nil }
        certain = sure
        enriched = finamiEnrichStatementMetadata(batch, operations: d.operations, account: account)
    }
    /// Purchases that a person can choose for the row: also the ones that only moved dates lead to.
    func choices(_ row: BankRow) -> [Operation] {
        let near = matches[row.id] ?? [], ids = Set(near.map(\.id))
        return near + (shift.choices[row.id] ?? []).filter { !ids.contains($0.id) && abs($0.date.timeIntervalSince(row.date)) <= finamiLatePosting }
    }
    /// Groups with a row that still waits.
    func open(_ waiting: [String]) -> [FinamiDateShift.Group] { let rows = Set(waiting); return shift.groups.filter { $0.pairs.contains { $0.row.map(rows.contains) == true } } }
    /// Everything that makes a row a question.
    func similar(_ row: BankRow) -> [Operation] { (matches[row.id] ?? []) + (earlier[row.id] ?? []) + (shift.questions[row.id] ?? []) }
}
/// What is left for the person to decide in a statement. A row that was turned off by hand is an answer too.
struct FinamiStatementReview: Equatable {
    /// Rows that wait for an answer, in the order of the statement.
    private(set) var waiting: [String] = []
    /// Rows whose key is on another account. No answer here can add them.
    private(set) var blocked: [String] = []
    /// answered: rows that are chosen, linked or turned off. moving: rows whose operation is moved to this account now.
    init(_ facts: FinamiStatementFacts, answered: Set<String>, moving: Set<String>, unclear: (BankRow) -> Bool) {
        for row in facts.rows where !moving.contains(row.id) && !facts.removed.contains(row.id) {
            let other = facts.otherKeys.check(row)
            if other == .recorded { blocked.append(row.id) }
            else if !answered.contains(row.id), other != .none || !facts.similar(row).isEmpty || unclear(row) { waiting.append(row.id) }
        }
    }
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
