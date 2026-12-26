import Foundation
#if canImport(os)
import os
#else
import Synchronization
#endif

/// 2026-12-15, owner: the inbox shows the event that arrived last at the top. Events queued before this build have no
/// arrival time; they use the time of their queue file, or their payment date. Ties keep one fixed order. Only the
/// screen uses this: the queue itself stays oldest first, the order in which events are processed and saved.
func finamiInboxNewestFirst(_ events: [CapturedPayment]) -> [CapturedPayment] {
    events.sorted { a, b in
        let x = a.receivedAt ?? a.date, y = b.receivedAt ?? b.date
        if x != y { return x > y }
        if a.date != b.date { return a.date > b.date }
        return a.id < b.id
    }
}

// No SMS body, OTP, card number or bank credential is retained by this feature.
struct CapturedPayment: Codable, Identifiable, Equatable, Sendable {
    var id = UUID().uuidString
    var date = Date()
    var account: String
    var currency: String
    var minor: Int64
    let merchant: String
    let source: String
    var incoming: Bool
    var clearPurchase: Bool
    // A + Б (owner, 2026-12-26): money certainly left the card, and nothing says transfer, loan, cash or fee. It is written as an
    // expense at once, although the text does not name a purchase. nil in events queued by an older build.
    var plainDebit: Bool? = nil
    // Such a text names no shop at all, so an answer given to one of them says nothing about the next.
    var shopUnknown: Bool? = nil
    // The name is only the text after the sum, and it can be a person or a purpose («Іван Тестовий», «за послуги»). It is shown, but
    // earlier answers about it never choose a category by themselves.
    var shopGuessed: Bool? = nil
    // «Оплату 100 грн скасовано» (owner, 2026-12-26: a taxi blocks the money and gives it back). It is never a payment itself: it only
    // finds the recorded debit. Without one it leaves the queue.
    var cancelled: Bool? = nil
    // The text names a return, so the debit is looked for among a week and not a day.
    var returned: Bool? = nil
    // Optional for decoding events from Preview 4. Contains no raw SMS text.
    var messageFingerprint: String? = nil
    var cardSuffix: String? = nil
    var bankHint: String? = nil
    var ambiguousCard: Bool? = nil
    var reportedAvailable: Int64? = nil
    // Only an explicit income label is retained, never the original message.
    var incomeHint: Bool? = nil
    // The fields below mark events that need a person. Such events are never posted automatically.
    // No usable amount: minor stays 0 until the amount is entered during review.
    var amountMissing: Bool? = nil
    // Short received amount such as "10.00 EUR". Shown as a hint, never read as money again.
    var amountHint: String? = nil
    // A number without a currency takes the currency of the chosen account.
    var currencyAssumed: Bool? = nil
    // The text does not say whether the money was debited or credited.
    var directionUnknown: Bool? = nil
    // The account found from the message itself. Only this account may receive the reported balance, whatever
    // account a person or an earlier answer chooses for the operation later.
    var balanceAccount: String? = nil
    // One-way hash of the words of a bank message, without any digit. Finds earlier answers to similar messages.
    var templateKey: String? = nil
    // The unresolved Wallet card key. Set only while the event is being reviewed, never written to the queue.
    var walletKey: String? = nil
    // When the message or Wallet payment reached Finami: set once when the event is made, kept by the queue unchanged.
    // Unlike date, which is the time of the payment itself, it orders the inbox. Events queued by an older build decode
    // as nil, like rules below; the queue scan then uses the time of their file.
    var receivedAt: Date? = Date()
    // Which rules marked this event. Events queued by an older build decode as nil and always need a person.
    // Older queued amounts may include card digits. Keep them for review, never post them automatically.
    static let currentRules = 110
    var rules: Int? = CapturedPayment.currentRules
    // The balance reported by the bank is in the old currency, so it cannot follow the event into another one.
    mutating func changeCurrency(to code: String) {
        guard currency != code else { return }
        currency = code
        reportedAvailable = nil
    }
}
enum CaptureError: LocalizedError {
    case invalid, invalidWalletAmount, invalidWalletCurrency, invalidWalletAccount, unsafeMessage, nonPayment, ambiguous, storage
    var errorDescription: String? {
        switch self {
        case .invalid: return "Некоректна сума, валюта або код рахунку / Invalid amount, currency or account code."
        case .invalidWalletAmount: return "Apple Pay: сума відсутня, непозитивна або некоректна. Перевірте змінну Сума в Shortcuts."
        case .invalidWalletCurrency: return "Apple Pay: підтримуються лише валюти UAH та USD. Перевірте поле Валюта."
        case .invalidWalletAccount: return "Apple Pay: відсутній код рахунку. Перевірте прив’язку картки."
        case .unsafeMessage: return "Це не платіж або повідомлення містить код безпеки / Not a payment or contains a security code."
        case .nonPayment: return "Не знайдено ознак платежу. Перевірте заголовок і текст сповіщення."
        case .ambiguous: return "Не вдалося однозначно визначити суму та валюту. Додайте вручну / Ambiguous amount or currency; add manually."
        case .storage: return "Не вдалося прочитати локальну чергу / Cannot read local inbox."
        }
    }
}
// MARK: - Reading amounts

// Every pattern is a single-line literal with a bounded look-behind, as ICU requires.
// Tests/check-build107-capture.sh covers them; keep new bank formats there as synthetic samples.
private enum CapturePattern {
    // 1 234,56 · 1,234.56 · 1.234,56 · 1234.56. Digits of a card mask ("4*35 500.00", "x123 100", "ХХХХ12 100") never join the amount.
    static let number = #"(?:(?<![*•●xXхХ])\d{1,3}(?:[ '’]\d{3})+(?:[.,]\d{1,2})?|\d{1,3}(?:,\d{3})+\.\d{1,2}|\d{1,3}(?:\.\d{3})+,\d{1,2}|\d+(?:[.,]\d{1,2})?)"#
    static let currency = #"(?:UAH|USD|грн\.?|гривень|гривні|hrn\.?|₴|US\$|\$)"#
    // A time ("12:30 500 грн") or a date never joins the amount either.
    static let amountFirst = #"(?i)(?<![\d.,])(?<!\d[/:-])([+-]?)(\#(number))\s*(\#(currency))(?![\p{L}\d])"#
    static let currencyFirst = #"(?i)(?<![\p{L}\d])([+-]?)(\#(currency))\s*([+-]?)\s*(\#(number))(?![\p{L}\d]|[.,/:-]\d)"#
    static let foreignAmount = #"(?i)(?<![\p{L}\d.,])\d[\d .,]{0,14}(?:EUR|PLN|GBP|CHF|CZK|TRY|RON|HUF|€|£|zł|₺)(?!\p{L})|[€£₺]\s?\d"#
    static let walletAmount = #"^([+-]?)\s*([\p{L}\p{Sc}.]{0,8})\s*([+-]?)\s*(\d(?:[\d .,'’]*\d)?)\s*([\p{L}\p{Sc}.]{0,8})$"#

    // Reference amounts next to their label. They are never the operation itself.
    // The currency is required and a card mask may not stand in between ("Баланс картки *1234 500 грн").
    static let gap = #"[^\d+.;|*•●…-]{0,24}"#
    static let money = #"(?:\#(currency)\s*[+-]?\#(number)|[+-]? ?\#(number)\s*\#(currency)(?![\p{L}\d]))"#
    static let balance = #"(?:баланс\p{L}{0,3}|бал\.|залиш(?:ок|ку|ком|илось|илося)|доступно|доступн(?:ий|а|і) (?:залишок|сума|кошти|ліміт|баланс)|кредитний ліміт|кред\.? ?ліміт|остаток|balance|bal\.|available|dostupno|zal[iy]shok|ostatok)"#
    static let balanceLabel = #"(?i)(?<!\p{L})\#(balance)(?!\p{L})"#
    static let balanceAmount = #"(?i)(?<!\p{L})\#(balance)(?!\p{L})\#(gap)\#(money)(?![\p{L}\d]|[.,/:-]\d)"#
    static let rate = #"(?i)(?<!\p{L})(?:курс\p{L}{0,3}|rate|kurs)(?!\p{L})\#(gap)\#(money)"#
    static let freeOfCharge = #"(?i)(?<!\p{L})(?:без комісії|(?:комісі\p{L}{1,2}|commission|fee|komis\p{L}{1,4})(?!\p{L})\#(gap)0(?:[.,]0{1,2})?(?:\s*\#(currency))?(?![\p{L}\d]|[.,]\d))"#
    static let sideAmount = #"(?i)(?<!\p{L})(?:комісі\p{L}{1,2}|кешб[еє]к\p{L}{0,3}|бонус\p{L}{0,3}|ліміт\p{L}{0,3}|борг\p{L}{0,2}|заборгован\p{L}{1,5}|commission|fee|cash ?back|bonus|limit|debt|komis\p{L}{1,4})(?!\p{L})\#(gap)\#(money)(?![\p{L}\d]|[.,/:-]\d)"#

