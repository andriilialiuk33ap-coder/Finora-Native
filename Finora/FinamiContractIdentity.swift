import Foundation

/// Four digits are not unique, so a contract is recognized only together with its bank. This is the only rule for that.
struct FinamiContractIdentity: Hashable {
    enum Relation { case same, different, unknown }
    static let empty = FinamiContractIdentity(bank: nil, suffix: nil)
    static let banks = ["pumb", "privat", "mono", "abank", "otp"]
    // A bank outside the list. It is certainly not one of them, but two such banks cannot be compared.
    static let otherBank = "other"
    // One of the values above, or empty when it is not known.
    let bank: String
    // Exactly four digits, or empty.
    let suffix: String
    var isComplete: Bool { !suffix.isEmpty && !bank.isEmpty && bank != Self.otherBank }

    init(bank: String?, suffix: String?) {
        let digits = suffix ?? "", name = bankCanonicalName(bank ?? "")
        let valid = digits.count == 4 && digits.allSatisfy { $0.isASCII && $0.isNumber }
        self.suffix = valid ? digits : ""
        // The bank of an operation without a contract is only the bank that paid.
        self.bank = valid && (Self.banks.contains(name) || name == Self.otherBank) ? name : ""
    }
    func relation(to other: FinamiContractIdentity) -> Relation {
        guard !suffix.isEmpty, !other.suffix.isEmpty else { return .unknown }
        if suffix != other.suffix { return .different }
        guard !bank.isEmpty, !other.bank.isEmpty else { return .unknown }
        if bank != other.bank { return .different }
        return bank == Self.otherBank ? .unknown : .same
    }
}
/// contracts: every contract with its typed bank and digits. They are probably unique, but nothing guarantees it.
/// links: the contracts of operations that the user has already linked to a payment. This is the only confirmed local
/// connection, so it decides first. Contracts that still cannot be told apart lose their bank and confirm nothing.
func finamiDistinctContracts(_ contracts: [(id: String, identity: FinamiContractIdentity)],
                             links: [(id: String, identity: FinamiContractIdentity)] = []) -> [String: FinamiContractIdentity] {
    var owners: [FinamiContractIdentity: Set<String>] = [:], owned: [String: Set<FinamiContractIdentity>] = [:]
    for link in links where link.identity.isComplete {
        owners[link.identity, default: []].insert(link.id)
        owned[link.id, default: []].insert(link.identity)
    }
    var result: [String: FinamiContractIdentity] = [:], rest: [(id: String, identity: FinamiContractIdentity)] = []
    for contract in contracts {
        // Exactly one linked contract, linked to nothing else, and not another one than what is typed.
        if let mine = owned[contract.id], mine.count == 1, let linked = mine.first, owners[linked]?.count == 1,
           contract.identity.relation(to: linked) != .different { result[contract.id] = linked }
        else if !contract.identity.suffix.isEmpty { rest.append(contract) }
    }
    // One pass instead of comparing every contract with every other one.
    var same: [FinamiContractIdentity: Int] = [:], unknown: [String: Int] = [:]
    for contract in rest {
        same[contract.identity, default: 0] += 1
        if contract.identity.bank.isEmpty { unknown[contract.identity.suffix, default: 0] += 1 }
    }
    for contract in rest {
        let identity = contract.identity
        // Its own links contradict what is typed, or the same contract is already linked to another payment.
        let disputed = owned[contract.id] != nil || owners[identity] != nil
        // A contract with the same digits and an unknown bank can be any of them.
        let rival = same[identity, default: 0] > 1 || (!identity.bank.isEmpty && unknown[identity.suffix] != nil)
        result[contract.id] = disputed || rival ? FinamiContractIdentity(bank: nil, suffix: identity.suffix) : identity
    }
    return result
}
