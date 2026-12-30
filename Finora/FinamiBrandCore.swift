import Foundation

// Local identifiers; display only, never used to route money or classify a transfer.
enum FinamiBrand: String, CaseIterable, Identifiable {
    case pumb, mono, privat, abank, spotify, netflix, silpo, atb, youtube, icloud
    case sense, otp, raif, oschad, ukrsib, izibank, appleMusic, appleTV, disney, megogo, sweettv, googleOne, googlePlay, chatgpt, microsoft365, dropbox, adobe, prime, steam, playstation, xbox, kyivstar, vodafone, lifecell, bolt, boltFood, uklon, uber, novaPoshta, rozetka, epicentr, wog, okko, glovo
    // 2026-12-10: popular subscriptions that were missing. Original letter tiles, not official logos.
    case appleServices, claude, telegram, duolingo, canva, notion, deezer, gemini
    var id: String { rawValue }
    var name: String {
        switch self {
        case .pumb: return "ПУМБ"
        case .mono: return "Monobank"
        case .privat: return "ПриватБанк"
        case .abank: return "А-Банк"
        case .spotify: return "Spotify"
        case .netflix: return "Netflix"
        case .silpo: return "Сільпо"
        case .atb: return "АТБ"
        case .youtube: return "YouTube"
        case .icloud: return "iCloud"
        case .sense: return "Sense Bank"
        case .otp: return "ОТП Банк"
        case .raif: return "Райффайзен Банк"
        case .oschad: return "Ощадбанк"
        case .ukrsib: return "UKRSIBBANK"
        case .izibank: return "izibank"
        case .appleMusic: return "Apple Music"
        case .appleTV: return "Apple TV"
        case .disney: return "Disney+"
        case .megogo: return "MEGOGO"
        case .sweettv: return "SWEET.TV"
        case .googleOne: return "Google One"
        case .googlePlay: return "Google Play"
        case .chatgpt: return "ChatGPT"
        case .microsoft365: return "Microsoft 365"
        case .dropbox: return "Dropbox"
        case .adobe: return "Adobe"
        case .prime: return "Amazon Prime"
        case .steam: return "Steam"
        case .playstation: return "PlayStation"
        case .xbox: return "Xbox"
        case .kyivstar: return "Київстар"
        case .vodafone: return "Vodafone"
        case .lifecell: return "lifecell"
        case .bolt: return "Bolt"
        case .boltFood: return "Bolt Food"
        case .uklon: return "Uklon"
        case .uber: return "Uber"
        case .novaPoshta: return "Нова пошта"
        case .rozetka: return "Rozetka"
        case .epicentr: return "Епіцентр"
        case .wog: return "WOG"
        case .okko: return "OKKO"
        case .glovo: return "Glovo"
        case .appleServices: return "Apple"
        case .claude: return "Claude"
        case .telegram: return "Telegram Premium"
        case .duolingo: return "Duolingo"
        case .canva: return "Canva"
        case .notion: return "Notion"
        case .deezer: return "Deezer"
        case .gemini: return "Gemini"
        }
    }
    enum Group: String, CaseIterable { case bank = "Банки", digital = "Цифрові сервіси", daily = "Щоденні покупки та послуги" }
    var group: Group {
        switch self {
        case .pumb, .mono, .privat, .abank, .sense, .otp, .raif, .oschad, .ukrsib, .izibank: return .bank
        case .silpo, .atb, .kyivstar, .vodafone, .lifecell, .bolt, .boltFood, .uklon, .uber, .novaPoshta, .rozetka, .epicentr, .wog, .okko, .glovo: return .daily
        default: return .digital
        }
    }
    var isBank: Bool { group == .bank }
    private var aliases: [String] {
        switch self {
        case .pumb: return ["пумб", "pumb", "fuib"]
        case .mono: return ["monobank", "монобанк", "mono", "моно"]
        case .privat: return ["приватбанк", "приват банк", "privatbank", "privat bank", "приват24", "privat24", "приват"]
        case .abank: return ["а банк", "а банку", "абанк", "a bank", "abank", "àbank"]
        case .spotify: return ["spotify", "спотіфай"]
        case .netflix: return ["netflix", "нетфлікс"]
        case .silpo: return ["silpo", "сільпо", "silpo food"]
        case .atb: return ["atb", "атб"]
        case .youtube: return ["youtube", "ютуб"]
        case .icloud: return ["icloud", "айклауд"]
        case .sense: return ["sense bank", "sense superapp", "сенс банк", "сенс супер апп"]
        case .otp: return ["отп банк", "otp bank", "otp", "отп"]
        case .raif: return ["райффайзен", "raiffeisen", "raif"]
        case .oschad: return ["ощадбанк", "ощад банк", "oschadbank"]
        case .ukrsib: return ["ukrsibbank", "укрсиббанк", "укрсиб банк"]
        case .izibank: return ["izibank", "ізібанк"]
        case .appleMusic: return ["apple music", "епл мюзік"]
        case .appleTV: return ["apple tv", "apple tv plus"]
        case .disney: return ["disney plus", "disney+", "дісней"]
        case .megogo: return ["megogo", "мегого"]
        case .sweettv: return ["sweet tv", "світ тв"]
        case .googleOne: return ["google one"]
        case .googlePlay: return ["google play"]
        case .chatgpt: return ["chatgpt", "openai"]
        case .microsoft365: return ["microsoft 365", "office 365"]
        case .dropbox: return ["dropbox"]
        case .adobe: return ["adobe", "creative cloud"]
        case .prime: return ["amazon prime", "prime video"]
        case .steam: return ["steam", "steamgames"]
        case .playstation: return ["playstation", "ps network"]
        case .xbox: return ["xbox", "game pass"]
        case .kyivstar: return ["київстар", "kyivstar"]
        case .vodafone: return ["vodafone", "водафон"]
        case .lifecell: return ["lifecell", "лайфселл"]
        case .bolt: return ["bolt", "болт"]
        case .boltFood: return ["bolt food", "болт фуд"]
        case .uklon: return ["uklon", "уклон"]
        case .uber: return ["uber", "убер"]
        case .novaPoshta: return ["нова пошта", "nova poshta", "novaposhta"]
        case .rozetka: return ["rozetka", "розетка"]
        case .epicentr: return ["епіцентр", "epicentr", "epicenter"]
        case .wog: return ["wog", "вог"]
        case .okko: return ["okko", "окко"]
        case .glovo: return ["glovo", "глово"]
        // APPLE.COM/BILL is how Apple's own subscriptions appear on a statement; Apple Pay is a way to pay, not a service.
        case .appleServices: return ["apple com bill", "apple one", "app store", "itunes"]
        case .claude: return ["claude ai", "claude", "anthropic"]
        case .telegram: return ["telegram premium", "telegram", "телеграм"]
        case .duolingo: return ["duolingo", "дуолінго"]
        case .canva: return ["canva"]
        case .notion: return ["notion so", "notion"]
        case .deezer: return ["deezer"]
        case .gemini: return ["gemini", "google ai pro"]
        }
    }
    fileprivate static func normalized(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "uk_UA"))
        return folded.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }
    private static let matchAliases: [FinamiBrand: [String]] = Dictionary(uniqueKeysWithValues: allCases.map { brand in
        (brand, brand.aliases.map { " " + normalized($0) + " " })
    })
    func matchesSearch(_ query: String) -> Bool {
        let term = Self.normalized(query)
        return term.isEmpty || Self.normalized(name).contains(term) || (Self.matchAliases[self] ?? []).contains { $0.contains(term) }
    }
    private static let shortBankNames: [FinamiBrand: String] = [
        FinamiBrand.sense: "Сенс", .raif: "Райф", .oschad: "Ощад", .ukrsib: "УкрСиб"
    ].mapValues { " " + normalized($0) + " " }
    static func match(_ value: String, banksOnly: Bool = false, merchantsOnly: Bool = false) -> FinamiBrand? {
        let text = " " + normalized(value) + " "
        var matches = allCases.filter { brand in
            guard (!banksOnly || brand.isBank) && (!merchantsOnly || !brand.isBank) else { return false }
            if banksOnly, let short = shortBankNames[brand], text.contains(short) { return true }
            return (matchAliases[brand] ?? []).contains { text.contains($0) }
        }
        // Explicit Bolt Food identifies a distinct service, not a ride. Other multi-brand strings remain ambiguous.
        if matches.contains(.boltFood) {
            var remainder = text
            for phrase in matchAliases[.boltFood] ?? [] { remainder = remainder.replacingOccurrences(of: phrase, with: " ") }
            if !(matchAliases[.bolt] ?? []).contains(where: { remainder.contains($0) }) {
                matches.removeAll { $0 == .bolt }
            }
        }
        return matches.count == 1 ? matches.first : nil
    }
}

