import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

// Foundation-only code: exercised by tests on Linux and macOS.
struct BankRow: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var source: String
    var date: Date
    var signed: Int64 // actual change to the UAH account, in kopecks
    var note: String
    var mcc: Int? = nil
    var original: Int64? = nil
    var currency: String = "UAH"
    var fee: Int64 = 0
    var reference: String? = nil
    var warning: String? = nil
    var operationType: String? = nil
    var postingDate: Date? = nil
    var postingKnown: Bool? = nil
    var cardLastFour: String? = nil
    var creditContractSuffix: String? = nil
    var categoryHint: String? = nil
    /// The bank gave neither a sign nor a clear type. Such a row holds a positive amount and is never recorded without an answer.
    var directionUnknown: Bool? = nil
    var tableLine: Int? = nil
    /// The direction was chosen by a person. Another answer for the same file gives the same row another key.
    var directionAnswered: Bool? = nil
    /// The row of a table that is read by its column names. An earlier version could record it with the other sign, from this file or
    /// from another one. It is only a reason to look for that record. It is never an answer of a person.
    var signDoubt: Bool? = nil
    /// The day and time, the sum and the text of the key, without the bank and the fee: these two can be read differently next time.
    /// nil: the bank's own number, it says nothing about the row.
    var likeness: String? { reference == nil ? BankRow.likeness(ofKey: key) : nil }
    static func likeness(ofKey key: String) -> String? {
        let parts = key.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count >= 5, Int64(parts[1]) != nil, Int64(parts[2]) != nil, Int64(parts[parts.count - 1]) != nil else { return nil }
        return parts[1..<(parts.count - 1)].joined(separator: "|")
    }
    var key: String {
        if let reference { return source + ":" + reference }
        let seconds = date.timeIntervalSince1970
        let timestamp = Int64(exactly: seconds.rounded(.towardZero)).map(String.init) ?? "invalid-date"
        return [source, timestamp, String(signed), note.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " "), String(fee)].joined(separator: "|")
    }
}
struct BankBatch { var rows: [BankRow] = []; var rejected = 0; var reconciliation: String? = nil; var statementLastFour: String? = nil; var statementIBAN: String? = nil; var opening: Int64? = nil; var closing: Int64? = nil; var statementMasks: [String] = []
    /// Why a row of the file was left out. Never its amount or text: the list is shown while amounts are hidden too.
    var skipped: [BankSkippedRow] = []
    /// What the person has to know about the whole file.
    var notices: [String] = []
    mutating func skip(line: Int = 0, date: String, reason: String) {
        rejected += 1
        if skipped.count < 500 { skipped.append(BankSkippedRow(line: line, date: date, reason: reason)) }
    }
}
struct BankSkippedRow: Equatable { var line: Int; var date: String; var reason: String }
func bankReconcile(_ batch: BankBatch, debit: Int64?, credit: Int64?) -> String {
    guard let debit, let credit else {return "Підсумки банку не розпізнано. Звірте виписку вручну."}
    // Decimal avoids an overflow even for malformed externally supplied rows.
    var out = Decimal.zero, incoming = Decimal.zero
    for row in batch.rows {
        if row.signed < 0 { out -= Decimal(row.signed) }
        else { incoming += Decimal(row.signed) }
    }
    let expectedDebit = abs(Decimal(debit)), expectedCredit = abs(Decimal(credit))
    if out == expectedDebit && incoming == expectedCredit && batch.rejected == 0 { return "Суми рядків збігаються з підсумками виписки." }
    let debitDifference = NSDecimalNumber(decimal: (out - expectedDebit) / 100).stringValue
    let creditDifference = NSDecimalNumber(decimal: (incoming - expectedCredit) / 100).stringValue
    return "Увага: суми рядків не збігаються з підсумками банку. Перевірте комісії, коригування й залишок перед імпортом. Різниця списань: \(debitDifference) грн; зарахувань: \(creditDifference) грн."
}
func bankSummary(_ text:String,label:String)->Int64? {
    let clean=bankClean(text); guard let range=clean.range(of:NSRegularExpression.escapedPattern(for:label)+#"\s*:?\s*[-−]?\d+(?:[ ]\d{3})*[.,]\d{2}"#,options:[.regularExpression,.caseInsensitive]) else{return nil}
    let match=String(clean[range]);let suffix=String(match.dropFirst(label.count)).trimmingCharacters(in:CharacterSet(charactersIn:": "));return bankMinor(suffix)
}
enum BankFailure: LocalizedError {
    case format, unsupported, empty, network(Int), rate, invalidToken, statementMismatch, oldExcel
    case tooLarge(String), tooManyRows, openQuote(Int), accountCurrency(String), nothingUsable(Int, String)
    var errorDescription: String? {
        switch self {
        case .format: return "Не вдалося прочитати формат. Перевірте файл."
        case .unsupported: return "Формат або валюта рахунку поки не підтримуються."
        case .empty: return "Не знайдено операцій. Перевірте банк, формат і період."
        case .statementMismatch: return "Рядки або залишки виписки не збігаються. Імпорт зупинено без зміни бази."
        case .oldExcel: return "Старий формат .xls не читається. Відкрий файл в Excel або Numbers і збережи як .xlsx чи CSV."
        case .network(401), .network(403): return "Токен monobank не підходить. Створи новий на api.monobank.ua і встав його тут."
        case .network(let code): return "Банк зараз не відповідає (помилка \(code)). Спробуй пізніше."
        case .tooLarge(let limit): return "Файл завеликий, межа \(limit). Вивантаж виписку за коротший період."
        case .tooManyRows: return "Забагато рядків. Вивантаж виписку за коротший період або очисти список виписок."
        case .openQuote(let line): return "У рядку \(line) файла не закрито лапку, тому межі наступних рядків незрозумілі. Вивантаж файл ще раз або виправ цей рядок."
        case .accountCurrency(let code): return "Це виписка рахунку у валюті \(code). Finami імпортує лише гривневі рахунки, тому нічого не записано."
        case .nothingUsable(let count, let reason): return "Жодного рядка не можна записати. Пропущено: \(count). Перша причина: \(reason)."
        case .rate: return "Ліміт API: повторіть запит через 60 секунд."
        case .invalidToken: return "Вкажіть персональний токен monobank."
        }
    }
}
/// An amount a person typed: never rounded. "123,456", "0,009" and "12 34" are mistakes, not 123,46, 0,01 and 1234.
/// Spaces may only group thousands. Statements and rates keep bankMinor.
func finamiTypedMinor(_ value: String) -> Int64? {
    let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.range(of: #"^(?:\d{1,3}(?:[ \u00A0\u202F'’]\d{3})+|\d+)(?:[.,]\d{1,2})?$"#, options: .regularExpression) != nil,
          let minor = bankMinor(text.filter { $0.isNumber || $0 == "." || $0 == "," }), minor > 0 else { return nil }
    return minor
}
func bankMinor(_ value: String) -> Int64? {
    var s = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "−", with: "-")
    s = s.filter { !$0.isWhitespace }
    if s.contains(",") && s.contains(".") { return nil }
    s = s.replacingOccurrences(of: ",", with: ".")
    guard s.range(of: #"^[+-]?\d+(\.\d+)?$"#, options: .regularExpression) != nil,
          let x = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")), abs(x) <= 10_000_000_000 else { return nil }
    var v = x * 100; var rounded = Decimal(); NSDecimalRound(&rounded, &v, 0, .plain)
    return NSDecimalNumber(decimal: rounded).int64Value
}
/// A written sum with any separators of thousands. "1.234" can mean thousands or a fraction, so it is not read at all.
func finamiAmountMinor(_ token: String) -> Int64? {
    let compact = token.filter { !$0.isWhitespace && $0 != "'" && $0 != "’" }
    func fits(_ pattern: String) -> Bool { compact.range(of: pattern, options: .regularExpression) != nil }
    if fits(#"^\d+(?:[.,](?:\d{1,2}|\d{4,}))?$"#) { return bankMinor(compact) }
    if fits(#"^\d{1,3}(?:,\d{3})+\.\d{1,2}$"#) { return bankMinor(compact.replacingOccurrences(of: ",", with: "")) }
    if fits(#"^\d{1,3}(?:\.\d{3})+,\d{1,2}$"#) { return bankMinor(compact.replacingOccurrences(of: ".", with: "")) }
    if fits(#"^\d{1,3}(?:(?:,\d{3}){2,}|(?:\.\d{3}){2,})$"#) { return bankMinor(compact.filter { $0.isNumber }) }
    return nil
}
/// Statement parsers call bankDate for every row, so the formatters are made once. Imports also run off the main
/// thread; the lock keeps one formatter from being used by two threads at the same time.
private enum BankDateFormatters {
    static let lock = NSLock()
    static let statement: [DateFormatter] = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "dd.MM.yyyy HH:mm:ss", "dd.MM.yyyy HH:mm", "yyyy-MM-dd", "dd.MM.yyyy"].map { format in
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Kyiv"); f.dateFormat = format; f.isLenient = false
        return f
    }
    static let excelWall: DateFormatter = {
        let f = DateFormatter(); f.timeZone = TimeZone(secondsFromGMT: 0); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()
}
func bankDate(_ s: String) -> Date? {
    BankDateFormatters.lock.lock(); defer { BankDateFormatters.lock.unlock() }
    for f in BankDateFormatters.statement {
        if let d = f.date(from: s), f.string(from: d) == s { return d }
    }
    return nil
}
func bankMoneyCell(_ s: String) -> (Int64, String)? {
    let parts = s.split(whereSeparator: \.isWhitespace); guard let code = parts.last, code.count == 3, let n = bankMinor(parts.dropLast().joined()) else { return nil }
    return (n, String(code))
}
func bankClean(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
func bankRedact(_ s: String) -> String {
    bankClean(s).replacingOccurrences(of: #"(?i)\bUA\d{27}\b"#, with: "[IBAN]", options: .regularExpression)
        .replacingOccurrences(of: #"(?<!\d)\d{4}(?:[ -]\d{4}){3}(?:[ -]\d{3})?(?!\d)"#, with: "[картка]", options: .regularExpression)
        .replacingOccurrences(of: #"\b\d{12,19}\b"#, with: "[рахунок]", options: .regularExpression)
}
func pumbRow(_ c: [String]) -> BankRow? {
    guard c.count == 7, let d = bankDate(bankClean(c[0])), let original = bankMoneyCell(c[1]), let amount = bankMoneyCell(c[2]), amount.1 == "UAH", amount.0 != 0, let commission = bankMoneyCell(c[3]), commission.1 == "UAH" else { return nil }
    let type = c[6].lowercased(); let positive = type.contains("надходження") || type.contains("повернення") || ["дохід", "зарплата", "заробітна плата", "кешбек", "пенсія"].contains(bankClean(type))
    guard positive || type.contains("покупка") || type.contains("списання") || type == "оплата" || type.contains("отримання готівки") else { return nil }
    let fee = abs(commission.0), magnitude = abs(amount.0)
    // PUMB exposes fee separately; do not silently guess whether included. Review required when nonzero.
    return BankRow(source: "ПУМБ", date: d, signed: positive ? magnitude : -magnitude, note: bankRedact(c[5]), original: abs(original.0), currency: original.1, fee: fee, warning: fee > 0 ? "Комісія окремо: перевірте фактичне списання." : (c[0].contains(":") ? nil : "Час відсутній"), operationType: bankClean(c[6]), creditContractSuffix:bankCreditContractSuffix(c[5]))
}
func abankRow(_ c: [String]) -> BankRow? {
    guard c.count == 9, ["UAH","USD","EUR","PLN","GBP","CHF","CAD"].contains(bankClean(c[6])), let d = bankDate(bankClean(c[0])), let amount = bankMinor(c[4]), amount != 0, let original = bankMinor(c[5]) else { return nil }
    return BankRow(source: "А-БАНК", date: d, signed: amount, note: bankRedact(c[2]), mcc: Int(bankClean(c[3])), original: abs(original), currency: bankClean(c[6]), fee: abs(bankMinor(c[8]) ?? 0))
}
/// date1904: a workbook of an old Excel for Mac counts days from 1904.
func excelBankDate(_ value: String, date1904: Bool = false) -> Date? {
    if let d = bankDate(value) { return d }
    guard let days = Double(value), days.isFinite else { return nil }
    let serial = date1904 ? days + 1462 : days
    guard serial > 30_000, serial < 100_000 else { return nil }
    // Excel serial encodes a local wall-clock date, not UTC.
    let wall = Date(timeIntervalSince1970: ((serial - 25569) * 86400).rounded())
    BankDateFormatters.lock.lock()
    let text = BankDateFormatters.excelWall.string(from: wall)
    BankDateFormatters.lock.unlock()
    return bankDate(text)
}
func bankMCC(_ s:String) -> Int? { guard let n = Double(s), n.isFinite, n >= 0, n <= 9999, n.rounded() == n else { return nil }; return Int(n) }
func otpRow(_ c: [String], date1904: Bool = false) -> BankRow? {
    guard c.count >= 21, bankClean(c[20]).lowercased() == "підтверджено", let d = excelBankDate(c[0], date1904: date1904), c[7] == "UAH", let n = bankMinor(c[6]), n != 0 else { return nil }
    let incoming = c[1] == "Поповнення"; guard incoming || c[1] == "Списання" else { return nil }
    guard (incoming && n > 0) || (!incoming && n < 0) else { return nil }
    return BankRow(source: "ОТП", date: d, signed: n, note: bankRedact([c[13],c[19]].filter{ !$0.isEmpty }.joined(separator: " · ")), mcc: bankMCC(c[18]), original: bankMinor(c[8]).map(abs), currency: c[9], fee: abs(bankMinor(c[10]) ?? 0), warning: (bankMinor(c[10]) ?? 0) != 0 ? "Комісію не додано повторно; звірте суму." : nil, operationType: c[1])
}
// XLSX XML parsing independent of zip library; only values, never evaluate formulas.
final class BankXML: NSObject, XMLParserDelegate {
    var shared: [String] = []; var rows: [[String]] = []
    var row: [String] = []; var current = ""; var cell = ""; var kind = ""; var column = 0; var inText = false; var inValue = false; var inCell = false; var inShared = false; var isShared: Bool
    init(shared: Bool, strings: [String] = []) { isShared = shared; self.shared = strings }
    func parse(_ data: Data) throws { let p = XMLParser(data:data); p.shouldResolveExternalEntities = false; p.delegate = self; guard p.parse() else { throw BankFailure.format } }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String:String]) {
        if name == "si" { current = ""; inShared = true }
        if name == "row" {
            row = []
            // Excel leaves out empty rows. They are kept so that a line has the number that Excel shows.
            if let number = a["r"].flatMap({ Int($0) }), number > rows.count + 1, number - rows.count <= 1_000 {
                rows += Array(repeating: [], count: number - rows.count - 1)
            }
        }
        if name == "c" { inCell = true; cell = ""; kind = a["t"] ?? ""; column = 0; for x in (a["r"] ?? "").utf8.prefix(while: { $0 >= 65 && $0 <= 90 }) { if column > 256 { break }; column = column * 26 + Int(x - 64) }; column -= 1 }
        if name == "t" { inText = true }
        if name == "v" { inValue = true }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inShared && inText { current += string }; if inCell && (inValue || inText) { cell += string } }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "t" { inText = false }; if name == "v" { inValue = false }
        if name == "si" { shared.append(current); inShared = false }
        if name == "c" { inCell = false; if column >= 0 && column < 256 { while row.count <= column { row.append("") }; if kind == "s" { if let i = Int(cell), shared.indices.contains(i) { row[column] = shared[i] } } else { row[column] = cell } } }
        if name == "row" { rows.append(row) }
    }
}
func otpBatch(_ rows: [[String]], date1904: Bool = false) throws -> BankBatch {
    guard let h = rows.firstIndex(where: { $0.count >= 21 && $0[0].contains("Дата та час проведення операції") && $0[20] == "Статус" }) else { throw BankFailure.format }
    var batch = BankBatch()
    for (i, r) in rows.enumerated() where i > h && r.count > 1 && (r[1] == "Поповнення" || r[1] == "Списання") {
        if let item = otpRow(r, date1904: date1904) { batch.rows.append(item); continue }
        let status = r.count > 20 ? bankClean(r[20]) : ""
        batch.skip(line: i + 1, date: excelBankDate(r[0], date1904: date1904).map(bankDayLabel) ?? r[0],
                   reason: status.isEmpty || status.lowercased() == "підтверджено" ? "рядок не прочитано" : "статус «\(status)»")
    }
    let debit=rows.first(where:{$0.first?.contains("оборотів по дебету") == true}).flatMap{$0.count>1 ? bankMoneyCell($0[1])?.0:nil}
    let credit=rows.first(where:{$0.first?.contains("оборотів по кредиту") == true}).flatMap{$0.count>1 ? bankMoneyCell($0[1])?.0:nil}
    batch.reconciliation=bankReconcile(batch,debit:debit,credit:credit)
    // Step A: the labelled account number identifies the Finami account, as for PUMB and Privat statements.
    batch.statementIBAN=rows.first(where:{bankClean($0.first ?? "") == "Номер рахунку"}).flatMap{$0.count>1 ? bankNormalizedIBAN($0[1]):nil}
    return batch
}
struct MonoAccount: Codable, Identifiable { var id: String; var currencyCode: Int; var type: String?; var maskedPan: [String]?; var balance: Int64; var creditLimit: Int64? = nil }
struct MonoClient: Codable { var accounts: [MonoAccount] }
struct MonoItem: Codable { var id: String; var time: Int64; var description: String; var mcc: Int; var amount: Int64; var operationAmount: Int64; var currencyCode: Int; var commissionRate: Int64; var hold: Bool? }
/// monobank answers with at most 500 operations, the newest first. A full answer means that older ones can be missing:
/// the next request ends at the oldest one. nil = the whole period is here.
func monoOlderEnd(_ items: [MonoItem], start: Int64, end: Int64) -> Int64? {
    guard items.count >= 500, let oldest = items.map(\.time).min(), oldest > start else { return nil }
    return oldest < end ? oldest : end - 1
}
/// Parts overlap in the second between them.
func monoJoined(_ parts: [[MonoItem]]) -> [MonoItem] {
    var seen = Set<String>()
    return parts.flatMap { $0 }.filter { seen.insert($0.id).inserted }
}
func monoRows(_ items: [MonoItem], account: String) -> BankBatch {
    var batch = BankBatch()
    for i in items {
        guard i.hold != true, i.amount != 0, i.amount >= -1_000_000_000_000, i.amount <= 1_000_000_000_000, i.operationAmount >= -1_000_000_000_000, i.operationAmount <= 1_000_000_000_000, i.commissionRate >= -1_000_000_000_000, i.commissionRate <= 1_000_000_000_000, i.time >= 0, i.time <= 253_402_300_799 else { batch.rejected += 1; continue }
        let code = [980:"UAH",840:"USD",978:"EUR",985:"PLN",826:"GBP"][i.currencyCode] ?? String(i.currencyCode)
        batch.rows.append(BankRow(source:"monobank",date:Date(timeIntervalSince1970:Double(i.time)),signed:i.amount,note:bankRedact(i.description),mcc:i.mcc,original:abs(i.operationAmount),currency:code,fee:i.commissionRate,reference:account+":"+i.id))
    }
    return batch
}
func mccCategory(_ mcc: Int?, incoming: Bool) -> String? {
    guard !incoming, let mcc else { return nil }
    switch mcc { case 5411, 5422, 5441, 5451, 5462, 5499: return "🛒 Продукти"; case 4121: return "🚕 Таксі"; case 4111, 4131: return "🚗 Транспорт"; case 5541, 5542: return "⛽ Паливо"; case 5812, 5814: return "🍽️ Ресторани"; case 5912: return "💊 Здоров’я"; case 4814: return "📱 Зв’язок"; case 4900: return "🧾 Комунальні"; case 5995: return "🐾 Тварини"; default: return nil }
}
func bankNewRows(_ incoming: [BankRow], existing: [String]) -> [BankRow] {
    // For identical statement rows preserve multiplicity, but only import the excess on re-import.
    var counts: [String:Int] = [:]; existing.forEach { counts[$0, default:0] += 1 }
    var seen: [String:Int] = [:]; var result: [BankRow] = []
    for row in incoming { seen[row.key, default:0] += 1; if row.reference != nil && seen[row.key, default:0] > 1 { continue }; if seen[row.key, default:0] > counts[row.key, default:0] { result.append(row) } }
    return result
}

// Classification changes reporting, never the signed movement of funds. Ambiguous transfers stay unclassified.
func bankKind(signed: Int64, note: String, mcc: Int?, operationType: String?, creditAccount: Bool, knownMerchant: Bool = false) -> String {
    let n = note.lowercased(), t = (operationType ?? "").lowercased()
    func has(_ words: [String]) -> Bool { words.contains { n.contains($0) || t.contains($0) } }
    let transfer = [4829, 6010, 6011, 6012, 6051, 6536, 6537, 6538, 6540].contains(mcc ?? -1) || has(["переказ", "transfer", "account ", "card*", "поповнення", "зняття готівки", "cash withdrawal"])
    if signed > 0 {
        if has(["повернення покупки", "повернення товару", "refund", "reversal"]) || t == "повернення" || t.contains("повернення коштів") { return "refund" }
        if has(["погашення кредиту", "погашення заборгованості", "repayment", "погашення кредитної"]) { return creditAccount ? "creditRepaymentIncoming" : "unclassifiedCredit" }
        if has(["видача кредиту", "отримання кредиту", "кредитні кошти", "loan disbursement"]) { return "creditDraw" }
        if !transfer && (t == "дохід" || has(["зарплат", "заробітн", "стипенд", "salary", "кешбек", "cashback", "виплата винагороди", "нагороди з пумб", "нарахування відсотків", "пенсія"])) { return "income" }
        if transfer { return "unclassifiedCredit" }
        return "unclassifiedCredit"
    }
    // «Розстрочка (регулярний платіж)» is how OTP names an installment payment (step A, 2026-12-09).
    if has(["погашення кредиту", "погашення заборгованості", "loan repayment", "погаш. з-ті за кред. договором", "розстрочка ("]) { return "creditRepayment" }
    if t.contains("покупка") || t == "оплата" { return "expense" }
    // A fee that names its transfer, and a mobile top-up, are spending although they use the words of a transfer.
    if n.hasPrefix("комісія") || t.hasPrefix("комісія") || mcc == 4814 { return "expense" }
    if transfer { return "unclassifiedDebit" }
    if knownMerchant { return "expense" }
    if t.contains("покупка") || mccCategory(mcc,incoming:false) != nil || has(["комісія", "відсотки за кредит", "fee", "uklon", "bolt.eu", "apteka", "thrash", "torba"]) { return "expense" }
    if let mcc, (mcc >= 3000 && mcc < 9000) && ![4829,6010,6011,6012,6051,6536,6537,6538,6540].contains(mcc) { return "expense" }
    return "unclassifiedDebit"
}

// Only a uniquely labelled masked card in the statement header is trusted.
func bankStatementLastFour(_ header: String) -> String? {
    let pattern = #"(?im)(?:номер\s+картки|номер\s+карти|картка|card\s+number)\s*[:№]?\s*(?:[0-9*•xX]{4}[ \t-]*){2,3}([0-9]{4})(?![0-9])"#
    guard let regex=try? NSRegularExpression(pattern:pattern) else{return nil}
    let matches=Set(regex.matches(in:header,range:NSRange(header.startIndex...,in:header)).compactMap{match -> String? in guard let full=Range(match.range,in:header),header[full].contains(where:{"*•xX".contains($0)}),let capture=Range(match.range(at:1),in:header) else{return nil};return String(header[capture])})
    return matches.count == 1 ? matches.first : nil
}
func bankCanonicalName(_ raw:String) -> String {
    let value=raw.lowercased().filter{$0.isLetter || $0.isNumber}
    if ["пумб","pumb"].contains(value){return "pumb"}
    if ["абанк","abank","акцентбанк"].contains(value){return "abank"}
    if ["отп","otp","otpbank","отпбанк"].contains(value){return "otp"}
    if ["monobank","mono","монобанк"].contains(value){return "mono"}
    if ["приватбанк","приват24","приват","privatbank","privat24"].contains(value){return "privat"}
    return value
}

/// A file that does not name its bank says nothing against an account.
func bankNamesItself(_ source: String) -> Bool { !["csv", "excel"].contains(source.lowercased()) }

// Statement identity is taken from its labelled header, never from a counterparty in the table.
func bankNormalizedIBAN(_ raw:String) -> String? {
    let v = raw.uppercased().filter { !$0.isWhitespace }
    guard v.range(of:#"^UA[0-9]{27}$"#,options:.regularExpression) != nil else{return nil}
    return v
}
func bankStatementIBAN(_ header:String) -> String? {
    let prefix = header.components(separatedBy:"Інформація про рух коштів").first ?? header
    let pattern = #"(?i)за\s+рахунком\s*№?\s*[:]?\s*(UA(?:[ \t]*[0-9]){27})(?![0-9])"#
    guard let regex=try? NSRegularExpression(pattern:pattern) else{return nil}
    let found=Set(regex.matches(in:prefix,range:NSRange(prefix.startIndex...,in:prefix)).compactMap { match -> String? in
        guard let r=Range(match.range(at:1),in:prefix) else{return nil};return bankNormalizedIBAN(String(prefix[r]))
    })
    return found.count == 1 ? found.first : nil
}
func bankRowMask(_ value:String) -> String? {
    let clean=value.filter{!$0.isWhitespace}
    guard clean.range(of:#"^[0-9]{4,8}[*•xX]{4,8}[0-9]{4}$"#,options:.regularExpression) != nil else{return nil}
    return String(clean.suffix(4))
}

func bankCreditContractSuffix(_ text:String)->String? {
    let pattern = #"(?i)(?:кред\.\s*договором|кредитним\s+договором|кредитного\s+договору)\s*№?\s*([0-9]{4,24})(?![0-9])"#
    guard let regex=try? NSRegularExpression(pattern:pattern),let m=regex.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),let range=Range(m.range(at:1),in:text) else{return nil}
    return String(text[range].suffix(4))
}

// MARK: - I1 (2026-12-09, owner-approved): Excel and CSV tables of any bank, read by their column names.
// The OTP template is tried first and keeps its exact rules. Other tables are recognised by the header words
// (date, amount or debit/credit, description...). Only the UAH movement of the account is recorded; rows in
// another account currency, declined or pending rows are counted as skipped, never guessed.

/// The text of an export: UTF-8 or UTF-16, then Windows-1251, which older bank exports use.
private func bankText(_ data: Data) -> String? {
    if data.starts(with: [0xEF, 0xBB, 0xBF]) { return String(data: data.dropFirst(3), encoding: .utf8) }
    if data.starts(with: [0xFF, 0xFE]) { return String(data: data.dropFirst(2), encoding: .utf16LittleEndian) }
    if data.starts(with: [0xFE, 0xFF]) { return String(data: data.dropFirst(2), encoding: .utf16BigEndian) }
    // UTF-16 without a mark: spaces, digits and separators have a zero byte, which no other text has.
    let head = Array(data.prefix(2_000))
    if head.contains(0) {
        let zeros = head.indices.filter { head[$0] == 0 }
        return String(data: data, encoding: zeros.filter { $0 % 2 == 1 }.count * 2 > zeros.count ? .utf16LittleEndian : .utf16BigEndian)
    }
    return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1251)
}
func bankCSVRows(_ data: Data) -> [[String]]? { try? bankCSVTable(data) }
/// Rows of a CSV export. The separator (; , | or tab) is the one that splits the header; without a known header the one
/// used most in the first lines. Quoted fields may hold separators, quotes and line breaks.
func bankCSVTable(_ data: Data) throws -> [[String]] {
    guard data.count <= 5_000_000 else { throw BankFailure.tooLarge("5 МБ") }
    guard !data.isEmpty, let text = bankText(data) else { throw BankFailure.format }
    let sample = text.split(whereSeparator: \.isNewline).prefix(30)
    func uses(_ separator: Character) -> Int { sample.reduce(0) { total, line in total + line.filter { $0 == separator }.count } }
    let used = ([";", ",", "\t", "|"] as [Character]).filter { uses($0) > 0 }
    let splitting = used.filter { separator in
        sample.contains { line in
            let cells = line.split(separator: separator, omittingEmptySubsequences: false).map { $0.filter { $0 != "\"" } }
            return cells.count >= 3 && bankTableColumns(cells) != nil
        }
    }
    guard let separator = (splitting.isEmpty ? used : splitting).max(by: { uses($0) < uses($1) }) else { throw BankFailure.format }
    let chars = Array(text)
    var rows: [[String]] = [], row: [String] = [], field = "", quoted = false, i = 0
    var line = 1, opened = 1
    while i < chars.count {
        let c = chars[i]
        if c.isNewline { line += 1 }
        if quoted {
            if c == "\"" {
                if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 }
                else {
                    quoted = false
                    // A field over several lines that ends in the middle of a word: a lost quote has swallowed other rows.
                    let next = chars[(i + 1)...].first { $0 == separator || $0.isNewline || !$0.isWhitespace }
                    if line > opened, let next, next != separator, !next.isNewline { throw BankFailure.openQuote(opened) }
                }
            } else { field.append(c) }
        } else if c == "\"" && field.trimmingCharacters(in: .whitespaces).isEmpty {
            quoted = true; field = ""; opened = line
        } else if c == separator {
            row.append(field); field = ""
        } else if c.isNewline {
            row.append(field); field = ""; rows.append(row); row = []
            guard rows.count <= 100_000 else { throw BankFailure.tooManyRows }
        } else { field.append(c) }
        i += 1
    }
    guard !quoted else { throw BankFailure.openQuote(opened) }
    if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
    return rows.map { $0.map(bankClean) }
}

/// Columns found in a table header. Indices are zero-based cells of the header row.
struct BankTableColumns: Equatable {
    var date: Int
    var time: Int? = nil
    var posting: Int? = nil
    var amount: Int? = nil
    var debit: Int? = nil
    var credit: Int? = nil
    var currency: Int? = nil
    var original: Int? = nil
    var originalCurrency: Int? = nil
    var notes: [Int] = []
    var category: Int? = nil
    var mcc: Int? = nil
    var fee: Int? = nil
    var status: Int? = nil
    var type: Int? = nil
    /// The currency that the header of the amount names: «Сума в валюті картки (USD)».
    var accountCurrency: String? = nil
}

/// One code for «грн», «₴», «980» and «UAH». nil = not a currency.
func bankCurrencyCode(_ raw: String) -> String? {
    let value = bankClean(raw).uppercased().trimmingCharacters(in: CharacterSet(charactersIn: ".()"))
    let known = ["ГРН": "UAH", "₴": "UAH", "980": "UAH", "ГРИВНЯ": "UAH", "$": "USD", "840": "USD", "ДОЛАР": "USD", "€": "EUR", "978": "EUR", "ЄВРО": "EUR", "985": "PLN", "ZŁ": "PLN", "£": "GBP", "826": "GBP"]
    if let code = known[value] { return code }
    return value.count == 3 && value.allSatisfy { $0.isASCII && $0.isLetter } ? value : nil
}
private func bankHeaderCurrency(_ header: String) -> String? {
    let words = Set(header.split { !$0.isLetter && !"₴$€£".contains($0) }.map(String.init))
    let codes = Set(["uah", "грн", "₴", "usd", "$", "eur", "€", "євро", "pln", "gbp", "£", "chf", "czk", "cad"].filter(words.contains).compactMap(bankCurrencyCode))
    return codes.count == 1 ? codes.first : nil
}

func bankTableColumns(_ header: [String]) -> BankTableColumns? {
    let h = header.map { bankClean($0).lowercased() }
    func has(_ i: Int, _ words: [String]) -> Bool { words.contains { h[i].contains($0) } }
    let cells = h.indices.filter { !h[$0].isEmpty }
    let dates = cells.filter { has($0, ["дата", "date"]) && !has($0, ["народж", "birth"]) }
    guard let date = dates.first(where: { has($0, ["операц", "транзакц", "transaction", "здійсн"]) }) ?? dates.first else { return nil }
    var c = BankTableColumns(date: date)
    c.posting = dates.first { $0 != date && has($0, ["обробк", "списан", "постинг", "posting", "проведен", "валютув"]) }
    c.time = cells.first { $0 != date && (h[$0] == "час" || h[$0] == "time" || h[$0].hasPrefix("час операц")) }
    let foreign = ["транзакц", "оригінал", "original", "валюті операції", "валюта операції"]
    let money = cells.filter { has($0, ["сума", "сумма", "amount"]) && !has($0, ["залишок", "баланс", "balance", "кешбек", "cashback", "комісі", "fee", "ліміт"]) }
    func score(_ i: Int) -> Int { (has(i, ["картк", "рахун", "card", "account", "грн", "uah"]) ? 2 : 0) - (has(i, foreign) ? 3 : 0) }
    // «Сума дебет» and «Сума кредит» are the two directions of one movement, not one amount.
    let spent = cells.first { !dates.contains($0) && has($0, ["дебет", "debit", "видаток", "витрати", "списан"]) }
    let received = cells.first { !dates.contains($0) && $0 != spent && has($0, ["кредит", "credit", "надходж", "зарахув", "прихід"]) && !has($0, ["ліміт", "limit"]) }
    let directed = [spent, received].compactMap { $0 }
    let undirected = directed.count == 2 && directed.allSatisfy(money.contains) ? money.filter { !directed.contains($0) } : money
    c.amount = undirected.filter { score($0) >= 0 }.max { score($0) < score($1) }
    c.original = money.first { $0 != c.amount && has($0, foreign) }
    if c.amount == nil {
        c.debit = spent
        c.credit = received
        guard c.debit != nil, c.credit != nil else { return nil }
    }
    let currencies = cells.filter { has($0, ["валюта", "currency"]) && !has($0, ["сума", "amount"]) }
    c.currency = currencies.first { !has($0, foreign) }
    c.originalCurrency = currencies.first { has($0, foreign) }
    c.accountCurrency = (c.amount ?? c.debit).flatMap { bankHeaderCurrency(h[$0]) }
    // monobank: «Сума в валюті картки (UAH)», «Сума в валюті операції», «Валюта». The amount already names the card, so the
    // currency is the one of the purchase.
    if let plain = c.currency, c.originalCurrency == nil, c.original != nil, let amount = c.amount,
       !has(plain, ["картк", "рахун", "card", "account"]), has(amount, ["картк", "рахун", "card", "account"]) || c.accountCurrency != nil {
        c.originalCurrency = plain; c.currency = nil
    }
    c.category = cells.first { has($0, ["категорія", "category"]) }
    c.mcc = cells.first { has($0, ["mcc"]) }
    c.fee = cells.first { has($0, ["комісі", "fee", "commission"]) && !has($0, ["валюта", "currency"]) }
    c.status = cells.first { has($0, ["статус", "status"]) }
    c.type = cells.first { has($0, ["тип", "type", "напрям", "direction"]) && !has($0, ["картк", "card", "рахун", "account"]) }
    let used = Set([c.date, c.amount, c.debit, c.credit, c.category, c.mcc, c.fee, c.status, c.type].compactMap { $0 })
    c.notes = cells.filter { !used.contains($0) && has($0, ["опис", "призначення", "деталі", "description", "details", "контрагент", "одержувач", "отримувач", "merchant", "торгов", "коментар", "назва"]) }
    return c
}

/// An amount cell as minor units: "1 234,56", "-1234.56", "1,234.56", "(12.50)", "100.00 UAH".
/// "1,234" is a thousand or a little more than one: without the grouping of its column it is not read at all.
/// exactDot: a number of an Excel cell always has a decimal point.
func bankLooseMinor(_ raw: String, grouping: Character? = nil, exactDot: Bool = false) -> Int64? {
    if exactDot, let value = bankExponentMinor(raw) { return value }
    guard let cell = bankAmountCell(raw) else { return nil }
    var s = cell.digits
    if let comma = s.lastIndex(of: ","), let dot = s.lastIndex(of: ".") {
        if comma < dot { s.removeAll { $0 == "," } } else { s.removeAll { $0 == "." } }
    } else if let mark = s.first(where: { $0 == "," || $0 == "." }) {
        let groups = s.split(separator: mark, omittingEmptySubsequences: false)
        let thousands = groups.count > 1 && (1...3).contains(groups[0].count) && groups[0] != "0" && groups.dropFirst().allSatisfy { $0.count == 3 }
        if thousands && (groups.count > 2 || mark == grouping) { s.removeAll { $0 == mark } }
        else if thousands && !(mark == "." && exactDot) { return nil }
    }
    guard let value = bankMinor(s) else { return nil }
    return cell.sign == "-" ? -value : value
}
/// One written amount: its sign and its digits with separators. Between the digits only separators in their places can stand:
/// "100/50", "1e5" and "1,2.34" are not amounts. Around them only one sign or brackets and one currency are allowed, not "xx100".
/// currency: the code of the currency that is written in the cell itself. The caller decides whether it can stand there.
private func bankAmountCell(_ raw: String) -> (sign: Character?, digits: String, currency: String?)? {
    let s = bankClean(raw).map { bankDashes.contains($0) ? "-" : $0 }
    func digit(_ c: Character) -> Bool { ("0"..."9").contains(c) && c.isASCII }
    guard var first = s.firstIndex(where: digit), let last = s.lastIndex(where: digit) else { return nil }
    // ".50", but not the point of "грн.50".
    if first > 0, s[first - 1] == "." || s[first - 1] == ",", first == 1 || !s[first - 2].isLetter { first -= 1 }
    let before = String(s[..<first]), after = String(s[(last + 1)...]), signs = before.filter { $0 == "-" || $0 == "+" }
    let brackets = before.contains("(") && after.contains(")")
    /// nil: something else than a currency is written. An empty text: nothing is.
    func currency(_ text: String, _ service: String) -> String? {
        let word = text.filter { !$0.isWhitespace && !service.contains($0) }.lowercased()
        return word.isEmpty ? "" : bankCurrencyMarks[word.hasSuffix(".") ? String(word.dropLast()) : word]
    }
    // Brackets already are a minus, so "(+100)" and "-(100)" contradict themselves.
    guard signs.count <= 1, !brackets || signs.isEmpty, let left = currency(before, brackets ? "(" : "-+"), let right = currency(after, brackets ? ")" : ""),
          left.isEmpty || right.isEmpty || left == right, let digits = bankGroupedDigits(String(s[first...last])) else { return nil }
    let code = left.isEmpty ? right : left
    return (brackets ? "-" : signs.first, digits, code.isEmpty ? nil : code)
}
/// The digits without spaces and apostrophes, when these and two different separators stand between groups of three digits.
/// A single kind of separator stays: "1,234" needs the other amounts of its column.
private func bankGroupedDigits(_ text: String) -> String? {
    func grouped(_ whole: Substring, _ isMark: (Character) -> Bool) -> Bool {
        let groups = whole.split(omittingEmptySubsequences: false, whereSeparator: isMark)
        return groups.allSatisfy { $0.allSatisfy(\.isNumber) } && (groups.count == 1 || ((1...3).contains(groups[0].count) && groups.dropFirst().allSatisfy { $0.count == 3 }))
    }
    let marks = Set(text.filter { !$0.isNumber }), spaces: Set<Character> = [" ", "'", "’"]
    guard marks.isSubset(of: spaces.union([",", "."])) else { return nil }
    if marks.isDisjoint(with: spaces) && !marks.isSuperset(of: [",", "."]) { return text }
    // Here the last «,» or «.» can only begin the fraction, and one kind of mark divides the thousands.
    let point = text.lastIndex { $0 == "," || $0 == "." }, whole = text[..<(point ?? text.endIndex)]
    guard Set(whole.filter { !$0.isNumber }).count <= 1, !(point.map { whole.contains(text[$0]) } ?? false), grouped(whole, { !$0.isNumber }),
          point.map({ text[text.index(after: $0)...].allSatisfy(\.isNumber) }) ?? true else { return nil }
    return text.filter { !spaces.contains($0) }
}
private let bankCurrencyMarks: [String: String] = Dictionary(Locale.commonISOCurrencyCodes.map { ($0.lowercased(), $0.uppercased()) }, uniquingKeysWith: { first, _ in first })
    .merging(["грн": "UAH", "гривня": "UAH", "гривні": "UAH", "гривень": "UAH", "₴": "UAH", "$": "USD", "долар": "USD", "€": "EUR", "євро": "EUR", "zł": "PLN", "£": "GBP"], uniquingKeysWith: { _, mark in mark })
private let bankDashes: Set<Character> = ["-", "−", "–", "—", "‒", "―", "‐", "‑", "﹣", "－"]
/// Excel keeps a number as "1E3" or "-1.5E-2" too.
private func bankExponentMinor(_ raw: String) -> Int64? {
    let s = bankClean(raw)
    guard s.contains("E") || s.contains("e"), s.range(of: #"^[+-]?\d+(\.\d+)?[eE][+-]?\d{1,3}$"#, options: .regularExpression) != nil,
          let value = Decimal(string: s, locale: Locale(identifier: "en_US_POSIX")), abs(value) <= 10_000_000_000 else { return nil }
    return bankMinor("\(value)")
}
/// Something is written in the cell, but it is not an amount. A dash, a lone currency or «немає» only says that there is none.
private func bankDamagedAmount(_ raw: String, _ value: Int64?) -> Bool {
    guard value == nil else { return false }
    let text = raw.lowercased().filter { !$0.isWhitespace && !bankDashes.contains($0) && $0 != "." }
    return !text.isEmpty && !["н/д", "n/a", "na", "немає", "нема", "відсутня", "відсутній", "безкомісії", "none", "null", "nil",
                              "грн", "uah", "₴", "usd", "$", "eur", "€", "pln", "zł", "gbp", "£"].contains(text)
}
/// The sign that is written in an amount that was read. nil: there is no sign, or it is not an amount.
private func bankWrittenSign(_ raw: String, exactDot: Bool) -> Character? {
    if exactDot, bankExponentMinor(raw) != nil { return bankClean(raw).first.flatMap { "+-".contains($0) ? $0 : nil } }
    return bankAmountCell(raw)?.sign
}
private let bankTotalHeads: Set<String> = ["разом", "всього", "усього", "підсумок", "підсумки", "залишок", "залишки", "баланс", "сальдо", "оборот", "обороти",
    "итого", "всего", "остаток", "total", "totals", "subtotal", "balance"]
private let bankTotalWords: Set<String> = ["за", "на", "по", "з", "із", "до", "від", "і", "та", "період", "періоду", "день", "дня", "тиждень", "місяць", "місяця", "рік", "року",
    "початок", "кінець", "дату", "рахунок", "рахунку", "картці", "виписці", "операцій", "операціями", "дебет", "дебету", "дебетом", "кредит", "кредиту", "кредитом",
    "витрат", "витрати", "надходжень", "надходження", "списань", "зарахувань", "сума", "загальна", "загальний", "вхідний", "вихідний", "початковий", "кінцевий",
    "поточний", "доступний", "грн", "гривень", "uah", "січень", "лютий", "березень", "квітень", "травень", "червень", "липень", "серпень", "вересень", "жовтень",
    "листопад", "грудень", "січня", "лютого", "березня", "квітня", "травня", "червня", "липня", "серпня", "вересня", "жовтня", "листопада", "грудня", "for", "of", "the", "at", "by", "period", "day", "month", "year", "start", "end", "grand", "opening", "closing", "beginning", "ending",
    "available", "current", "account", "statement", "debit", "credit", "amount"]
/// «Разом за період», but not «Разом Маркет»: the whole text is made of the words of a total. "TOTAL 4521" is a filling station.
private func bankTotalLabel(_ text: String) -> Bool {
    let words = text.lowercased().split { !$0.isLetter }.map(String.init)
    guard words.contains(where: bankTotalHeads.contains), words.allSatisfy({ bankTotalHeads.contains($0) || bankTotalWords.contains($0) }) else { return false }
    if words.count > 1 || !text.contains(where: \.isNumber) { return true }
    // Accept a calendar date after a single heading, but never a bare store number such as TOTAL 4521.
    let label = text.lowercased()
    guard let head = words.first, label.hasPrefix(head) else { return false }
    let suffix = label.dropFirst(head.count).trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
    guard let date = bankWrittenDay(suffix, monthFirst: false), date.rest.isEmpty else { return false }
    return bankDate(date.day) != nil
}
/// The separator of thousands, when other amounts of the file prove it: "1,234.50", "1.234.567" or "12.50".
func bankGrouping(_ cells: [String]) -> Character? {
    var grouping = Set<Character>(), decimal = Set<Character>()
    for cell in cells {
        guard let s = bankAmountCell(cell)?.digits else { continue }
        let marks = s.filter { $0 == "," || $0 == "." }
        guard let last = marks.last, let first = marks.first else { continue }
        if first != last { grouping.insert(first); decimal.insert(last) }
        else if marks.count > 1 { grouping.insert(first) }
        else if let tail = s.split(separator: last, omittingEmptySubsequences: false).last, (1...2).contains(tail.count) { decimal.insert(last) }
    }
    let proven = grouping.union(decimal == ["."] ? [","] : decimal == [","] ? ["."] : [])
    guard proven.count == 1, let mark = proven.first, !decimal.contains(mark) else { return nil }
    return mark
}

private enum BankDatePatterns {
    static let tail = #"(?:\s*р\.?)?(?:,?\s+(?:о\s+)?(\S.*))?$"#
    static let numeric = try? NSRegularExpression(pattern: #"^(\d{1,2})([./-])(\d{1,2})[./-](\d{4}|\d{2})"# + tail)
    static let yearFirst = try? NSRegularExpression(pattern: #"^(\d{4})[./-](\d{1,2})[./-](\d{1,2})"# + tail)
    static let named = try? NSRegularExpression(pattern: #"^(\d{1,2})\s+(\p{L}{3,})\.?\s+(\d{4})"# + tail)
    static let instant = try? NSRegularExpression(pattern: #"^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2})(:\d{2})?(?:\.\d+)?\s?(Z|[+-]\d{2}:?\d{2})?$"#)
    static let months = ["січ": 1, "лют": 2, "бер": 3, "кві": 4, "тра": 5, "чер": 6, "лип": 7, "сер": 8, "вер": 9, "жов": 10, "лис": 11, "гру": 12,
                         "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12]
    static func parts(_ expression: NSRegularExpression?, _ text: String) -> [String]? {
        guard let match = expression?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
}
/// The day of a written date as "dd.MM.yyyy" and the text after it.
private func bankWrittenDay(_ s: String, monthFirst: Bool) -> (day: String, rest: String)? {
    func text(_ day: Int?, _ month: Int?, _ year: String) -> String? {
        guard let day, let month, (1...31).contains(day), (1...12).contains(month) else { return nil }
        return (day < 10 ? "0" : "") + String(day) + "." + (month < 10 ? "0" : "") + String(month) + "." + (year.count == 2 ? "20" : "") + year
    }
    if let p = BankDatePatterns.parts(BankDatePatterns.numeric, s) {
        let swapped = monthFirst && p[1] == "/"
        return text(Int(swapped ? p[2] : p[0]), Int(swapped ? p[0] : p[2]), p[3]).map { ($0, p[4]) }
    }
    if let p = BankDatePatterns.parts(BankDatePatterns.yearFirst, s) { return text(Int(p[2]), Int(p[1]), p[0]).map { ($0, p[3]) } }
    if let p = BankDatePatterns.parts(BankDatePatterns.named, s) { return text(Int(p[0]), BankDatePatterns.months[String(p[1].lowercased().prefix(3))], p[2]).map { ($0, p[3]) } }
    return nil
}
/// "2026-01-05T08:05:00Z" is a moment, not a clock on the wall. Without a zone it is the time of Kyiv, as in every statement.
private func bankInstant(_ s: String) -> Date? {
    guard let p = BankDatePatterns.parts(BankDatePatterns.instant, s) else { return nil }
    let clock = p[1] + (p[2].isEmpty ? ":00" : p[2])
    if p[3].isEmpty { return bankDate(p[0] + " " + clock) }
    let day = p[0].split(separator: "-").compactMap { Int($0) }, time = clock.split(separator: ":").compactMap { Int($0) }
    guard day.count == 3, time.count == 3, bankDate(p[0]) != nil, time[0] < 24, time[1] < 60, time[2] < 60 else { return nil }
    var seconds = 0
    if p[3] != "Z" {
        let digits = p[3].filter(\.isNumber)
        guard let hours = Int(digits.prefix(2)), let minutes = Int(digits.suffix(2)), hours <= 14, minutes < 60 else { return nil }
        seconds = (hours * 3600 + minutes * 60) * (p[3].hasPrefix("-") ? -1 : 1)
    }
    var calendar = Calendar(identifier: .gregorian)
    guard let zone = TimeZone(secondsFromGMT: seconds) else { return nil }
    calendar.timeZone = zone
    return calendar.date(from: DateComponents(year: day[0], month: day[1], day: day[2], hour: time[0], minute: time[1], second: time[2]))
}

/// A date cell, with an optional separate time cell: "02.01.2026 10:11", "2026-01-02T10:11:12", "2/1/26", "2 січня 2026", Excel serials.
/// monthFirst: another row of the same column proves "01/25/2026".
func bankLooseDate(_ raw: String, time: String? = nil, monthFirst: Bool = false, date1904: Bool = false) -> Date? {
    let s = bankClean(raw)
    if let serial = Double(s), serial.rounded() == serial, let fraction = time.flatMap({ Double(bankClean($0)) }), fraction > 0, fraction < 1 {
        return excelBankDate(String(serial + fraction), date1904: date1904)
    }
    if let moment = bankInstant(s) { return moment }
    guard let written = bankWrittenDay(s, monthFirst: monthFirst) else { return excelBankDate(s, date1904: date1904) }
    if !written.rest.isEmpty { return bankClockText(written.rest).flatMap { bankDate(written.day + " " + $0) } }
    return time.flatMap(bankClockText).flatMap { bankDate(written.day + " " + $0) } ?? bankDate(written.day)
}
/// The day of a skipped row as the list shows it.
private func bankDayLabel(_ date: Date) -> String {
    BankDateFormatters.lock.lock(); defer { BankDateFormatters.lock.unlock() }
    return BankDateFormatters.statement.last?.string(from: date) ?? ""
}

/// "9:05", "09:05:30" or an Excel time fraction (0.5 = 12:00:00) as "HH:mm" / "HH:mm:ss".
func bankClockText(_ raw: String) -> String? {
    let t = bankClean(raw)
    if t.range(of: #"^\d{1,2}:\d{2}(:\d{2})?$"#, options: .regularExpression) != nil { return t.count == 4 || t.count == 7 ? "0" + t : t }
    guard let fraction = Double(t), fraction.isFinite, fraction >= 0, fraction < 1 else { return nil }
    let seconds = min(86_399, Int((fraction * 86_400).rounded()))
    func two(_ n: Int) -> String { n < 10 ? "0" + String(n) : String(n) }
    return two(seconds / 3600) + ":" + two(seconds / 60 % 60) + ":" + two(seconds % 60)
}

/// The bank named above the table or in the file name; a stable label keeps re-imports of one bank's files together.
func bankTableSource(_ text: String, format: String) -> String {
    let t = text.lowercased()
    if t.contains("приват") || t.contains("privat") { return "ПриватБанк" }
    if t.contains("пумб") || t.contains("pumb") { return "ПУМБ" }
    if t.contains("отп") || t.contains("otp") { return "ОТП" }
    if t.contains("акцент") || t.contains("a-bank") || t.contains("а-банк") { return "А-БАНК" }
    if t.contains("monobank") || t.contains("монобанк") || t.contains("універсал") { return "monobank" }
    return format
}

/// What a word of the bank says about the movement of money. nil = it can go both ways.
enum BankDirection: String { case outgoing, incoming, skip }
func bankDirection(_ type: String) -> BankDirection? {
    let t = bankClean(type).lowercased()
    func has(_ words: [String]) -> Bool { words.contains { t.contains($0) } }
    if ["дт", "dt", "dr", "fee"].contains(t) || (t.count == 1 && t.allSatisfy(bankDashes.contains)) { return .outgoing }
    if ["кт", "kt", "ct", "cr", "+"].contains(t) { return .incoming }
    // A charge for a service is spending, whatever the service is: «Комісія за зарахування», «Комісія за вхідний переказ».
    // «Зарплата за» is another word. A charge that is itself returned is asked about.
    if ["комісія за ", "комісії за ", "плата за ", "commission for ", "fee for "].contains(where: t.hasPrefix) {
        return has(["повернен", "refunded", "сторн"]) && !has(["за повернен"]) ? nil : .outgoing
    }
    if t.hasPrefix("поверн"), t.contains("комісі") { return .incoming }
    // A shop returns money to the card, but a person returns a debt: the bank uses one word for both.
    if t.contains("поверн"), has(["борг", "позик", "позич", "кредиту", "кредитів"]) { return nil }
    if has(["поверн", "refund", "вхідн", "incoming"]) { return .incoming }
    if has(["вихідн", "outgoing", "поповнення моб"]) { return .outgoing }
    // Cash goes both ways, so its action decides. «Безготівковий» is not cash.
    let cash = t.split { !$0.isLetter }.contains { $0.hasPrefix("готівк") }
    // Cash that is a loan is money of the person and of the bank at once.
    if cash, has(["видач", "отриман"]), has(["кредит", "позик"]) { return nil }
    let out = has(["знят", "withdraw", "списан", "дебет", "debit", "видат", "витрат", "розхід", "расход"]) || (cash && has(["видач", "отриман"]))
    let into = has(["надходж", "зарахув", "поповн", "дохід", "доход", "прихід", "приход", "income", "deposit", "зарплат"]) || (cash && has(["внес", "внос"]))
    // «Комісія, зарахування» can be either.
    if into, has(["комісі", "commission"]), !t.contains("без комісі") { return nil }
    if out || into { return out && into ? nil : out ? .outgoing : .incoming }
    if has(["погашен", "переказ", "перевод", "transfer", "обмін", "exchange", "конверт"]) { return nil }
    if has(["оплат", "платіж", "платеж", "покупк", "purchase", "payment", "комісі", "commission"]) { return .outgoing }
    if has(["кредит", "credit"]) { return .incoming }
    return nil
}
/// A type of the bank whose rows wait for the answer «списання чи надходження». An empty name: the table has no types.
struct BankUnclearType: Equatable, Identifiable { var name: String; var count: Int; var id: String { name } }
func bankUnclearTypes(_ batch: BankBatch) -> [BankUnclearType] {
    var result: [BankUnclearType] = []
    for row in batch.rows where row.directionUnknown == true {
        let name = row.operationType ?? ""
        if let i = result.firstIndex(where: { $0.name == name }) { result[i].count += 1 } else { result.append(BankUnclearType(name: name, count: 1)) }
    }
    return result
}
/// Rows of a type without an answer are left out and counted, never recorded with a guessed sign.
func bankApplyDirections(_ batch: BankBatch, _ answers: [String: BankDirection]) -> BankBatch {
    var result = batch
    result.rows = []
    for row in batch.rows {
        guard row.directionUnknown == true else { result.rows.append(row); continue }
        guard let answer = answers[row.operationType ?? ""], answer != .skip else {
            result.skip(line: row.tableLine ?? 0, date: bankDayLabel(row.date), reason: "не вказано, списання це чи надходження")
            continue
        }
        var decided = row
        decided.signed = answer == .outgoing ? -abs(row.signed) : abs(row.signed)
        decided.directionUnknown = nil
        decided.directionAnswered = true
        result.rows.append(decided)
    }
    return result
}
private enum BankStatusMeaning { case done, refused, unknown }
private func bankStatus(_ raw: String) -> BankStatusMeaning {
    if raw.isEmpty { return .done }
    let status = raw.lowercased()
    // Only the finished form of a whole word: «виконано», not «виконання» or «виконується». «Незавершена» and "unsettled" hold a
    // word of success, but say the opposite.
    let stems = ["виконан", "проведен", "підтверджен", "завершен", "оброблен", "зарахован", "списан", "оплачен", "сплачен", "успішн"]
    let exact: Set = ["готово", "ok", "okay", "ок", "complete", "completed", "success", "successful", "successfully", "posted", "approved", "done", "settled",
                      "executed", "processed", "confirmed"]
    func finished(_ word: String) -> Bool { exact.contains(word) || stems.contains { word.hasPrefix($0) && ["о", "а", "і", "е", "ий"].contains(word.dropFirst($0.count)) } }
    var good = false, bad = false, doubt = status.contains("%")
    // A «не» belongs to its own part of the sentence: «Не потребує підтвердження, виконано».
    for part in status.split(whereSeparator: { ",;.:/()—–\n".contains($0) }) {
        var denial = false
        for word in part.split(whereSeparator: { !$0.isLetter }).map(String.init) {
            if ["не", "not", "non"].contains(word) { denial = true; continue }
            // «Частково виконано»: nothing says that it was this sum.
            if ["частков", "неповн", "partial"].contains(where: word.hasPrefix) || (denial && ["повн", "fully"].contains(where: word.hasPrefix)) { doubt = true }
            // «Ще не проведено» denies the next word that says how it ended.
            if finished(word) || (denial && ["пройш", "прийнят", "вдал", "дозволен", "paid", "accept", "authori"].contains { word.hasPrefix($0) }) {
                if denial { bad = true } else { good = true }
                denial = false
            } else if ["не", "un", "in", "non"].contains(where: { word.hasPrefix($0) && finished(String(word.dropFirst($0.count))) })
                        || (word.hasSuffix("ться") && ["викон", "заверш", "провод", "обробл", "зарахову", "підтверджу", "списує"].contains { word.hasPrefix($0) }) { bad = true }
        }
        // «Виконано не повністю», «Не потребує підтвердження»: what is denied is not clear.
        if denial { doubt = true }
    }
    if ["неуспіш", "невдал", "відхил", "скасов", "анульов", "помилк", "відмов", "fail", "error", "declin", "reject", "cancel", "void", "заплан", "schedul",
        "обробці", "процесі", "pending", "processing", "progress", "awaiting", "очіку", "заблок", "hold", "резерв"].contains(where: status.contains) { bad = true }
    // Both at once, «Виконано, без резерву», is for the person.
    return doubt || good == bad ? .unknown : good ? .done : .refused
}

func bankGenericBatch(_ rows: [[String]], format: String, name: String = "", date1904: Bool = false) throws -> BankBatch {
    guard let h = rows.prefix(60).firstIndex(where: { r in r.filter { !bankClean($0).isEmpty }.count >= 3 && bankTableColumns(r) != nil }),
          let c = bankTableColumns(rows[h]) else { throw BankFailure.format }
    let preamble = rows.prefix(h).flatMap { $0 }.joined(separator: " ")
    if let code = c.accountCurrency, code != "UAH" { throw BankFailure.accountCurrency(code) }
    let source = bankTableSource(preamble + " " + name, format: format)
    let body = rows.dropFirst(h + 1)
    func column(_ i: Int?) -> [String] { guard let i else { return [] }; return body.compactMap { $0.indices.contains(i) ? bankClean($0[i]) : nil } }
    let grouping = bankGrouping(column(c.amount) + column(c.debit) + column(c.credit) + column(c.original) + column(c.fee))
    func money(_ text: String) -> Int64? { bankLooseMinor(text, grouping: grouping, exactDot: format == "Excel") }
    // An amount in another currency is left out.
    func foreignCode(_ text: String) -> String? { bankAmountCell(text)?.currency.flatMap { $0 == "UAH" ? nil : $0 } }
    /// The amounts that change the account and its fee: "100 USD" is never 100 hryvnias.
    func accountMoney(_ text: String) -> Int64? { foreignCode(text) == nil ? money(text) : nil }
    // Only "1,234" can be explained by its three digits.
    func unreadReason(_ text: String) -> String {
        if text.isEmpty { return "немає суми" }
        return [",", "."].contains { bankLooseMinor(text, grouping: $0) != nil } ? "незрозуміла сума: три цифри після коми чи крапки можуть бути тисячами або дробом" : "незрозуміла сума"
    }
    let slashed = column(c.date).compactMap { text -> (Int, Int)? in
        let p = text.split(separator: "/"); guard p.count == 3, let a = Int(p[0]), let b = Int(p[1]) else { return nil }; return (a, b)
    }
    let monthFirst = slashed.contains { $0.1 > 12 } && !slashed.contains { $0.0 > 12 }
    let totals = ["разом", "всього", "усього", "підсум", "итого", "total", "оборот", "залишок", "баланс"]
    var batch = BankBatch()
    var foreignOnly: Set<String> = []
    // Only a table that writes signs at all can say that a positive amount is money in. Only its operations prove it: a total, a
    // refused operation or an amount that was left out says nothing about the others.
    var hasSigns = false
    // A sign of a doubtful row (a total, an unknown status) proves nothing, but the table is no longer one without signs.
    var doubtfulSigns = false, ownSign: Set<Int> = []
    for (i, r) in rows.enumerated() where i > h {
        func cell(_ i: Int?) -> String { guard let i, r.indices.contains(i) else { return "" }; return bankClean(r[i]) }
        guard r.contains(where: { !bankClean($0).isEmpty }) else { continue }
        let dateText = cell(c.date), line = i + 1
        let written = c.amount.map { cell($0) } ?? (cell(c.debit) + cell(c.credit))
        guard let date = bankLooseDate(dateText, time: c.time.map { cell($0) }, monthFirst: monthFirst, date1904: date1904) else {
            // Totals and notes under the table have no date. Every other row with an amount is an operation that was not read.
            if written.contains(where: \.isNumber), !r.contains(where: { value in totals.contains { bankClean(value).lowercased().hasPrefix($0) } }) {
                batch.skip(line: line, date: "", reason: dateText.isEmpty ? "немає дати" : "не прочитано дату")
            }
            continue
        }
        let day = bankDayLabel(date)
        let status = cell(c.status), meaning = bankStatus(status)
        if meaning == .refused { batch.skip(line: line, date: day, reason: "операцію не проведено: статус «\(status)»"); continue }
        let currencyText = cell(c.currency)
        if !currencyText.isEmpty, bankCurrencyCode(currencyText) != "UAH" {
            let code = bankCurrencyCode(currencyText) ?? currencyText
            foreignOnly.insert(code)
            batch.skip(line: line, date: day, reason: "валюта рядка \(code), а не гривня")
            continue
        }
        if let code = (c.amount == nil ? [cell(c.debit), cell(c.credit)] : [written]).compactMap(foreignCode).first {
            foreignOnly.insert(code)
            batch.skip(line: line, date: day, reason: "валюта рядка \(code), а не гривня")
            continue
        }
        var signed: Int64
        if c.amount != nil {
            guard let value = money(written) else {
                batch.skip(line: line, date: day, reason: unreadReason(written))
                continue
            }
            signed = value
        } else {
            let out = cell(c.debit), incoming = cell(c.credit)
            guard [out, incoming].allSatisfy({ !bankDamagedAmount($0, money($0)) }) else {
                batch.skip(line: line, date: day, reason: "незрозуміла сума"); continue
            }
            signed = abs(money(incoming) ?? 0) - abs(money(out) ?? 0)
        }
        guard signed != 0, signed >= -1_000_000_000_000, signed <= 1_000_000_000_000 else {
            batch.skip(line: line, date: day, reason: signed == 0 ? "сума 0" : "завелика сума"); continue
        }
        let type = cell(c.type), mcc = bankMCC(cell(c.mcc))
        // A total with a date looks like an operation. Only a person can say what it is.
        let labels = c.notes.map { cell($0) }.filter { $0.contains(where: \.isLetter) }
        // A zero-filled MCC is not evidence that this is a card purchase.
        let total = (mcc ?? 0) == 0 && (bankTotalLabel(type) || (!labels.isEmpty && labels.allSatisfy(bankTotalLabel)))
        if c.amount != nil, bankWrittenSign(written, exactDot: format == "Excel") != nil {
            ownSign.insert(batch.rows.count)
            if total || meaning == .unknown { doubtfulSigns = true } else { hasSigns = true }
        }
        var parts: [String] = []
        for part in c.notes.map({ cell($0) }) where !part.isEmpty && !parts.contains(part) { parts.append(part) }
        var row = BankRow(source: source, date: date, signed: signed, note: bankRedact(parts.joined(separator: " · ")))
        row.tableLine = line
        row.signDoubt = true
        row.mcc = mcc
        let original = cell(c.original), marked = bankAmountCell(original)?.currency, named = bankCurrencyCode(cell(c.originalCurrency))
        if let code = named ?? marked { row.currency = code }
        // "100 USD" in a row of euros: the original amount stays unknown.
        let disputed = marked != nil && named != nil && marked != named
        if !disputed, let value = money(original) { row.original = abs(value) }
        let fee = cell(c.fee)
        row.fee = abs(accountMoney(fee) ?? 0)
        if meaning == .unknown { row.warning = "Статус «\(status)» невідомий: перевір, чи банк провів операцію." }
        else if row.fee > 0 { row.warning = "Комісія окремо: перевір фактичне списання." }
        else if bankDamagedAmount(fee, accountMoney(fee)) { row.warning = "Комісію не прочитано: перевір фактичне списання." }
        else if disputed { row.warning = "Валюта початкової суми суперечлива: перевір операцію." }
        if total { row.warning = ["Схоже на підсумок виписки. Перевір, чи це окрема операція.", row.warning].compactMap { $0 }.joined(separator: " ") }
        if !type.isEmpty { row.operationType = type }
        let category = cell(c.category)
        if !category.isEmpty { row.categoryHint = category }
        if let posting = c.posting, let day = bankLooseDate(cell(posting), monthFirst: monthFirst, date1904: date1904) { row.postingKnown = true; row.postingDate = day }
        batch.rows.append(row)
        guard batch.rows.count <= 20_000 else { throw BankFailure.tooManyRows }
    }
    guard !batch.rows.isEmpty else {
        if batch.skipped.allSatisfy({ $0.reason.hasPrefix("валюта рядка") }), foreignOnly.count == 1, let code = foreignOnly.first { throw BankFailure.accountCurrency(code) }
        if let first = batch.skipped.first { throw BankFailure.nothingUsable(batch.rejected, first.reason) }
        throw BankFailure.empty
    }
    // Now all the rows are known, so their order does not matter.
    if c.amount != nil {
        for i in batch.rows.indices where batch.rows[i].signed > 0 {
            switch bankDirection(batch.rows[i].operationType ?? "") {
            case .outgoing?: if hasSigns || doubtfulSigns { batch.rows[i].directionUnknown = true } else { batch.rows[i].signed = -batch.rows[i].signed }
            case .incoming?: break
            default: if !hasSigns && !ownSign.contains(i) { batch.rows[i].directionUnknown = true }
            }
        }
    }
    batch.statementIBAN = bankStatementIBAN(preamble)
    batch.reconciliation = "Колонки визначено автоматично за назвами (" + source + "). Перевір кілька рядків перед записом; підсумків банку в таблиці не знайдено."
    return batch
}

/// The OTP template first (exact rules, bank totals); any other table by its column names.
func bankTableBatch(_ rows: [[String]], format: String, name: String = "", date1904: Bool = false) throws -> BankBatch {
    do { return try otpBatch(rows, date1904: date1904) } catch BankFailure.format { return try bankGenericBatch(rows, format: format, name: name, date1904: date1904) }
}
/// The first sheet that holds operations. The others are only counted: a sheet of totals would record everything twice.
func bankWorkbookBatch(_ sheets: [[[String]]], name: String, date1904: Bool = false) throws -> BankBatch {
    var failure: Error?
    for (i, rows) in sheets.enumerated() {
        do {
            var batch = try bankTableBatch(rows, format: "Excel", name: name, date1904: date1904)
            if sheets.count > 1 { batch.notices.append("У файлі аркушів: \(sheets.count). Прочитано лише аркуш \(i + 1). Якщо потрібен інший, збережи його окремим файлом.") }
            return batch
        } catch BankFailure.format { continue }
        catch { if failure == nil { failure = error } }
    }
    throw failure ?? BankFailure.format
}

// MARK: - Step A (2026-12-09, owner-approved): statements as the banks actually issue them.

/// Приват24 issues the statement PDF inside a CMS (PKCS#7) signature file that keeps the .pdf name.
/// The reader walks the BER structure and returns the octet string that holds the PDF. The signature itself is
/// not checked: the Privat parser still validates every row against the statement's running balance.
private struct BankBER {
    let bytes: [UInt8]
    var found: [UInt8]? = nil
    static let magic: [UInt8] = Array("%PDF-".utf8)

    /// Tag, start of the content and its length (nil for an indefinite-length constructed element).
    func header(_ start: Int, _ limit: Int) -> (tag: UInt8, body: Int, length: Int?)? {
        guard start >= 0, start + 2 <= limit, limit <= bytes.count else { return nil }
        let tag = bytes[start]
        guard tag & 0x1F != 0x1F else { return nil } // multi-byte tags are not used by CMS
        let first = bytes[start + 1]
        if first < 0x80 { return (tag, start + 2, Int(first)) }
        if first == 0x80 {
            guard tag & 0x20 != 0 else { return nil }
            return (tag: tag, body: start + 2, length: nil)
        }
        let count = Int(first & 0x7F)
        guard count <= 4, start + 2 + count <= limit else { return nil }
        var length = 0
        for k in 0..<count { length = length << 8 | Int(bytes[start + 2 + k]) }
        return (tag, start + 2 + count, length)
    }

    /// Walks one element and returns the index after it. Inside a constructed octet string the chunks are collected.
    mutating func walk(_ start: Int, _ limit: Int, _ depth: Int, _ octets: inout [UInt8]?) -> Int? {
        guard depth < 40, found == nil, let h = header(start, limit) else { return nil }
        var end: Int? = nil
        if let length = h.length {
            guard length <= limit - h.body else { return nil }
            end = h.body + length
        }
        if h.tag == 0x04 {
            guard let end else { return nil }
            if octets != nil { octets?.append(contentsOf: bytes[h.body..<end]) }
            else if bytes[h.body..<end].starts(with: Self.magic) { found = Array(bytes[h.body..<end]) }
            return end
        }
        guard h.tag & 0x20 != 0 else { return end }
        if h.tag == 0x24 && octets == nil {
            var chunks: [UInt8]? = []
            let after = children(h.body, end, limit, depth, &chunks)
            if let chunks, chunks.starts(with: Self.magic) { found = chunks }
            return after
        }
        return children(h.body, end, limit, depth, &octets)
    }

    mutating func children(_ body: Int, _ end: Int?, _ limit: Int, _ depth: Int, _ octets: inout [UInt8]?) -> Int? {
        var p = body
        while true {
            if let end {
                if p == end { return end }
                guard p < end else { return nil }
            } else {
                guard p + 2 <= limit else { return nil }
                if bytes[p] == 0 && bytes[p + 1] == 0 { return p + 2 }
            }
            guard let next = walk(p, end ?? limit, depth + 1, &octets), next > p else { return nil }
            p = next
        }
    }
}

/// The PDF inside a signed statement file, or nil when the data is not such a container.
func bankUnwrapSignedPDF(_ data: Data) -> Data? {
    guard data.count > 16, data.count <= 60_000_000, data.first == 0x30 else { return nil }
    let count = data.count
    var reader = BankBER(bytes: [UInt8](data))
    var none: [UInt8]? = nil
    _ = reader.walk(0, count, 0, &none)
    return reader.found.map { Data($0) }
}

/// A signed PDF unwrapped; a plain PDF as it is; anything else nil. The signature file is tried first: its PDF header
/// sits in the first bytes too, but the file itself starts with a DER sequence, which a PDF never does.
func bankPDFData(_ data: Data) -> Data? {
    if let inner = bankUnwrapSignedPDF(data) { return inner }
    if data.first != 0x30, data.prefix(1024).range(of: Data(BankBER.magic)) != nil { return data }
    return nil
}

/// «з 01.11.2026 р. по 30.11.2026 р.» in a PUMB header: the first instant and the instant after the last day (Kyiv time).
func pumbStatementPeriod(_ header: String) -> (start: Date, end: Date)? {
    let clean = bankClean(header.components(separatedBy: "Інформація про рух коштів").first ?? header)
    guard let re = try? NSRegularExpression(pattern: #"(?i)період\s*:?\s*з\s+(\d{2}\.\d{2}\.\d{4})\s*(?:р\.)?\s+по\s+(\d{2}\.\d{2}\.\d{4})"#),
          let m = re.firstMatch(in: clean, range: NSRange(clean.startIndex..., in: clean)),
          let a = Range(m.range(at: 1), in: clean), let b = Range(m.range(at: 2), in: clean),
          let start = bankDate(String(clean[a])), let last = bankDate(String(clean[b])) else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
    guard let end = calendar.date(byAdding: .day, value: 1, to: last), start < end else { return nil }
    return (start, end)
}

/// The text of the last PUMB page that carries the totals (the last page may hold only the deposit notice).
func pumbSummaryPage(_ pages: [String]) -> String {
    pages.last(where: { bankClean($0).contains("Баланс рахунку на кінець періоду") }) ?? pages.last ?? ""
}

/// A PUMB row whose «Опис операції» is empty. The bank gives no direction, so the amount is kept as a magnitude
/// and only pumbFinishBatch may decide it, from the bank's own totals. Never a guess from the merchant name.
func pumbUntypedRow(_ c: [String]) -> BankRow? {
    guard c.count == 7, bankClean(c[6]).isEmpty, let d = bankDate(bankClean(c[0])), let original = bankMoneyCell(c[1]),
          let amount = bankMoneyCell(c[2]), amount.1 == "UAH", amount.0 != 0, let commission = bankMoneyCell(c[3]),
          commission.1 == "UAH", commission.0 == 0 else { return nil }
    return BankRow(source: "ПУМБ", date: d, signed: abs(amount.0), note: bankRedact(c[5]), original: abs(original.0), currency: original.1,
                   warning: "Банк не вказав тип операції.", creditContractSuffix: bankCreditContractSuffix(c[5]))
}

/// PUMB totals count only operations whose operation date lies inside the statement period. Rows dated earlier but
/// posted inside it are listed and imported, yet not totalled: the previous statement counted them.
/// Untyped rows get a direction only when together they close exactly one gap to the bank's totals while the other
/// gap is already zero; otherwise they are skipped and the difference stays visible.
func pumbFinishBatch(rows: [BankRow], untyped: Set<String>, rejected: Int, period: (start: Date, end: Date)?, debit: Int64?, credit: Int64?) -> (rows: [BankRow], rejected: Int, reconciliation: String) {
    func inside(_ row: BankRow) -> Bool { period.map { row.date >= $0.start && row.date < $0.end } ?? true }
    var skipped = rejected
    var resolved: [String: BankRow] = [:]
    let pending = rows.filter { untyped.contains($0.id) && inside($0) }
    skipped += rows.filter { untyped.contains($0.id) && !inside($0) }.count
    if !pending.isEmpty {
        var out = Decimal.zero, incoming = Decimal.zero, unknown = Decimal.zero
        for row in rows where !untyped.contains(row.id) && inside(row) {
            if row.signed < 0 { out -= Decimal(row.signed) } else { incoming += Decimal(row.signed) }
        }
        for row in pending { unknown += abs(Decimal(row.signed)) }
        var direction: Int64 = 0
        if let debit, let credit {
            let gapOut = abs(Decimal(debit)) - out, gapIn = abs(Decimal(credit)) - incoming
            if gapOut == 0 && gapIn == unknown { direction = 1 } else if gapIn == 0 && gapOut == unknown { direction = -1 }
        }
        if direction == 0 { skipped += pending.count }
        else {
            for row in pending {
                var r = row
                r.signed = direction * abs(row.signed)
                r.warning = direction > 0 ? "Банк не вказав тип операції; за підсумками виписки це зарахування. Перевір." : "Банк не вказав тип операції; за підсумками виписки це списання. Перевір."
                resolved[row.id] = r
            }
        }
    }
    let kept = rows.compactMap { row -> BankRow? in untyped.contains(row.id) ? resolved[row.id] : row }
    let outside = kept.filter { !inside($0) }.count
    var message = bankReconcile(BankBatch(rows: kept.filter { inside($0) }, rejected: skipped), debit: debit, credit: credit)
    if outside > 0 { message += " Рядків з датою операції до початку періоду: \(outside). Банк не включає їх у підсумки; якщо попередню виписку вже імпортовано, повтор не додасться." }
    if !resolved.isEmpty { message += " Рядків без типу від банку: \(resolved.count). Напрям визначено за підсумками, перевір їх." }
    return (kept, skipped, message)
}