    // Operation words, matched in lowercased text. Latin words must stand alone: "coffee" is not a fee.
    static let planned = #"(?<!\p{L})(?:(?:буде|будуть|очікується|очікуються|заплановано|запланован(?:а|ий|е|і)) (?:списан\p{L}{1,3}|оплат\p{L}{1,2}|оплачен\p{L}{1,2}|покупк\p{L}{1,2}|зарахован\p{L}{1,2}|зарахуван\p{L}{1,2}|нарахован\p{L}{1,2})|(?:оплата|покупка|купівля|сплата|списання|зарахування|повернення) (?:буде|відбудеться|очікується|запланован(?:а|е|о))(?: \p{L}+)?|(?:purchase|payment|debit|refund) (?:will be|is scheduled|scheduled)(?: \p{L}+)?|(?:scheduled|upcoming) (?:purchase|payment|debit|refund)|(?:oplata|pokupka) bude(?: \p{L}+)?)(?!\p{L})"#
    static let debit = #"покупка|купівля|оплата|сплачено|списання|списано|(?<!\p{L})(?:оплачено|сплата|зняття|витрата|purchase|payment|repayment|paid|spent|withdrawal|debited|debit(?! card)|oplata|oplacheno|splacheno|splata|pokupka|kup[iy]vl(?:ya|ia|ja)|sp[iy]san(?:o|nya|nia|nja|ie)|zn(?:ya|ia|ja)tt(?:ya|ia|ja))(?!\p{L})"#
    static let credit = #"зарахування|зараховано|надходження|поповнення|поповнено|повернення|(?<!\p{L})(?:отримано|нараховано|credited|received|refund(?:s|ed)?|zara(?:h|kh)uvann(?:ya|ia|ja)|zara(?:h|kh)ovano|nad(?:h|kh)odzhenn(?:ya|ia|ja)|popovnenn(?:ya|ia|ja)|popovneno|povernenn(?:ya|ia|ja))(?!\p{L})"#
    static let movement = #"переказ|перерахуван|(?<!\p{L})(?:transfer|perekaz|perevod)(?!\p{L})"#
    static let purchase = #"покупка|купівля|оплата|сплачено|(?<!\p{L})(?:оплачено|purchase|paid|oplata|oplacheno|splacheno|pokupka|kup[iy]vl(?:ya|ia|ja))(?!\p{L})"#
    static let notPurchase = #"переказ|перерахуван|погашення|готівк|кредит|комісі|авторизаці|заблокован|позик|зняття|(?<!\p{L})(?:transfer\p{L}{0,4}|repay\p{L}{0,6}|withdraw\p{L}{0,4}|atm|loans?|commission|fees?|authori[sz]\p{L}{0,6}|hold|perekaz|perevod|pogashenn(?:ya|ia|ja)|[gh]otivk\p{L}{0,3}|kredyt\p{L}{0,4}|komis\p{L}{1,4}|zn(?:ya|ia|ja)tt(?:ya|ia|ja))(?!\p{L})"#
    // A masked credit-card label does not make a normal purchase a credit repayment.
    static let cardLabel = #"(?:(?:кредитн|дебетов)\p{L}{1,3} )?(?:карт\p{L}{1,4}|рахун\p{L}{2,4})\s*(?::\s*[•*●… .\d]+|:?\s*[•*●xх…]+\s*\d{4})"#

    // The bank gave the money back or never took it.
    static let cancelled = #"(?i)(?<!\p{L})(?:скасован(?:о|а|ий|і)|скасування|анульован(?:о|а|ий|і)|анулювання|сторно(?:вано)?|розблокован(?:о|а|і)|cancell?ed|reversed|reversal|voided|skasovan[oa]|skasuvann(?:ya|ia|ja))(?!\p{L})"#
    static let returned = #"(?i)(?<!\p{L})(?:повернен(?:ня|о)|refund(?:s|ed)?|povernenn(?:ya|ia|ja)|poverneno)(?!\p{L})"#

    // «Не скасовано», «буде скасовано», «запит на скасування»: the cancellation itself has not happened.
    static let cancelDenied = #"(?i)(?<!\p{L})(?:не|ні|неможлив\p{L}*|буд(?:е|уть)|може|можна|можливо|запит\p{L}*|заявк\p{L}*|відхилен\p{L}*|якщо|not|cannot|will|may|if|request\p{L}*|pending|ne|bude|nemozhlyv\p{L}*)(?!\p{L})"#

    // «Для скасування зверніться до банку» is advice, and «підписку скасовано» is not about the payment beside it.
    private static let subscription = #"(?:підписк|автоплат|автоспис|автопродовж|subscription|auto-?(?:pay|renew))\p{L}*"#
    static let cancelAdvice = #"(?i)(?<!\p{L})(?:для|щоб|to)\s+(?:\p{L}+\s+)?(?:скасув|анулюв|cancel|skasuv)\p{L}*[^.!?;\n\d*]*"#
    static let cancelledSubscription = #"\#(cancelled)\s+(?:(?!оплат|плат|списан|операц|покупк)\p{L}+\s+)?\#(subscription)|(?<!\p{L})\#(subscription)(?:\s+[\p{L}\d]+){0,2}\s+\#(cancelled)"#
    static let subscriptionPayment = #"(?i)(?<!\p{L})(?:оплат|плат[іе]ж|списан|операці|покупк|payment)\p{L}*\s+(?:\p{L}+\s+)?\#(subscription)"#
    // A later payment. Its own sentence after the sum («Наступний платіж 5 січня») does not stop the payment itself.
    static let later = #"(?i)(?<!\p{L})(?:наступн|майбутн|upcoming|next)\p{L}*"#

    // Security codes and operations that did not happen.
    static let bankNameOTP = #"(?<![\p{L}\d])otp[ -]?(?:bank|банк)"#
    static let refused = #"одноразов|код підтвердж|код подтвержд|код авторизац|код для|код операції|пароль|не повідомляйте|не передавайте|не сообщайте|відхилен|отклон[её]н|неуспіш|скасован|отмен[её]н|відмов|отказано|недостатньо коштів|недостаточно средств|не вдал|не проведен|не виконан|не списан|не ?сплачен|не ?оплачен|(?<!\p{L})не (?:(?:була?|було|були) )?(?:здійсн|пройш|відбул|прийнят|проведен|виконан|списан|сплачен|оплачен)|анульован|verification code|security code|password|one-time|declined|rejected|failed|cancell?ed|(?<!\p{L})(?:voided|unsuccessful|not (?:been )?(?:completed|paid|processed|charged|debited))(?!\p{L})|insufficient funds|(?<!\p{L})(?:parol|odnoraz|kod (?:pidtv|avtor|dl)|vidkhyl|vidhyl|vidmov|skasov|nedostatn|ne (?:bula )?(?:zd[iy]{1,2}sn|pro[iy]shl|v[iy]dbul|proveden|vykonan)|ne povidoml|ne peredav)|(?<![\p{L}\d])otp|(?<![\p{L}\d])3-?ds(?![\p{L}\d])|3-?d[ -]?secure|(?<![\p{L}\d])(?<!mcc[ -])(?:код|code|kod|пін|pin|cvv2?|cvc2?)(?![\p{L}\d])\s*[№#=:-]?\s*\d{4,8}(?!\d)"#

    // Automatic posting needs proof that the purchase is finished. A list of bad words can never be complete, so every
    // word about the operation must be one of these. Any other wording goes to review. "рахунок" alone may be a bill.
    static let settledWord = #"^(?:uah|usd|us|грн|гривень|гривні|hrn|оплата|покупка|купівля|оплачено|сплачено|списано|списання|успішн(?:о|а|ий)|проведен(?:о|а)|виконан(?:о|а)|здійснен(?:о|а)|підтверджен(?:о|а)|завершен(?:о|а)|карт(?:ка|ки|ці|ку|кою)|рахун(?:ку|ка|ком)|кредитн(?:а|ої|ій|у|ою)|дебетов(?:а|ої|ій|у|ою)|товарів|послуг|сум(?:а|у|і)|дата|час|термінал|інтернет|mcc|код|[аaвузіо]|на|із|зі|та|об|apple|google|pay|visa|mastercard|банк|bank|пумб|pumb|отп|otp|приват|приватбанк|privatbank|monobank|монобанк|abank|purchase|paid|payment|card|account|credit|debit|amount|date|time|success(?:ful|fully)|completed|approved|confirmed|with|by|at|in|on|from|of|the|your|and|oplata|oplacheno|splacheno|pokupka|kup[iy]vl(?:ya|ia|ja)|uspishno|kartk(?:a|y|oyu|oiu))$"#
    // Only a label with its mask describes a card. "Рахунок:" without one may be a bill, so the word stays in the check.
    // Share the prefix between amount extraction and the auto-post guard. Dots separated from
    // the suffix need a card label or leading digits, so "Оплата… 100 грн" keeps its amount.
    static let maskPrefix = #"(?<![\p{L}\d])(?:\d{0,6}[*•●xх]+|(?:\d{1,6}|(?:карт\p{L}{0,4}|рахун\p{L}{2,4}|card|account)\s*:?\s*)(?:…|\.{2,}))"#
    static let cardMask = #"(?i)(?:\#(maskPrefix)\s?|(?<![\p{L}\d])(?:…|\.{2,}))\d{1,4}(?!\d)"#
    static let unclearMask = #"(?i)\#(maskPrefix)\s\d{1,4}\s+\d"#
    // A sign standing apart from the digits ("Оплата + 100 грн").
    // Also before a currency sign: "+ ₴100", "+ UAH 100".
    static let loosePlus = #"(?i)\+\s*(?:\#(currency)\s*)?\d"#
    static let looseMinus = #"(?i)(?<![\d+-])-(?:\s+|\s*\#(currency)\s*)\d"#
    static let maskedCard = #"(?:(?:кредитн|дебетов)\p{L}{1,3} )?(?:карт\p{L}{1,4}|рахун\p{L}{2,4})\s*:?\s*(?:[•*●xх…]+|\.{2,})\s*\d{4}(?!\d)"#
    // Checked in the whole text as well: a status may hide where the shop name is expected.
    static let unsettled = #"(?<!\p{L})(?:не|ні|буд(?:е|уть)|відбудеться|очіку\p{L}+|запланован\p{L}+|планов\p{L}+|обробк\p{L}+|обробц\p{L}+|обробля\p{L}+|нагад\p{L}+|підтверд(?:іть|ьте|ити|ження)|потрібн\p{L}+|необхідн\p{L}+|завтра|помилк\p{L}+|неможлив\p{L}+|незаверш\p{L}+|непідтвердж\p{L}+|нездійсн\p{L}+|зупин\p{L}+|призупин\p{L}+|відклад\p{L}+|відкликан\p{L}+|до сплати|рахунок (?:на|до|за)|холд\p{L}*|утриман\p{L}*|утриму\p{L}+|(?:за)?блокован\p{L}*|(?:за)?блокуван\p{L}+|резерв\p{L}*|зарезерв\p{L}*|преавториз\p{L}+|авторизаці\p{L}+|через \d+ ?(?:хв|год|дн|день|тиж|міс)\p{L}*|планує\p{L}*|спише\p{L}+|спишуть|запит\p{L}*|заморож\p{L}+|скасу\p{L}+|опрацюван\p{L}+|hold|on hold|pre-?auth\p{L}*|authori[sz]\p{L}+|reserved|blocked|kholdy?|zablokovan\p{L}*|rezerv\p{L}*|ne|bude|budut|ochiku\p{L}+|zaplan\p{L}+|pomylk\p{L}+|zavtra|not|never|cannot|will|pending|processing|scheduled|upcoming|reminder|unpaid|unconfirmed|unsettled|expired|reversed|reversal|estimated|awaiting|requested)(?!\p{L})|(?<=\p{L})n['’]t(?!\p{L})"#

