import Foundation

/// Remembers how the user resolved an incoming event and suggests the same answer for the next similar one.
/// A lesson only fills in the review. It never posts an operation and never makes an event a clear purchase.
enum FinamiCaptureLearning {
    struct Suggestion: Equatable {
        let kind: Kind
        let category: String?
        let account: String?
        let confirmations: Int
    }

    /// Bank messages use the hash of their words. Apple Pay has no message, so its shop is the key.
    static func key(for event: CapturedPayment) -> String? {
        // The queue is a file. A damaged key must not reach the database, where it would block the whole save.
        if let template = event.templateKey {
            return template.range(of: #"^[0-9a-f]{64}$"#, options: .regularExpression) == nil ? nil : "message:" + template
        }
        guard event.source == "Apple Pay" else { return nil }
        let merchant = finamiCategoryMerchantKey(event.merchant)
        guard finamiLearnableMerchant(merchant) else { return nil }
        return "wallet:" + captureSHA256(Array(merchant.utf8))
    }

    /// "Уточнити" is not an answer, so it teaches nothing. A different answer replaces the previous one.
    static func remember(_ event: CapturedPayment, operation: Operation, in lessons: inout [String: FinamiCaptureLesson], now: Date = Date()) {
        guard let key = key(for: event), !operation.kind.needsReview, operation.kind != .transfer else { return }
        let category = operation.category == "Без категорії" ? nil : operation.category
        // The same shop is often paid with different cards, so Apple Pay lessons have no account.
        let account = event.templateKey == nil ? nil : operation.account
        var lesson = FinamiCaptureLesson(kind: operation.kind, category: category, account: account, confirmations: 1, updated: now)
        if let old = lessons[key], old.kind == lesson.kind, old.category == lesson.category, old.account == lesson.account {
            lesson.confirmations = min(999, old.confirmations + 1)
        }
        guard lesson.isValid(key: key) else { return }
        lessons[key] = lesson
        lessons = FinamiCaptureLessons(lessons).items
    }

    /// The written direction always wins. A deleted account or category is left out instead of being replaced.
    static func suggestion(for event: CapturedPayment, lessons: [String: FinamiCaptureLesson], accounts: [Account], categories: (Kind) -> [String]) -> Suggestion? {
        guard let key = key(for: event), let lesson = lessons[key], lesson.isValid(key: key),
              event.directionUnknown == true || lesson.kind.incoming == event.incoming else { return nil }
        let currencyOpen = event.currencyAssumed == true || event.amountMissing == true
        let account = accounts.first { $0.id == lesson.account && (currencyOpen || $0.code == event.currency) }
        let category = lesson.category.flatMap { categories(lesson.kind).contains($0) ? $0 : nil }
        return Suggestion(kind: lesson.kind, category: category, account: account?.id, confirmations: lesson.confirmations)
    }
}

/// What the person answered earlier for the same words. It is read from the journal itself, so an answer given in the inbox,
/// on a screenshot, in a statement or in the editor counts everywhere, and a corrected record corrects the memory too.
/// It only suggests: nothing is written without a confirmation.
struct FinamiAnswerMemory {
    struct Answer: Equatable {
        let kind: Kind
        let category: String
        var treatment: FinamiReceiptTreatment? = nil
        /// How many of the newest records say the same.
        let times: Int
    }
    private struct Key: Hashable { let words: String, incoming: Bool }
    private var answers: [Key: Answer] = [:]
    /// Statements repeat the same words, and cleaning them is slow. The result depends on the text alone.
    private nonisolated(unsafe) static let cleaned = NSCache<NSString, NSString>()
    private static func clean(_ note: String) -> String {
        if let known = cleaned.object(forKey: note as NSString) { return known as String }
        let words = finamiMerchantKey(note)
        cleaned.setObject(words as NSString, forKey: note as NSString)
        return words
    }

    init(_ operations: [Operation]) {
        var newest: [Key: [Operation]] = [:]
        for o in operations.sorted(by: { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }) where Self.answered(o) {
            let clean = Self.clean(o.note)
            guard !clean.isEmpty else { continue }
            let key = Key(words: clean, incoming: o.kind.incoming)
            if newest[key, default: []].count < 3 { newest[key, default: []].append(o) }
        }
        for (key, rows) in newest {
            guard let first = rows.first, rows.allSatisfy({ $0.kind == first.kind && $0.category == first.category && $0.receiptTreatment == first.receiptTreatment }),
                  // «Переказ» says little, so it needs three equal answers.
                  rows.count >= 3 || finamiLearnableMerchant(key.words) else { continue }
            answers[key] = Answer(kind: first.kind, category: first.category, treatment: first.receiptTreatment, times: rows.count)
        }
    }
    func answer(for note: String, incoming: Bool) -> Answer? { answers[Key(words: Self.clean(note), incoming: incoming)] }

    private static func answered(_ o: Operation) -> Bool {
        switch o.kind {
        case .income, .expense: return !["", "Без категорії"].contains(o.category) && o.splitParts.isEmpty
        case .receipt: return !o.requiresReview && !o.isReimbursement
        case .movementIn, .movementOut: return true
        default: return false
        }
    }
}
