import Foundation

// The inbox without screens and without Store: rules, duplicates, the background check and answers.

struct CapturePreferences: Codable {
    var walletAuto = false
    var messageAuto = false
    var notifySaved: Bool? = nil
    var walletBindings: [String:String]? = nil
}

// What the inbox shows beside an event. Derived data only, never stored.
struct FinamiCaptureState {
    struct Ready: Equatable {
        let event: CapturedPayment
        let operation: Operation
        let confirmations: Int
    }
    var repeated = false
    var duplicate = false
    /// The same sum has just moved the other way on another own account.
    var ownTransfer = false
    /// The recorded debits whose money may have come back, the best one first.
    var cancelledCharges: [Operation] = []
    /// A purchase that this credit can be the return of.
    var returnsPurchase = false
    var ready: Ready? = nil
}
// Says what to check, in the order in which it blocks saving.
func finamiCaptureReasons(_ e: CapturedPayment, state: FinamiCaptureState, autoEnabled: Bool? = nil, now: Date = Date()) -> [String] {
    // A cancellation has one question only. An early one waits a week for its debit and then stays as unmatched, so nothing disappears silently.
    if e.cancelled == true {
        if !state.cancelledCharges.isEmpty { return ["Списання скасовано?"] }
        if e.account.isEmpty { return ["Вибери рахунок"] }
        return [now.timeIntervalSince(e.date) <= FinamiCaptureBatch.cancelWait ? "Скасовано. Чекає на списання" : "Без збігу: списання не знайдено"]
    }
    var reasons: [String] = []
    if state.duplicate { reasons.append(state.repeated ? "Повтор повідомлення" : "Можливий дублікат") }
    if state.returnsPurchase { reasons.append("Повернення за покупку?") }
    if state.ownTransfer { reasons.append("Це переказ між своїми?") }
    if e.amountMissing == true { reasons.append("Вкажи суму") }
    if e.directionUnknown == true { reasons.append("Вибери напрям") }
    if e.account.isEmpty {
        reasons.append(e.source == "Bank message" && e.cardSuffix != nil && e.bankHint == nil ? "Вкажи банк у Командах або вибери рахунок" : "Вибери рахунок")
    }
    if e.currencyAssumed == true { reasons.append("Перевір валюту") }
    if e.ambiguousCard == true { reasons.append("Картка неоднозначна") }
    guard reasons.isEmpty else { return reasons }
    if e.incoming { return ["Підтвердь тип надходження"] }
    if !e.clearPurchase && e.plainDebit != true { return ["Перевір статус і тип операції"] }
    if e.rules != CapturedPayment.currentRules { return ["Отримано попередньою версією, перевір"] }
    if e.currency != "UAH" { return ["Валютна операція потребує підтвердження"] }
    if autoEnabled == false { return ["Автоматичний запис вимкнено"] }
    return ["Готово до підтвердження"]
}

