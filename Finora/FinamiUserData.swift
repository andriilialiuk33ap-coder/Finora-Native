import Foundation

/// Whether a backup would protect anything. Any difference from a new database counts: accounts, opening balances, budgets,
/// rules, categories, settings and everything added later, not only operations. Only a technical revision and an untouched
/// appearance are ignored. If the databases cannot be compared, the answer is yes.
func finamiHasUserData(_ database: Database) -> Bool {
    // The usual case, without encoding a large database.
    if !database.operations.isEmpty || !database.obligations.isEmpty || !(database.subscriptions ?? []).isEmpty { return true }
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    func content(_ value: Database) throws -> Data {
        var copy = value
        copy.appearanceRevision = nil
        if let preferences = copy.preferences, try encoder.encode(preferences) == encoder.encode(AppearancePreferences()) { copy.preferences = nil }
        return try encoder.encode(copy)
    }
    guard let current = try? content(database), let empty = try? content(Database()) else { return true }
    return current != empty
}
