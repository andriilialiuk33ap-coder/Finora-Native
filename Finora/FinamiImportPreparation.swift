import Foundation

/// Pure preparation of an immutable statement candidate. The Store owns the
/// revision check, single-writer reservation and atomic persistence.
enum FinamiImportPreparation {
    enum Failure: LocalizedError {
        case linkedPayment, paymentIntegrity, refund, groupedTransfer
        var errorDescription: String? {
            switch self {
            case .linkedPayment: return "Імпорт змінює операцію, пов’язану з платежем. Перевір зіставлення."
            case .paymentIntegrity: return "Імпорт порушує зв’язок оплати з операцією."
            case .refund: return "Імпорт порушує зв’язок повернення з покупкою."
            case .groupedTransfer: return "Імпорт змінює груповий переказ."
            }
        }
    }
    static func prepare(before: Database, operations: [Operation], recordUndo: Bool) throws -> (database: Database, bytes: Data) {
        var copy = before
        copy.operations = operations
        copy.appearanceRevision = UUID().uuidString
        try FinamiDatabaseSafety.validate(copy)
        guard finamiLinkedOperationsPreserved(before: before, after: copy) else { throw Failure.linkedPayment }
        guard finamiPaymentIntegrityPreserved(beforeOperations: before.operations, beforeAccounts: before.accounts, beforeRecords: before.paidRecords ?? [], afterOperations: copy.operations, afterAccounts: copy.accounts, afterRecords: copy.paidRecords ?? []) else { throw Failure.paymentIntegrity }
        guard finamiSynchronizeRefundLinks(&copy.operations) else { throw Failure.refund }
        guard finamiGroupedTransfersPreserved(before: before.operations, after: copy.operations) else { throw Failure.groupedTransfer }
        if before.operations != copy.operations {
            // An explicitly requested undo must be encoded successfully before publication.
            copy.reconciliationUndo = recordUndo ? try JSONEncoder().encode(FinamiBalanceUndo(before: before.operations, after: copy.operations)) : nil
        }
        return (copy, try JSONEncoder().encode(copy))
    }
}

// The same complete validation is used for synchronous and asynchronous ordinary
// mutations. No UIKit or observable state is accessed during preparation.
enum FinamiMutationPreparation {
    enum Failure: LocalizedError {
        case linked, payment, refund, grouped
        var errorDescription: String? {
            switch self {
            case .linked: return "Операція пов’язана з оплаченим платежем. Зміна суми, рахунку, дати, типу або видалення заблоковані, щоб не порушити графік."
            case .payment: return "Новий зв’язок оплати не відповідає операції, рахунку або сумі. Перевір дані."
            case .refund: return "Повернення пов’язано з покупкою. Спочатку перевір або відв’яжи повернення."
            case .grouped: return "Груповий переказ захищено. Спочатку скасуй звірку."
            }
        }
    }
    struct Encoded {
        let database: Database
        let data: Data
        let captured: Int
    }
    /// The complete check and the bytes of exactly the checked database.
    static func encoded(before: Database, candidate: Database) throws -> Encoded {
        let (database, captured) = try prepare(before: before, candidate: candidate)
        return Encoded(database: database, data: try JSONEncoder().encode(database), captured: captured)
    }
    static func prepare(before: Database, candidate: Database) throws -> (Database, Int) {
        var copy = candidate
        try FinamiDatabaseSafety.validate(copy)
        guard finamiLinkedOperationsPreserved(before: before, after: copy) else { throw Failure.linked }
        guard finamiPaymentIntegrityPreserved(beforeOperations: before.operations, beforeAccounts: before.accounts, beforeRecords: before.paidRecords ?? [], afterOperations: copy.operations, afterAccounts: copy.accounts, afterRecords: copy.paidRecords ?? []) else { throw Failure.payment }
        guard finamiSynchronizeRefundLinks(&copy.operations) else { throw Failure.refund }
        if !finamiGroupedTransfersPreserved(before: before.operations, after: copy.operations) {
            guard copy.reconciliationUndo == nil, let data = before.reconciliationUndo, let undo = try? JSONDecoder().decode(FinamiBalanceUndo.self, from: data), undo.restore(current: before.operations) == copy.operations else { throw Failure.grouped }
        }
        if before.operations != copy.operations, before.reconciliationUndo == copy.reconciliationUndo { copy.reconciliationUndo = nil }
        var newlyCaptured = 0
        if copy.capturePreferences?.notifySaved == true {
            let oldIDs = Set(before.operations.map(\.id))
            newlyCaptured = copy.operations.filter { $0.captureSource != nil && !oldIDs.contains($0.id) }.count
        }
        return (copy, newlyCaptured)
    }
}