// Review-only identity index: amount/currency buckets limit the search, while
// the existing account, direction, time and source rules remain authoritative.
struct FinamiCaptureIdentityIndex {
    private struct Key: Hashable { let currency: String; let amount: Int64; let incoming: Bool }
    private struct Leg { let operation: Operation; let account: String; let date: Date; let bank: Bool }
    private let currencies: [String: String]
    private let paid: Set<String>
    private var buckets: [Key: [Leg]] = [:]
    init(operations: [Operation], accounts: [Account], paid: Set<String>) {
        currencies = Dictionary(accounts.map { ($0.id, $0.code) }, uniquingKeysWith: { first, _ in first })
        self.paid = paid
        for operation in operations { insert(operation) }
    }
    mutating func insert(_ o: Operation) {
        let currency = currencies[o.account] ?? o.entryCurrency ?? "UAH"
        let bank = o.sourceBank != nil || o.bankKey != nil || paid.contains(o.id)
        buckets[Key(currency: currency, amount: o.sourceMinor ?? o.amount, incoming: o.kind.incoming), default: []].append(Leg(operation: o, account: o.account, date: o.date, bank: bank))
        if o.kind == .transfer, !o.destination.isEmpty, o.destination != o.account {
            let targetCurrency = currencies[o.destination] ?? "UAH"
            if let parts = o.groupedBankParts {
                for part in parts {
                    buckets[Key(currency: targetCurrency, amount: part.amount, incoming: true), default: []].append(Leg(operation: o, account: o.destination, date: part.date, bank: true))
                }
            } else {
                buckets[Key(currency: targetCurrency, amount: o.destinationMinor ?? o.amount, incoming: true), default: []].append(Leg(operation: o, account: o.destination, date: o.date, bank: bank || o.destinationBankKey != nil))
            }
        }
    }
    /// A new manual expense is checked against the same account and native amount as an incoming event.
    func manualMatches(_ draft: Operation) -> [Operation] {
        guard draft.kind == .expense, draft.captureSource == nil, draft.sourceBank == nil,
              draft.bankKey == nil, let currency = currencies[draft.account] else { return [] }
        let key = Key(currency: currency, amount: draft.sourceMinor ?? draft.amount, incoming: false)
        return (buckets[key] ?? []).compactMap { leg -> Operation? in
            let saved = leg.operation
            guard leg.account == draft.account, saved.id != draft.id else { return nil }
            let window: TimeInterval = leg.bank || saved.captureSource != nil || saved.matchedCaptureSources?.isEmpty == false ? 36 * 3600 : 600
            return abs(leg.date.timeIntervalSince(draft.date)) <= window ? saved : nil
        }.sorted { abs($0.date.timeIntervalSince(draft.date)) < abs($1.date.timeIntervalSince(draft.date)) }
    }

    func candidates(_ event: CapturedPayment) -> [Operation] {
        let key = Key(currency: event.currency, amount: event.minor, incoming: event.incoming)
        var seen = Set<String>()
        return (buckets[key] ?? []).compactMap { leg in
            let o = leg.operation
            // A delayed replay from the same source needs a merchant match beyond the short window.
            let sameShop = o.captureSource == event.source && leg.account == event.account &&
                abs(leg.date.timeIntervalSince(event.date)) <= 2 * 3600 &&
                // Three letters are a name too: «АТБ».
                event.merchant.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 &&
                event.merchant.caseInsensitiveCompare(o.note) == .orderedSame
            let matches = sameShop || finamiCaptureAccountConflict(event, otherAccount: leg.account, otherCurrency: key.currency, otherAmount: key.amount, otherIncoming: key.incoming, otherDate: leg.date, otherSource: o.captureSource, otherMerchant: o.note) || capturePossibleDuplicate(event, otherAccount: leg.account, otherCurrency: key.currency, otherAmount: key.amount, otherIncoming: key.incoming, otherDate: leg.date, otherSource: o.captureSource, isBank: leg.bank)
            return matches && seen.insert(o.id).inserted ? o : nil
        }
    }
}

/// One scan compared with one copy of the database. It never uses Store, so the timer runs all of it outside the main
/// thread: finding the accounts, the index of the whole journal, the categories and the new copy.
struct FinamiCaptureBatch {
    let queue: [String]
    var staged: Database
    /// Handled earlier. They only have to leave the queue.
    var finished: [CapturedPayment] = []
    /// Only in the copy. They stay in the queue until it is saved.
    var accepted: [CapturedPayment] = []
    var pending: [CapturedPayment] = []
    var warnings: [String] = []

