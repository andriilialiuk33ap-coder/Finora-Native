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
    var ready: Ready? = nil
}
// Says what to check, in the order in which it blocks saving.
func finamiCaptureReasons(_ e: CapturedPayment, state: FinamiCaptureState, autoEnabled: Bool? = nil) -> [String] {
    var reasons: [String] = []
    if state.duplicate { reasons.append(state.repeated ? "Повтор повідомлення" : "Можливий дублікат") }
    if e.amountMissing == true { reasons.append("Вкажи суму") }
    if e.directionUnknown == true { reasons.append("Вибери напрям") }
    if e.account.isEmpty {
        reasons.append(e.source == "Bank message" && e.cardSuffix != nil && e.bankHint == nil ? "Вкажи банк у Командах або вибери рахунок" : "Вибери рахунок")
    }
    if e.currencyAssumed == true { reasons.append("Перевір валюту") }
    if e.ambiguousCard == true { reasons.append("Картка неоднозначна") }
    guard reasons.isEmpty else { return reasons }
    if e.incoming { return ["Підтвердь тип надходження"] }
    if !e.clearPurchase { return ["Перевір статус і тип операції"] }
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
        var seen = Set<String>()
        for original in scan.events where seen.insert(original.id).inserted {
            let e = Self.routed(original, in: database, accounts: accounts)
            if handled.contains(e.id) || existing.contains(e.id) { finished.append(e); continue }
            let enabled = e.source == "Apple Pay" ? preferences.walletAuto : preferences.messageAuto
            // Events marked by the rules of an older build are never posted without a person.
            guard auto, enabled, e.rules == CapturedPayment.currentRules, e.currency == "UAH", e.clearPurchase, !e.incoming,
                  e.amountMissing != true, e.currencyAssumed != true, e.directionUnknown != true, e.ambiguousCard != true,
                  !captureRepeatedMessage(e, handled: staged.captureMessageFingerprints ?? []) else { pending.append(e); continue }
            if identity == nil { identity = Self.index(staged) }
            guard identity?.candidates(e).isEmpty == true,
                  let o = Self.operation(e, kind: .expense, in: database, rate: rate, category: category) else { pending.append(e); continue }
            Self.record(e, operation: o, learn: false, in: &staged)
            identity?.insert(o)
            accepted.append(e)
        }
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
        guard e.minor > 0, e.directionUnknown != true, let a=database.accounts.first(where:{$0.id==e.account && $0.code==e.currency}), kind != .transfer, kind.incoming==e.incoming else {return nil}
        let used = a.code == "USD" ? rate : nil
        let total: Int64
        if a.code == "USD" {guard let used, let value=fxMinor(e.minor,rate:used),value>0 else{return nil};total=value}
        else {total=e.minor}
        let name = kind.isReportCategory ? category(e.merchant, kind) : "Без категорії"
        var o=Operation(id:e.id,kind:kind,amount:total,date:e.date,category:name,note:e.merchant.isEmpty ? e.source:e.merchant,account:a.id)
        o.sourceMinor=e.minor; o.entryCurrency=a.code; o.originalAmount=e.minor; o.originalCurrency=a.code; o.exchangeRate=used.map(fxString); o.captureSource=e.source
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
              hint.kind == .expense || hint.kind == .income else { return nil }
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

    static func canMatch(_ event: CapturedPayment, to operation: Operation) -> Bool {
        !event.incoming && event.directionUnknown != true && event.amountMissing != true &&
        event.minor > 0 && operation.kind == .expense && operation.account == event.account &&
        (operation.sourceMinor ?? operation.amount) == event.minor && operation.id != event.id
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
        if let matched {
            guard operation == nil, Self.canMatch(event, to: matched),
                  d.accounts.contains(where: { $0.id == matched.account && $0.code == event.currency }),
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
            FinamiCaptureBatch.recordBalance(event, for: matched.account, in: &d)
            // Linking to a purchase already in the journal keeps the person's choice about the card too.
            if bindCard { FinamiCaptureBatch.bindWallet(event, to: matched.account, in: &d) }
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
