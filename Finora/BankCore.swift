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
    case format, unsupported, empty, network(Int), rate, invalidToken, statementMismatch, oldExcel
    var errorDescription: String? {
        switch self {
        case .format: return "Не вдалося прочитати формат. Перевірте файл."
        case .unsupported: return "Формат або валюта рахунку поки не підтримуються."
        case .empty: return "Не знайдено операцій. Перевірте банк, формат і період."
        case .statementMismatch: return "Рядки або залишки виписки не збігаються. Імпорт зупинено без зміни бази."
        case .oldExcel: return "Старий формат .xls не читається. Відкрий файл в Excel або Numbers і збережи як .xlsx чи CSV."
        case .network(let code): return "Банк повернув помилку HTTP \(code)."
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
    // Step A: the labelled account number identifies the Finami account, as for PUMB and Privat statements.
    batch.statementIBAN=rows.first(where:{bankClean($0.first ?? "") == "Номер рахунку"}).flatMap{$0.count>1 ? bankNormalizedIBAN($0[1]):nil}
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
    // «Розстрочка (регулярний платіж)» is how OTP names an installment payment (step A, 2026-12-09).
    if has(["погашення кредиту", "погашення заборгованості", "loan repayment", "погаш. з-ті за кред. договором", "розстрочка ("]) { return "creditRepayment" }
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

// MARK: - I1 (2026-12-09, owner-approved): Excel and CSV tables of any bank, read by their column names.
// The OTP template is tried first and keeps its exact rules. Other tables are recognised by the header words
// (date, amount or debit/credit, description...). Only the UAH movement of the account is recorded; rows in
// another account currency, declined or pending rows are counted as skipped, never guessed.

/// Rows of a CSV export. UTF-8 (with or without BOM) first, then Windows-1251, which older bank exports use.
/// The separator (; , or tab) is the one used most in the first lines; quoted fields may hold separators and quotes.
func bankCSVRows(_ data: Data) -> [[String]]? {
    guard !data.isEmpty, data.count <= 5_000_000 else { return nil }
    let body = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
    guard let text = String(data: body, encoding: .utf8) ?? String(data: body, encoding: .windowsCP1251) else { return nil }
    let sample = text.split(whereSeparator: \.isNewline).prefix(30)
    func uses(_ separator: Character) -> Int { sample.reduce(0) { total, line in total + line.filter { $0 == separator }.count } }
    let separators: [Character] = [";", ",", "\t"]
    guard let separator = separators.max(by: { uses($0) < uses($1) }), uses(separator) > 0 else { return nil }
    let chars = Array(text)
    var rows: [[String]] = [], row: [String] = [], field = "", quoted = false, i = 0
    while i < chars.count {
        let c = chars[i]
        if quoted {
            if c == "\"" {
                if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 } else { quoted = false }
            } else { field.append(c) }
        } else if c == "\"" && field.trimmingCharacters(in: .whitespaces).isEmpty {
            quoted = true; field = ""
        } else if c == separator {
            row.append(field); field = ""
        } else if c.isNewline {
            row.append(field); field = ""; rows.append(row); row = []
            guard rows.count <= 100_000 else { return nil }
        } else { field.append(c) }
        i += 1
    }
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
    c.amount = money.filter { score($0) >= 0 }.max { score($0) < score($1) }
    c.original = money.first { $0 != c.amount && has($0, foreign) }
    if c.amount == nil {
        c.debit = cells.first { !dates.contains($0) && has($0, ["дебет", "debit", "видаток", "витрати", "списан"]) }
        c.credit = cells.first { !dates.contains($0) && $0 != c.debit && has($0, ["кредит", "credit", "надходж", "зарахув", "прихід"]) && !has($0, ["ліміт", "limit"]) }
        guard c.debit != nil, c.credit != nil else { return nil }
    }
    let currencies = cells.filter { has($0, ["валюта", "currency"]) && !has($0, ["сума", "amount"]) }
    c.currency = currencies.first { !has($0, foreign) }
    c.originalCurrency = currencies.first { has($0, foreign) }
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
func bankLooseMinor(_ raw: String) -> Int64? {
    var s = bankClean(raw).replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
    var negative = false
    if s.hasPrefix("(") && s.hasSuffix(")") { negative = true; s = String(s.dropFirst().dropLast()) }
    s = s.filter { ("0"..."9").contains($0) || $0 == "," || $0 == "." || $0 == "-" || $0 == "+" }
    if let comma = s.lastIndex(of: ","), let dot = s.lastIndex(of: ".") {
        if comma < dot { s.removeAll { $0 == "," } } else { s.removeAll { $0 == "." } }
    }
    guard !s.isEmpty, let value = bankMinor(s) else { return nil }
    return negative ? -abs(value) : value
}

/// A date cell, with an optional separate time cell: "02.01.2026 10:11", "2026-01-02T10:11:12", "02/01/2026", Excel serials.
func bankLooseDate(_ raw: String, time: String? = nil) -> Date? {
    var s = bankClean(raw)
    if s.range(of: #"^\d{2}/\d{2}/\d{4}"#, options: .regularExpression) != nil { s = s.replacingOccurrences(of: "/", with: ".") }
    if s.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}"#, options: .regularExpression) != nil {
        s = String(s.replacingOccurrences(of: "T", with: " ").prefix(19))
    }
    if let serial = Double(s), serial.rounded() == serial, let fraction = time.flatMap({ Double(bankClean($0)) }), fraction > 0, fraction < 1 {
        return excelBankDate(String(serial + fraction))
    }
    if s.count == 10, let clock = time.flatMap(bankClockText) {
        if let d = bankDate(s + " " + clock) { return d }
    }
    return excelBankDate(s)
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

func bankGenericBatch(_ rows: [[String]], format: String, name: String = "") throws -> BankBatch {
    guard let h = rows.prefix(60).firstIndex(where: { r in r.filter { !bankClean($0).isEmpty }.count >= 3 && bankTableColumns(r) != nil }),
          let c = bankTableColumns(rows[h]) else { throw BankFailure.format }
    let preamble = rows.prefix(h).flatMap { $0 }.joined(separator: " ")
    let source = bankTableSource(preamble + " " + name, format: format)
    let skipped = ["відхил", "скасов", "declined", "rejected", "cancel", "в обробці", "pending", "очіку", "заблок", "hold"]
    let debitWords = ["списан", "витрат", "debit", "оплата", "покупка", "зняття"]
    var batch = BankBatch()
    for r in rows.dropFirst(h + 1) {
        func cell(_ i: Int?) -> String { guard let i, r.indices.contains(i) else { return "" }; return bankClean(r[i]) }
        guard r.contains(where: { !bankClean($0).isEmpty }) else { continue }
        let dateText = cell(c.date)
        guard let date = bankLooseDate(dateText, time: c.time.map { cell($0) }) else {
            // Totals and notes under the table have no date; only a row that looks dated is counted as skipped.
            if dateText.range(of: #"\d{2}[./-]\d{2}"#, options: .regularExpression) != nil { batch.rejected += 1 }
            continue
        }
        let status = cell(c.status).lowercased()
        if skipped.contains(where: { status.contains($0) }) { batch.rejected += 1; continue }
        let currency = cell(c.currency).uppercased()
        if !currency.isEmpty && !["UAH", "ГРН", "ГРН.", "980", "₴"].contains(currency) { batch.rejected += 1; continue }
        var signed: Int64
        if let amount = c.amount {
            guard let value = bankLooseMinor(cell(amount)) else { batch.rejected += 1; continue }
            signed = value
        } else {
            signed = abs(bankLooseMinor(cell(c.credit)) ?? 0) - abs(bankLooseMinor(cell(c.debit)) ?? 0)
        }
        let type = cell(c.type)
        if signed > 0, debitWords.contains(where: { type.lowercased().contains($0) }) { signed = -signed }
        guard signed != 0, signed >= -1_000_000_000_000, signed <= 1_000_000_000_000 else { batch.rejected += 1; continue }
        var parts: [String] = []
        for part in c.notes.map({ cell($0) }) where !part.isEmpty && !parts.contains(part) { parts.append(part) }
        var row = BankRow(source: source, date: date, signed: signed, note: bankRedact(parts.joined(separator: " · ")))
        row.mcc = bankMCC(cell(c.mcc))
        if let original = c.original, let value = bankLooseMinor(cell(original)) { row.original = abs(value) }
        let originalCurrency = cell(c.originalCurrency).uppercased()
        if originalCurrency.count == 3 { row.currency = originalCurrency }
        row.fee = abs(bankLooseMinor(cell(c.fee)) ?? 0)
        if row.fee > 0 { row.warning = "Комісія окремо: перевір фактичне списання." }
        if !type.isEmpty { row.operationType = type }
        let category = cell(c.category)
        if !category.isEmpty { row.categoryHint = category }
        if let posting = c.posting, let day = bankLooseDate(cell(posting)) { row.postingKnown = true; row.postingDate = day }
        batch.rows.append(row)
        guard batch.rows.count <= 20_000 else { throw BankFailure.unsupported }
    }
    guard !batch.rows.isEmpty else { throw BankFailure.empty }
    batch.statementIBAN = bankStatementIBAN(preamble)
    batch.reconciliation = "Колонки визначено автоматично за назвами (" + source + "). Перевір кілька рядків перед записом; підсумків банку в таблиці не знайдено."
    return batch
}

/// The OTP template first (exact rules, bank totals); any other table by its column names.
func bankTableBatch(_ rows: [[String]], format: String, name: String = "") throws -> BankBatch {
    do { return try otpBatch(rows) } catch BankFailure.format { return try bankGenericBatch(rows, format: format, name: name) }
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
