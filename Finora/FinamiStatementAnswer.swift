import Foundation

/// What a statement row will be saved as, and who said so (ВП2, owner, 2026-12-23).
struct FinamiStatementAnswer: Equatable {
    enum Source { case bank, remembered, chosen }
    let kind: Kind
    let category: String
    let treatment: FinamiReceiptTreatment?
    let source: Source

    /// bank: what the text of the bank says. An earlier answer only fills in what that text leaves open.
    init(bank: Kind, bankCategory: String, chosen: FinamiIncomingChoice?, remembered: FinamiAnswerMemory.Answer?, allowed: (Kind) -> [String]) {
        let none = "Без категорії"
        let earlier = remembered.flatMap { answer -> FinamiAnswerMemory.Answer? in
            guard answer.kind.incoming == bank.incoming, !answer.kind.isReportCategory || allowed(answer.kind).contains(answer.category),
                  bank.needsReview || (bank == answer.kind && bank.isReportCategory && bankCategory == none) else { return nil }
            return answer
        }
        if let chosen {
            kind = chosen.kind; category = chosen.category; source = .chosen
            treatment = chosen.kind != .receipt ? nil : remembered?.kind == .receipt && remembered?.category == chosen.category ? remembered?.treatment : .suggestion(chosen.category)
        } else if let earlier {
            kind = earlier.kind; category = earlier.kind.isReportCategory ? earlier.category : none; treatment = earlier.treatment; source = .remembered
        } else {
            kind = bank; category = bankCategory; treatment = nil; source = .bank
        }
    }
    /// The person still has to say what this money is.
    var open: Bool { kind.needsReview || (kind.isReportCategory && kind != .refund && category == "Без категорії") }
    var title: String {
        if kind.needsReview { return kind.incoming ? "Що це за гроші?" : "На що ці гроші?" }
        if kind == .refund && category == "Без категорії" { return kind.title }
        return kind.isReportCategory ? kind.title + " · " + category : kind.title
    }
    /// Loans, cash and other special rows have their own questions.
    static func editable(_ bank: Kind) -> Bool {
        [.income, .receipt, .movementIn, .refund, .unclassifiedCredit, .expense, .movementOut, .unclassifiedDebit].contains(bank)
    }
    func apply(to o: inout Operation) {
        guard source != .bank else { return }
        o.kind = kind; o.category = category; o.receiptTreatment = treatment
        if !kind.needsReview { o.classificationReviewed = true }
    }
}
