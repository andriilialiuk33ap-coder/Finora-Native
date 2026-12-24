import Foundation

/// An answer to «Що це за гроші?»: a type of the ledger and, for income and receipts, a category from the person's own lists.
struct FinamiIncomingChoice: Hashable, Identifiable {
    let kind: Kind
    var category = "Без категорії"
    var id: String { kind.rawValue + "|" + category }
    var title: String {
        switch kind {
        case .movementIn: return "Зі свого рахунку"
        case .refund: return "Повернення покупки"
        case .unclassifiedCredit: return "Визначу пізніше"
        case .income, .receipt, .expense: return category
        default: return kind.title
        }
    }
}
struct FinamiIncomingChoices {
    let income: [FinamiIncomingChoice], receipts: [FinamiIncomingChoice], other: [FinamiIncomingChoice]
}
func finamiIncomingChoices(income: [String], hidden: [String], receipts: [String]) -> FinamiIncomingChoices {
    let none = "Без категорії"
    return FinamiIncomingChoices(income: income.filter { $0 != none && !hidden.contains($0) }.map { FinamiIncomingChoice(kind: .income, category: $0) },
                                 receipts: receipts.filter { $0 != none }.map { FinamiIncomingChoice(kind: .receipt, category: $0) },
                                 other: [.movementIn, .refund, .unclassifiedCredit].map { FinamiIncomingChoice(kind: $0) })
}
/// The last answered record with the same note. It only fills in the form.
func finamiLastIncoming(_ note: String, in operations: [Operation]) -> Operation? {
    let key = note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !key.isEmpty else { return nil }
    return operations.filter { $0.kind.incoming && !$0.kind.needsReview && $0.note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key }.max { $0.date < $1.date }
}
/// A buyer may pay an order in parts, and the bank reports each of them. Written together with the order they count twice.
func finamiOrderParts(of received: Int64, account: String, date: Date, in operations: [Operation]) -> [Operation] {
    operations.filter { $0.account == account && $0.kind.incoming && $0.signedNative <= received && abs($0.date.timeIntervalSince(date)) < 86_400 }
}
/// An order written from a screenshot near this moment.
func finamiSavedOrder(_ account: String, near date: Date, in operations: [Operation]) -> Operation? {
    operations.last { $0.account == account && $0.kind.incoming && $0.scanFingerprint?.hasSuffix(":order") == true && abs($0.date.timeIntervalSince(date)) < 86_400 }
}