    /// category is called only for an event that passed every other check.
    init(_ scan: CaptureInbox.Scan, database: Database, auto: Bool, rate: Decimal?, category: (String, Kind) -> String) {
        queue = scan.events.map(\.id)
        staged = database
        if scan.unreadable > 0 { warnings.append("Не вдалося прочитати файли черги: \(scan.unreadable). Збережено для повторної спроби.") }
        guard !scan.events.isEmpty else { return }
        let handled = Set(database.captureHandled ?? [])
        let existing = Set(database.operations.map(\.id))
        let accounts = Self.accounts(database)
        let preferences = database.capturePreferences ?? .init()
        var identity: FinamiCaptureIdentityIndex?
        var memory: FinamiAnswerMemory?
        var seen = Set<String>()
        for original in scan.events where seen.insert(original.id).inserted {
            let e = Self.routed(original, in: database, accounts: accounts)
            if handled.contains(e.id) || existing.contains(e.id) { finished.append(e); continue }
            if e.cancelled == true {
                // Its debit may come later. Only a person puts it away.
                pending.append(e); continue
            }
            let enabled = e.source == "Apple Pay" ? preferences.walletAuto : preferences.messageAuto
            // Events marked by the rules of an older build are never posted without a person.
            guard auto, enabled, e.rules == CapturedPayment.currentRules, e.currency == "UAH", e.clearPurchase || e.plainDebit == true, !e.incoming,
                  e.amountMissing != true, e.currencyAssumed != true, e.directionUnknown != true, e.ambiguousCard != true,
                  !captureRepeatedMessage(e, handled: staged.captureMessageFingerprints ?? []) else { pending.append(e); continue }
            if identity == nil { identity = Self.index(staged) }
            if memory == nil { memory = FinamiAnswerMemory(database.operations) }
            let hint = Self.hint(for: e, in: database, memory: memory)
            // «Це був переказ» answered earlier: the same words are not an expense. The same sum received on another own account: a question.
            guard identity?.candidates(e).isEmpty == true, hint == nil || hint?.kind == .expense, Self.ownTransferLegs(e, in: staged).isEmpty,
                  var o = Self.operation(e, kind: .expense, in: database, rate: rate, category: category) else { pending.append(e); continue }
            // Two equal answers about the shop decide its category from then on.
            // For a name that may be a person only a rule the person has saved, or a known shop, counts.
            if e.shopGuessed == true {
                o.category = finamiIntelligentCategory(e.merchant, kind: .expense, allowed: finamiAllowedCategories(.expense, database: database), rules: FinamiMerchantRules(database.merchantRules ?? [:]))
            } else if e.shopUnknown != true, let hint, hint.confirmations >= Self.trustedAnswers, let learned = hint.category { o.category = learned }
            Self.record(e, operation: o, learn: false, in: &staged)
            identity?.insert(o)
            accepted.append(e)
        }
    }
    static let trustedAnswers = 2
    static let cancelWait: TimeInterval = 7 * 86_400
    /// Recorded debits that a cancellation can take back: the same account and sum, written by the app itself and not confirmed by a
    /// statement, up to a week earlier or a day later than the message. The same shop first, then the newest.
    static func cancelledCharges(_ e: CapturedPayment, in d: Database) -> [Operation] {
        guard e.cancelled == true, e.minor > 0, e.amountMissing != true, e.currencyAssumed != true, e.currency == "UAH", !e.account.isEmpty else { return [] }
        let shop = finamiMerchantKey(e.merchant)
        let found = d.operations.filter { o in
            guard o.captureSource != nil, o.id != e.id, o.kind == .expense || o.kind == .unclassifiedDebit, o.account == e.account,
                  o.amount == e.minor, (o.sourceMinor ?? o.amount) == e.minor, o.bankKey == nil, o.groupedBankParts == nil,
                  o.splitParts.isEmpty, o.refundOriginalID == nil else { return false }
            let passed = e.date.timeIntervalSince(o.date)
            return passed >= -86_400 && passed <= cancelWait
        }
        guard !found.isEmpty else { return [] }
        // A debit of a payment or with a refund is corrected in its own window.
        let linked = Set((d.paidRecords ?? []).compactMap(\.operationID) + d.operations.compactMap(\.refundOriginalID))
        return found.filter { !linked.contains($0.id) }.sorted {
            let first = !shop.isEmpty && finamiMerchantKey($0.note) == shop, second = !shop.isEmpty && finamiMerchantKey($1.note) == shop
            return first != second ? first : $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id
        }
    }
    /// Recorded messages about the same sum on another own account at nearly the same time, in the other direction. They may be the
    /// other side of a transfer; only a person says so. Records tied to a payment, a refund or a statement never take part.
    static func ownTransferLegs(_ e: CapturedPayment, in d: Database) -> [Operation] {
        guard e.cancelled != true, e.returned != true, e.minor > 0, e.amountMissing != true, e.directionUnknown != true, e.currencyAssumed != true, e.currency == "UAH",
              d.accounts.contains(where: { $0.id == e.account && $0.code == "UAH" }) else { return [] }
        let kinds: [Kind] = e.incoming ? [.expense, .unclassifiedDebit, .movementOut] : [.unclassifiedCredit, .receipt, .movementIn]
        let legs = d.operations.filter { o in
            o.captureSource != nil && o.id != e.id && kinds.contains(o.kind) && o.amount == e.minor && (o.sourceMinor ?? o.amount) == e.minor &&
            o.account != e.account && abs(o.date.timeIntervalSince(e.date)) <= 1800 && o.destination.isEmpty &&
            o.bankKey == nil && o.destinationBankKey == nil && o.groupedBankParts == nil && o.splitParts.isEmpty && o.refundOriginalID == nil &&
            d.accounts.contains(where: { $0.id == o.account && $0.code == "UAH" })
        }
        guard !legs.isEmpty else { return [] }
        let paid = Set((d.paidRecords ?? []).compactMap(\.operationID)), refunded = Set(d.operations.compactMap(\.refundOriginalID))
        return legs.filter { !paid.contains($0.id) && !refunded.contains($0.id) }.sorted { abs($0.date.timeIntervalSince(e.date)) < abs($1.date.timeIntervalSince(e.date)) }
    }
    /// One transfer instead of the recorded side. It keeps the identifier, tags and receipt of that record.
    static func ownTransfer(_ e: CapturedPayment, with leg: Operation) -> Operation {
        var o = leg
        if e.incoming { o.destination = e.account } else { o.account = e.account; o.destination = leg.account; o.date = e.date }
        o.kind = .transfer; o.category = "Без категорії"; o.classificationReviewed = true
        o.sourceMinor = o.amount; o.destinationMinor = o.amount; o.entryCurrency = "UAH"
        o.receiptTreatment = nil; o.receiptExpenseCategory = nil; o.split = nil
        o.matchedCaptureSources = (leg.matchedCaptureSources ?? [:]).merging([e.id: e.source]) { first, _ in first }
        return o
    }
    static func accounts(_ database: Database) -> [FinamiCaptureAccount] {
        database.accounts.map { a in FinamiCaptureAccount(id: a.id, currency: a.code, suffix: a.lastFour, bank: finamiAccountBank(bankName: a.bankName, name: a.name), additionalMasks: Set((a.additionalCardMasks ?? []).filter { $0.count == 4 && $0.allSatisfy { $0.isASCII && $0.isNumber } })) }
    }
    static func routed(_ e: CapturedPayment, in database: Database, accounts: [FinamiCaptureAccount]) -> CapturedPayment {
        var event = finamiWalletAccount(e, bindings: database.capturePreferences?.walletBindings ?? [:])
        if let own = database.accounts.first(where: { $0.id == event.account }) { event = finamiCaptureInAccountCurrency(event, code: own.code) }
        event.account = finamiCaptureRoute(event, accounts: accounts) ?? ""
        // Routing reads the message, so its result also owns the balance. An unknown account owns none.
        event.balanceAccount = event.reportedAvailable == nil || event.account.isEmpty ? nil : event.account
        return event
    }
    // Read-only suggestion, never auto-complete or discard a Wallet event with a missing amount.
    // The bank transaction must already be durably recorded, on the same resolved account,
    // in the same currency, with the same merchant and a very close timestamp.
    static func possibleBankMatch(_ event: CapturedPayment, in database: Database) -> Operation? {
        guard event.source == "Apple Pay", event.amountMissing == true, !event.account.isEmpty,
              event.currencyAssumed != true, database.accounts.contains(where: { $0.id == event.account && $0.code == event.currency }) else { return nil }
        func key(_ text: String) -> String {
            text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty && !["vinnitsa", "vinnytsia", "vinnytsya", "ua", "uaua", "kyiv"].contains($0) }.joined()
        }
        let merchant = key(event.merchant)
        guard merchant.count >= 4 else { return nil }
        let matches = database.operations.filter {
            $0.captureSource == "Bank message" && $0.kind == .expense && $0.account == event.account &&
            $0.entryCurrency == event.currency && ($0.sourceMinor ?? 0) > 0 &&
            abs($0.date.timeIntervalSince(event.date)) <= 120 && key($0.note) == merchant
        }
        return matches.count == 1 ? matches.first : nil
    }
    static func index(_ database: Database) -> FinamiCaptureIdentityIndex {
        FinamiCaptureIdentityIndex(operations: database.operations, accounts: database.accounts, paid: Set((database.paidRecords ?? []).compactMap(\.operationID)))
    }
    static func operation(_ e: CapturedPayment, kind: Kind, in database: Database, rate: Decimal?, category: (String, Kind) -> String) -> Operation? {
        guard e.cancelled != true, e.minor > 0, e.directionUnknown != true, let a=database.accounts.first(where:{$0.id==e.account && $0.code==e.currency}), kind != .transfer, kind.incoming==e.incoming else {return nil}
        let used = a.code == "USD" ? rate : nil
        let total: Int64
        if a.code == "USD" {guard let used, let value=fxMinor(e.minor,rate:used),value>0 else{return nil};total=value}
        else {total=e.minor}
        let name = kind.isReportCategory ? category(e.merchant, kind) : "Без категорії"
        var o=Operation(id:e.id,kind:kind,amount:total,date:e.date,category:name,note:e.merchant.isEmpty ? e.source:e.merchant,account:a.id)
        o.sourceMinor=e.minor; o.entryCurrency=a.code; o.originalAmount=e.minor; o.originalCurrency=a.code; o.exchangeRate=used.map(fxString); o.captureSource=e.source
        // «Повернення» stays known in the journal, so the record can be linked to its purchase later too.
        if e.returned == true, kind == .unclassifiedCredit { o.bankType = "Повернення" }
        return o
    }
    /// The answer to an earlier message, else what the journal says about the same name.
    static func hint(for e: CapturedPayment, in database: Database, memory: FinamiAnswerMemory? = nil) -> FinamiCaptureLearning.Suggestion? {
        if let lesson = FinamiCaptureLearning.suggestion(for: e, lessons: database.captureLessons?.items ?? [:], accounts: database.accounts,
                                                         categories: { finamiAllowedCategories($0, database: database) }) { return lesson }
        guard e.directionUnknown != true, !e.merchant.isEmpty,
              let answer = (memory ?? FinamiAnswerMemory(database.operations)).answer(for: e.merchant, incoming: e.incoming),
              !answer.kind.isReportCategory || finamiAllowedCategories(answer.kind, database: database).contains(answer.category) else { return nil }
        return .init(kind: answer.kind, category: answer.category == "Без категорії" ? nil : answer.category, account: nil, confirmations: answer.times)
    }
    /// The event completed with the earlier answer. nil while an amount, account or direction is still open.
    /// Only plain expenses and income qualify: other types need details that a lesson does not have.
    static func suggested(_ e: CapturedPayment, in database: Database, memory: FinamiAnswerMemory? = nil, rate: Decimal?, category: (String, Kind) -> String) -> FinamiCaptureState.Ready? {
        guard e.amountMissing != true, e.currencyAssumed != true, e.ambiguousCard != true,
              let hint = hint(for: e, in: database, memory: memory),
              hint.kind == .expense || hint.kind == .income, ownTransferLegs(e, in: database).isEmpty else { return nil }
        var event = e
        if event.account.isEmpty { event.account = hint.account ?? "" }
        if event.directionUnknown == true {
            event.incoming = hint.kind.incoming
            event.directionUnknown = nil
        }
        guard var result = Self.operation(event, kind: hint.kind, in: database, rate: rate, category: category) else { return nil }
        if let learned = hint.category { result.category = learned }
        return .init(event: event, operation: result, confirmations: hint.confirmations)
    }
    static func recordBalance(_ e: CapturedPayment, for account: String, in d: inout Database) {
        guard let amount = e.reportedAvailable, e.balanceAccount == account,
              d.accounts.contains(where: { $0.id == account && $0.code == e.currency }) else { return }
        var observations = d.balanceObservations ?? [:]
        if let last = observations[account], last.date > e.date { return }
        observations[account] = FinamiBalanceObservation(accountID: account, date: e.date, available: amount, currency: e.currency)
        d.balanceObservations = observations
    }

    static func record(_ e: CapturedPayment, operation: Operation?, learn: Bool, answer: Bool = false, bindCard: Bool = false, in d: inout Database) {
        guard !(d.captureHandled ?? []).contains(e.id) else { return }
        if let operation, !d.operations.contains(where: { $0.id == e.id }) {
            d.operations.append(operation)
            if answer {
                var lessons = d.captureLessons?.items ?? [:]
                FinamiCaptureLearning.remember(e, operation: operation, in: &lessons)
                d.captureLessons = FinamiCaptureLessons(lessons)
            }
            if bindCard { bindWallet(e, to: operation.account, in: &d) }
            if learn && (operation.kind == .expense || operation.kind == .income || operation.kind == .receipt) && operation.category != "Без категорії" && !e.merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                var rules = d.merchantRules ?? [:]; finamiRememberMerchant(e.merchant, kind: operation.kind, category: operation.category, rules: &rules); d.merchantRules = rules
            }
            recordBalance(e, for: operation.account, in: &d)
        }
        var handled = d.captureHandled ?? []; handled.append(e.id); d.captureHandled = handled
        d.captureMessageFingerprints = captureRememberMessage(e, handled: d.captureMessageFingerprints ?? [])
    }
}
extension FinamiCaptureBatch {
    /// The Apple Pay card of the event pays from this account from now on. An existing binding is never replaced from here.
    static func bindWallet(_ e: CapturedPayment, to account: String, in d: inout Database) {
        guard let key = e.walletKey, d.capturePreferences?.walletBindings?[key] == nil else { return }
        var preferences = d.capturePreferences ?? .init()
        var bindings = preferences.walletBindings ?? [:]
        bindings[key] = account
        preferences.walletBindings = bindings
        d.capturePreferences = preferences
    }
}
/// A check that had nothing to save and nothing to remove. Without it, one suspicious event would rebuild the index of the
/// whole journal every few seconds.
struct FinamiCaptureIdle {
    let events: [CapturedPayment]
    let unreadable: Int
    let version: UInt64
    let pending: [CapturedPayment]
    let warnings: [String]
}

