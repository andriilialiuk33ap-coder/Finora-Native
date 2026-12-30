import Foundation

// Exact key counts retain distinct identical transactions within a statement.
// Amount/date matches are suggestions only, never silently discarded or merged.
struct FinamiStatementMatchIndex {
    private var bySigned: [Int64: [Operation]] = [:]
    private var foreign: [Operation] = []
    let existingKeys: [String]
    init(operations: [Operation], account: String) {
        var keys: [String] = []
        for o in operations {
            if o.account == account {
                if let key = o.bankKey { keys.append(key) }
                else {
                    bySigned[o.signedNative, default: []].append(o)
                    if o.originalAmount != nil, (o.originalCurrency ?? "UAH") != "UAH" { foreign.append(o) }
                }
            }
            if o.kind == .transfer && o.destination == account && o.account != account {
                if let parts = o.groupedBankParts { keys.append(contentsOf: parts.map(\.key)) }
                else if let key = o.destinationBankKey { keys.append(key) }
                else { bySigned[o.destinationMinor ?? o.amount, default: []].append(o) }
            }
        }
        existingKeys = keys
    }
    func newRows(_ rows: [BankRow]) -> [BankRow] { bankNewRows(rows, existing: existingKeys) }
    func candidates(_ row: BankRow) -> [Operation] {
        // Merchant equality is a ranking hint only. Never discard a candidate or
        // attach a statement automatically based on a normalized label.
        let merchant = bankClean(row.note).lowercased()
        let all = (bySigned[row.signed] ?? []).map { operation -> (operation: Operation, sameMerchant: Bool, distance: TimeInterval) in
            (operation, !merchant.isEmpty && bankClean(operation.note).lowercased() == merchant, abs(operation.date.timeIntervalSince(row.date)))
        }
        var matches = all.filter { $0.distance <= 36 * 3600 }
        // A bank can post a purchase days later. Only the same shop counts then, and only when no nearer record exists:
        // the same coffee every morning is not a repeat.
        if matches.isEmpty { matches = all.filter { ($0.sameMerchant || finamiSameShop($0.operation.note, row.note)) && $0.distance <= finamiLatePosting } }
        return matches.sorted { lhs, rhs in
            if lhs.sameMerchant != rhs.sameMerchant { return lhs.sameMerchant }
            if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
            return lhs.operation.id < rhs.operation.id
        }.map(\.operation)
    }
    /// The same purchase in another currency, written down at another rate. The hryvnias differ, so it is only a question
    /// and cannot be linked.
    func otherRate(_ row: BankRow) -> [Operation] {
        guard let original = row.original, original != 0, row.currency.uppercased() != "UAH" else { return [] }
        return foreign.filter { o in
            abs(o.originalAmount ?? 0) == abs(original) && o.originalCurrency?.uppercased() == row.currency.uppercased() && o.signedNative != row.signed
                && (o.signedNative < 0) == (row.signed < 0) && abs(o.date.timeIntervalSince(row.date)) <= finamiLatePosting
        }.sorted { abs($0.date.timeIntervalSince(row.date)) < abs($1.date.timeIntervalSince(row.date)) }
    }
}
/// New rows whose operation was deleted by hand. One deletion holds back one row, so two equal purchases stay two.
func finamiRemovedRows(_ rows: [BankRow], keys: [String]) -> Set<String> {
    var rest: [String: Int] = [:]
    for key in keys { rest[key, default: 0] += 1 }
    return Set(rows.filter { row in
        guard let count = rest[row.key], count > 0 else { return false }
        rest[row.key] = count - 1
        return true
    }.map(\.id))
}
/// How much later than the purchase a bank can post it: four days and a clock change.
let finamiLatePosting: TimeInterval = 4 * 86400 + 3600
/// Records of an old copy that are not here yet. Every record here explains one of them, so two equal purchases of one
/// file stay two, and the same file again adds nothing.
func finamiLegacyNew(_ incoming: [Operation], existing: [Operation]) -> [Operation] {
    var rest = existing
    return incoming.filter { o in
        guard let i = rest.firstIndex(where: {
            $0.kind == o.kind && $0.amount == o.amount && abs($0.date.timeIntervalSince(o.date)) < 1 && $0.note == o.note && $0.category == o.category
        }) else { return true }
        rest.remove(at: i)
        return false
    }
}
/// I3 (2026-12-09, owner-approved): one purchase can come from two files of a bank (PDF and Excel, or the API) with
/// different bank keys. An operation already imported to this account on the statement's days, whose key this
/// statement does not repeat, with the same amount within 36 hours, is a possible duplicate. Nothing is deleted or
/// merged: the row is not recorded until the owner turns it on.
/// 2026-12-22: the days are whole days in Kyiv, because one of the files can have no times. Outside them only an
/// operation within an hour of the row counts, so a purchase of the day after the statement is not questioned. A transfer
/// between own accounts has one date for both sides, so the other side can be hours away: it always counts for 36 hours.
struct FinamiEarlierImportIndex {
    private struct Entry { let operation: Operation; let date: Date; let limit: TimeInterval }
    private var bySigned: [Int64: [Entry]] = [:]
    /// Records of this account by the likeness of their bank key, only those that the rows of this statement do not explain.
    private var unexplained: [String: [Operation]] = [:]
    init(operations: [Operation], account: String, batch: BankBatch) {
        guard let first = batch.rows.map(\.date).min(), let last = batch.rows.map(\.date).max() else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
        let start = calendar.startOfDay(for: first)
        // Never 86 400 seconds: two days of the year are shorter or longer.
        guard let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: last)) else { return }
        let keys = Set(batch.rows.map(\.key))
        func add(_ operation: Operation, _ key: String?, _ signed: Int64, _ date: Date) {
            guard let key else { return }
            if let likeness = BankRow.likeness(ofKey: key) { unexplained[likeness, default: []].append(operation) }
            guard !keys.contains(key) else { return }
            bySigned[signed, default: []].append(Entry(operation: operation, date: date, limit: (date >= start && date < end) || operation.kind == .transfer ? 36 * 3600 : 3600))
        }
        for o in operations {
            if o.account == account && o.groupedBankParts == nil { add(o, o.bankKey, o.signedNative, o.date) }
            // The money that arrived with a transfer between own accounts has its own bank key, or one for each part.
            if o.kind == .transfer && o.destination == account && o.account != account {
                if let parts = o.groupedBankParts { for part in parts { add(o, part.key, part.amount, part.date) } }
                else { add(o, o.destinationBankKey, o.destinationMinor ?? o.amount, o.date) }
            }
        }
        // A purchase and its return in one file are two operations. Only when there are more records than rows can one of them have a
        // wrong sign. All of them are shown then: nothing says which one it is.
        var rows: [String: Int] = [:]
        for row in batch.rows { if let likeness = row.likeness { rows[likeness, default: 0] += 1 } }
        unexplained = unexplained.filter { $0.value.count > rows[$0.key, default: 0] }
    }
    func matches(_ row: BankRow) -> [Operation] {
        var other = row
        other.signed = 0 - row.signed
        // The same row, recorded with the other direction by a person or by an earlier version: the time, the text and the sum are the
        // same, only the sign is not. It can be a real return too, so it is a question, never a second record by itself.
        let asks = row.signed != 0 && (row.directionAnswered == true || row.signDoubt == true)
        let answered = asks ? other.likeness.flatMap { unexplained[$0] } ?? [] : []
        let named = Set(answered.map(\.id))
        return answered + (bySigned[row.signed] ?? []).compactMap { entry -> (operation: Operation, distance: TimeInterval)? in
            let distance = abs(entry.date.timeIntervalSince(row.date))
            return distance <= entry.limit && !named.contains(entry.operation.id) ? (entry.operation, distance) : nil
        }.sorted { $0.distance != $1.distance ? $0.distance < $1.distance : $0.operation.id < $1.operation.id }.map(\.operation)
    }
}
/// Bank keys recorded on the other accounts. A key with the bank's own number is the same operation, so it is never
/// recorded twice. A key made of the time, amount and text can repeat on two cards of one bank: that is a question.
struct FinamiOtherAccountKeys {
    enum Found { case none, similar, recorded }
    private let keys: Set<String>
    /// The other side of a transfer that the person changed into something else: it is not recorded anywhere now.
    private let released: Set<String>
    init(operations: [Operation], account: String) {
        var keys = Set<String>(), released = Set<String>()
        for o in operations {
            if o.account != account, let key = o.bankKey { keys.insert(key) }
            if o.destination != account {
                if let key = o.destinationBankKey { if o.kind == .transfer { keys.insert(key) } else { released.insert(key) } }
                for part in o.groupedBankParts ?? [] { keys.insert(part.key) }
            }
        }
        self.keys = keys
        self.released = released
    }
    func check(_ row: BankRow) -> Found {
        guard keys.contains(row.key) else { return released.contains(row.key) ? .similar : .none }
        return row.reference == nil ? .similar : .recorded
    }
}
/// batch: the statement of the row. A transfer remembers both of its statements, sending side first, as in
/// finamiStatementTransfer. An operation written by hand or from a screenshot never becomes a part of a statement.
func finamiAttachStatement(_ row: BankRow, to operation: inout Operation, account: String, batch: String? = nil) -> Bool {
    guard abs(operation.date.timeIntervalSince(row.date)) <= finamiLatePosting else { return false }
    let earlier = operation.captureSource == nil ? operation.importBatch : nil
    // Do not overwrite amounts, category, date, transfer destination or other metadata.
    if operation.account == account, operation.bankKey == nil, operation.signedNative == row.signed {
        operation.bankKey = row.key
        operation.bankRowDate = row.date
        if operation.kind == .transfer, operation.destinationBankKey != nil, let earlier, let batch { operation.mergedImportBatches = [batch, earlier] }
        return true
    }
    if operation.kind == .transfer, operation.destination == account, operation.account != account, operation.destinationBankKey == nil, operation.groupedBankParts == nil, (operation.destinationMinor ?? operation.amount) == row.signed {
        operation.destinationBankKey = row.key
        if operation.bankKey != nil, let earlier, let batch { operation.mergedImportBatches = [earlier, batch] }
        return true
    }
    return false
}

