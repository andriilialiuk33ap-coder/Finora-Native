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
    var key: String {
        if let reference { return source + ":" + reference }
        let seconds = date.timeIntervalSince1970
        let timestamp = Int64(exactly: seconds.rounded(.towardZero)).map(String.init) ?? "invalid-date"
        return [source, timestamp, String(signed), note.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " "), String(fee)].joined(separator: "|")
    }
}
struct BankBatch { var rows: [BankRow] = []; var rejected = 0; var reconciliation: String? = nil; var statementLastFour: String? = nil; var statementIBAN: String? = nil; var opening: Int64? = nil; var closing: Int64? = nil; var statementMasks: [String] = [] }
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
    case format, unsupported, empty, network(Int), rate, invalidToken, statementMismatch
    var errorDescription: String? {
        switch self {
        case .format: return "Не вдалося прочитати формат. Перевірте файл."
        case .unsupported: return "Формат або валюта рахунку поки не підтримуються."
        case .empty: return "Не знайдено операцій. Перевірте банк, формат і період."
        case .statementMismatch: return "Рядки або залишки виписки не збігаються. Імпорт зупинено без зміни бази."
        case .network(let code): return "Банк повернув помилку HTTP \(code)."
        case .rate: return "Ліміт API: повторіть запит через 60 секунд."
        case .invalidToken: return "Вкажіть персональний токен monobank."
        }
    }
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
func excelBankDate(_ value: String) -> Date? {
    if let d = bankDate(value) { return d }
    guard let serial = Double(value), serial.isFinite, serial > 30_000, serial < 100_000 else { return nil }
    // Excel serial encodes a local wall-clock date, not UTC.
    let wall = Date(timeIntervalSince1970: ((serial - 25569) * 86400).rounded())
    BankDateFormatters.lock.lock()
    let text = BankDateFormatters.excelWall.string(from: wall)
    BankDateFormatters.lock.unlock()
    return bankDate(text)
}
func bankMCC(_ s:String) -> Int? { guard let n = Double(s), n.isFinite, n >= 0, n <= 9999, n.rounded() == n else { return nil }; return Int(n) }
func otpRow(_ c: [String]) -> BankRow? {
    guard c.count >= 21, bankClean(c[20]).lowercased() == "підтверджено", let d = excelBankDate(c[0]), c[7] == "UAH", let n = bankMinor(c[6]), n != 0 else { return nil }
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
        if name == "row" { row = [] }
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
func otpBatch(_ rows: [[String]]) throws -> BankBatch {
    guard let h = rows.firstIndex(where: { $0.count >= 21 && $0[0].contains("Дата та час проведення операції") && $0[20] == "Статус" }) else { throw BankFailure.format }
    var batch = BankBatch()
    for r in rows.dropFirst(h+1) where r.count > 1 && (r[1] == "Поповнення" || r[1] == "Списання") { if let item = otpRow(r) { batch.rows.append(item) } else { batch.rejected += 1 } }
    let debit=rows.first(where:{$0.first?.contains("оборотів по дебету") == true}).flatMap{$0.count>1 ? bankMoneyCell($0[1])?.0:nil}
    let credit=rows.first(where:{$0.first?.contains("оборотів по кредиту") == true}).flatMap{$0.count>1 ? bankMoneyCell($0[1])?.0:nil}
    batch.reconciliation=bankReconcile(batch,debit:debit,credit:credit)
    return batch
}
struct MonoAccount: Codable, Identifiable { var id: String; var currencyCode: Int; var type: String?; var maskedPan: [String]?; var balance: Int64; var creditLimit: Int64? = nil }
struct MonoClient: Codable { var accounts: [MonoAccount] }
struct MonoItem: Codable { var id: String; var time: Int64; var description: String; var mcc: Int; var amount: Int64; var operationAmount: Int64; var currencyCode: Int; var commissionRate: Int64; var hold: Bool? }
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
func bankKind(signed: Int64, note: String, mcc: Int?, operationType: String?, creditAccount: Bool) -> String {
    let n = note.lowercased(), t = (operationType ?? "").lowercased()
    func has(_ words: [String]) -> Bool { words.contains { n.contains($0) || t.contains($0) } }
    let transfer = [4829, 6010, 6011, 6012, 6051, 6536, 6537, 6538, 6540].contains(mcc ?? -1) || has(["переказ", "transfer", "account ", "card*", "поповнення", "зняття готівки", "cash withdrawal"])
    if signed > 0 {
        if has(["повернення покупки", "повернення товару", "refund", "reversal"]) || t == "повернення" || t.contains("повернення коштів") { return "refund" }
        if has(["погашення кредиту", "погашення заборгованості", "repayment", "погашення кредитної"]) { return creditAccount ? "creditRepaymentIncoming" : "unclassifiedCredit" }
        if has(["видача кредиту", "отримання кредиту", "кредитні кошти", "loan disbursement"]) { return "creditDraw" }
        if !transfer && (t == "дохід" || has(["зарплата", "заробітна плата", "salary", "кешбек", "cashback", "виплата винагороди", "нагороди з пумб", "нарахування відсотків", "пенсія"])) { return "income" }
        if transfer { return "unclassifiedCredit" }
        return "unclassifiedCredit"
    }
    if has(["погашення кредиту", "погашення заборгованості", "loan repayment", "погаш. з-ті за кред. договором"]) { return "creditRepayment" }
    if t.contains("покупка") || t == "оплата" { return "expense" }
    if transfer { return "unclassifiedDebit" }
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