/// A person's answer about one event of the inbox.
struct FinamiCaptureAnswer {
    /// The event with everything that the person has added.
    let event: CapturedPayment
    /// nil: the event is dismissed.
    let operation: Operation?
    /// Similar operations that were on the screen when the person called this purchase a different one. A similar
    /// operation that came or changed later still stops the answer.
    var separate: Set<FinamiSimilarRecord> = []
    /// The person knows that the same message was already handled.
    var repeated = false
    var learn = false
    var remember = false
    var bindCard = false
    var matched: Operation? = nil
    /// «Так, це переказ між своїми»: the recorded other side, as it was on the screen.
    var ownTransfer: Operation? = nil
    /// «Так, скасовано»: the recorded debit, as it was on the screen.
    var cancelledCharge: Operation? = nil

    /// The recorded operation can be this very event: the same direction, account and sum, whatever type it has.
    static func canMatch(_ event: CapturedPayment, to operation: Operation) -> Bool {
        guard event.cancelled != true, event.directionUnknown != true, event.amountMissing != true, event.minor > 0, operation.id != event.id else { return false }
        if event.incoming, operation.kind == .transfer {
            return operation.destination == event.account && operation.groupedBankParts == nil && (operation.destinationMinor ?? operation.amount) == event.minor
        }
        return operation.kind.incoming == event.incoming && operation.account == event.account && (operation.sourceMinor ?? operation.amount) == event.minor
    }
    /// One tap without a review: the received event and what was shown.
    var suggestion: (received: CapturedPayment, shown: FinamiCaptureState.Ready)? = nil

