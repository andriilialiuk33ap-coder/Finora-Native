import Foundation

// Conservative merchant normalization. Never infer a transfer or income from a vendor name.
func finamiMerchantKey(_ raw: String) -> String {
    var text = raw.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "uk_UA")).lowercased()
    text = text.replacingOccurrences(of: #"\b(?:kyiv|kiev|київ|vinnytsia|vinnytsya|vinnitsa|вінниця|ukraine|україна|uaua|ua|tallinn|eeee)\b"#, with: " ", options: .regularExpression)
    text = text.replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
    text = text.replacingOccurrences(of: #"\bbolt[ ._/]*eu[ ._/]*o?[ ._/]*[0-9]+\b"#, with: "bolt", options: .regularExpression)
    text = text.replacingOccurrences(of: #"\bplaton[0-9]* +uklon(?: +[mv])?\b"#, with: "uklon", options: .regularExpression)
    let tokens = text.split(separator: " ").map(String.init)
    let canonical = tokens.filter { !["easypay", "purchase", "оплата", "купівля"].contains($0) }
    let key = canonical.joined(separator: " ")
    let variants = ["бадді":"baddi","бадди":"baddi","чил тайм":"chill time","чіл тайм":"chill time","чіл таим":"chill time","чил таим":"chill time","для своїх":"dlyasvoyih","для своіх":"dlyasvoyih","dlya svoyih":"dlyasvoyih","dlia svoikh":"dlyasvoyih","окраса":"okrasa","наше пиво":"nashe pivo","bolt eu":"bolt","уклон":"uklon"]
    return variants[key] ?? key
}
// Category aliases are separate from recurring-payment and transfer matching.
func finamiCategoryMerchantKey(_ raw: String) -> String {
    let key = finamiMerchantKey(raw)
    // Normalize a known chain plus terminal/store number, not arbitrary merchant strings.
    if key.range(of: #"^(?:silpo|сільпо)(?: [0-9]{2,8})?$"#, options: .regularExpression) != nil { return "silpo" }
    if key.range(of: #"^(?:atb|атб|atб)(?: market)?(?: [0-9]{2,8})?$"#, options: .regularExpression) != nil { return "atb" }
    return key
}
// A source, an operation word or a payment service says nothing about the shop itself.
func finamiLearnableMerchant(_ key: String) -> Bool {
    key.count >= 3 && key.rangeOfCharacter(from: .letters) != nil &&
        !["apple pay", "bank message", "переказ", "transfer", "зарахування", "надходження", "інше", "покупка", "kiosk", "clover", "apple com bill", "google play"].contains(key)
}
/// The kinds of a place, in the same form as the compared names: «Київ» becomes «киів» there.
private enum FinamiGeneralWords {
    static let all: Set<String> = {
        let words = ["shop", "store", "market", "supermarket", "minimarket", "cafe", "coffee", "restaurant", "bar", "pizza", "sushi", "food", "bakery", "pharmacy", "apteka", "taxi", "hotel",
                     "service", "online", "payment", "city", "center", "centre", "station", "fuel", "azs", "kiosk", "magazin", "kafe", "fop", "tov", "llc", "the", "kyiv", "kiev", "lviv", "odesa", "ukraine",
                     "магазин", "маркет", "супермаркет", "мінімаркет", "кафе", "кава", "ресторан", "бар", "піцерія", "піца", "суші", "пекарня", "аптека", "таксі", "готель", "сервіс", "послуги", "онлайн", "оплата",
                     "центр", "станція", "азс", "кіоск", "фоп", "тов", "продукти", "їжа", "київ", "львів", "одеса", "україна"]
        return Set(words + words.map { finamiMerchantKey($0) })
    }()
}
/// «SHOP», «Кафе 12»: the kind of a place, not its name. It is inside the names of different shops.
func finamiGeneralName(_ key: String) -> Bool {
    key.split(separator: " ").allSatisfy { $0.count < 3 || $0.allSatisfy(\.isNumber) || FinamiGeneralWords.all.contains(String($0)) }
}
/// The same shop written shorter or longer: one name is the other or is inside it as whole words («BOLT» and «BOLT KYIV RIDE»).
func finamiSameShop(_ first: String, _ second: String) -> Bool {
    let a = finamiMerchantKey(first), b = finamiMerchantKey(second)
    guard finamiLearnableMerchant(a), finamiLearnableMerchant(b) else { return false }
    // Two equal general words are still no name of a shop.
    if a == b { return !finamiGeneralName(a) }
    let short = a.count < b.count ? a : b, long = a.count < b.count ? b : a
    return !finamiGeneralName(short) && (" " + long + " ").contains(" " + short + " ")
}
/// Both names say something, and they say different things. Equal words never differ, also general ones.
func finamiShopsDiffer(_ first: String, _ second: String) -> Bool {
    finamiMerchantKey(first) != finamiMerchantKey(second) && finamiLearnableMerchant(finamiMerchantKey(first)) && finamiLearnableMerchant(finamiMerchantKey(second)) && !finamiSameShop(first, second)
}
// Explicit user choices replace equivalent older rules only for the same financial kind.
func finamiWords(_ text: String) -> [String] {
    finamiMerchantKey(text).split(separator: " ").map(String.init).filter { $0.count >= 3 && !$0.allSatisfy(\.isNumber) }
}
/// Every word of the subscription name appears in the bank description, also glued together («YouTubePremium»).
func finamiNameMatches(_ name: String, note: String) -> Bool {
    let words = finamiWords(name), key = finamiMerchantKey(note).replacingOccurrences(of: " ", with: "")
    return !words.isEmpty && !key.isEmpty && words.allSatisfy { key.contains($0) }
}
func finamiRememberMerchant(_ note: String, kind: Kind, category: String, rules: inout [String:String]) {
    guard kind == .expense || kind == .income || kind == .receipt, !category.isEmpty, category != "Без категорії" else { return }
    let key = finamiCategoryMerchantKey(note)
    guard finamiLearnableMerchant(key) else { return }
    if kind == .receipt {
        let generic = ["переказ коштів", "поповнення картки", "переказ на картку", "зарахування коштів", "card transfer", "p2p", "пумб", "monobank", "приватбанк"]
        guard !generic.contains(key), key.split(separator: " ").count >= 2 else { return }
    }
    let prefix = kind.rawValue + ":"
    rules = rules.filter { pair in !pair.key.hasPrefix(prefix) || finamiCategoryMerchantKey(String(pair.key.dropFirst(prefix.count))) != key }
    rules[prefix + key] = category
}
/// The category a button may set, or nil: an unknown shop never clears a category that the person has chosen.
func finamiSuggestedCategory(_ suggestion: String, current: String) -> String? {
    suggestion.isEmpty || suggestion == "Без категорії" || suggestion == current ? nil : suggestion
}
/// What a spoken phrase says about the direction. A word about paying decides over «отримала знижку».
/// A repaid debt is neither an income nor an expense, so a person names it.
func finamiVoiceKind(_ text: String) -> Kind {
    let words = text.lowercased().split { !$0.isLetter && $0 != "'" && $0 != "’" }.map(String.init)
    func has(_ stems: [String]) -> Bool { words.contains { word in stems.contains { word.hasPrefix($0) } } }
    if has(["повернул", "повернув", "повернен"]) {
        let toMe = words.contains("повернули") || words.contains("мені")
        if has(["борг", "позик"]) { return toMe ? .unclassifiedCredit : .unclassifiedDebit }
        return toMe || has(["повернен"]) ? .refund : .unclassifiedDebit
    }
    if has(["витрати", "витрача", "заплати", "оплати", "сплати", "купи", "придба", "віддав", "віддала"]) { return .expense }
    return has(["отрима", "прийш", "надійш", "зарплат", "дохід", "доход", "зароби", "аванс", "премі"]) ? .income : .expense
}
/// Saved rules with their names normalized once. A lookup used to normalize every rule again.
struct FinamiMerchantRules {
    private let saved: [String: String]
    private var normalized: [String: Set<String>] = [:]
    init(_ rules: [String: String]) {
        saved = rules
        for (key, category) in rules {
            guard let colon = key.firstIndex(of: ":") else { continue }
            let merchant = finamiCategoryMerchantKey(String(key[key.index(after: colon)...]))
            normalized[String(key[...colon]) + merchant, default: []].insert(category)
        }
    }
    func exact(_ key: String) -> String? { saved[key] }
    func categories(_ key: String) -> Set<String> { normalized[key] ?? [] }
}
func finamiIntelligentCategory(_ note: String, kind: Kind, allowed: [String], learned: [String: String]) -> String {
    finamiIntelligentCategory(note, kind: kind, allowed: allowed, rules: FinamiMerchantRules(learned))
}
func finamiIntelligentCategory(_ note: String, kind: Kind, allowed: [String], rules learned: FinamiMerchantRules) -> String {
    let prefix = kind.rawValue + ":"
    let key = note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if let exact = learned.exact(prefix + key), allowed.contains(exact) { return exact }
    let normalized = finamiCategoryMerchantKey(note)
    guard !normalized.isEmpty else { return "Без категорії" }
    let matching = learned.categories(prefix + normalized).filter { allowed.contains($0) }
    if matching.count == 1, let match = matching.first { return match }
    if matching.count > 1 { return "Без категорії" }
    // Food delivery, although "bolt" alone is a taxi. The saved key of a shop has "й" and "ї" without their marks, so its alias above has both spellings.
    if kind == .expense, ["bolt food", "boltfood", "glovo", "uber eats"].contains(where: { (" " + normalized + " ").contains(" " + $0 + " ") }) {
        return allowed.contains("🍽️ Ресторани") ? "🍽️ Ресторани" : "Без категорії"
    }
    let tokens = Set(normalized.split(separator: " ").map(String.init))
    let rules: [([String], String)]
    if kind == .income {
        rules = [(["зарплата", "заробітна плата", "salary"], "💼 Зарплата"), (["кешбек", "cashback", "нагороди з пумб", "виплата винагороди"], "💵 Кешбек"), (["відсотки", "interest"], "📈 Відсотки")]
    } else if kind == .expense {
        rules = [(["uklon", "bolt", "1taxi"], "🚕 Таксі"), (["atb", "атб", "atб", "silpo", "сільпо", "thrash", "torba", "novus", "varus", "фора"], "🛒 Продукти"), (["lifecell", "київстар", "киівстар", "kyivstar", "vodafone"], "📱 Зв’язок"), (["apteka", "аптека", "tabletki"], "💊 Здоров’я"), (["netflix", "spotify", "youtube premium", "apple music", "icloud"], "📺 Підписки"), (["utility", "комунальні"], "🧾 Комунальні"), (["kavy ta chaiu", "coffee", "кава"], "☕ Кава"), (["wog", "okko", "upg"], "⛽ Паливо"), (["нова пошта", "nova poshta", "ukrposhta", "укрпошта"], "📦 Доставка"), (["barnomertri", "bar bulvar", "smachna pica z soboiu", "dyadya doner", "catcafe", "kafelvivskikruasani"], "🍽️ Ресторани"), (["avrora"], "🏠 Дім"), (["zoosalon", "limpopo"], "🐾 Тварини"), (["vinntravel"], "🚗 Транспорт"), (["roshen", "magazinprodukti", "mahazyn tor"], "🛒 Продукти")]
    } else { return "Без категорії" }
    let found = Set(rules.filter { aliases, category in
        allowed.contains(category) && aliases.contains { alias in
            alias.contains(" ") ? (" " + normalized + " ").contains(" " + alias + " ") : tokens.contains(alias)
        }
    }.map { $0.1 })
    return found.count == 1 ? found.first! : "Без категорії"
}

/// Learns categories from the user's own journal. Nothing leaves the phone and there is no separate training step.
/// A guess needs enough agreeing operations; otherwise there is no guess at all.
struct FinamiCategoryHistory {
    struct Guess: Equatable {
        let category: String
        let matches: Int
        let total: Int
        // false: another branch of the same chain, recognized without its number.
        let sameMerchant: Bool
    }
    private var merchants: [String: [String: Int]] = [:]
    private var chains: [String: [String: Int]] = [:]

    init(operations: [Operation] = []) {
        // Normalizing a name is slow and names repeat, so every distinct note is normalized once.
        var counts: [String: [String: Int]] = [:]
        for operation in operations where operation.kind == .expense || operation.kind == .income {
            guard !operation.note.isEmpty, !["Без категорії", "Інше", ""].contains(operation.category) else { continue }
            counts[operation.kind.rawValue + ":" + operation.note, default: [:]][operation.category, default: 0] += 1
        }
        for (entry, categories) in counts {
            guard let colon = entry.firstIndex(of: ":") else { continue }
            let prefix = String(entry[...colon])
            let merchant = finamiCategoryMerchantKey(String(entry[entry.index(after: colon)...]))
            guard finamiLearnableMerchant(merchant) else { continue }
            let chain = Self.chain(merchant)
            for (category, count) in categories {
                merchants[prefix + merchant, default: [:]][category, default: 0] += count
                if let chain { chains[prefix + chain, default: [:]][category, default: 0] += count }
            }
        }
    }
    /// "wog 1204" and "wog 77" are one chain. A short rest could be anything, so it is not used.
    private static func chain(_ merchant: String) -> String? {
        let words = merchant.split(separator: " ").filter { $0.rangeOfCharacter(from: .letters) != nil }.joined(separator: " ")
        return words.count >= 3 && finamiLearnableMerchant(words) ? words : nil
    }
    private static func best(_ counts: [String: Int]?, allowed: [String], minimum: Int, percent: Int, same: Bool) -> Guess? {
        guard let counts else { return nil }
        let total = counts.values.reduce(0, +)
        guard total >= minimum, let top = counts.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }),
              top.value * 100 >= total * percent, allowed.contains(top.key) else { return nil }
        return Guess(category: top.key, matches: top.value, total: total, sameMerchant: same)
    }
    func guess(_ note: String, kind: Kind, allowed: [String]) -> Guess? {
        let merchant = finamiCategoryMerchantKey(note)
        guard finamiLearnableMerchant(merchant) else { return nil }
        let prefix = kind.rawValue + ":"
        if let known = merchants[prefix + merchant], known.values.reduce(0, +) >= 3 {
            // Enough operations of this very shop, so a disagreement here must not be hidden by its chain.
            return Self.best(known, allowed: allowed, minimum: 3, percent: 80, same: true)
        }
        return Self.chain(merchant).flatMap { Self.best(chains[prefix + $0], allowed: allowed, minimum: 4, percent: 90, same: false) }
    }
}

/// A category shown to the user, with everything it was based on.
struct FinamiCategoryOffer: Equatable {
    let id: String
    let kind: Kind
    let note: String
    let category: String
}
/// Offers that still hold: the same operation, type and shop, still without a category, and the same suggestion now.
/// The suggestion itself returns only categories that are currently available.
func finamiCurrentOffers(_ offers: [FinamiCategoryOffer], operations: [Operation], suggestion: (Operation) -> String) -> [String: String] {
    let live = Dictionary(operations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var result: [String: String] = [:]
    for offer in offers {
        guard offer.category != "Без категорії", let operation = live[offer.id], operation.category == "Без категорії",
              operation.kind == offer.kind, operation.note == offer.note, suggestion(operation) == offer.category else { continue }
        result[offer.id] = offer.category
    }
    return result
}

struct FinamiRecurringCandidate: Identifiable, Equatable {
    let id: String
    let merchant: String
    let account: String
    let currency: String
    // The last charge, or the usual one when the amount changes every time.
    let amount: Int64
    let previousAmount: Int64
    let next: Date
    let count: Int
    // "week", "month" or "year"
    let cadence: String
    let operationIDs: [String]
    var variable = false
    // Agreed day (29...31) while a shorter month shows an earlier date.
    var billingDay: Int? = nil
    var changedPrice: Bool { !variable && previousAmount > 0 && amount > previousAmount && Double(amount - previousAmount) / Double(previousAmount) >= 0.05 }
}

private enum FinamiRecurringRules {
    static func matches(_ category: String, _ names: [String]) -> Bool { names.contains { category.localizedCaseInsensitiveContains($0) } }
    static func fixed(_ category: String) -> Bool {
        category == "Без категорії" || category == "Інше" || matches(category, ["Підписки", "Зв’язок", "Комунальні", "Оренда", "Страхування", "Спорт", "Освіта"])
    }
    // Other shops are also visited once a month or a year, so these patterns need a category made of regular bills.
    static func variable(_ category: String) -> Bool { matches(category, ["Зв’язок", "Комунальні", "Оренда"]) }
    static func yearly(_ category: String) -> Bool { matches(category, ["Підписки", "Страхування", "Зв’язок", "Освіта", "Податки"]) }

    /// The stored day is known only from earlier charges: 31 January, 28 February means the 31st.
    static func agreedDay(_ charges: [Operation], calendar: Calendar) -> Int? {
        guard let last = charges.last?.date, let length = calendar.range(of: .day, in: .month, for: last)?.count,
              calendar.component(.day, from: last) == length,
              let latest = charges.map({ calendar.component(.day, from: $0.date) }).max(), latest > length else { return nil }
        return latest
    }
}

// Only a suggestion: no ledger changes or automatic subscription creation.
func finamiRecurringCandidates(operations: [Operation], accounts: [Account], now: Date = Date(), calendar: Calendar = .current) -> [FinamiRecurringCandidate] {
    let codes = Dictionary(accounts.map { ($0.id, $0.code) }, uniquingKeysWith: { a, _ in a })
    // Two yearly charges need more than a year of history. Other patterns still use the last 14 months.
    let cutoff = calendar.date(byAdding: .month, value: -27, to: now) ?? now
    let recentCutoff = calendar.date(byAdding: .month, value: -14, to: now) ?? now
    // Normalizing a name is slow and names repeat, so every distinct name is normalized once.
    var merchants: [String: String] = [:]
    var groups: [String: [Operation]] = [:]
    for operation in operations where operation.kind == .expense && operation.amount > 0 && operation.date <= now && operation.date >= cutoff {
        guard let code = codes[operation.account] else { continue }
        let merchant = merchants[operation.note] ?? finamiMerchantKey(operation.note)
        merchants[operation.note] = merchant
        groups[operation.account + "|" + code + "|" + merchant, default: []].append(operation)
    }
    func gaps(_ charges: [Operation]) -> [Int] {
        zip(charges, charges.dropFirst()).map { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0.date), to: calendar.startOfDay(for: $1.date)).day ?? 0 }
    }
    func value(_ operation: Operation) -> Int64 { operation.sourceMinor ?? operation.amount }
    func difference(_ a: Int64, _ b: Int64) -> Double { abs(Double(a) - Double(b)) / Double(max(1, b)) }
    func upcoming(_ charges: [Operation], _ component: Calendar.Component, _ step: Int, grace: Int) -> (next: Date, day: Int?)? {
        guard let last = charges.last else { return nil }
        let agreed = component == .day ? nil : FinamiRecurringRules.agreedDay(charges, calendar: calendar)
        guard let next = FinamiRecurrence.nextDue(after: last.date, adding: component, step: step, day: agreed, calendar: calendar),
              let limit = calendar.date(byAdding: .day, value: grace, to: next), limit >= now else { return nil }
        return (next, component == .day ? nil : FinamiRecurrence.dayToKeep(agreed, for: last.date, calendar: calendar))
    }

    return groups.compactMap { key, values -> FinamiRecurringCandidate? in
        guard values.count >= 2 else { return nil }
        let history = values.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        guard let last = history.last, let currency = codes[last.account], let merchant = merchants[last.note], merchant.count >= 3,
              !["apple com bill", "google", "google play", "покупка", "переказ", "інше"].contains(merchant),
              currency == "UAH" || history.allSatisfy({ $0.sourceMinor != nil && $0.entryCurrency == currency }),
              history.allSatisfy({ value($0) > 0 }) else { return nil }
        let sorted = history.filter { $0.date >= recentCutoff }
        // Utilities, rent and communications change by themselves. A rise is a new tariff only when every earlier
        // amount was practically the same. Otherwise two similar months in a row are just a coincidence.
        let latest = sorted.suffix(6)
        let earlier = latest.dropLast().map(value)
        let tariff = !latest.contains { FinamiRecurringRules.variable($0.category) }
            || (earlier.count >= 2 && difference(earlier.min() ?? 0, earlier.max() ?? 0) <= 0.01)

        // 1. The last three charges are regular and nearly equal. Daily shopping does not qualify.
        func similar() -> FinamiRecurringCandidate? {
            guard sorted.count >= 3 else { return nil }
            let recent = Array(sorted.suffix(3)), days = gaps(recent)
            let monthly = days.allSatisfy { (25...35).contains($0) }
            let weekly = recent.allSatisfy { FinamiRecurringRules.matches($0.category, ["Підписки"]) } && days.allSatisfy { (6...8).contains($0) }
            let first = value(recent[0]), previous = value(recent[1]), amount = value(recent[2])
            if monthly || weekly, recent.allSatisfy({ FinamiRecurringRules.fixed($0.category) }),
               difference(first, previous) <= 0.05, tariff ? difference(amount, previous) <= 0.30 : difference(amount, previous) < 0.05,
               let due = upcoming(recent, monthly ? .month : .day, monthly ? 1 : 7, grace: monthly ? 14 : 4) {
                return .init(id: key, merchant: last.note, account: last.account, currency: currency, amount: amount, previousAmount: previous, next: due.next,
                             count: sorted.count, cadence: monthly ? "month" : "week", operationIDs: recent.map(\.id), billingDay: due.day)
            }
            return nil
        }
        // 2. A bill whose amount changes: exactly one charge in each of the last four months.
        func changing() -> FinamiRecurringCandidate? {
            guard sorted.count >= 4 else { return nil }
            let recent = Array(sorted.suffix(4)), amounts = recent.map(value).sorted()
            let months = recent.compactMap { calendar.dateInterval(of: .month, for: $0.date)?.start }
            let consecutive = months.count == 4 && zip(months, months.dropFirst()).allSatisfy { calendar.date(byAdding: .month, value: 1, to: $0) == $1 }
            let alone = sorted.filter { $0.date >= (months.first ?? now) }.count == 4
            if consecutive, alone, gaps(recent).allSatisfy({ (20...42).contains($0) }), recent.allSatisfy({ FinamiRecurringRules.variable($0.category) }),
               Double(amounts[3]) <= Double(amounts[0]) * 4, let due = upcoming(recent, .month, 1, grace: 14) {
                return .init(id: key, merchant: last.note, account: last.account, currency: currency, amount: (amounts[1] + amounts[2]) / 2, previousAmount: value(recent[2]), next: due.next,
                             count: sorted.count, cadence: "month", operationIDs: recent.map(\.id), variable: true, billingDay: due.day)
            }
            return nil
        }
        if let found = tariff ? similar() ?? changing() : changing() ?? similar() { return found }
        // 3. A yearly payment: no other charges of this shop, about a year apart.
        if history.count <= 3, gaps(history).allSatisfy({ (350...380).contains($0) }), history.allSatisfy({ FinamiRecurringRules.yearly($0.category) }) {
            let previous = value(history[history.count - 2]), amount = value(last)
            if difference(amount, previous) <= 0.30, let due = upcoming(history, .year, 1, grace: 30) {
                return .init(id: key, merchant: last.note, account: last.account, currency: currency, amount: amount, previousAmount: previous, next: due.next,
                             count: history.count, cadence: "year", operationIDs: history.map(\.id), billingDay: due.day)
            }
        }
        return nil
    }.sorted { $0.next == $1.next ? $0.id < $1.id : $0.next < $1.next }
}

struct FinamiReconciliationResult: Equatable {
    let computedAtObservation: Int64
    let reported: Int64
    let laterOperations: Int
    let possibleUnclassified: Int
    var difference: Int64 { reported - computedAtObservation }
}
// Compare the bank amount with the ledger at the same timestamp, not today's balance.
func finamiReconcile(account: Account, operations: [Operation], observedAt: Date, reported: Int64) -> FinamiReconciliationResult {
    let relevant = operations.filter { $0.account == account.id || ($0.kind == .transfer && $0.destination == account.id) }
    let historical = relevant.filter { $0.date <= observedAt }
    let available = CardPosition(net: FinamiLedgerIndex(operations: relevant).balanceAt(account,date:observedAt), limit: account.limit).available
    return .init(computedAtObservation: available, reported: reported, laterOperations: relevant.count - historical.count, possibleUnclassified: historical.filter { $0.requiresReview }.count)
}

// Display only. Raw statement text stays intact for matching and audit.
func finamiMerchantDisplay(_ raw:String) -> String {
    let key=finamiMerchantKey(raw)
    let aliases:[String:String] = ["bolt":"Bolt","uklon":"Uklon","platon uklon":"Uklon","1taxi838":"1Taxi","lifecell":"lifecell","thrash":"THRASH!","torba":"TORBA","avrora":"Аврора","roshen":"ROSHEN","baddi":"Baddi","okrasa":"Okrasa","chill time":"Chill Time","dlyasvoyih":"Для Своїх","nashe pivo":"Наше пиво","barnomertri":"Бар №3","bar bulvar":"Bar Bulvar","smachna pica z soboiu":"Смачна піца з собою","dyadya doner":"Дядя Донер","zoosalon limpopo":"Зоосалон Лімпопо"]
    if let value=aliases[key] {return value}
    return raw
}
