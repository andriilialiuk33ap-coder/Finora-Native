import Foundation

struct FinamiExportCell {
    let text: String
    var numeric = false
    // The number of days that Excel shows as a date.
    var serial: String? = nil
    init(_ text: String, numeric: Bool = false) { self.text = text; self.numeric = numeric }
    init(minor: Int64) { self.text = NSDecimalNumber(decimal: Decimal(minor) / 100).stringValue; self.numeric = true }
    init(date: Date, calendar: Calendar) {
        text = finamiExportDate(date, calendar: calendar)
        let local = date.timeIntervalSince1970 + Double(calendar.timeZone.secondsFromGMT(for: date))
        serial = String(format: "%.10f", locale: Locale(identifier: "en_US_POSIX"), local / 86_400 + 25_569)
    }
}
/// The local date of a table: an operation at half past midnight belongs to the same day and month as in the app.
func finamiExportDate(_ date: Date, calendar: Calendar = .current) -> String {
    let p = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    func two(_ value: Int?) -> String { let value = value ?? 0; return value < 10 ? "0\(value)" : String(value) }
    return String(p.year ?? 0) + "-" + two(p.month) + "-" + two(p.day) + " " + two(p.hour) + ":" + two(p.minute)
}
func finamiExportDateTitle(_ calendar: Calendar = .current) -> String { "Дата (" + calendar.timeZone.identifier + ")" }
struct FinamiExportSheet {
    let name: String
    let rows: [[FinamiExportCell]]
}
func finamiXML(_ raw: String) -> String {
    let valid = raw.unicodeScalars.filter { $0.value == 9 || $0.value == 10 || $0.value == 13 || (0x20...0xD7FF).contains($0.value) || (0xE000...0xFFFD).contains($0.value) || (0x10000...0x10FFFF).contains($0.value) }
    return String(String.UnicodeScalarView(valid)).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
}
// Minimal genuine OOXML workbook. Inline strings cannot execute spreadsheet formulas.
/// The period offered first: a report looks back one month, a calendar of payments looks ahead.
func finamiExportPeriod(calendar coming: Bool, now: Date) -> (start: Date, end: Date) {
    let other = Calendar.current.date(byAdding: .month, value: coming ? 1 : -1, to: now) ?? now
    return coming ? (now, other) : (other, now)
}
func finamiWorkbookParts(_ sheets: [FinamiExportSheet]) -> [String: Data] {
    let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    let pkg = "http://schemas.openxmlformats.org/package/2006/relationships"
    let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
    var parts: [String: Data] = [:]
    func put(_ path: String, _ value: String) { parts[path] = Data((header + value).utf8) }
    put("_rels/.rels", "<Relationships xmlns=\"\(pkg)\"><Relationship Id=\"rId1\" Type=\"\(rel)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>")
    var types = "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
    var workbook = "<workbook xmlns=\"\(ns)\" xmlns:r=\"\(rel)\"><sheets>"
    var relationships = "<Relationships xmlns=\"\(pkg)\">"
    for (index, sheet) in sheets.enumerated() {
        let i = index + 1
        types += "<Override PartName=\"/xl/worksheets/sheet\(i).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        workbook += "<sheet name=\"\(finamiXML(String(sheet.name.prefix(31))))\" sheetId=\"\(i)\" r:id=\"rId\(i)\"/>"
        relationships += "<Relationship Id=\"rId\(i)\" Type=\"\(rel)/worksheet\" Target=\"worksheets/sheet\(i).xml\"/>"
        var xml = "<worksheet xmlns=\"\(ns)\"><sheetData>"
        for (r, row) in sheet.rows.enumerated() {
            xml += "<row r=\"\(r+1)\">"
            for (c, cell) in row.enumerated() {
                var n = c + 1, col = ""
                while n > 0 { n -= 1; col = String(UnicodeScalar(65 + n % 26)!) + col; n /= 26 }
                let ref = col + String(r+1)
                if let serial = cell.serial { xml += "<c r=\"\(ref)\" s=\"1\"><v>\(serial)</v></c>" }
                else if cell.numeric, Decimal(string: cell.text, locale: Locale(identifier:"en_US_POSIX")) != nil { xml += "<c r=\"\(ref)\"><v>\(finamiXML(cell.text))</v></c>" }
                else { xml += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(finamiXML(String(cell.text.prefix(32767))))</t></is></c>" }
            }
            xml += "</row>"
        }
        xml += "</sheetData></worksheet>"
        put("xl/worksheets/sheet\(i).xml", xml)
    }
    // Style 1 shows a date with its time.
    put("xl/styles.xml", "<styleSheet xmlns=\"\(ns)\"><numFmts count=\"1\"><numFmt numFmtId=\"164\" formatCode=\"yyyy\\-mm\\-dd\\ hh:mm\"/></numFmts><fonts count=\"1\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts><fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills><borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs><cellXfs count=\"2\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/><xf numFmtId=\"164\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyNumberFormat=\"1\"/></cellXfs></styleSheet>")
    types += "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>"
    relationships += "<Relationship Id=\"rId\(sheets.count + 1)\" Type=\"\(rel)/styles\" Target=\"styles.xml\"/>"
    put("[Content_Types].xml", types + "</Types>")
    put("xl/workbook.xml", workbook + "</sheets></workbook>")
    put("xl/_rels/workbook.xml.rels", relationships + "</Relationships>")
    return parts
}
/// A plain number for a CSV whose columns are separated by «;»: the decimal sign is a comma, as a Ukrainian Excel expects.
/// With a point it read 12.05 as 12 May and 125.50 as text. Anything that is not a plain number stays protected text.
func finamiCSVNumber(_ value: String) -> String {
    guard value.range(of: #"\A-?[0-9]+(?:\.[0-9]+)?\z"#, options: .regularExpression) != nil else { return finamiCSVText(value) }
    return value.replacingOccurrences(of: ".", with: ",")
}
func finamiCSVText(_ value: String) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    let safe = trimmed.first.map { "=+-@".contains($0) } == true || value.first == "\t" || value.first == "\r" ? "'" + value : value
    return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}
struct FinamiCalendarExportEvent { let id: String; let date: Date; let title: String; let detail: String }
func finamiCalendarData(_ events: [FinamiCalendarExportEvent], now: Date = Date(), calendar: Calendar = .current) -> Data {
    let f = DateFormatter(); f.locale = Locale(identifier:"en_US_POSIX"); f.calendar = Calendar(identifier:.gregorian); f.timeZone = TimeZone(secondsFromGMT:0); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
    let day = DateFormatter(); day.locale = f.locale; day.calendar = f.calendar; day.timeZone = calendar.timeZone; day.dateFormat = "yyyyMMdd"
    func escape(_ s: String) -> String { s.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\r\n",with:"\\n").replacingOccurrences(of:"\n",with:"\\n").replacingOccurrences(of:"\r",with:"\\n").replacingOccurrences(of:";",with:"\\;").replacingOccurrences(of:",",with:"\\,") }
    func fold(_ s: String) -> String { var lines = [String](), line = ""; for scalar in s.unicodeScalars { let token = String(scalar); if line.utf8.count + token.utf8.count > 75 { lines.append(line); line = " " }; line += token }; lines.append(line); return lines.joined(separator:"\r\n") }
    var lines = ["BEGIN:VCALENDAR","VERSION:2.0","PRODID:-//Finami//Payments//UK","CALSCALE:GREGORIAN"]
    for e in events { lines += ["BEGIN:VEVENT", "UID:" + escape(e.id) + "@finami.local", "DTSTAMP:" + f.string(from:now), "DTSTART;VALUE=DATE:" + day.string(from:e.date), "SUMMARY:" + escape(e.title), "DESCRIPTION:" + escape(e.detail), "END:VEVENT"] }
    lines.append("END:VCALENDAR"); return Data((lines.map(fold).joined(separator:"\r\n") + "\r\n").utf8)
}