    /// d: a copy of the newest database. After an error it must be dropped.
    func apply(to d: inout Database) throws {
        var index: FinamiCaptureIdentityIndex?
        try apply(to: &d, index: &index)
    }
    /// index: of the operations in d. Several answers in a row share it, so the journal is not indexed again for each one.
    /// Everything is checked before the first change: after an error both are as they were.
    func apply(to d: inout Database, index: inout FinamiCaptureIdentityIndex?) throws {
        guard !(d.captureHandled ?? []).contains(event.id), !d.operations.contains(where: { $0.id == event.id }) else {
            throw FinamiEditConflict.related("Цю подію вже записано або відхилено. Перевір журнал операцій.")
        }
        guard event.cancelled != true || (operation == nil && matched == nil && ownTransfer == nil) else {
            throw FinamiEditConflict.related("Скасування не можна записати як операцію.")
        }
        if let cancelledCharge {
            guard operation == nil, matched == nil, ownTransfer == nil, FinamiCaptureBatch.cancelledCharges(event, in: d).contains(cancelledCharge) else {
                throw FinamiEditConflict.related("Запис тим часом змінився. Відкрий подію й перевір ще раз.")
            }
            d.operations.removeAll { $0.id == cancelledCharge.id }
            index = nil
            FinamiCaptureBatch.record(event, operation: nil, learn: false, in: &d)
            FinamiCaptureBatch.recordBalance(event, for: event.account, in: &d)
            return
        }
        if let ownTransfer {
            guard operation == nil, matched == nil, FinamiCaptureBatch.ownTransferLegs(event, in: d).contains(ownTransfer),
                  let place = d.operations.firstIndex(where: { $0.id == ownTransfer.id }) else {
                throw FinamiEditConflict.related("Запис тим часом змінився. Відкрий подію й перевір ще раз.")
            }
            d.operations[place] = FinamiCaptureBatch.ownTransfer(event, with: ownTransfer)
            index = nil
            FinamiCaptureBatch.record(event, operation: nil, learn: false, in: &d)
            FinamiCaptureBatch.recordBalance(event, for: event.account, in: &d)
            return
        }
        if let matched {
            guard operation == nil, Self.canMatch(event, to: matched),
                  d.accounts.contains(where: { $0.id == event.account && $0.code == event.currency }),
                  let place = d.operations.firstIndex(where: { $0.id == matched.id }),
                  d.operations[place] == matched,
                  FinamiCaptureBatch.index(d).candidates(event).contains(matched) else {
                throw FinamiEditConflict.related("Збіг змінився. Відкрий подію й обери списання ще раз.")
            }
            var sources = matched.matchedCaptureSources ?? [:]
            sources[event.id] = event.source
            d.operations[place].matchedCaptureSources = sources
            index = nil
            FinamiCaptureBatch.record(event, operation: nil, learn: false, in: &d)
            FinamiCaptureBatch.recordBalance(event, for: event.account, in: &d)
            // Linking to a purchase already in the journal keeps the person's choice about the card too.
            if bindCard { FinamiCaptureBatch.bindWallet(event, to: event.account, in: &d) }
            return
        }
        guard let operation else {
            FinamiCaptureBatch.record(event, operation: nil, learn: false, in: &d)
            return
        }
        guard d.accounts.contains(where: { $0.id == operation.account && $0.code == event.currency }) else {
            throw FinamiEditConflict.related("Рахунок події тим часом змінився. Перевір подію ще раз.")
        }
        guard repeated || !captureRepeatedMessage(event, handled: d.captureMessageFingerprints ?? []) else {
            throw FinamiEditConflict.related("Таке саме повідомлення вже оброблено. Підтвердь, що це окрема покупка.")
        }
        let journal = index ?? FinamiCaptureBatch.index(d)
        index = journal
        guard journal.candidates(event).allSatisfy({ separate.contains(FinamiSimilarRecord($0)) }) else {
            throw FinamiEditConflict.related("Можливий дублікат. Перевір схожі операції та підтвердь, що це окрема покупка.")
        }
        if let suggestion {
            let rule = FinamiCategoryRule(d)
            let now = FinamiCaptureBatch.suggested(suggestion.received, in: d, rate: fxRate(d.currencyPreferences?.usdRate ?? ""), category: { rule.category($0, kind: $1) })
            // How often it was confirmed can change with every answer. The operation itself must be the same.
            guard let now, now.event == suggestion.shown.event, now.operation == suggestion.shown.operation else {
                throw FinamiEditConflict.related("Підказка змінилася. Відкрий подію та перевір її.")
            }
        }
        FinamiCaptureBatch.record(event, operation: operation, learn: learn, answer: remember, bindCard: bindCard, in: &d)
        index?.insert(operation)
    }
}