/// What stays after one statement, or one set of screenshots, is deleted from the import history. An operation that
/// something else confirms too is never deleted with it: a transfer loses only the side of this statement.
struct FinamiBatchRemoval {
    private(set) var operations: [Operation] = []
    private(set) var removed: [Operation] = []
    /// Operations of this statement that stay, because another statement confirms them.
    private(set) var kept: [Operation] = []
    /// Operations to delete that are linked to a payment. Nothing is deleted while there is one.
    let blocked: [Operation]

    /// linked: the operations of recorded payments.
    init(_ id: String, operations all: [Operation], linked: Set<String>) {
        for o in all {
            let merged = o.mergedImportBatches ?? []
            guard o.importBatch == id || merged.contains(id) else { operations.append(o); continue }
            if let rest = Self.rest(of: o, merged: merged, without: id) { operations.append(rest); kept.append(rest) }
            else { removed.append(o) }
        }
        blocked = removed.filter { linked.contains($0.id) }
    }
    private static func rest(of o: Operation, merged: [String], without id: String) -> Operation? {
        if o.groupedBankParts != nil { return o }
        var copy = o
        if o.kind == .transfer, o.bankKey != nil, o.destinationBankKey != nil {
            let sides: (sending: String?, receiving: String?)
            if merged.count == 2 { sides = (merged[0], merged[1]) }
            else if merged.count == 1 { sides = o.importBatch == merged[0] ? (merged[0], nil) : (nil, merged[0]) }
            else {
                // Older data: the other statement was linked without its number, so it is not known which side is whose.
                copy.importBatch = nil
                return copy
            }
            if sides.sending == id && sides.receiving == id { return nil }
            if sides.sending == id { copy.bankKey = nil; copy.bankRowDate = nil; copy.importBatch = sides.receiving }
            else { copy.destinationBankKey = nil; copy.destinationBankNote = nil; copy.importBatch = sides.sending }
            copy.mergedImportBatches = nil
            return copy
        }
        // A confirmed transfer that the person changed into something else stays only on its own account, so it belongs
        // to the statement of that account: the sending one.
        let owner = merged.count == 2 ? merged[0] : o.importBatch
        if owner != id {
            copy.importBatch = owner; copy.mergedImportBatches = nil
            copy.destinationBankKey = nil; copy.destinationBankNote = nil
            return copy
        }
        // Screenshots have no bank key of their own: a key means that a statement confirmed the operation.
        if o.captureSource != nil, o.bankKey != nil || o.destinationBankKey != nil { copy.importBatch = nil; return copy }
        return nil
    }
    /// Without amounts: it is shown even when amounts are hidden.
    var blockedMessage: String? {
        guard let first = blocked.first else { return nil }
        let name = first.note.isEmpty ? first.kind.title : first.note
        let more = blocked.count > 1 ? " Усього таких операцій: \(blocked.count)." : ""
        return "Нічого не видалено. Операцію «\(name)» (\(finamiFullDate(first.date))) прив’язано до оплати.\(more) Відкрий цю операцію, натисни «Відв’язати від оплати», а потім видали виписку."
    }
}

// Reimport can enrich existing bank metadata, without recording money again.
func finamiEnrichStatementMetadata(_ batch:BankBatch,operations:[Operation],account:String)->(operations:[Operation],count:Int) {
    let byKey=Dictionary(grouping:batch.rows,by:\.key)
    let old=Dictionary(grouping:operations.filter{$0.account==account && $0.bankKey != nil && $0.groupedBankParts==nil},by:{$0.bankKey ?? ""})
    var result=operations,count=0
    for i in result.indices where result[i].account==account && result[i].groupedBankParts==nil {
        guard let key=result[i].bankKey,old[key]?.count==1,let rows=byKey[key],rows.count==1,let row=rows.first else{continue}
        var o=result[i]
        if let iban=batch.statementIBAN {
            guard o.statementIBAN==nil || o.statementIBAN==iban else{continue}
            o.statementIBAN=iban
        }
        if row.postingKnown==true {
            if o.bankPostingDate==nil {o.bankPostingDate=row.postingDate}
            o.bankPostingKnown=true
        }
        if o.creditContractSuffix==nil {o.creditContractSuffix=row.creditContractSuffix}
        if o != result[i] {result[i]=o;count+=1}
    }
    return (result,count)
}
