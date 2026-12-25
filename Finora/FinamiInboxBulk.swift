import Foundation

// ВО1 (owner, 2026-12-23): several events of «Вхідні операції», and saved records that still need an answer, get one answer
// or are put away together. The whole choice is one command, so it is saved completely or not at all.

/// One answer for everything that it fits. What it does not fit stays in the list and is counted.
struct FinamiInboxPlan {
    let answers: [FinamiCaptureAnswer]
    let saved: FinamiBulkChange
    let skipped: Int
    var done: Int { answers.count + saved.after.count }
    /// nil: the answer fits nothing.
    var command: FinamiCommand? {
        let steps = answers.map { FinamiCommand.answerCapture($0) } + (saved.after.isEmpty ? [] : [.changeOperations(before: saved.before, after: saved.after)])
        return steps.isEmpty ? nil : .group(steps)
    }

    /// choice: a category of spending, or an answer to «Що це за гроші?».
    init(_ choice: FinamiIncomingChoice, events: [CapturedPayment], saved rows: [Operation], in database: Database, rate: Decimal?) {
        // Each answer is tried on a copy with the earlier ones, so the same purchase chosen twice is written once.
        var copy = database, fits: [FinamiCaptureAnswer] = [], index: FinamiCaptureIdentityIndex?
        for event in events {
            guard let answer = Self.answer(choice, event, in: copy, rate: rate) else { continue }
            do { try answer.apply(to: &copy, index: &index) } catch { continue }
            fits.append(answer)
        }
        answers = fits
        saved = .answered(choice.kind, category: choice.category, rows, in: database)
        skipped = events.count - fits.count + saved.skipped
    }
    /// An event without a sum, an account or a certain currency is answered in its own window.
    private static func answer(_ choice: FinamiIncomingChoice, _ received: CapturedPayment, in d: Database, rate: Decimal?) -> FinamiCaptureAnswer? {
        var event = received
        guard !choice.kind.needsReview, event.amountMissing != true, event.currencyAssumed != true, event.ambiguousCard != true, !event.account.isEmpty else { return nil }
        if event.directionUnknown == true { event.incoming = choice.kind.incoming; event.directionUnknown = nil }
        guard var operation = FinamiCaptureBatch.operation(event, kind: choice.kind, in: d, rate: rate, category: { _, _ in choice.category }) else { return nil }
        if choice.kind == .receipt { operation.receiptTreatment = FinamiReceiptTreatment.suggestion(choice.category) }
        return FinamiCaptureAnswer(event: event, operation: operation, learn: choice.category != "Без категорії", remember: true)
    }
}

/// Events leave the queue without a record, as «Відхилити подію» does; saved records are deleted.
func finamiDismissInbox(_ events: [CapturedPayment], saved: [Operation]) -> FinamiCommand? {
    let steps = events.map { FinamiCommand.answerCapture(FinamiCaptureAnswer(event: $0, operation: nil)) } + (saved.isEmpty ? [] : [.removeOperations(saved)])
    return steps.isEmpty ? nil : .group(steps)
}
