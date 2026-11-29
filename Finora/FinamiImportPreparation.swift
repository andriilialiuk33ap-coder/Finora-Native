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
