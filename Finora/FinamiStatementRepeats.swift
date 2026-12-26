import Foundation

/// How a bank message and its statement name one shop. Only a person's «Одна покупка» teaches it (`Database.shopPairs`), never a pair
/// that the import joined itself or a name edited later. Two answers about two payments that are still in the journal make it known.
struct FinamiShopAliases {
    private var known = Set<String>()
    init(_ pairs: [String: [String]]? = nil, operations: [Operation] = []) {
        guard let pairs, !pairs.isEmpty else { return }
        let confirmed = Set(operations.filter { $0.bankKey != nil }.map(\.id))
        known = Set(pairs.filter { Set($0.value).intersection(confirmed).count >= 2 }.keys)
    }
    /// nil: the names already are the same, or one of them says nothing about the shop.
    static func key(_ note: String, _ row: String) -> String? {
        let own = finamiMerchantKey(note), name = finamiMerchantKey(row)
        guard finamiShopsDiffer(own, name), !finamiGeneralName(own), !finamiGeneralName(name) else { return nil }
        return own + "|" + name
    }
    func same(_ note: String, _ row: String) -> Bool { finamiSameShop(note, row) || Self.key(note, row).map(known.contains) == true }
}
/// The same payment without a question (owner, 2026-12-26): the same account, sum and shop, and at most ten minutes apart. Without a
/// name, or with another one, a person always answers. The pair must be
/// the only one from both sides: two equal coffees in ten minutes stay a question. A row without a time of day never joins by itself.
/// The result is row → operation. It is only a choice made in advance: the screen shows it, and nothing is recorded before «Зберегти».
func finamiCertainRepeats(_ rows: [BankRow], account: String, matches: [String: [Operation]], aliases: FinamiShopAliases = .init()) -> [String: String] {
    let window: TimeInterval = 600
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
    var found: [String: String] = [:], uses: [String: Int] = [:]
    for row in rows {
        let near = (matches[row.id] ?? []).filter { abs($0.date.timeIntervalSince(row.date)) <= window }
        // Every row near an operation counts, also one that cannot be joined itself.
        for operation in near { uses[operation.id, default: 0] += 1 }
        let time = calendar.dateComponents([.hour, .minute, .second], from: row.date)
        guard near.count == 1, var operation = near.first, aliases.same(operation.note, row.note), row.warning == nil, row.directionUnknown != true,
              time.hour != 0 || time.minute != 0 || time.second != 0,
              finamiAttachStatement(row, to: &operation, account: account) else { continue }
        found[row.id] = operation.id
    }
    return found.filter { uses[$0.value] == 1 }
}