// Local appearance only. These values never take part in statement or account matching.
enum FinamiAccountIcon: Codable, Equatable {
    case automatic
    case bank(String)
    case symbol(String)
    case photo(Data)

    static let namesKey = "finami.icons.customBanks.v1"
    static func key(_ id: String) -> String { "finami.icons.account.v1." + id }
    static func photoKey(_ name: String) -> String { "finami.icons.bank.v1." + FinamiBrand.normalized(name) }
    static func names(_ data: Data) -> [String] { (try? JSONDecoder().decode([String].self, from: data)) ?? [] }
    static func read(_ data: Data) -> Self { (try? JSONDecoder().decode(Self.self, from: data)) ?? .automatic }
    static func load(_ id: String, defaults: UserDefaults = .standard) -> Self {
        read(defaults.data(forKey: key(id)) ?? Data())
    }
    func save(_ id: String, defaults: UserDefaults = .standard) throws {
        if self == .automatic { defaults.removeObject(forKey: Self.key(id)) }
        else { defaults.set(try JSONEncoder().encode(self), forKey: Self.key(id)) }
    }
    static func title(bank: String?, account: String) -> String {
        let value = bank?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? account : value
    }
    static func custom(_ name: String, in names: [String]) -> String? {
        let query = FinamiBrand.normalized(name)
        guard !query.isEmpty else { return nil }
        return names.first { FinamiBrand.normalized($0) == query }
    }
    static func canAdd(_ name: String, to names: [String]) -> Bool {
        !FinamiBrand.normalized(name).isEmpty && name.count <= 64 &&
        custom(name, in: names) == nil && FinamiBrand.match(name, banksOnly: true) == nil
    }
}