    // An offer or an advertisement is not an operation, even with a sum in it.
    static let offer = #"(?i)%|https?:|www\.|!|(?<!\p{L})(?:акці|знижк|розпродаж|промокод|пропозиц|подару|вигра|приз|розіграш|оформ|отримай|запрос|запрош|замов|купуй|плати(?!\p{L})|встигн|лише|тільки|всього за|від|до|під|тариф|вартіст|ціна|нагаду|рахунок на оплат|до сплати|заборгован|борг|ліміт|кредит\p{L}{0,3}|sale|offer|promo|discount|win|up to|from)"#

    // Signs of a card operation, used only when the text has no single clear operation word.
    static let shortMask = #"(?<![\p{L}\d])(?:\d\*\d{2}(?!\d)|[*•●]+\s?\d{4}(?!\d))"#
    static let time = #"(?<![\d:])(?:[01]?\d|2[0-3]):[0-5]\d(?!\d)"#
}
@available(macOS 13, *)
private final class CaptureRegexCache: Sendable {
    static let shared = CaptureRegexCache()
    #if canImport(os)
    private let compiled = OSAllocatedUnfairLock(initialState: [String: NSRegularExpression]())
    #else
    private let compiled = Mutex([String: NSRegularExpression]())
    #endif

    // Only pattern literals reach the cache, never message text, so it stays small and holds nothing private.
    func regex(_ pattern: String) -> NSRegularExpression? {
        compiled.withLock { expressions in
            if let ready = expressions[pattern] { return ready }
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
            expressions[pattern] = regex
            return regex
        }
    }
}
private func captureRegex(_ pattern: String) -> NSRegularExpression? {
    // Command-line tests can target older macOS versions than the app's supported platforms.
    if #available(macOS 13, *) { return CaptureRegexCache.shared.regex(pattern) }
    return try? NSRegularExpression(pattern: pattern)
}
private func captureHas(_ pattern: String, in text: String) -> Bool {
    captureRegex(pattern)?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
}
// The separator keeps the remaining parts apart, so they cannot merge into a new amount or merchant.
private func captureStrip(_ pattern: String, from text: String) -> String {
    guard let regex = captureRegex(pattern) else { return text }
    return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " | ")
}
private func captureMatches(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
    captureRegex(pattern)?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
}
private func captureGroup(_ match: NSTextCheckingResult, _ index: Int, in text: String) -> String {
    Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
}
// Banks mix in invisible direction marks, a typographic minus and a Latin "i" inside Ukrainian words.
// The reader sees ordinary text, so the parser should too. Fingerprints keep using the original text.
func finamiCaptureReadable(_ text: String) -> String {
    let visible: String.UnicodeScalarView = text.unicodeScalars.filter { $0.properties.generalCategory != .format }
    return String(visible)
        .replacingOccurrences(of: "−", with: "-")
        .replacingOccurrences(of: #"(?<=[а-яєіїґА-ЯЄІЇҐ])i|i(?=[а-яєіїґ])"#, with: "і", options: .regularExpression)
        .replacingOccurrences(of: #"(?<=[А-ЯЄІЇҐ])I|I(?=[А-ЯЄІЇҐ])"#, with: "І", options: .regularExpression)
}
// An unknown sign stays unknown instead of silently becoming hryvnias.
func finamiCurrencyCode(_ raw: String) -> String? {
    let token = raw.uppercased().filter { !$0.isWhitespace && !".()".contains($0) }
    switch token {
    case "₴", "ГРН", "ГРИВНЯ", "ГРИВНІ", "ГРИВЕНЬ", "HRN", "UAH", "980": return "UAH"
    case "$", "US$", "USD", "840": return "USD"
    case "€", "EUR", "ЄВРО", "978": return "EUR"
    case "£", "GBP", "826": return "GBP"
    case "ZŁ", "PLN", "985": return "PLN"
    default: return token.count == 3 && token.allSatisfy { $0.isASCII && $0.isLetter } ? token : nil
    }
}
struct FinamiCaptureAmount: Equatable {
    let minor: Int64?   // nil: the number cannot be read as money without guessing
    let currency: String
    let sign: Int       // -1, 0 or 1, exactly as written
}
func finamiCaptureAmounts(_ text: String) -> [FinamiCaptureAmount] {
    struct Found { let range: NSRange; let number: NSRange; let amount: FinamiCaptureAmount }
    func found(_ pattern: String, signs: [Int], number: Int, currency: Int) -> [Found] {
        captureMatches(pattern, in: text).map { match in
            let sign = signs.map { captureGroup(match, $0, in: text) }.joined()
            let code = finamiCurrencyCode(captureGroup(match, currency, in: text)) ?? "UAH"
            let amount = FinamiCaptureAmount(minor: finamiAmountMinor(captureGroup(match, number, in: text)), currency: code,
                                             sign: sign.contains("-") ? -1 : sign.contains("+") ? 1 : 0)
            return Found(range: match.range, number: match.range(at: number), amount: amount)
        }
    }
    // "125 ₴ 40" and "₴125 40" share the sign with a neighbouring number, so the more frequent style wins.
    let after = found(CapturePattern.amountFirst, signs: [1], number: 2, currency: 3)
    let before = found(CapturePattern.currencyFirst, signs: [1, 3], number: 4, currency: 2)
    let main = after.count >= before.count ? after : before
    let other = after.count >= before.count ? before : after
    let separate = other.filter { item in
        !main.contains { $0.range.location < item.range.location + item.range.length && item.range.location < $0.range.location + $0.range.length }
    }
    return main.map { item -> FinamiCaptureAmount in
        // One number between two different currencies: "UAH 125.50 USD".
        let conflict = other.contains { $0.number.location == item.number.location && $0.amount.currency != item.amount.currency }
        return conflict ? FinamiCaptureAmount(minor: nil, currency: item.amount.currency, sign: item.amount.sign) : item.amount
    } + separate.map(\.amount)
}
// exact is false when the amount was repeated or other labelled amounts had to be left out.
private func captureOperationAmount(_ operation: String) -> (amount: FinamiCaptureAmount, exact: Bool)? {
    func single(_ amounts: [FinamiCaptureAmount]) -> FinamiCaptureAmount? {
        guard let first = amounts.first, amounts.allSatisfy({ $0.minor == first.minor && $0.currency == first.currency }) else { return nil }
        let signs = Set(amounts.map(\.sign).filter { $0 != 0 })
        guard signs.count <= 1 else { return nil }
        return FinamiCaptureAmount(minor: first.minor, currency: first.currency, sign: signs.first ?? 0)
    }
    let all = finamiCaptureAmounts(operation)
    if let amount = single(all) { return (amount, all.count == 1) }
    if let amount = single(finamiCaptureAmounts(captureStrip(CapturePattern.sideAmount, from: operation))) { return (amount, false) }
    return nil
}

// MARK: - Apple Pay

func captureWallet(amount: Double, merchant: String, account: String, currency: String) throws -> CapturedPayment {
    let code = finamiCurrencyCode(currency) ?? ""
    guard !account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CaptureError.invalidWalletAccount }
    guard ["UAH", "USD"].contains(code) else { throw CaptureError.invalidWalletCurrency }
    guard amount.isFinite, amount > 0, amount <= 10_000_000_000,
          let minor = bankMinor(String(amount)), minor > 0 else { throw CaptureError.invalidWalletAmount }
    return CapturedPayment(account:account.trimmingCharacters(in:.whitespacesAndNewlines),currency:code,minor:minor,merchant:String(bankRedact(merchant).prefix(160)),source:"Apple Pay",incoming:false,clearPurchase:true)
}
// Shortcuts passes the Wallet amount as text in the iPhone's region format: "125,50 ₴", "UAH 125.50", "€10.00".
// minor is nil without a usable positive amount, currency is nil for a bare number.
func finamiWalletAmount(_ raw: String) -> (minor: Int64?, currency: String?) {
    let text = finamiCaptureReadable(bankClean(raw))
    // Only the exact format is money. "not paid 125 UAH" or "125 UAH (estimated)" may not be a payment at all.
    guard let match = captureMatches(CapturePattern.walletAmount, in: text).first else { return (nil, nil) }
    let signs = [2, 5].map { captureGroup(match, $0, in: text) }.filter { !$0.isEmpty }
    let currencies = Set(signs.map { finamiCurrencyCode($0) ?? $0.uppercased() })
    guard currencies.count <= 1 else { return (nil, nil) }
    // A written sign may mean a refund, so a person decides.
    let signed = !(captureGroup(match, 1, in: text) + captureGroup(match, 3, in: text)).isEmpty
    let token = captureGroup(match, 4, in: text)
    if token.contains(where: { $0.isWhitespace || $0 == "'" || $0 == "’" }) {
        // Only genuine three-digit grouping; "1 2" must not become 12.
        guard captureHas(#"^\d{1,3}(?:[ '’]\d{3})+(?:[.,]\d{1,2})?$"#, in: token) else { return (nil, currencies.first) }
    }
    // The Wallet field must describe exact cents. Accept padded zeros, never round a purchase.
    if let separator = token.lastIndex(where: { $0 == "," || $0 == "." }) {
        let fraction = token[token.index(after: separator)...]
        if fraction.count > 3 && fraction.dropFirst(2).contains(where: { $0 != "0" }) {
            return (nil, currencies.first)
        }
    }
    guard !signed, let minor = finamiAmountMinor(token), minor > 0 else { return (nil, currencies.first) }
    return (minor, currencies.first)
}
/// The value after an exact "Сума:" or "Amount:" label, otherwise the whole text.
private func finamiWalletField(_ text: String) -> String {
    guard let match = captureMatches(#"(?i)^(?:сума|amount)\s*:\s*(.+)$"#, in: text).first else { return text }
    return captureGroup(match, 1, in: text)
}
/// The sign written on a Wallet amount, also apart from the digits ("+ 125 ₴", "Сума: +125,50 ₴"): -1, 0 or 1.
private func finamiWalletSign(_ text: String) -> Int {
    let field = finamiWalletField(text)
    guard let match = captureMatches(CapturePattern.walletAmount, in: field).first else { return 0 }
    let written = captureGroup(match, 1, in: field) + captureGroup(match, 3, in: field)
    return written.contains("-") ? -1 : written.contains("+") ? 1 : 0
}
// A hint is rebuilt from one amount and a known currency. The received text itself is never stored.
private let captureHintCurrencies: Set<String> = ["UAH", "USD", "EUR", "PLN", "GBP", "CHF", "CZK", "TRY", "RON", "HUF", "BGN", "SEK", "NOK", "DKK", "CAD", "AUD", "JPY", "CNY", "GEL", "MDL", "ILS", "AED", "EGP", "THB", "KZT", "ARS"]
private func captureHintText(_ minor: Int64, _ currency: String) -> String {
    let cents = minor % 100
    return String(minor / 100) + (cents < 10 ? ".0" : ".") + String(cents) + " " + currency
}
// A bank may show the debit and the price in either order. The pair is a hint only.
// Neither amount nor an inferred exchange rate is posted before review.
private func capturePurchasePair(_ text: String) -> (currency: String, hint: String)? {
    guard text.contains("("), text.contains(")") else { return nil }
    let pattern = #"(?i)(?<![\p{L}\d.,])(\#(CapturePattern.money))\s*\(\s*(\#(CapturePattern.money))\s*\)"#
    guard let match = captureMatches(pattern, in: text).first else { return nil }
    let pair = captureGroup(match, 0, in: text)
    guard !captureHas(#"\d(?:[ -]?\d){8,}"#, in: pair) else { return nil }
    let all = finamiCaptureAmounts(text)
    guard all.count == 2, all.allSatisfy({ $0.minor != nil }),
          let a = finamiCaptureAmounts(captureGroup(match, 1, in: text)).first,
          let b = finamiCaptureAmounts(captureGroup(match, 2, in: text)).first,
          a.currency != b.currency, let first = a.minor, first > 0, let second = b.minor, second > 0,
          all.contains(a), all.contains(b) else { return nil }
    return (a.currency, captureHintText(first, a.currency) + " (" + captureHintText(second, b.currency) + ")")
}
private func captureAmountHint(_ text: String) -> String? {
    // A long digit group may be a card or account number; its last digits must not look like an amount.
    guard text.count <= 64, !captureHas(#"\d(?:[ -]?\d){8,}"#, in: text) else { return nil }
    // On reopening the queue, accept only the two canonical values, never other notification text.
    if let pair = capturePurchasePair(text), pair.hint == text { return pair.hint }
    // Parse the sign only for display. Signed Wallet values still require a human decision.
    // The bank-message fallback below knows only UAH and USD, while Wallet also sends EUR, PLN, etc.
    let field = finamiWalletField(text)
    let writtenSign = finamiWalletSign(field)
    let unsigned = writtenSign == 0 ? field : field.filter { $0 != "+" && $0 != "-" }
    let exact = finamiWalletAmount(unsigned)
    if let minor = exact.minor, let currency = exact.currency {
        guard captureHintCurrencies.contains(currency) else { return nil }
        return (writtenSign < 0 ? "-" : writtenSign > 0 ? "+" : "") + captureHintText(minor, currency)
    }
    let labelled = finamiCaptureAmounts(text)
    guard labelled.count == 1, let amount = labelled.first, let minor = amount.minor, minor > 0 else { return nil }
    // A written sign may mean a refund: the person sees it as it came, also when it stands apart ("+ 125 ₴").
    let sign = amount.sign != 0 ? amount.sign : writtenSign
    return (sign < 0 ? "-" : sign > 0 ? "+" : "") + captureHintText(minor, amount.currency)
}
// Dedicated Shortcuts amount field: allow only one exact, anchored amount label.
// Never extract a number from arbitrary notification text or a failed-payment sentence.
func finamiWalletTextField(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let text = finamiCaptureReadable(bankClean(raw))
    let amount = finamiWalletField(text)
    guard amount != text else { return text }
    return finamiWalletAmount(amount).minor != nil ? amount : text
}

// Wallet has already confirmed the payment, so nothing here may drop it. Community reports show blank
// merchants and zero amounts; such an event waits in the inbox until its amount is entered by hand.
func finamiWalletPayment(amount: String?, merchant: String?, account: String?, currency: String?) -> CapturedPayment {
    let received = finamiCaptureReadable(bankClean(amount ?? ""))
    let declared = bankClean(currency ?? "")
    let parsed = finamiWalletAmount(received)
    // The currency written next to the amount wins over the fixed field of the shortcut.
    let code = parsed.currency ?? (declared.isEmpty ? nil : finamiCurrencyCode(declared) ?? declared.uppercased())
    let supported = code == "UAH" || code == "USD"
    let usable = supported || code == nil ? parsed.minor : nil
    let accountCode = bankClean(account ?? "")
    var event = CapturedPayment(account: accountCode.isEmpty ? "wallet:unresolved" : accountCode,
                                currency: code == "USD" ? "USD" : "UAH", minor: usable ?? 0,
                                merchant: String(bankRedact(merchant ?? "").prefix(160)), source: "Apple Pay",
                                incoming: false, clearPurchase: supported && usable != nil)
    if !supported { event.currencyAssumed = true }
    // "+125,50 ₴" may be a refund and "-125,50 ₴" a purchase: a person picks the direction, never the sign alone.
    if finamiWalletSign(received) != 0 { event.directionUnknown = true }
    if usable == nil {
        event.amountMissing = true
        // "Сума: + 125 ₴" already names its currency; adding the shortcut's one would hide the sign.
        let written = parsed.currency ?? finamiWalletAmount(finamiWalletField(received)).currency
        event.amountHint = captureAmountHint(written == nil && !declared.isEmpty ? received + " " + declared : received)
    }
    return event
}
// A purchase in another currency is debited at the bank's rate, which the notification does not contain.
// Ask for the debited amount instead of converting it. A bare number is already in the card's currency.
func finamiCaptureInAccountCurrency(_ event: CapturedPayment, code: String) -> CapturedPayment {
    guard event.currency != code else { return event }
    var local = event
    local.changeCurrency(to: code)
    if event.currencyAssumed != true && event.amountMissing != true {
        local.amountHint = captureHintText(event.minor, event.currency)
        local.minor = 0
        local.amountMissing = true
        local.clearPurchase = false
    }
    return local
}

// MARK: - Bank messages

// Shortcuts may expose the notification title and body separately.
func captureBankNotification(title: String?, body: String, account: String) throws -> CapturedPayment {
    let header = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return try captureMessage(header.isEmpty ? body : header + "\n" + body, account: account)
}
// Conservative recognition of explicit income headings. Generic deposits, transfers,
// loan funds and advertising remain unclassified (or rejected). No automatic posting.
func finamiExplicitIncome(_ text: String) -> Bool {
    let lower = bankClean(text).lowercased()
    let label = #"^(?:(?:зарахування|надходження|зараховано|credited|received)\s*[:–—-]?\s*)?(?:зарплата|заробітна плата|salary|кешбек|cashback|пенсія|виплата винагороди|нарахування відсотків|дохід)(?=\s|:|$)"#
    guard lower.range(of: label, options: .regularExpression) != nil else { return false }
    return !["повернення", "refund", "поповнення", "поповнено", "переказ", "transfer", "погашення", "видача кредиту", "кредитні кошти", "доступний кешбек", "можливий кешбек", "до ", "бонус за", "отримайте", "нарахуємо", "очікується"].contains { lower.contains($0) }
}
// Security codes and operations that did not happen must never become a payment, whatever else the text says.
func finamiCaptureRefused(_ text: String) -> Bool {
    // OTP Bank is a bank; a separate "OTP" is a one-time password.
    let lower = text.lowercased().replacingOccurrences(of: CapturePattern.bankNameOTP, with: "банк", options: .regularExpression)
    return captureHas(CapturePattern.refused, in: lower)
}
// True only when every word about the operation is known and nothing, not even the shop name, says that the
// payment failed, is planned or still waits. details is the text without the merchant.
private func captureSettled(_ details: String, message: String) -> Bool {
    guard !captureHas(CapturePattern.unsettled, in: message.lowercased()) else { return false }
    let status = captureStrip(CapturePattern.maskedCard, from: details.lowercased())
    return captureMatches(#"\p{L}+"#, in: status).allSatisfy { captureHas(CapturePattern.settledWord, in: captureGroup($0, 0, in: status)) }
}
// Amounts, cards, dates and times consist of digits, so they never take part. The text cannot be restored from the
// hash, and any other wording, including another status, gives another key. Each card keeps its own answers.
func captureTemplateKey(_ text: String, suffix: String?) -> String? {
    let lower = text.lowercased()
    let words = captureMatches(#"\p{L}+"#, in: lower).map { captureGroup($0, 0, in: lower) }
    guard words.count >= 2 else { return nil }
    return captureSHA256(Array(("finami-template-v1|" + (suffix ?? "") + "|" + words.joined(separator: " ")).utf8))
}
private func captureSentences(_ text: String) -> [String] {
    text.replacingOccurrences(of: #"[.!?;\n]+(?=\s|$)|\n"#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}")
}
/// The text without words about cancelling that are not about this operation. subscription: one of them was a cancelled subscription.
private func captureWithoutAsides(_ text: String) -> (text: String, subscription: Bool) {
    var result = captureStrip(CapturePattern.cancelAdvice, from: text), found = false
    for part in captureSentences(result) where !captureHas(CapturePattern.subscriptionPayment, in: part) && captureHas(CapturePattern.cancelledSubscription, in: part) {
        result = result.replacingOccurrences(of: part, with: captureStrip(CapturePattern.cancelledSubscription, from: part)); found = true
    }
    return (result, found)
}
/// The sentence of the sum, or anything before it, speaks about a later payment. «грн.» does not end a sentence.
private func captureLater(_ payment: String) -> Bool {
    let sums = captureMatches(#"(?i)\d\s*(?:UAH|грн|₴)|(?:UAH|₴)\s*\d"#, in: payment)
    guard let sum = sums.last, let end = Range(sum.range, in: payment)?.upperBound else { return captureHas(CapturePattern.later, in: payment) }
    let rest = payment[end...].replacingOccurrences(of: #"^[.\s]+"#, with: " ", options: .regularExpression)
    return captureHas(CapturePattern.later, in: payment[..<end] + (captureSentences(rest).first ?? ""))
}
/// True only when a sentence says that the operation was cancelled, not that it was not, will be or may be.
private func captureCancelled(_ text: String) -> Bool {
    let said = captureSentences(text).filter { captureHas(CapturePattern.cancelled, in: $0) }
    return !said.isEmpty && !said.contains { captureHas(CapturePattern.cancelDenied, in: $0) }
}
/// Terminals are named in Latin letters or have a number, a quotation mark or one word. Two or three Cyrillic words can be a person,
/// and a small first letter is a purpose.
private func captureUncertainShop(_ name: String) -> Bool {
    guard !captureHas(#"[A-Za-z\d«»"“”]"#, in: name) else { return false }
    let words = captureMatches(#"[\p{L}'’]+"#, in: name)
    return (2...3).contains(words.count) || name.first?.isLowercase == true
}
/// nil unless the name is short, has letters and holds no long number, no status word and no second sum.
private func captureShopAfterAmount(_ text: String) -> String? {
    let pattern = #"(?i)\d(?:[.,]\d{1,2})?\s*(?:UAH|грн\.?|₴)[\s.,;:|]+([\p{L}][^;|\n]{2,60}?)\s*(?=карт|рахун|баланс|доступн|залиш|дата|card|account|balance|available|[*•●]|\d{2}[.:/-]\d{2}|[;|\n]|$)"#
    guard let match = captureMatches(pattern, in: text).first else { return nil }
    let name = captureGroup(match, 1, in: text).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    let words = captureMatches(#"\p{L}+"#, in: name.lowercased()).map { captureGroup($0, 0, in: name.lowercased()) }
    guard words.contains(where: { $0.count >= 3 && !captureHas(CapturePattern.settledWord, in: $0) }), words.count <= 6,
          !captureHas(#"\d(?:[ -]?\d){4,}"#, in: name), finamiCaptureAmounts(name).isEmpty else { return nil }
    return String(bankRedact(name).prefix(80))
}
func captureMessage(_ text: String, account: String) throws -> CapturedPayment {
    let account = account.trimmingCharacters(in:.whitespacesAndNewlines)
    guard !account.isEmpty, text.count <= 4000 else {throw CaptureError.invalid}
    let normalized = bankClean(text)
    let (received, subscriptionCancelled) = captureWithoutAsides(finamiCaptureReadable(normalized))
    // Codes, refusals and lack of money are still refused: only the words of the cancellation itself are set aside.
    let cancelled = captureCancelled(received)
    let readable = cancelled ? received.replacingOccurrences(of: CapturePattern.cancelled, with: " ", options: .regularExpression) : received
    guard !finamiCaptureRefused(readable) else {throw CaptureError.unsafeMessage}
    // Balances, limits, rates and a zero fee are reference amounts, wherever the bank puts them.
    let charged = captureStrip(CapturePattern.rate, from: captureStrip(CapturePattern.freeOfCharge, from: readable))
    let unbalanced = captureStrip(CapturePattern.balanceAmount, from: charged)
    // A label that is left has no readable amount beside it. As before, ignore everything after it.
    let payment = unbalanced.range(of: CapturePattern.balanceLabel, options: .regularExpression).map { String(unbalanced[..<$0.lowerBound]) } ?? unbalanced
    let words = captureStrip(CapturePattern.planned, from: payment.lowercased())
    let explicitIncome = finamiExplicitIncome(normalized)
    let debit = captureHas(CapturePattern.debit, in: words)
    let credit = explicitIncome || captureHas(CapturePattern.credit, in: words)
    // A fee, cashback or bonus is never the purchase. When a purchase names only such an amount, its own amount was not
    // readable ("Оплата 100 … Кешбек 5 грн"), so the inbox asks for it. A message about the fee or cashback itself keeps it.
    // The digits of a card mask never become the high digits of the amount ("картка * 123 100 грн" is 100 грн).
    let money = captureStrip(CapturePattern.cardMask, from: payment)
    let sideOnly = !finamiCaptureAmounts(money).isEmpty && finamiCaptureAmounts(captureStrip(CapturePattern.sideAmount, from: money)).isEmpty
    // "Оплата комісії 5 грн" pays the fee itself.
    let paysSide = captureHas(#"(?:покупка|купівля|оплата|сплачено|оплачено|сплата|списання|списано)\s+(?:комісі|кешб[еє]к|бонус)"#, in: words)
    let purchaseWords = captureStrip(CapturePattern.cardLabel, from: words)
    let transfer = captureHas(CapturePattern.notPurchase, in: purchaseWords)
    let explicitPurchase = captureHas(CapturePattern.purchase, in: purchaseWords)
    let purchase = debit && !credit && explicitPurchase
    let pair = purchase && !transfer && !captureHas(CapturePattern.sideAmount, in: money) ? capturePurchasePair(money) : nil
    let missingAmount = pair != nil || (sideOnly && !paysSide && purchase)
    // Several different operation amounts still require manual entry.
    let reading: (amount: FinamiCaptureAmount, exact: Bool)
    if missingAmount { reading = (FinamiCaptureAmount(minor: 0, currency: pair?.currency ?? "UAH", sign: 0), false) }
    else {
        guard let found = captureOperationAmount(money), let value = found.amount.minor, value > 0, value <= 1_000_000_000_000 else {
            throw debit || credit ? CaptureError.ambiguous : CaptureError.nonPayment
        }
        reading = found
    }
    let minor = reading.amount.minor ?? 0
    let currency = reading.amount.currency
    let sign = reading.amount.sign
    // Only an explicitly labelled card ending is kept. A bare "*1234" helps only when no account was given.
    let masks = finamiCardSuffixes(readable, unlabelled: account.lowercased() == "auto")
    let hasBalance = captureHas(CapturePattern.balanceAmount, in: charged)
    let hasCard = !masks.isEmpty || captureHas(CapturePattern.shortMask, in: readable)
    let hasTime = captureHas(CapturePattern.time, in: readable)
    let incoming: Bool
    var directionUnknown = false
    if debit != credit {
        incoming = credit
        // "Оплата + 100 грн" or "Зарахування - 100 грн": the words and a sign apart from the digits disagree, so a person
        // picks the direction. A plus alone never proves a credit.
        // A sign beside a cashback or fee ("Кешбек + 5 грн") is about that amount, not the operation.
        let main = captureStrip(CapturePattern.sideAmount, from: money)
        directionUnknown = credit
            ? sign < 0 || captureHas(CapturePattern.looseMinus, in: main)
            : sign > 0 || captureHas(CapturePattern.loosePlus, in: main)
        // A negative credit on its own is ambiguous. Only a separate bank detail
        // justifies keeping it for manual direction selection.
        if credit && directionUnknown && !(hasCard || hasBalance || hasTime) {
            throw CaptureError.ambiguous
        }
    } else {
        // "Переказ", contradictory words or none at all. The text must still look like a card operation,
        // and only a written sign decides the direction. Otherwise the user chooses it during review.
        let confirmed: Bool
        if debit || captureHas(CapturePattern.movement, in: words) { confirmed = hasBalance || hasCard || hasTime }
        else if sign != 0 { confirmed = hasBalance || hasCard }
        else { confirmed = hasBalance && (hasCard || hasTime) }
        // Audit 22.12, no. 40: «Платіж 200 UAH», «Продукти 250 грн. Баланс…». A sum with its currency is kept, and a person says
        // what it is, unless the text is an offer or its words contradict each other.
        // «Оплату підписки скасовано» has no word of a debit in this form.
        let undone = cancelled && captureHas(#"(?i)(?<!\p{L})(?:оплат|плат[іе]ж|списан|операці|покупк|купівл)\p{L}*"#, in: words)
        guard confirmed || undone || (!debit && !captureHas(CapturePattern.offer, in: readable)) else { throw debit ? CaptureError.ambiguous : CaptureError.nonPayment }
        incoming = sign > 0
        directionUnknown = sign == 0
    }
    // Extract only an explicitly labelled merchant, never arbitrary private SMS contents.
    // Shop numbers such as "АТБ 512" are fine; longer digit groups may be an account.
    let merchantPattern = #"(?i)(?:merchant|магазин|торговець|продавець)\s*[:=]\s*([^;|]+)"#
    var merchant = ""
    var details = payment
    if let m = captureMatches(merchantPattern, in: payment).first {
        var candidate = captureGroup(m, 1, in: payment)
        // "Магазин: TEST Кешбек 5 грн": the shop's name ends where a fee, cashback or bonus begins.
        var tail = ""
        if let side = candidate.range(of: CapturePattern.sideAmount, options: .regularExpression) {
            tail = String(candidate[side.lowerBound...])
            candidate = String(candidate[..<side.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        // The fee or cashback stays in the details, so the message still waits for review.
        details = details.replacingOccurrences(of: captureGroup(m, 0, in: payment), with: " | " + tail)
        if !captureHas(#"\d(?:[ -]?\d){5,}"#, in: candidate) { merchant = String(bankRedact(candidate).prefix(160)) }
    }
    // PUMB sends title, amount, merchant, date and card metadata as separate lines.
    // Only a bounded merchant segment before an explicit transaction date is accepted.
    let pumbPattern = #"(?i)(?:купівля|покупка)\s+[+-]?\d+(?:[ ]\d{3})*(?:[.,]\d{1,2})?\s*(?:UAH|USD|грн\.?|₴|\$)\s+([^;|]+?)\s+(\d{2}[-.]\d{2}[-.]\d{4}\s+\d{2}:\d{2})(?!\d)"#
    var transactionDate: Date? = nil
    var pumbShop: String? = nil
    if let m = captureMatches(pumbPattern, in: payment).first {
        // «Купівля 100 UAH Кешбек: 1.00UAH TEST SHOP 01-12-2026 18:50»: the cashback is not a part of the shop's name.
        let candidate = captureGroup(m, 1, in: payment)
            .replacingOccurrences(of: #"(?i)^\s*(?:кешб[еє]к|cashback)\s*[:=]?\s*\+?\d+(?:[.,]\d+)?\s*(?:UAH|USD|грн\.?|₴|\$)\s*"#, with: "", options: .regularExpression)
        if !candidate.isEmpty && candidate.count <= 160 && !captureHas(#"(?i)(?:рахунок|картка|доступно|баланс|\d{6,})"#, in: candidate) {
            if merchant.isEmpty { merchant = bankRedact(candidate) }
            pumbShop = candidate
            details = details.replacingOccurrences(of: candidate, with: " | ")
            transactionDate = bankDate(captureGroup(m, 2, in: payment).replacingOccurrences(of: "-", with: "."))
        }
    }
    if transactionDate == nil, let m = captureMatches(#"(?<!\d)\d{2}[-.]\d{2}[-.]\d{4}\s+\d{2}:\d{2}(?!\d)"#, in: payment).first {
        transactionDate = bankDate(captureGroup(m, 0, in: payment).replacingOccurrences(of: "-", with: "."))
    }
    // Automatic posting needs one plain purchase: one amount in one currency, no transfer, loan, cash or fee.
    let foreign = captureHas(CapturePattern.foreignAmount, in: money)
    // A mask right before the amount with a space between them: the amount is read, but a person confirms it.
    let unclearMask = captureHas(CapturePattern.unclearMask, in: payment)
    // A later debit is not a payment yet, and a cancelled subscription beside a payment is a question.
    let doubtful = subscriptionCancelled || captureLater(payment)
    let plain = purchase && !doubtful && !missingAmount && !transfer && !foreign && !unclearMask && !directionUnknown && reading.exact && sign <= 0 && captureSettled(details, message: readable)
    let clear = plain && !merchant.isEmpty
    let left = !credit && !incoming && !directionUnknown && (debit || sign < 0) && sign <= 0
    let plainDebit = left && !doubtful && !missingAmount && !transfer && !foreign && !unclearMask && reading.exact && masks.count <= 1
        && !captureHas(CapturePattern.unsettled, in: readable.lowercased()) && !captureHas(CapturePattern.offer, in: readable)
    let settled = captureSettled(details, message: readable)
    // «Списання 120 грн TEST SHOP Картка *1234»: only a short name between the sum and the next known detail.
    var guessed = false
    // A return or a cancellation is compared with the shop of its purchase.
    let givenBack = cancelled || (incoming && captureHas(CapturePattern.returned, in: received))
    if plainDebit || givenBack, merchant.isEmpty, !settled, let name = captureShopAfterAmount(money) { merchant = name; guessed = captureUncertainShop(name) }
    var event = CapturedPayment(account:account,currency:currency,minor:minor,merchant:merchant,source:"Bank message",incoming:incoming,clearPurchase:clear)
    if plainDebit { event.plainDebit = true }
    if merchant.isEmpty && settled { event.shopUnknown = true }
    if guessed { event.shopGuessed = true }
    if let pair {
        event.amountMissing = true
        event.amountHint = pair.hint
    } else if missingAmount {
        event.amountMissing = true
        // A purchase in another currency shows what was bought, as a hint for the amount to enter.
        let foreignAmounts = captureMatches(CapturePattern.foreignAmount, in: money).map { captureGroup($0, 0, in: money) }
        if foreignAmounts.count == 1 { event.amountHint = captureAmountHint(foreignAmounts[0]) }
    }
    if directionUnknown { event.directionUnknown = true }
    if explicitIncome && incoming { event.incomeHint = true }
    if cancelled {
        event.cancelled = true; event.incoming = true
        event.clearPurchase = false; event.plainDebit = nil; event.directionUnknown = nil; event.incomeHint = nil
    }
    if givenBack { event.returned = true }
    if let transactionDate { event.date = transactionDate }
    // Always the original text: fingerprints saved by earlier builds must still block a delayed replay.
    event.messageFingerprint = captureMessageFingerprint(account:account, text:normalized)
    event.cardSuffix = masks.count == 1 ? masks.first : nil
    event.ambiguousCard = masks.count > 1 ? true : nil
    event.reportedAvailable = finamiReportedAvailable(normalized, currency: currency)
    if event.reportedAvailable != nil { event.balanceAccount = account }
    // The bank is read without the shop's name: "Магазин: Приват Маркет" is a shop, not PrivatBank.
    var bankText = captureStrip(#"(?i)(?:merchant|магазин|торговець|продавець)\s*[:=][^;|\n]*"#, from: readable)
    if let pumbShop { bankText = bankText.replacingOccurrences(of: pumbShop, with: " | ") }
    event.bankHint = finamiBankHint(bankText)
    event.templateKey = captureTemplateKey(payment, suffix: event.cardSuffix)
    return event
}
// The notification action must complete silently on missing or rejected input.
// Only a bounded diagnostic code and timestamp are retained, never notification text.
enum FinamiNotificationStatus: String, Codable {
    case empty, ignored, missingPaymentType, ambiguous, invalid, queued, queuedNeedsBank, storageError
    var accepted: Bool { self == .queued || self == .queuedNeedsBank }
    var label: String {
        switch self {
        case .empty: return "Немає тексту. Ручний запуск без сповіщення?"
        case .ignored: return "Захисне або відхилене повідомлення пропущено"
        case .missingPaymentType: return "Немає типу операції. Передай заголовок і текст"
        case .ambiguous: return "Неоднозначна сума, напрям або банк; не записано"
        case .invalid: return "Некоректний код рахунку або вхідні дані"
        case .queued: return "Операцію прийнято в чергу"
        case .queuedNeedsBank: return "Прийнято, але для Auto не передано банк. Розгорни дію Команд і вкажи банк."
        case .storageError: return "Не вдалося записати локальну чергу"
        }
    }
    static func display(_ raw: String) -> String { Self(rawValue: raw)?.label ?? "Ще не було викликів" }
    init(error: Error) {
        switch error as? CaptureError {
        case .unsafeMessage: self = .ignored
        case .nonPayment: self = .missingPaymentType
        case .ambiguous: self = .ambiguous
        case .storage: self = .storageError
        default: self = .invalid
        }
    }
}
struct FinamiNotificationResult {
    let status: FinamiNotificationStatus
    let event: CapturedPayment?
}
func finamiPrepareNotification(title: String?, body: String?, account: String?, bank: String? = nil) -> FinamiNotificationResult {
    let heading = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let content = body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    // Some banks put the whole message into the title.
    guard !heading.isEmpty || !content.isEmpty else { return .init(status: .empty, event: nil) }
    let rawAccount = account?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let code = rawAccount.isEmpty || rawAccount.lowercased() == "auto" ? "auto" : rawAccount
    do {
        var event = try captureBankNotification(title: content.isEmpty ? nil : heading, body: content.isEmpty ? heading : content, account: code)
        if let supplied = bank.flatMap(finamiBankHint) {
            // The message names another bank than the one set in Shortcuts: a person chooses the account in the inbox.
            if let inferred = event.bankHint, inferred != supplied { event.ambiguousCard = true }
            event.bankHint = supplied
            // Two banks may use the same words.
            event.templateKey = event.templateKey.map { captureSHA256(Array((supplied + "|" + $0).utf8)) }
        }
        let needsBank = code == "auto" && event.cardSuffix != nil && event.bankHint == nil
        return .init(status: needsBank ? .queuedNeedsBank : .queued, event: event)
    } catch { return .init(status: FinamiNotificationStatus(error: error), event: nil) }
}
// Inject the queue writer for regression tests. No rejected input can reach disk.
@discardableResult func finamiHandleNotification(title: String?, body: String?, account: String?, bank: String? = nil, enqueue: (CapturedPayment) throws -> Void) -> FinamiNotificationStatus {
    let result = finamiPrepareNotification(title: title, body: body, account: account, bank: bank)
    guard let event = result.event else { return result.status }
    do { try enqueue(event); return result.status } catch { return .storageError }
}
// Entirely synthetic sample, never used for a real financial write.
func finamiNotificationSelfTest() -> Bool {
    let result = finamiPrepareNotification(title: "Купівля", body: "20.00UAH\nEASYPAY*LIFECELL KYIV UA\n26-11-2026 09:47\nКредитна картка: *1234", account: "auto", bank: "ПУМБ")
    return result.event?.minor == 2000 && result.event?.bankHint == "pumb" && result.event?.cardSuffix == "1234" && result.event?.clearPurchase == true && finamiPrepareNotification(title: nil, body: nil, account: "auto").status == .empty && finamiPrepareNotification(title: "Код підтвердження", body: "Оплата 20 грн 123456", account: "auto").status == .ignored
}
// SHA-256 for a stable, non-reversible duplicate hint. Never store the message body.
// A digest is not a bank-issued transaction ID: identical legitimate payments can exist.
func captureSHA256(_ bytes: [UInt8]) -> String {
    let k: [UInt32] = [
        0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
        0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
        0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
        0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
        0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
        0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
        0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
        0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2]
    var h: [UInt32] = [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]
    func rotate(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32-n)) }
    var data = bytes; let bits = UInt64(bytes.count) * 8
    data.append(0x80)
    while data.count % 64 != 56 {data.append(0)}
    for i in (0..<8).reversed() {data.append(UInt8(truncatingIfNeeded:bits >> (i*8)))}
    for offset in stride(from:0,to:data.count,by:64) {
        var w = [UInt32](repeating:0,count:64)
        for i in 0..<16 {let j=offset+i*4;w[i]=(UInt32(data[j])<<24)|(UInt32(data[j+1])<<16)|(UInt32(data[j+2])<<8)|UInt32(data[j+3])}
        for i in 16..<64 {
            let x=w[i-15], y=w[i-2]
            let s0=rotate(x,7)^rotate(x,18)^(x>>3), s1=rotate(y,17)^rotate(y,19)^(y>>10)
            w[i]=w[i-16] &+ s0 &+ w[i-7] &+ s1
        }
        var a=h[0],b=h[1],c=h[2],d=h[3],e=h[4],f=h[5],g=h[6],z=h[7]
        for i in 0..<64 {
            let s1=rotate(e,6)^rotate(e,11)^rotate(e,25), ch=(e&f)^((~e)&g)
            let t1=z &+ s1 &+ ch &+ k[i] &+ w[i]
            let s0=rotate(a,2)^rotate(a,13)^rotate(a,22), maj=(a&b)^(a&c)^(b&c)
            let t2=s0 &+ maj
            z=g;g=f;f=e;e=d &+ t1;d=c;c=b;b=a;a=t1 &+ t2
        }
        for (i,v) in [a,b,c,d,e,f,g,z].enumerated() {h[i] = h[i] &+ v}
    }
    return h.map {String(format:"%08x",$0)}.joined()
}
func captureMessageFingerprint(account: String, text: String) -> String {
    let normalized = bankClean(text).precomposedStringWithCanonicalMapping.lowercased()
    return captureSHA256(Array(("izanami-message-v1|\(account.utf8.count)|\(account)|" + normalized).utf8))
}
// A fingerprint has no expiry: a delayed replay must never auto-post again. The user
// may explicitly save a separate real payment even if the bank sends identical text.
func captureRepeatedMessage(_ event: CapturedPayment, handled: [String]) -> Bool {
    guard let fingerprint = event.messageFingerprint else {return false}
    return handled.contains(fingerprint)
}
func captureRememberMessage(_ event: CapturedPayment, handled: [String]) -> [String] {
    guard let fingerprint = event.messageFingerprint, !handled.contains(fingerprint) else {return handled}
    return handled + [fingerprint]
}
func capturePossibleDuplicate(_ e: CapturedPayment, otherAccount: String, otherCurrency: String, otherAmount: Int64, otherIncoming: Bool, otherDate: Date, otherSource: String?, isBank: Bool) -> Bool {
    guard e.currency == otherCurrency else {return false}
    // Delayed delivery from a different source or posted bank statement gets a wider review window.
    let window: TimeInterval = isBank || otherSource != e.source ? 36 * 3600 : 600
    return captureSimilar(account:e.account,amount:e.minor,incoming:e.incoming,date:e.date,otherAccount:otherAccount,otherAmount:otherAmount,otherIncoming:otherIncoming,otherDate:otherDate,window:window)
}
func captureSimilar(account: String, amount: Int64, incoming: Bool, date: Date, otherAccount: String, otherAmount: Int64, otherIncoming: Bool, otherDate: Date, window: TimeInterval = 600) -> Bool {
    account == otherAccount && amount == otherAmount && incoming == otherIncoming && abs(date.timeIntervalSince(otherDate)) <= window
}
// Each intent writes its own atomic file. Only the foreground Store writes Finora.json.
enum CaptureInbox {
    static func folder() throws -> URL {
        let base = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        let dir = base.appendingPathComponent("IzanamiInbox",isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        return dir
    }
    private static let maxEventBytes = 64 * 1024
    static func enqueue(_ event: CapturedPayment, in dir: URL) throws {
        guard valid(event) else { throw CaptureError.invalid }
        let data = try JSONEncoder().encode(event)
        guard data.count <= maxEventBytes else { throw CaptureError.invalid }
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        try data.write(to:dir.appendingPathComponent(event.id+".json"),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
    }
    struct Scan: Sendable {
        var events: [CapturedPayment] = []
        var unreadable = 0
    }
    private static func valid(_ event: CapturedPayment) -> Bool {
        // Only an event that explicitly asks for an amount may have none, and it can never be a clear purchase.
        let amountValid = event.amountMissing == true ? event.minor == 0 && !event.clearPurchase : event.minor > 0 && event.minor <= 1_000_000_000_000
        return UUID(uuidString: event.id) != nil && amountValid && (event.amountHint?.count ?? 0) <= 64 &&
        ["UAH", "USD"].contains(event.currency) && event.date.timeIntervalSinceReferenceDate.isFinite &&
        (event.receivedAt.map { $0.timeIntervalSinceReferenceDate.isFinite } ?? true) &&
        (event.reportedAvailable.map { $0 >= 0 && $0 <= 1_000_000_000_000 } ?? true)
    }
    // Isolate damaged or temporarily inaccessible files. Keep them intact for retry.
    static func scan(in dir: URL) throws -> Scan {
        var result = Scan()
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        for url in files where url.pathExtension == "json" {
            do {
                let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true, let size = values.fileSize, size <= maxEventBytes else { throw CaptureError.storage }
                let data = try Data(contentsOf: url)
                guard data.count <= maxEventBytes else { throw CaptureError.storage }
                var event = try JSONDecoder().decode(CapturedPayment.self, from: data)
                guard valid(event), url.lastPathComponent == event.id + ".json" else { throw CaptureError.storage }
                // A hint saved by Build 107 may still hold received text. Show only its amount and currency.
                event.amountHint = event.amountHint.flatMap(captureAmountHint)
                // Queued by an older build: the queue file was written when the event arrived. The file is not changed.
                if event.receivedAt == nil { event.receivedAt = values.creationDate ?? values.contentModificationDate }
                result.events.append(event)
            } catch { result.unreadable += 1 }
        }
        result.events.sort { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        return result
    }
    static func read(in dir: URL) throws -> [CapturedPayment] {
        let result = try scan(in: dir)
        guard result.unreadable == 0 else { throw CaptureError.storage }
        return result.events
    }
    static func remove(_ event: CapturedPayment, in dir: URL) throws {
        guard UUID(uuidString:event.id) != nil else {throw CaptureError.invalid}
        let url = dir.appendingPathComponent(event.id+".json")
        if FileManager.default.fileExists(atPath:url.path) {try FileManager.default.removeItem(at:url)}
    }
}

// Shared shortcut exported by the Finami owner: bank notifications, not Wallet.
let finamiDefaultBankShortcutLink = "https://www.icloud.com/shortcuts/95b7f9e2b947455ab96932f8de514b2e"

func finamiSharedShortcutURL(_ text: String) -> URL? {
    guard var c = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
          c.scheme?.lowercased() == "https", let host = c.host?.lowercased(),
          ["icloud.com", "www.icloud.com"].contains(host),
          c.user == nil, c.password == nil, c.port == nil,
          c.query == nil, c.fragment == nil,
          c.percentEncodedPath.range(of: #"^/shortcuts/[0-9a-fA-F]{32}/?$"#, options: .regularExpression) != nil else { return nil }
    c.scheme = "https"
    c.host = "www.icloud.com"
    return c.url
}

// Existing installations may have saved an empty or invalid override.
func finamiBankShortcutURL(_ override: String) -> URL? {
    finamiSharedShortcutURL(override) ?? finamiSharedShortcutURL(finamiDefaultBankShortcutLink)
}

// Only a labelled, masked suffix is accepted. Never keep full card numbers.
// All grammatical cases of the label count ("карткою *1234", "з рахунку •1234").
// An unlabelled mask is a fallback for automatic routing and must be the only one in the text.
func finamiCardSuffixes(_ text: String, unlabelled: Bool = false) -> Set<String> {
    func values(_ pattern: String) -> Set<String> { Set(captureMatches(pattern, in: text).map { captureGroup($0, 1, in: text) }) }
    let labelled = values(#"(?i)(?:карт(?:ка|ки|ці|ку|кою|а|и|і|у|ою)|рахун(?:ок|ку|ка|ком)|card|account)\s*:?\s*(?:[*•●xXхХ…]+|\.{2,})\s*(\d{4})(?!\d)"#)
    guard labelled.isEmpty && unlabelled else { return labelled }
    let loose = values(#"(?<![\p{L}\d])[*•●]+\s?(\d{4})(?!\d)"#)
    return loose.count == 1 ? loose : []
}
func finamiCardSuffix(_ text: String) -> String? { let values = finamiCardSuffixes(text); return values.count == 1 ? values.first : nil }
// Whole names only: "Альфа-Банк" is not А-Банк, and "Приватна клініка" is not ПриватБанк.
func finamiBankHint(_ text: String) -> String? {
    let lower = text.lowercased()
    let candidates: [(String,String)] = [
        ("pumb", #"(?<![\p{L}\d])(?:пумб|pumb)"#),
        ("otp", #"(?<![\p{L}\d])(?:отп|otp)(?:[ -]?(?:банк|bank)|(?![\p{L}\d]))"#),
        ("privat", #"(?<![\p{L}\d])(?:приват|privat)(?:[ -]?(?:банк|bank|24)|(?![\p{L}\d]))"#),
        ("mono", #"(?<![\p{L}\d])(?:monobank|монобанк)"#),
        ("abank", #"(?<![\p{L}\d-])[аa][-–‑]?(?:банк|bank)"#)
    ]
    let found = candidates.filter { captureHas($0.1, in: lower) }
    return found.count == 1 ? found[0].0 : nil
}
// An account may be called just "Mono" or "А банк", while a message has to name its bank in full.
func finamiAccountBank(bankName: String?, name: String) -> String? {
    if let hint = finamiBankHint((bankName ?? "") + " " + name) { return hint }
    let known: Set<String> = ["pumb", "abank", "otp", "mono", "privat"]
    return [bankName ?? "", name].map(bankCanonicalName).first { known.contains($0) }
}
struct FinamiCaptureAccount {
    let id: String
    let currency: String
    let suffix: String?
    let bank: String?
    var additionalMasks: Set<String> = []
    func matches(_ value: String) -> Bool { suffix == value || additionalMasks.contains(value) }
}
// Wallet aliases are explicit user bindings. Never infer a card from the merchant or name alone.
func finamiWalletAliasKey(_ label: String) -> String? {
    let clean = label.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased().precomposedStringWithCanonicalMapping
    guard !clean.isEmpty, clean.count <= 120, clean.range(of: #"\d(?:[ -]?\d){7,}"#, options: .regularExpression) == nil else { return nil }
    return "wallet:" + captureSHA256(Array(clean.utf8))
}
func finamiWalletAccount(_ event: CapturedPayment, bindings: [String:String]) -> CapturedPayment {
    var routed = event
    if event.source == "Apple Pay" && event.account.hasPrefix("wallet:") {
        routed.account = bindings[event.account] ?? ""
        if routed.account.isEmpty && event.account != "wallet:unresolved" { routed.walletKey = event.account }
    }
    return routed
}
// Cross-account conflicts are review candidates, never automatic deletion or reassignment.
func finamiCaptureAccountConflict(_ e: CapturedPayment, otherAccount: String, otherCurrency: String, otherAmount: Int64, otherIncoming: Bool, otherDate: Date, otherSource: String?, otherMerchant: String) -> Bool {
    guard !e.account.isEmpty, !otherAccount.isEmpty, e.account != otherAccount, e.currency == otherCurrency,
          e.minor == otherAmount, e.incoming == otherIncoming, abs(e.date.timeIntervalSince(otherDate)) <= 600,
          let otherSource, (e.source == "Apple Pay") != (otherSource == "Apple Pay") else { return false }
    func merchantKey(_ value: String) -> String {
        let parts = value.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        return parts.filter { !["vinnitsa", "vinnytsia", "vinnytsya", "ua", "uaua", "kyiv"].contains($0) }.joined()
    }
    let first = merchantKey(e.merchant), second = merchantKey(otherMerchant)
    // Three letters are a name too: «АТБ».
    return first.count >= 3 && first == second
}
// Explicit account remains the fallback only when metadata does not contradict it.
// An unscoped suffix cannot redirect a payment to a different bank on its own.
func finamiCaptureRoute(_ event: CapturedPayment, accounts: [FinamiCaptureAccount]) -> String? {
    guard event.ambiguousCard != true else { return nil }
    let compatible = accounts.filter { $0.currency == event.currency }
    let explicit = compatible.first { $0.id == event.account }
    guard let suffix = event.cardSuffix else {
        if let bank = event.bankHint, let explicit, explicit.bank != bank { return nil }
        return explicit?.id
    }
    let bank = event.bankHint ?? explicit?.bank
    // A contradictory or shared mask is never resolved merely by the default account.
    if let bank {
        let matches = compatible.filter { $0.matches(suffix) && $0.bank == bank }
        return matches.count == 1 ? matches.first?.id : nil
    }
    let matches = compatible.filter { $0.matches(suffix) }
    guard let explicit, matches.count == 1, matches.first?.id == explicit.id else { return nil }
    return explicit.id
}

struct FinamiBalanceObservation: Codable {
    var accountID: String
    var date: Date
    var available: Int64
    var currency: String
}
// A bank's reported available amount can include credit and authorization holds.
// Save it only as a comparison reference, not as an opening balance or transaction.
func finamiReportedAvailable(_ text: String, currency: String) -> Int64? {
    let pattern = #"(?i)(?:доступно|доступна сума|available)\s*[:=]?\s*([+-]?\d+(?:[ ]\d{3})*(?:[.,]\d{1,2})?)\s*(UAH|USD|грн\.?|₴|\$)(?![\p{L}\d])"#
    let matches = captureMatches(pattern, in: text)
    guard matches.count == 1, let m = matches.first, let ar = Range(m.range(at: 1), in: text), let cr = Range(m.range(at: 2), in: text) else { return nil }
    let token = String(text[cr]).uppercased(); let code = token == "USD" || token == "$" ? "USD" : "UAH"
    guard code == currency, let n = bankMinor(String(text[ar])), n >= 0 else { return nil }
    return n
}

// Diagnostics contain only a timestamp and a finite status code, never merchant,
// account, amount, raw input or a replayable payment. Queue files remain separate.
enum FinamiWalletAttemptStatus: String, Codable {
    case queued, queuedWithoutAmount, queuedEmptyAmount, queuedZeroAmount, queuedUnreadableAmount, queuedUnsupportedCurrency, invalidAmount, invalidCurrency, invalidAccount, invalid, storageError
    var accepted: Bool {
        switch self {
        case .queued, .queuedWithoutAmount, .queuedEmptyAmount, .queuedZeroAmount, .queuedUnreadableAmount, .queuedUnsupportedCurrency: return true
        default: return false
        }
    }
    // The only retained diagnostic is this finite code. The raw value is never logged.
    static func queuedStatus(event: CapturedPayment, amount: String?, currency: String?) -> Self {
        guard event.amountMissing == true else { return .queued }
        let text = finamiCaptureReadable(bankClean(amount ?? ""))
        guard !text.isEmpty else { return .queuedEmptyAmount }
        let parsed = finamiWalletAmount(text)
        let code = parsed.currency ?? finamiCurrencyCode(currency ?? "")
        if let code, code != "UAH", code != "USD", parsed.minor != nil { return .queuedUnsupportedCurrency }
        if captureHas(#"(?i)^(?:UAH|USD|₴|грн\.?)?\s*0+(?:[.,]0+)?\s*(?:UAH|USD|₴|грн\.?)?$"#, in: text) { return .queuedZeroAmount }
        return .queuedUnreadableAmount
    }
    static func display(_ raw: String) -> String { Self(rawValue: raw)?.label ?? "Ще не було викликів" }
    init(error: Error) {
        switch error as? CaptureError {
        case .invalidWalletAmount: self = .invalidAmount
        case .invalidWalletCurrency: self = .invalidCurrency
        case .invalidWalletAccount: self = .invalidAccount
        default: self = .invalid
        }
    }
    var label: String {
        switch self {
        case .queued: return "Прийнято в чергу"
        case .queuedWithoutAmount: return "Прийнято без суми: вкажи її у Вхідних"
        case .queuedEmptyAmount: return "Команди не передали суму. Перевір змінну Amount або банківське сповіщення."
        case .queuedZeroAmount: return "Команди передали нуль. Звір фактичне списання з банком."
        case .queuedUnreadableAmount: return "Формат суми не розпізнано. Використай дію Apple Pay · надійний запис."
        case .queuedUnsupportedCurrency: return "Передано іншу валюту. Потрібна фактична сума списання з рахунку."
        case .invalidAmount: return "Некоректна або відсутня сума"
        case .invalidCurrency: return "Непідтримувана валюта"
        case .invalidAccount: return "Відсутній код рахунку"
        case .invalid: return "Некоректні вхідні дані"
        case .storageError: return "Не вдалося записати чергу"
        }
    }
}
struct FinamiAttempt<Status: Codable>: Codable, Identifiable {
    let id: UUID
    let date: Date
    let status: Status
}
typealias FinamiWalletAttempt = FinamiAttempt<FinamiWalletAttemptStatus>
typealias FinamiNotificationAttempt = FinamiAttempt<FinamiNotificationStatus>
// Shared by both journals: the newest 100 entries of the last 30 days.
private enum FinamiAttemptStore {
    static func folder(_ name: String) throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return base.appendingPathComponent(name, isDirectory: true)
    }
    // Each invocation owns a unique file, so concurrent intents do not overwrite one another.
    static func append<Status: Codable>(_ status: Status, in dir: URL, now: Date) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: dir, withIntermediateDirectories: true)
        let entry = FinamiAttempt(id: UUID(), date: now, status: status)
        try JSONEncoder().encode(entry).write(to: dir.appendingPathComponent(entry.id.uuidString + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // Best-effort retention; a concurrent deletion must not invalidate the queue or its receipt.
        let entries = try? read(Status.self, in: dir)
        for (index, old) in (entries ?? []).enumerated() where index >= 100 || now.timeIntervalSince(old.date) > 30 * 86400 {
            try? manager.removeItem(at: dir.appendingPathComponent(old.id.uuidString + ".json"))
        }
    }
    static func read<Status: Codable>(_ type: Status.Type, in dir: URL) throws -> [FinamiAttempt<Status>] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: dir.path) else { return [] }
        let files = try manager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey], options: [.skipsHiddenFiles])
        return files.compactMap { url -> FinamiAttempt<Status>? in
            guard url.pathExtension == "json", let props = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]), props.isRegularFile == true, props.isSymbolicLink != true, let size = props.fileSize, size <= 2048,
                  let data = try? Data(contentsOf: url), data.count <= 2048,
                  let entry = try? JSONDecoder().decode(FinamiAttempt<Status>.self, from: data), entry.date.timeIntervalSinceReferenceDate.isFinite,
                  url.lastPathComponent == entry.id.uuidString + ".json" else { return nil }
            return entry
        }.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
    }
}
enum FinamiWalletJournal {
    static func folder() throws -> URL { try FinamiAttemptStore.folder("FinamiWalletDiagnostics") }
    static func append(_ status: FinamiWalletAttemptStatus, in dir: URL, now: Date = Date()) throws { try FinamiAttemptStore.append(status, in: dir, now: now) }
    static func read(in dir: URL) throws -> [FinamiWalletAttempt] { try FinamiAttemptStore.read(FinamiWalletAttemptStatus.self, in: dir) }
}
// Bank notifications that were skipped used to leave no trace except the latest status.
enum FinamiNotificationJournal {
    static func folder() throws -> URL { try FinamiAttemptStore.folder("FinamiNotificationDiagnostics") }
    static func append(_ status: FinamiNotificationStatus, in dir: URL, now: Date = Date()) throws { try FinamiAttemptStore.append(status, in: dir, now: now) }
    static func read(in dir: URL) throws -> [FinamiNotificationAttempt] { try FinamiAttemptStore.read(FinamiNotificationStatus.self, in: dir) }
}
