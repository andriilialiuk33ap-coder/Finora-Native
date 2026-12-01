import Foundation

/// A record exactly as a person saw it. The identifier alone is not enough: the same operation can get another seller or
/// amount, and an earlier answer says nothing about that. The seller keeps every word, because the usual rule for names
/// leaves out some of them. Only capital letters and spaces do not matter. sourceLabel is the same for all statements, so
/// the bank, its identifiers and its fee are compared too.
struct FinamiSimilarRecord: Hashable {
    private let fields: [String]
    private let dates: [Date]

    init(_ o: Operation) {
        func number(_ value: Int64?) -> String { value.map { String($0) } ?? "" }
        let note = Self.text(o.note)
        let money: [String] = ["operation", o.id, o.kind.rawValue, o.account, o.destination, String(o.amount), number(o.sourceMinor), number(o.destinationMinor)]
        let shown: [String] = [o.entryCurrency ?? "", o.originalCurrency ?? "", number(o.originalAmount), note, note.isEmpty ? o.category : "", o.sourceLabel]
        let bank: [String?] = [o.sourceBank, o.captureSource, o.bankKey, o.destinationBankKey, o.statementIBAN, o.creditContractSuffix, number(o.bankFee)]
        let parts: [String] = (o.groupedBankParts ?? []).map { $0.key }
        fields = money + shown + bank.map { $0 ?? "" } + parts
        dates = [o.date]
    }
    init(_ r: FinamiPaidRecord) {
        fields = ["record", r.id, r.paymentID, String(r.amount), r.currency, r.accountID ?? "", r.operationID ?? ""]
        dates = [r.paidDate, r.scheduledDate]
    }
    private static func text(_ value: String) -> String {
        value.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
