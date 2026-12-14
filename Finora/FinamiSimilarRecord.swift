import Foundation

/// A record exactly as a person saw it. The identifier alone is not enough: the same operation can get another seller or
/// amount, and an earlier answer says nothing about that. The seller keeps every word, because the usual rule for names
/// leaves out some of them. Only capital letters and spaces do not matter. sourceLabel is the same for all statements, so
/// the bank, its identifiers and its fee are compared too. The parts of a grouped transfer are compared completely: the
/// same keys can have other amounts and dates. Only the order of the parts and their import do not matter.
struct FinamiSimilarRecord: Hashable {
    private let fields: [String]
    private let dates: [Date]

    init(_ o: Operation) {
        func number(_ value: Int64?) -> String { value.map { String($0) } ?? "" }
        let note = Self.text(o.note)
        let money: [String] = ["operation", o.id, o.kind.rawValue, o.account, o.destination, String(o.amount), number(o.sourceMinor), number(o.destinationMinor)]
        let shown: [String] = [o.entryCurrency ?? "", o.originalCurrency ?? "", number(o.originalAmount), note, note.isEmpty ? o.category : "", o.sourceLabel]
        let bank: [String?] = [o.sourceBank, o.captureSource, o.bankKey, o.destinationBankKey, o.statementIBAN, o.creditContractSuffix, number(o.bankFee)]
        let parts = (o.groupedBankParts ?? []).sorted { $0.key < $1.key }
        var details: [String] = []
        for (id, source) in (o.matchedCaptureSources ?? [:]).sorted(by: { $0.key < $1.key }) {
            details += ["linked", id, source]
        }
        var moments: [Date] = [o.date, o.bankPostingDate ?? .distantPast]
        // Every part has the same number of values, so values of two parts can never be mixed up.
        for part in parts {
            details += [part.key, String(part.amount), Self.text(part.note)]
            details += [part.sourceBank ?? "", number(part.originalAmount), part.originalCurrency ?? ""]
            moments += [part.date, part.postingDate ?? .distantPast]
        }
        fields = money + shown + bank.map { $0 ?? "" } + details
        dates = moments
    }
    init(_ r: FinamiPaidRecord) {
        fields = ["record", r.id, r.paymentID, String(r.amount), r.currency, r.accountID ?? "", r.operationID ?? ""]
        dates = [r.paidDate, r.scheduledDate]
    }
    private static func text(_ value: String) -> String {
        value.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
