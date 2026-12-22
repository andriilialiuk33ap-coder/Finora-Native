import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import ZIPFoundation
import Vision
import PhotosUI
import Security

// The PDF templates are coordinate-based, so date/posting date and account/operation amounts never get mixed up.
private enum StatementPDF {
    static func read(_ url: URL) throws -> BankBatch {
        // Step A: Приват24 hands out a signed file (CMS) that keeps the .pdf name; the PDF inside it is read.
        let raw = try Data(contentsOf: url)
        guard let pdfData = bankPDFData(raw), let doc = PDFDocument(data: pdfData), !doc.isLocked, doc.pageCount <= 500, let first = doc.page(at: 0)?.string else { throw BankFailure.format }
        let pumb = first.localizedCaseInsensitiveContains("ПУМБ") && first.localizedCaseInsensitiveContains("Інформація про рух коштів")
        let abank = first.localizedCaseInsensitiveContains("АКЦЕНТ-БАНК") && first.localizedCaseInsensitiveContains("Виписка по картці")
        if first.localizedCaseInsensitiveContains("ПриватБанк") && first.localizedCaseInsensitiveContains("Виписка по картці") {
            return try readPrivat(doc,header:first)
        }
        guard pumb || abank else { throw BankFailure.unsupported }
        let cols: [(CGFloat,CGFloat)] = pumb ? [(27,79),(80,149),(202,259),(260,317),(318,391),(392,520),(521,582)] : [(35,103),(104,184),(185,369),(370,405),(406,476),(477,548),(549,595),(596,637),(638,696)]
        let width: CGFloat = pumb ? 595.304 : 841.889
        let pattern = pumb ? #"^\d{4}-\d{2}-\d{2}$"# : #"^\d{2}\.\d{2}\.\d{4}$"#
        var result = BankBatch()
        var untyped = Set<String>()
        result.statementLastFour = bankStatementLastFour(String(first.prefix(1800)))
        if pumb { result.statementIBAN = bankStatementIBAN(first) }
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at:i) else { continue }
            let bounds = page.bounds(for:.mediaBox), scale = bounds.width / width
            guard page.rotation == 0, abs(scale - 1) < 0.15 else { throw BankFailure.unsupported }
            func column(_ c: (CGFloat,CGFloat), _ top: CGFloat, _ bottom: CGFloat) -> String {
                guard top > bottom else { return "" }
                let rect = CGRect(x:bounds.minX+c.0*scale,y:bottom,width:(c.1-c.0)*scale,height:top-bottom)
                return bankClean(page.selection(for:rect)?.string ?? "")
            }
            let col = CGRect(x:bounds.minX+cols[0].0*scale,y:bounds.minY,width:(cols[0].1-cols[0].0)*scale,height:bounds.height)
            guard let selection = page.selection(for:col) else { continue }
            let anchors = selection.selectionsByLine().compactMap { line -> (String,CGRect)? in
                let value = bankClean(line.string ?? "")
                guard value.range(of: pattern,options:.regularExpression) != nil else { return nil }
                let rect = line.bounds(for:page)
                if !pumb && (bounds.maxY - rect.maxY) < (i == 0 ? 400 : 140)*scale { return nil }
                return (value,rect)
            }.sorted { $0.1.midY > $1.1.midY }
            for j in anchors.indices {
                let (date, r) = anchors[j]
                // Date precedes the time by one line. A row's center is just below the date.
                let top = min(bounds.maxY,r.maxY+3*scale)
                let bottom = j+1 < anchors.count ? anchors[j+1].1.maxY+3*scale : max(bounds.minY,r.minY-(pumb ? 22 : 24)*scale)
                var cells = cols.map { column($0,top,bottom) }
                let timePattern = pumb ? #"\b\d{2}:\d{2}:\d{2}\b"# : #"\b\d{2}:\d{2}\b"#
                var time = cells[0].range(of:timePattern,options:.regularExpression).map { String(cells[0][$0]) }
                // PUMB can split the last row across two pages, including its timestamp.
                if time == nil && pumb && j == anchors.count-1 && i+1 < doc.pageCount, let next = doc.page(at:i+1) {
                    let nb = next.bounds(for:.mediaBox)
                    let head = next.selection(for:CGRect(x:nb.minX+27*scale,y:nb.maxY-45*scale,width:52*scale,height:45*scale))?.string ?? ""
                    if let match = head.range(of:timePattern,options:.regularExpression) { time = String(head[match]) }
                }
                cells[0] = date + (time.map { " " + $0 } ?? "")
                var parsed = pumb ? pumbRow(cells) : abankRow(cells)
                if parsed == nil && pumb, let blank = pumbUntypedRow(cells) { parsed = blank; untyped.insert(blank.id) }
                if var row = parsed {
                    if pumb {
                        row.postingKnown = true
                        row.postingDate = bankDate(column((150,201),top,bottom))
                        row.cardLastFour = bankRowMask(cells[4])
                    }
                    result.rows.append(row)
                } else { result.rejected += 1 }
            }
        }
        // Step A: PUMB can put its totals on the second-to-last page and only the deposit notice on the last one.
        let summary = pumb ? pumbSummaryPage((0..<doc.pageCount).map { doc.page(at:$0)?.string ?? "" }) : first
        if pumb {
            result.opening=bankSummary(summary,label:"Баланс рахунку на початок періоду")
            result.closing=bankSummary(summary,label:"Баланс рахунку на кінець періоду")
            // Step A: bank totals by operation date inside the period; untyped rows decided only by those totals.
            let finished = pumbFinishBatch(rows: result.rows, untyped: untyped, rejected: result.rejected, period: pumbStatementPeriod(first),
                                           debit: bankSummary(summary,label:"Всього списань за період"), credit: bankSummary(summary,label:"Всього зарахувань за період"))
            result.rows = finished.rows; result.rejected = finished.rejected; result.reconciliation = finished.reconciliation
            result.statementMasks=Array(Set(result.rows.compactMap(\.cardLastFour))).sorted()
        } else {
            result.reconciliation = bankReconcile(result,debit:bankSummary(summary,label:"Сума витрат за період"),credit:bankSummary(summary,label:"Сума зарахувань за період"))
        }
        guard !result.rows.isEmpty else { throw BankFailure.empty }
        return result
    }
    private static func readPrivat(_ doc:PDFDocument,header:String) throws -> BankBatch {
        let ranges:[(CGFloat,CGFloat)]=[(30,78),(198,324),(326,369),(371,418),(420,456),(458,494),(495,563)]
        var pages:[FinamiPrivatPage]=[]
        for i in 0..<doc.pageCount {
            guard let page=doc.page(at:i) else{throw BankFailure.format}
            let bounds=page.bounds(for:.mediaBox),scale=bounds.width/595
            guard page.rotation==0,abs(scale-1)<0.15 else{throw BankFailure.unsupported}
            let columns=ranges.map { range -> [FinamiPrivatLine] in
                let rect=CGRect(x:bounds.minX+range.0*scale,y:bounds.minY,width:(range.1-range.0)*scale,height:bounds.height)
                return (page.selection(for:rect)?.selectionsByLine() ?? []).compactMap { line in
                    guard let text=line.string,!bankClean(text).isEmpty else{return nil}
                    return FinamiPrivatLine(y:Double((bounds.maxY-line.bounds(for:page).midY)/scale),text:text)
                }
            }
            pages.append(.init(columns:columns))
        }
        return try privatStatementBatch(header:header,pages:pages)
    }
}
/// I1: an Excel workbook of any bank. The first sheet is read (sheet1, or the first sheet file when it has another name).
private func readXLSX(_ url: URL) throws -> BankBatch {
    let archive = try Archive(url:url,accessMode:.read)
    func entry(_ path: String, required: Bool) throws -> Data {
        guard let e = archive[path] else { if required { throw BankFailure.format }; return Data() }
        guard e.uncompressedSize <= 20_000_000 else { throw BankFailure.unsupported }
        var data = Data(); _ = try archive.extract(e) { chunk in data.append(chunk) }; return data
    }
    let shared = BankXML(shared:true); let strings = try entry("xl/sharedStrings.xml",required:false)
    if !strings.isEmpty { try shared.parse(strings) }
    let sheet = BankXML(shared:false,strings:shared.shared)
    let sheets = archive.map(\.path).filter { $0.hasPrefix("xl/worksheets/sheet") && $0.hasSuffix(".xml") }
    let first = sheets.contains("xl/worksheets/sheet1.xml") ? "xl/worksheets/sheet1.xml" : (sheets.sorted().first ?? "xl/worksheets/sheet1.xml")
    try sheet.parse(entry(first,required:true))
    return try bankTableBatch(sheet.rows, format: "Excel", name: url.deletingPathExtension().lastPathComponent)
}
/// I1: a CSV export of any bank (UTF-8 or Windows-1251; ; , or tab).
private func readCSV(_ url: URL) throws -> BankBatch {
    let data = try Data(contentsOf: url)
    guard let rows = bankCSVRows(data) else { throw BankFailure.format }
    return try bankTableBatch(rows, format: "CSV", name: url.deletingPathExtension().lastPathComponent)
}
private enum MonoKeychain {
    static let base: [String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"ua.finora.personal.mono",kSecAttrAccount as String:"token"]
    static func get() -> String {
        var q = base; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?; guard SecItemCopyMatching(q as CFDictionary,&result) == errSecSuccess, let data = result as? Data else { return "" }; return String(data:data,encoding:.utf8) ?? ""
    }
    static func save(_ token: String) throws {
        let data = Data(token.utf8)
        let status = SecItemUpdate(base as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if status == errSecItemNotFound { var q = base; q[kSecValueData as String] = data; q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly; guard SecItemAdd(q as CFDictionary,nil) == errSecSuccess else { throw BankFailure.invalidToken } }
        else if status != errSecSuccess { throw BankFailure.invalidToken }
    }
    static func remove() { SecItemDelete(base as CFDictionary) }
}
private enum MonoAPI {
    static func get<T:Decodable>(_ path:String,token:String,as type:T.Type) async throws -> T {
        guard !token.isEmpty, let url = URL(string:"https://api.monobank.ua"+path) else { throw BankFailure.invalidToken }
        var request = URLRequest(url:url); request.setValue(token,forHTTPHeaderField:"X-Token"); request.timeoutInterval = 30; request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data,response) = try await URLSession(configuration:.ephemeral).data(for:request)
        guard let http = response as? HTTPURLResponse else { throw BankFailure.format }
        if http.statusCode == 429 { throw BankFailure.rate }; guard http.statusCode == 200 else { throw BankFailure.network(http.statusCode) }
        return try JSONDecoder().decode(T.self,from:data)
    }
}
private struct BankStatementEntry: Identifiable {
    let id = UUID()
    let label: String
    let batch: BankBatch
    var account: String
    var savedSummary: String? = nil
}
struct BankCenter: View {
    @EnvironmentObject var s: Store
    @State private var importing = false; @State private var statements: [BankStatementEntry] = []; @State private var fileErrors: [String] = []; @State private var busy = false
    @State private var token = ""; @State private var mono: [MonoAccount] = []; @State private var monoID = ""; @State private var from = Calendar.current.date(byAdding:.day,value:-7,to:Date()) ?? Date(); @State private var lastFetch = Date.distantPast
    private var supportedMonoAccounts: [MonoAccount] {
        mono.filter { $0.currencyCode == 980 }
    }
    private var supportedLocalAccounts: [Account] {
        s.db.accounts.filter { $0.code == "UAH" }
    }
    private var statementDates: ClosedRange<Date> {
        let now = Date()
        let start = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
        return start...now
    }
    private var importTypes: [UTType] {
        [.pdf, UTType(filenameExtension: "xlsx") ?? .spreadsheet, .commaSeparatedText, UTType(filenameExtension: "xls") ?? .spreadsheet]
    }
    var body: some View {
        FinamiList {
            statementSection
            monoSection
            if busy { ProgressView() }
            if !fileErrors.isEmpty {
                Section("Не вдалося прочитати") { ForEach(Array(fileErrors.enumerated()), id: \.offset) { error in Text(error.element).font(.caption).foregroundStyle(.orange) } }
            }
            ForEach($statements) { entry in reviewSection(entry) }
            if !statements.isEmpty && !busy {
                Button("Очистити список виписок", role: .destructive) { statements.removeAll(); fileErrors.removeAll() }
            }
        }
        .finamiPage().navigationTitle("Банки та імпорт")
        .onAppear {
            if token.isEmpty { token = MonoKeychain.get() }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: importTypes, allowsMultipleSelection: true, onCompletion: importFiles)
    }
    private var statementSection: some View {
        Section("Виписки") {
            Button { importing = true } label: {
                IzanamiLabel(title: "Завантажити виписки PDF / Excel / CSV", icon: "doc.badge.plus", color: .red)
            }
            .disabled(busy)
            Text("Можна вибрати до 10 файлів за раз. Для кожної виписки перевір рахунок і баланс, потім підтвердь імпорт. PDF: ПУМБ, А-БАНК, ПриватБанк. Excel (.xlsx) і CSV будь-якого банку: колонки дати, суми й опису Finami знаходить сам. Повтори не записуються вдруге. Лише гривневі рахунки; оригінальні суми в іншій валюті зберігаються.")
                .font(.caption)
            NavigationLink { AutomationCenter() } label: { IzanamiLabel(title: "Apple Pay / SMS — налаштування", icon: "bolt.fill", color: .orange) }
            NavigationLink { BankImportHistory() } label: {
                IzanamiLabel(title: "Історія імпорту", icon: "clock.arrow.circlepath", color: .blue)
            }
            NavigationLink { FinamiScanView() } label: { IzanamiLabel(title: "Finami Scan · операції / розстрочки", icon: "doc.viewfinder", color: .purple) }
            NavigationLink { ReceiptScanView() } label: {
                IzanamiLabel(title: "Розпізнати фото чека", icon: "viewfinder", color: .purple)
            }
        }
    }
    private var monoSection: some View {
        Section("monobank · персональний API") {
            Link("Отримати токен", destination: URL(string: "https://api.monobank.ua/")!)
            SecureField("Токен", text: $token)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Зберегти токен і завантажити рахунки") { loadAccounts() }
                .disabled(busy || token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if !mono.isEmpty { monoControls }
            Button("Видалити токен", role: .destructive) {
                MonoKeychain.remove()
                token = ""
                mono = []
                monoID = ""
            }
            .disabled(busy)
            Text("Читання операцій, без права оплати. Запити не частіше разу за 60 секунд. Поки оновлення вручну, без постійного фонового доступу.")
                .font(.caption)
        }
    }
    private func monoAccountTitle(_ a: MonoAccount) -> String {
        let lastFour: String
        if let pan = a.maskedPan?.first {
            lastFour = String(pan.suffix(4))
        } else {
            lastFour = String(a.id.suffix(4))
        }
        let type = a.type ?? "Рахунок"
        return type + " · " + lastFour + " · " + "Кредитний ліміт" + ": " + currencyMoney(a.creditLimit ?? 0,"UAH")
    }
    private var monoControls: some View {
        Group {
            Picker("Рахунок банку", selection: $monoID) {
                ForEach(supportedMonoAccounts) { a in
                    Text(monoAccountTitle(a)).tag(a.id)
                }
            }
            DatePicker("Виписка з", selection: $from, in: statementDates, displayedComponents: .date)
            Button("Завантажити операції") { fetchMono() }
                .disabled(busy || monoID.isEmpty)
        }
    }
    private func reviewSection(_ entry: Binding<BankStatementEntry>) -> some View {
        let batch = entry.wrappedValue.batch
        let account = entry.wrappedValue.account
        let id = entry.wrappedValue.id
        return Section {
            Text(entry.wrappedValue.label).font(.headline)
            if let bank = batch.rows.first?.source { Text("Банк: " + bank).font(.caption) }
            if let summary = entry.wrappedValue.savedSummary { Label(summary, systemImage: "checkmark.circle").font(.caption) }
            Text(account.isEmpty ? "Обери рахунок вручну" : (finamiStatementAccount(batch, accounts: supportedLocalAccounts) == account ? "Рахунок визначено за реквізитами" : "Рахунок вибрано вручну")).font(.caption)
            Text("Розпізнано \(batch.rows.count), пропущено \(batch.rejected)")
            if let last=batch.statementLastFour { Text("Картка у заголовку: ••"+last).font(.caption) }
            if let iban=batch.statementIBAN { Text("IBAN: ••••"+String(iban.suffix(4))).font(.caption) }
            if !batch.statementMasks.isEmpty { Text("Картки рахунку: "+batch.statementMasks.map{"••"+$0}.joined(separator:", ")).font(.caption) }
            if let a=supportedLocalAccounts.first(where:{$0.id==account}),finamiStatementConflict(batch,account:a,accounts:supportedLocalAccounts) { Text("Рахунок суперечить реквізитам виписки. Виправ вибір або реквізити рахунку.").foregroundStyle(.orange).font(.caption) }
            let masks = Set(batch.statementMasks + [batch.statementLastFour].compactMap { $0 })
            if let a = supportedLocalAccounts.first(where: { $0.id == account }),
               !finamiStatementConflict(batch, account: a, accounts: supportedLocalAccounts),
               (batch.statementIBAN != nil && a.statementIBAN != batch.statementIBAN) || !masks.isSubset(of: finamiAccountMasks(a)) {
                Button("Запам’ятати реквізити вибраного рахунку") {
                    s.change { d in
                        guard let i = d.accounts.firstIndex(where: { $0.id == account }),
                              !finamiStatementConflict(batch, account: d.accounts[i], accounts: d.accounts) else { return }
                        if let iban = batch.statementIBAN { d.accounts[i].statementIBAN = iban }
                        if let bank = batch.rows.first?.source { d.accounts[i].bankName = bank }
                        d.accounts[i].additionalCardMasks = Array(finamiAccountMasks(d.accounts[i]).union(masks)).sorted()
                    }
                }.disabled(busy)
            }
            if let a=supportedLocalAccounts.first(where:{$0.id==account}), let last=batch.statementLastFour, let own=a.lastFour, !finamiAccountMasks(a).contains(last), !own.isEmpty { Text("Номер картки не збігається. Обери правильний рахунок.").foregroundStyle(.orange).font(.caption) }
            if let bank=batch.rows.first?.source,let a=supportedLocalAccounts.first(where:{$0.id==account}),let assigned=a.bankName,!assigned.isEmpty,bankCanonicalName(bank) != bankCanonicalName(assigned) { Text("Банк виписки відрізняється від банку рахунку. Перевір вибір.").foregroundStyle(.orange).font(.caption) }
            if !s.privacyPolicy.masksAggregates, let a = supportedLocalAccounts.first(where: { $0.id == account }), !finamiStatementConflict(batch, account: a, accounts: supportedLocalAccounts) {
                statementSummary(batch, account: a)
            }
            Picker("Рахунок Finami", selection: Binding(get: { entry.wrappedValue.account }, set: { value in
                if entry.wrappedValue.account != value { entry.wrappedValue.account = value; entry.wrappedValue.savedSummary = nil }
            })) {
                Text("Вибрати").tag("")
                ForEach(supportedLocalAccounts) { a in
                    Text(([a.name, a.bankName ?? "", a.code] + (a.lastFour.map { ["••" + $0] } ?? [])).filter { !$0.isEmpty }.joined(separator: " · ")).tag(a.id)
                }
            }
            NavigationLink("Звірити баланс та імпортувати") {
                BankReview(batch: batch, account: account, onSaved: { summary in
                    if let i = statements.firstIndex(where: { $0.id == id }) { statements[i].savedSummary = summary }
                })
            }
            .disabled(busy || account.isEmpty || (supportedLocalAccounts.first(where:{$0.id==account}).map{finamiStatementConflict(batch,account:$0,accounts:supportedLocalAccounts)} ?? true))
        }
    }
    private func statementSummary(_ batch: BankBatch, account: Account) -> some View {
        let history = s.historyForAccount(account.id)
        let index = FinamiStatementMatchIndex(operations: history, account: account.id)
        let rows = index.newRows(batch.rows)
        let period = batch.rows.map(\.date).max().flatMap { last in
            batch.rows.map(\.date).min().flatMap { FinamiStatementPeriod(first: $0, last: last) }
        }
        return Group {
            LabeledContent("Рядків без наявного банківського ключа", value: String(rows.count))
            if let period, let closing = batch.closing,
               let ledger = FinamiLedgerIndex(checking: history, accounts: [account]) {
                LabeledContent("Кінцевий баланс банку", value: s.visibleMoney(closing, account.code))
                LabeledContent("Finami на дату останнього рядка", value: s.visibleMoney(ledger.balanceAt(account, date: period.last), account.code))
                Text("Попередньо; уточни дати у звірці.").font(.caption)
            }
        }
    }
    private func importFiles(_ result: Result<[URL], Error>) {
        guard !busy else { return }
        let urls: [URL]
        do { urls = try result.get() } catch { s.error = error.localizedDescription; return }
        guard !urls.isEmpty else { return }
        guard urls.count <= 10, statements.count + urls.count <= 10 else { s.error = "До 10 виписок у списку. Спочатку опрацюй або очисти попередні."; return }
        busy = true; fileErrors = []
        Task { @MainActor in
            defer { busy = false }
            for url in urls {
                do {
                    let batch = try await Task.detached(priority: .userInitiated) { () throws -> BankBatch in
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard bytes > 0, bytes <= 30_000_000 else { throw BankFailure.unsupported }
                        let ext = url.pathExtension.lowercased()
                        if ext == "xls" { throw BankFailure.oldExcel }
                        guard ["pdf", "xlsx", "csv"].contains(ext) else { throw BankFailure.unsupported }
                        let parsed = try ext == "pdf" ? StatementPDF.read(url) : (ext == "csv" ? readCSV(url) : readXLSX(url))
                        guard !parsed.rows.isEmpty else { throw BankFailure.empty }
                        guard parsed.rows.count <= 20_000 else { throw BankFailure.unsupported }
                        return parsed
                    }.value
                    guard statements.reduce(0, { $0 + $1.batch.rows.count }) + batch.rows.count <= 30_000 else { throw BankFailure.unsupported }
                    statements.append(.init(label: url.lastPathComponent, batch: batch, account: finamiStatementAccount(batch, accounts: supportedLocalAccounts) ?? ""))
                } catch { fileErrors.append(url.lastPathComponent + ": " + error.localizedDescription) }
            }
        }
    }
    func loadAccounts() {
        let value=token.trimmingCharacters(in:.whitespacesAndNewlines);busy=true
        Task { defer { busy=false }; do { try MonoKeychain.save(value); let response=try await MonoAPI.get("/personal/client-info",token:value,as:MonoClient.self);mono=response.accounts;monoID=mono.first(where:{$0.currencyCode == 980})?.id ?? ""; if monoID.isEmpty {s.error="Немає підтримуваного гривневого рахунку"} } catch {s.error=error.localizedDescription} }
    }
    func fetchMono() {
        guard statements.count < 10 else {s.error="Очисти список виписок перед завантаженням.";return}; guard Date().timeIntervalSince(lastFetch) >= 60 else {s.error=BankFailure.rate.localizedDescription;return}; guard let a=mono.first(where:{$0.id == monoID && $0.currencyCode == 980}), !a.id.isEmpty, a.id.range(of:#"^[A-Za-z0-9_=-]+$"#,options:.regularExpression) != nil else {return}
        let start=Int64(Calendar.current.startOfDay(for:from).timeIntervalSince1970),end=Int64(Date().timeIntervalSince1970); guard end>start,end-start<=2_682_000 else {s.error="Обери період до 31 дня";return}; let key=MonoKeychain.get();lastFetch=Date();busy=true
        Task { defer{busy=false}; do {let items=try await MonoAPI.get("/personal/statement/\(a.id)/\(start)/\(end)",token:key,as:[MonoItem].self);let batch=monoRows(items,account:a.id); guard statements.reduce(0, { $0 + $1.batch.rows.count }) + batch.rows.count <= 30_000 else {throw BankFailure.unsupported}; statements.append(.init(label:"monobank · ••"+String(a.id.suffix(4)),batch:batch,account:finamiStatementAccount(batch,accounts:supportedLocalAccounts) ?? ""))} catch{s.error=error.localizedDescription} }
    }
}
struct BankReview: View {
    @EnvironmentObject var s: Store; @Environment(\.dismiss) var dismiss
    let batch: BankBatch; let account: String
    var onSaved: ((String) -> Void)? = nil
    @State private var periodStart: Date
    @State private var periodEnd: Date
    @State private var periodConfirmed = false
    @State private var reconciliation: FinamiStatementReconciliation?
    init(batch: BankBatch, account: String, onSaved: ((String) -> Void)? = nil) {
        self.batch = batch; self.account = account; self.onSaved = onSaved
        _periodStart = State(initialValue: batch.rows.map(\.date).min() ?? Date())
        _periodEnd = State(initialValue: batch.rows.map(\.date).max() ?? Date())
    }
    private var statementMasked: Bool { s.privacyPolicy.masksAggregates || s.accountMasked(account) }
    private func statementMoney(_ value: Int64) -> String { statementMasked ? "••••" : s.visibleMoney(value) }
    @State private var excluded: Set<String> = []
    @State private var includedMatches: Set<String> = []
    @State private var linked: [String: String] = [:]
    /// I4: categories the owner picked on this screen. They are used for the new operations and remembered for the merchant.
    @State private var chosenCategories: [String: String] = [:]
    /// Step B: rows the owner joined with a recorded leg on another own account (row → that operation).
    @State private var transferPairs: [String: String] = [:]
    /// Step B: rows recorded as a transfer whose other statement is not imported yet (row → the other account).
    @State private var pendingTransfers: [String: String] = [:]
    @State private var notTransfers: Set<String> = []
    /// Step B: an installment payment linked after the import is saved (row → contract).
    @State private var installmentLinks: [String: FinamiInstallmentChoice] = [:]
    @State private var newInstallments: [String: InstallmentDraft] = [:]
    @State private var installmentSheet: BankRow?
    struct InstallmentDraft: Equatable { var name: String; var total: Int; var paidCount: Int }
    /// Step V: subscriptions. Hints are worked out once per database version, not in the body.
    enum SubscriptionHint: Equatable { case match(SubscriptionRecord, unlinked: [SubscriptionPayment]), proposal(FinamiSubscriptionProposal) }
    struct SubscriptionDraft: Equatable { var name: String; var period: SubscriptionPeriod }
    @State private var subscriptionHints: [String: SubscriptionHint] = [:]
    @State private var subscriptionLinks: [String: String] = [:]
    // The answer for a subscription whose payment was already written by hand.
    @State private var unlinkedAnswers: [String: FinamiUnlinkedAnswer] = [:]
    @State private var newSubscriptions: [String: SubscriptionDraft] = [:]
    @State private var subscriptionSheet: BankRow?
    @State private var confirm = false
    @State private var saving = false
    @State private var repairAccounts = false
    @State private var confirmedVersion:UInt64? = nil
    private var protectedIDs:Set<String> {Set((s.db.paidRecords ?? []).compactMap(\.operationID) + (s.db.exchangeDiary ?? []).flatMap{$0.linkedReceiptIDs ?? []})}
    private var reassignments:[String:String] {
        guard let target=s.db.accounts.first(where:{$0.id==account}) else{return [:]}
        return finamiStatementReassignments(batch,operations:s.db.operations,target:target,accounts:s.db.accounts,protected:protectedIDs)
    }
    private var otherAccountKeys:Set<String> {Set(s.db.operations.flatMap { o in [o.account != account ? o.bankKey : nil,o.destination != account ? o.destinationBankKey : nil].compactMap{$0} + (o.destination != account ? (o.groupedBankParts ?? []).map(\.key) : []) })}
    private func isSelected(_ row: BankRow, matches: [Operation], otherKeys:Set<String>) -> Bool {
        !otherKeys.contains(row.key) && linked[row.id] == nil && transferPairs[row.id] == nil && !excluded.contains(row.id) && ((matches.isEmpty && !rowNeedsReview(row)) || includedMatches.contains(row.id))
    }
    private func rowNeedsReview(_ row: BankRow) -> Bool {
        row.warning != nil || (row.postingKnown == true && row.postingDate == nil)
    }
    private func setSelected(_ row: BankRow, _ value: Bool) {
        if value { excluded.remove(row.id); includedMatches.insert(row.id); linked.removeValue(forKey:row.id); transferPairs.removeValue(forKey: row.id) }
        else { excluded.insert(row.id); includedMatches.remove(row.id); pendingTransfers.removeValue(forKey: row.id); installmentLinks.removeValue(forKey: row.id); newInstallments.removeValue(forKey: row.id); subscriptionLinks.removeValue(forKey: row.id); unlinkedAnswers.removeValue(forKey: row.id); newSubscriptions.removeValue(forKey: row.id) }
    }
    private func linksOnly(_ row: BankRow) -> Bool {
        if case .same? = unlinkedAnswers[row.id] { return true }
        return false
    }
    private func refreshSubscriptionHints() {
        let history = finamiChargeHistory(operations: s.db.operations, rows: batch.rows)
        let subscriptions = s.db.subscriptions ?? [], records = s.db.paidRecords ?? []
        var hints: [String: SubscriptionHint] = [:]
        for row in batch.rows where kind(row) == .expense {
            if let r = finamiSubscriptionMatch(row: row, subscriptions: subscriptions, records: records) {
                hints[row.id] = .match(r, unlinked: finamiUnlinkedPayments(subscription: r.id, currency: r.currency, amount: r.amount, date: row.date, in: s.db))
            }
            else if let p = finamiSubscriptionProposal(row: row, history: history, subscriptions: subscriptions) { hints[row.id] = .proposal(p) }
        }
        subscriptionHints = hints
    }
    private func subscriptionProposal(_ row: BankRow) -> FinamiSubscriptionProposal? {
        if case .proposal(let p)? = subscriptionHints[row.id] { return p }
        return nil
    }
    private func subscriptionDraftName(_ row: BankRow) -> String { subscriptionProposal(row)?.name ?? String(bankClean(row.note).prefix(40)) }
    private func subscriptionDraftAmount(_ row: BankRow) -> String {
        subscriptionProposal(row).map { subscriptionMoney($0.amount, $0.currency) } ?? statementMoney(abs(row.signed))
    }
    private func subscriptionMoney(_ amount: Int64, _ currency: String, id: String? = nil) -> String {
        statementMasked || id.map { s.paymentMasked($0) } == true ? "••••" : s.visibleMoney(amount, currency)
    }
    @ViewBuilder private func subscriptionCard(_ row: BankRow, _ hint: SubscriptionHint) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch hint {
            case .match(let r, let unlinked):
                Label("Оплата підписки «\(r.name)»", systemImage: "repeat").font(.caption.weight(.semibold)).foregroundStyle(.blue)
                if !finamiSubscriptionLinkable(r, accountCode: s.db.accounts.first(where: { $0.id == account })?.code ?? "UAH") {
                    Text("Підписка в \(r.currency), а рахунок гривневий, тому тут оплату не прив’язати. Познач її в розділі підписок.").font(.caption).foregroundStyle(.secondary)
                } else if subscriptionLinks[row.id] == r.id {
                    Label(linksOnly(row) ? "Буде прив’язано до вже записаної оплати; наступна дата не зміниться" : "Буде зараховано як оплату; наступна дата зсунеться на період", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                    Button("Скасувати") { subscriptionLinks.removeValue(forKey: row.id); unlinkedAnswers.removeValue(forKey: row.id) }.font(.caption).buttonStyle(.borderless)
                } else if subscriptionLinks.contains(where: { $0.key != row.id && $0.value == r.id }) {
                    // One payment date of a subscription takes one charge.
                    Text("Цю оплату вже вибрано в іншому рядку. Цей рядок запишеться як звичайна витрата.").font(.caption).foregroundStyle(.secondary)
                } else if !unlinked.isEmpty {
                    FinamiUnlinkedQuestion(found: unlinked, amount: subscriptionMoney(r.amount, r.currency, id: r.id), next: r.next,
                                           after: FinamiRecurrence.nextDue(after: r.next, adding: r.period.component, step: r.period.step, day: r.billingDay),
                                           answer: Binding(get: { unlinkedAnswers[row.id] }, set: { value in
                        unlinkedAnswers[row.id] = value; subscriptionLinks[row.id] = r.id; setSelected(row, true)
                    }))
                    Text("Без відповіді витрата запишеться, а підписка не зміниться.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("За графіком: \(subscriptionMoney(r.amount, r.currency, id: r.id)), \(r.next.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))).").font(.caption)
                    Button("Зарахувати як оплату підписки") { subscriptionLinks[row.id] = r.id; setSelected(row, true) }
                        .buttonStyle(.borderedProminent).font(.caption).accessibilityIdentifier("qa.statement.subscription." + row.id)
                }
            case .proposal(let p):
                if let draft = newSubscriptions[row.id] {
                    Label("Буде створено підписку «\(draft.name)», оплата \(draft.period == .week ? "щотижня" : draft.period == .month ? "щомісяця" : "щороку")", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                    Button("Скасувати") { newSubscriptions.removeValue(forKey: row.id) }.font(.caption).buttonStyle(.borderless)
                } else {
                    Label("Схоже на підписку", systemImage: "repeat").font(.caption.weight(.semibold)).foregroundStyle(.blue)
                    Text(p.repeats > 0 ? "Така сама сума в цього продавця списувалася раніше приблизно раз на місяць (знайдено: \(p.repeats))." : "«\(p.name)» зазвичай оплачується як підписка.").font(.caption)
                    Button("Створити підписку · \(subscriptionMoney(p.amount, p.currency))") { subscriptionSheet = row }
                        .buttonStyle(.bordered).font(.caption).accessibilityIdentifier("qa.statement.newSubscription." + row.id)
                    Text("Без вибору це звичайна витрата.").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }.padding(.top, 4)
    }
    // MARK: Step B cards
    private func otherMoney(_ value: Int64, account other: String) -> String {
        statementMasked || s.accountMasked(other) ? "••••" : s.visibleMoney(value)
    }
    @ViewBuilder private func transferCard(_ row: BankRow, _ t: FinamiTransferSuggestion) -> some View {
        let name = s.accountName(t.otherAccount)
        VStack(alignment: .leading, spacing: 6) {
            Label(t.counterpart == nil ? (row.signed < 0 ? "Переказ на «\(name)»" : "Переказ з «\(name)»") : "Схоже на переказ", systemImage: "arrow.left.arrow.right").font(.caption.weight(.semibold)).foregroundStyle(.blue)
            if let id = t.counterpart, let c = s.db.operations.first(where: { $0.id == id }) {
                Text(t.cardMatched ? "Картка в описі — це ваш рахунок «\(name)»." : "На рахунку «\(name)» є операція з такою самою сумою.").font(.caption)
                Text("На ньому вже є \(c.kind.incoming ? "зарахування" : "списання") \(otherMoney(c.signedNative, account: c.account)) від \(c.date.formatted(FinamiDateText.dayTime))\(c.sourceBank.map { " (з виписки \($0))" } ?? "").").font(.caption).foregroundStyle(.secondary)
                if transferPairs[row.id] == id {
                    Label("Буде записано як один переказ", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                    Button("Скасувати") { transferPairs.removeValue(forKey: row.id) }.font(.caption).buttonStyle(.borderless)
                } else if !notTransfers.contains(row.id) {
                    Button("Записати як переказ") { transferPairs[row.id] = id; excluded.insert(row.id); includedMatches.remove(row.id); pendingTransfers.removeValue(forKey: row.id) }
                        .buttonStyle(.borderedProminent).font(.caption).accessibilityIdentifier("qa.statement.transfer." + row.id)
                    Button("Це різні операції") { notTransfers.insert(row.id) }.buttonStyle(.bordered).font(.caption)
                }
                Text("Два рядки стануть одним переказом. Баланси не зміняться, з витрат і доходів суми зникнуть. Нічого не видаляється.").font(.caption2).foregroundStyle(.secondary)
            } else if t.counterpart == nil {
                Text("Виписку цього рахунку ще не імпортовано. Пару буде знайдено, коли ви її завантажите.").font(.caption).foregroundStyle(.secondary)
                if pendingTransfers[row.id] != nil {
                    Label("Буде записано як переказ", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                    Button("Не переказ") { pendingTransfers.removeValue(forKey: row.id) }.font(.caption).buttonStyle(.borderless)
                } else if !notTransfers.contains(row.id) {
                    Button("Записати як переказ") { pendingTransfers[row.id] = t.otherAccount; setSelected(row, true) }
                        .buttonStyle(.bordered).font(.caption).accessibilityIdentifier("qa.statement.pendingTransfer." + row.id)
                    Button("Не переказ") { notTransfers.insert(row.id) }.buttonStyle(.borderless).font(.caption)
                }
            }
            if notTransfers.contains(row.id) {
                Button("Повернути пропозицію переказу") { notTransfers.remove(row.id) }.font(.caption2).buttonStyle(.borderless)
            }
        }.padding(.top, 4)
    }
    /// Only one row can be the payment due now; older payments of the same contract stay history.
    private func installmentModes(_ o: Obligation, row: BankRow) -> [FinamiInstallmentMode] {
        finamiInstallmentModes(o, row: row, rows: batch.rows, choices: installmentLinks, records: s.db.paidRecords ?? [])
    }
    private func chooseInstallment(_ o: Obligation, _ mode: FinamiInstallmentMode, row: BankRow) {
        installmentLinks[row.id] = FinamiInstallmentChoice(contract: o.id, mode: mode)
        newInstallments.removeValue(forKey: row.id)
        setSelected(row, true)
    }
    private func installmentTitle(_ o: Obligation, _ mode: FinamiInstallmentMode) -> String {
        switch mode {
        case .current:
            if let n = finamiPaymentCount(target: o.target, paid: o.paid, monthly: o.monthly, confirmedSchedule: o.confirmedSchedule != nil), n.paid < n.total { return "Зарахувати як платіж \(n.paid + 1) з \(n.total)" }
            return "Зарахувати як платіж"
        case .historical: return "Позначити як уже врахований платіж"
        case .marked(let id):
            guard let record = (s.db.paidRecords ?? []).first(where: { $0.id == id }) else { return "Додати до позначеної оплати" }
            return "Додати до оплати за \(record.scheduledDate.formatted(FinamiDateText.day)), позначеної \(record.paidDate.formatted(FinamiDateText.day))"
        }
    }
    /// What each answer does to the debt and the next date.
    private func installmentEffect(_ o: Obligation, _ mode: FinamiInstallmentMode, row: BankRow) -> String {
        if case .marked = mode { return "Цю оплату вже позначено сплаченою. Борг і дата не зміняться, до неї додасться списання." }
        var after = o
        let day = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))
        guard mode == .current, finamiApplyInstallment(&after, scheduled: o.due, amount: abs(row.signed)) else {
            return "Борг \(subscriptionMoney(o.remaining, "UAH", id: o.id)) і дата \(o.due.formatted(day)) не зміняться, списання додасться до історії."
        }
        let left = subscriptionMoney(after.remaining, "UAH", id: o.id)
        return after.remaining > 0 ? "Борг стане \(left), наступна дата \(after.due.formatted(day))." : "Борг стане \(left), розстрочку буде сплачено."
    }
    private func installmentIdentifier(_ mode: FinamiInstallmentMode, row: BankRow) -> String {
        switch mode {
        case .current: return "qa.statement.installment.current." + row.id
        case .historical: return "qa.statement.installment.counted." + row.id
        case .marked(let id): return "qa.statement.installment.marked." + id + "." + row.id
        }
    }
    private func installmentMenuTitle(_ o: Obligation, _ mode: FinamiInstallmentMode, alone: Bool) -> String {
        switch mode {
        case .current: return alone ? o.name : o.name + ": новий платіж"
        case .historical: return alone ? o.name : o.name + ": уже враховано"
        case .marked: return o.name + ": " + installmentTitle(o, mode).lowercased()
        }
    }
    @ViewBuilder private func installmentQuestion(_ o: Obligation, _ modes: [FinamiInstallmentMode], row: BankRow) -> some View {
        Text("Це новий платіж чи він уже є в сплаченій сумі?").font(.caption.weight(.medium))
        // The nearest marked payments are buttons, the others are in a menu.
        let far = Array(modes.filter { if case .marked = $0 { return true } else { return false } }.dropFirst(3))
        ForEach(modes.filter { !far.contains($0) }, id: \.self) { mode in
            Button(installmentTitle(o, mode)) { chooseInstallment(o, mode, row: row) }.buttonStyle(.bordered).font(.caption)
                .accessibilityIdentifier(installmentIdentifier(mode, row: row))
            Text(installmentEffect(o, mode, row: row)).font(.caption2).foregroundStyle(.secondary)
        }
        if !far.isEmpty {
            Menu("Ще позначені оплати: \(far.count)") {
                ForEach(far, id: \.self) { mode in
                    Button(installmentTitle(o, mode)) { chooseInstallment(o, mode, row: row) }.accessibilityIdentifier(installmentIdentifier(mode, row: row))
                }
            }.font(.caption)
        }
    }
    @ViewBuilder private func installmentCard(_ row: BankRow, _ found: [Obligation]) -> some View {
        // A contract whose current payment is already chosen in another row is not offered again.
        let candidates = found.filter { !installmentModes($0, row: row).isEmpty }
        let others = s.db.obligations.filter { o in o.kind == .installment && !found.contains(where: { $0.id == o.id }) && !installmentModes(o, row: row).isEmpty }
        VStack(alignment: .leading, spacing: 6) {
            if let draft = newInstallments[row.id] {
                Label("Буде створено розстрочку «\(draft.name)»: \(draft.total) платежів, сплачено \(draft.paidCount)", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                Button("Скасувати") { newInstallments.removeValue(forKey: row.id) }.font(.caption).buttonStyle(.borderless)
            } else if let choice = installmentLinks[row.id], let o = s.db.obligations.first(where: { $0.id == choice.contract }) {
                Label("«\(o.name)»: \(installmentTitle(o, choice.mode).lowercased())", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                Button("Скасувати") { installmentLinks.removeValue(forKey: row.id) }.font(.caption).buttonStyle(.borderless)
            } else if let o = candidates.first, let mode = installmentModes(o, row: row).first {
                let modes = installmentModes(o, row: row)
                Label("Платіж за розстрочкою", systemImage: "calendar.badge.clock").font(.caption.weight(.semibold)).foregroundStyle(.blue)
                Text("Схоже на вашу розстрочку «\(o.name)» — \(subscriptionMoney(o.monthly, "UAH", id: o.id))/міс, платіж \(o.due.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))).").font(.caption)
                if modes.count > 1 { installmentQuestion(o, modes, row: row) }
                else { Button(installmentTitle(o, mode)) { chooseInstallment(o, mode, row: row) }.buttonStyle(.borderedProminent).font(.caption).accessibilityIdentifier("qa.statement.installment." + row.id) }
                if candidates.count + others.count > 1 { otherInstallmentMenu(row, Array(candidates.dropFirst()) + others) }
            } else if let o = found.first {
                Label("Платіж за розстрочкою «\(o.name)»", systemImage: "calendar.badge.clock").font(.caption.weight(.semibold)).foregroundStyle(.blue)
                Text("Поточний платіж цієї розстрочки вже вибрано в іншому рядку. Цей рядок запишеться як погашення кредиту.").font(.caption).foregroundStyle(.secondary)
                if !others.isEmpty { otherInstallmentMenu(row, others) }
            } else {
                Label("Розстрочки не знайдено", systemImage: "calendar.badge.exclamationmark").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                Text("Створити розстрочку з цього платежу? \(statementMoney(abs(row.signed))) щомісяця, \(Calendar.current.component(.day, from: row.date)) числа. Кількість платежів і назву вкажете ви.").font(.caption)
                Button("Створити розстрочку") { installmentSheet = row }.buttonStyle(.bordered).font(.caption).accessibilityIdentifier("qa.statement.newInstallment." + row.id)
                if !others.isEmpty { otherInstallmentMenu(row, others) }
            }
            if installmentLinks[row.id] == nil && newInstallments[row.id] == nil {
                Text("Без вибору платіж просто запишеться як погашення кредиту.").font(.caption2).foregroundStyle(.secondary)
            }
        }.padding(.top, 4)
    }
    private func otherInstallmentMenu(_ row: BankRow, _ list: [Obligation]) -> some View {
        Menu("Інша розстрочка…") {
            ForEach(list) { o in
                let modes = installmentModes(o, row: row)
                ForEach(modes, id: \.self) { mode in
                    Button(installmentMenuTitle(o, mode, alone: modes.count == 1)) { chooseInstallment(o, mode, row: row) }
                        .accessibilityIdentifier(installmentIdentifier(mode, row: row) + "." + o.id)
                }
            }
        }.font(.caption)
    }
    private func rowView(_ row: BankRow, matches: [Operation], earlier: [Operation], otherKeys:Set<String>, transfer: FinamiTransferSuggestion?, installments: [Obligation]) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Toggle(isOn:Binding(get:{isSelected(row,matches:matches+earlier,otherKeys:otherKeys)},set:{setSelected(row,$0)})) {
                VStack(alignment:.leading,spacing:4) {
                    Text(row.note.isEmpty ? "Без опису":row.note)
                    Text(statementMoney(row.signed)).bold()
                    Text(row.date.formatted(FinamiDateText.dayTime)).font(.caption)
                    Text(kind(row).title).font(.caption).foregroundStyle(kind(row).needsReview ? Color.orange : Color.secondary)
                    if !kind(row).isReportCategory { Text(category(row)).font(.caption) }
                    if otherKeys.contains(row.key) {Text("Цей ключ уже на іншому рахунку. Повторний запис заблоковано; перевір перенесення або звірку.").font(.caption).foregroundStyle(.orange)}
                    if row.postingKnown == true && row.postingDate == nil {Text("Дата постінгу відсутня — звірити з банком").font(.caption).foregroundStyle(.orange)}
                    if let warning=row.warning {Text(statementMasked ? "Рядок потребує перевірки." : warning).font(.caption).foregroundStyle(.orange)}
                    if row.fee>0 {Text("Комісія: "+statementMoney(row.fee)).font(.caption)}
                }
            }.disabled(otherKeys.contains(row.key)).accessibilityIdentifier("qa.statement.new." + row.id)
            // I4: the category can be fixed here; the choice is remembered for this merchant after the import is saved.
            if kind(row).isReportCategory && !otherKeys.contains(row.key) {
                Picker("Категорія", selection: Binding(get: { category(row) }, set: { chosenCategories[row.id] = $0 })) {
                    ForEach(allowedCategories(row), id: \.self) { Text($0).tag($0) }
                }.font(.caption).accessibilityIdentifier("qa.statement.category." + row.id)
                if chosenCategories[row.id] != nil { Text("Finami запам’ятає цю категорію для «\(row.note.isEmpty ? "Без опису" : row.note)»").font(.caption2).foregroundStyle(.secondary) }
            }
            if let previous = earlier.first, !otherKeys.contains(row.key) {
                Text("Схоже, цю операцію вже імпортовано з іншої виписки (\(previous.sourceBank ?? "виписка") · \(previous.date.formatted(FinamiDateText.dayTime))). Її не буде записано, доки ти не ввімкнеш її вручну.").font(.caption).foregroundStyle(.orange).accessibilityIdentifier("qa.statement.earlier." + row.id)
            }
            if !matches.isEmpty && !otherKeys.contains(row.key) {
                Text("Можливий дубль: запис із такою сумою вже є. Обери його або увімкни імпорт, якщо це інша операція.").font(.caption).foregroundStyle(.orange)
                Picker("Пов’язати з операцією",selection:Binding(get:{linked[row.id] ?? ""},set:{ value in
                    if value.isEmpty {linked.removeValue(forKey:row.id)}
                    else { linked[row.id]=value; includedMatches.remove(row.id); excluded.insert(row.id) }
                })) {
                    Text("Не пов’язувати").tag("")
                    ForEach(matches.filter { candidate in !linked.contains(where: { $0.key != row.id && $0.value == candidate.id }) }) { candidate in
                        Text(candidate.note + " · " + candidate.date.formatted(FinamiDateText.dayTime)).tag(candidate.id)
                    }
                }
                if linked[row.id] != nil { Label("Буде звірено без зміни балансу",systemImage:"link").font(.caption).foregroundStyle(.green) }
            }
            // Step B: only for rows without another match; each suggestion waits for the owner's tap.
            if matches.isEmpty && earlier.isEmpty && !otherKeys.contains(row.key) && linked[row.id] == nil {
                if let transfer { transferCard(row, transfer) }
                else if kind(row) == .creditRepayment && row.signed < 0 && row.fee == 0 { installmentCard(row, installments) }
                else if kind(row) == .expense, let hint = subscriptionHints[row.id] { subscriptionCard(row, hint) }
            }
        }
    }
    var body: some View {
        let index = FinamiStatementMatchIndex(operations:s.historyForAccount(account),account:account)
        let rows = index.newRows(batch.rows)
        let matches = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, index.candidates($0)) })
        let earlierIndex = FinamiEarlierImportIndex(operations: s.historyForAccount(account), account: account, batch: batch)
        let earlier = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, earlierIndex.matches($0)) })
        let otherKeys=otherAccountKeys
        let selected = rows.filter { isSelected($0,matches:(matches[$0.id] ?? []) + (earlier[$0.id] ?? []),otherKeys:otherKeys) }
        let transfers = transferSuggestions(rows, matches: matches, earlier: earlier, otherKeys: otherKeys)
        let records = s.db.paidRecords ?? []
        let installments = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, finamiInstallmentCandidates(row: $0, kind: kind($0), obligations: s.db.obligations, records: records)) })
        let pairCount = rows.filter { transferPairs[$0.id] != nil }.count
        let linkedCount = rows.filter { linked[$0.id] != nil }.count
        let enrichCount=finamiEnrichStatementMetadata(batch,operations:s.db.operations,account:account).count
        let moves=reassignments
        let moveCount=repairAccounts ? moves.count:0
        let needsReview = rows.filter { (!(matches[$0.id] ?? []).isEmpty || !(earlier[$0.id] ?? []).isEmpty || otherKeys.contains($0.key) || rowNeedsReview($0)) && linked[$0.id] == nil && transferPairs[$0.id] == nil && !isSelected($0,matches:(matches[$0.id] ?? []) + (earlier[$0.id] ?? []),otherKeys:otherKeys) }.count
        return FinamiList {
            balanceSection
            Section {
                LabeledContent("Рахунок",value:s.accountName(account))
                LabeledContent("Нові рядки",value:String(rows.count))
                if batch.rows.contains(where:{otherKeys.contains($0.key)}) { Text("Деякі банківські ключі вже є на іншому рахунку. Повторний імпорт заблоковано; підтвердь перенесення однозначних рядків або звір їх вручну.").font(.caption).foregroundStyle(.orange) }
                LabeledContent("Уже імпортовано / повтори",value:String(batch.rows.count-rows.count))
                LabeledContent("Потребують звірки",value:String(needsReview))
                LabeledContent("Нових операцій до запису",value:String(selected.count))
                LabeledContent("Звірити без списання",value:String(linkedCount))
                if pairCount > 0 { LabeledContent("Об’єднати в перекази", value: String(pairCount)) }
                if enrichCount>0 {LabeledContent("Оновити реквізити наявних",value:String(enrichCount))}
                LabeledContent("Не розпізнано / не проведено",value:String(batch.rejected))
                if let n=batch.opening {LabeledContent("Початковий баланс банку",value:statementMoney(n))}
                if let n=batch.closing {LabeledContent("Кінцевий баланс банку",value:statementMoney(n))}
                if let message=batch.reconciliation {Text(statementMasked ? "Числові підсумки звірки приховано." : message).font(.caption).foregroundStyle(message.hasPrefix("Суми") ? Color.green : Color.orange)}
                if rows.isEmpty {Label("У цій виписці немає нових операцій",systemImage:"checkmark.shield").foregroundStyle(.green)}
                else {Text("Нові однозначні рядки вибрано автоматично. Схожі ручні, скановані та автоматичні операції й рядки з попередженнями потребують підтвердження.").font(.caption)}
            }
            if !moves.isEmpty { repairSection(moves) }
            ForEach(rows) { row in rowView(row,matches:matches[row.id] ?? [],earlier:earlier[row.id] ?? [],otherKeys:otherKeys,transfer:transfers[row.id],installments:installments[row.id] ?? []) }
        }.disabled(saving).overlay { if saving { ProgressView("Збереження…").padding().background(.regularMaterial,in:RoundedRectangle(cornerRadius:12)) } }.finamiPage().navigationTitle("Перевірити імпорт").toolbar{Button("Зберегти (\(selected.count + linkedCount + pairCount + enrichCount + moveCount))"){confirmedVersion=s.databaseVersion;confirm=true}.disabled(saving || (selected.isEmpty && linkedCount==0 && pairCount==0 && enrichCount==0 && moveCount==0))}.confirmationDialog("Зберегти вибрані операції?",isPresented:$confirm){Button("Зберегти") { save() }}
            .sheet(item: $installmentSheet) { row in
                NavigationStack { InstallmentDraftForm(row: row, amount: statementMoney(abs(row.signed))) { draft in newInstallments[row.id] = draft; installmentLinks.removeValue(forKey: row.id); setSelected(row, true) } }
            }
            .sheet(item: $subscriptionSheet) { row in
                NavigationStack {
                    SubscriptionDraftForm(name: subscriptionDraftName(row), amount: subscriptionDraftAmount(row)) { draft in
                        newSubscriptions[row.id] = draft; setSelected(row, true)
                    }
                }
            }
            .onAppear { refreshSubscriptionHints() }
            .onChange(of: s.databaseVersion) { _ in refreshSubscriptionHints() }
            .onAppear { refreshReconciliation() }
            .onChange(of: reconciliationTrigger) { _ in refreshReconciliation() }
            .onChange(of: periodStart) { _ in periodConfirmed = false }
            .onChange(of: periodEnd) { _ in periodConfirmed = false }
    }
    private struct ReconciliationTrigger: Equatable {
        let version: UInt64
        let excluded: Set<String>
        let included: Set<String>
        let linked: [String: String]
        let pairs: [String: String]
        let pending: [String: String]
        let repair: Bool
        let start: Date
        let end: Date
        let masked: Bool
    }
    private var reconciliationTrigger: ReconciliationTrigger {
        .init(version: s.databaseVersion, excluded: excluded, included: includedMatches, linked: linked, pairs: transferPairs, pending: pendingTransfers,
              repair: repairAccounts, start: periodStart, end: periodEnd, masked: statementMasked)
    }
    private var balanceSection: some View {
        Section("Звірка балансу") {
            DatePicker("Період з", selection: $periodStart, displayedComponents: .date)
            DatePicker("Період до", selection: $periodEnd, displayedComponents: .date)
            Toggle("Дати відповідають періоду виписки", isOn: $periodConfirmed)
            Text("Початково дати взято з першої й останньої операції, а не з заголовка виписки. Уточни повний період. Порівнюємо чистий баланс за датами операцій (Київ), не доступний кредит; постінг банку може відрізнятися.").font(.caption)
            if statementMasked {
                Text("Суми та результат звірки приховано.").font(.caption)
            } else if let r = reconciliation {
                if let n = r.bankOpening { LabeledContent("Початковий баланс банку", value: statementMoney(n)) }
                LabeledContent("Початковий Finami після імпорту", value: statementMoney(r.afterOpening))
                if let n = r.bankClosing { LabeledContent("Кінцевий баланс банку", value: statementMoney(n)) }
                LabeledContent("Finami до імпорту", value: statementMoney(r.before))
                LabeledContent("Finami після вибраних змін", value: statementMoney(r.after))
                if let n = r.beforeDifference { LabeledContent("Різниця до (Finami − банк)", value: statementMoney(n)) }
                if let n = r.afterDifference { LabeledContent("Різниця після (Finami − банк)", value: statementMoney(n)) }
                LabeledContent("Рух коштів у виписці", value: statementMoney(r.bankMovement))
                LabeledContent("Рух у Finami після імпорту", value: statementMoney(r.movementAfter))
                LabeledContent("Розбіжність руху", value: statementMoney(r.movementDifference))
                if !periodConfirmed { Text("Попередній результат — підтвердь дати.").font(.caption).foregroundStyle(.orange) }
                else {
                    switch r.diagnosticStatus {
                    case .ready: Label("Залишки та рух за періодом збігаються", systemImage: "checkmark.circle").foregroundStyle(.green)
                    case .warning(let message), .error(let message): Label("Звірку не завершено", systemImage: "exclamationmark.triangle").foregroundStyle(.orange); Text(message).font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if r.incomplete { Text("Виписка або відповідність рядків неповна: перевір підсумки, дати постінгу, ключі та пропущені рядки.").font(.caption) }
                if r.unresolved > 0 { Text("Не звірено рядків: \(r.unresolved). Перевір можливі дублікати або пропущені операції.").font(.caption) }
            } else {
                Text("Неможливо розрахувати попередню звірку. Перевір дати, рахунок і вибір рядків.").font(.caption).foregroundStyle(.orange)
            }
            Text("Розбіжність не створює коригувальну операцію автоматично. Записуються лише вибрані рядки виписки після підтвердження.").font(.caption)
        }.environment(\.timeZone, FinamiStatementPeriod.calendar.timeZone)
    }
    private func refreshReconciliation() {
        guard !statementMasked, let a = s.db.accounts.first(where: { $0.id == account }),
              let period = FinamiStatementPeriod(first: periodStart, last: periodEnd),
              let proposal = prepareImport() else { reconciliation = nil; return }
        reconciliation = FinamiStatementReconciliation.compare(batch: batch, account: a,
            before: s.historyForAccount(account), proposed: proposal.operations.filter { $0.account == account || ($0.kind == .transfer && $0.destination == account) },
            period: period, unresolved: proposal.unresolved)
    }
    private func repairSection(_ moves:[String:String])->some View {
        let ids=Set(moves.values)
        let selectedRows=s.db.operations.filter{ids.contains($0.id)}
        let oldLedger=FinamiLedgerIndex(operations:s.db.operations,accounts:s.db.accounts)
        let next=s.db.operations.map { o -> Operation in var copy=o;if ids.contains(o.id){copy.account=account};return copy }
        let newLedger=FinamiLedgerIndex(operations:next,accounts:s.db.accounts)
        return Section("Виправити рахунок раніше імпортованих") {
            Toggle("Перенести \(ids.count) точних збігів",isOn:$repairAccounts)
            Text("Перенесення лише після підтвердження. Не створює нові записи, зберігає категорії та ключі. Перевір рахунок і список. Баланси нижче — ефект тільки перенесення, без нових рядків.").font(.caption)
            ForEach(s.db.accounts.filter{oldLedger.balance($0) != newLedger.balance($0)}) { a in
                VStack(alignment:.leading) { Text(a.name);Text(statementMasked || a.hideAmounts == true ? "••••" : s.visibleMoney(oldLedger.balance(a),a.code)+" → "+s.visibleMoney(newLedger.balance(a),a.code)).font(.caption) }
            }
            ForEach(selectedRows) { o in
                VStack(alignment:.leading) { Text(o.note.isEmpty ? o.kind.title:o.note);Text(repairRowLabel(o)).font(.caption) }
            }
        }
    }
    private func repairRowLabel(_ o:Operation)->String {
        let hidden=s.db.accounts.contains { ($0.id==o.account || $0.id==account) && $0.hideAmounts==true }
        return s.accountName(o.account)+" → "+s.accountName(account)+" · "+(statementMasked || hidden ? "••••":s.visibleMoney(o.signedNative))
    }
    /// Step B: rows with a duplicate candidate, an earlier import or a key on another account keep their own warnings only.
    private func transferSuggestions(_ rows: [BankRow], matches: [String: [Operation]], earlier: [String: [Operation]], otherKeys: Set<String>) -> [String: FinamiTransferSuggestion] {
        let free = rows.filter { (matches[$0.id] ?? []).isEmpty && (earlier[$0.id] ?? []).isEmpty && !otherKeys.contains($0.key) && linked[$0.id] == nil }
        return finamiTransferSuggestions(rows: free, kinds: Dictionary(uniqueKeysWithValues: free.map { ($0.id, kind($0)) }), account: account,
                                         accounts: s.db.accounts, operations: s.db.operations, records: s.db.paidRecords ?? [])
    }
    private func importedOperation(_ row: BankRow, batchID: String) -> Operation {
        var o=Operation(kind:kind(row),amount:abs(row.signed),date:row.date,category:category(row),note:row.note,account:account)
        o.importBatch=batchID; o.bankKey=row.key; o.sourceBank=row.source; o.originalAmount=row.original; o.originalCurrency=row.currency; o.bankFee=row.fee; o.bankMCC=row.mcc; o.bankType=row.operationType; o.statementIBAN=batch.statementIBAN; o.bankPostingDate=row.postingDate; o.bankPostingKnown=row.postingKnown; o.creditContractSuffix=row.creditContractSuffix
        return o
    }
    func kind(_ row: BankRow) -> Kind {
        let credit = s.db.accounts.first(where: {$0.id == account})?.isCredit ?? false
        return Kind(rawValue: bankKind(signed:row.signed,note:row.note,mcc:row.mcc,operationType:row.operationType,creditAccount:credit)) ?? (row.signed > 0 ? .unclassifiedCredit : .unclassifiedDebit)
    }
    private func allowedCategories(_ row: BankRow) -> [String] {
        let list = kind(row) == .income ? s.db.incomeCategories.filter { !(s.db.hiddenIncomeCategories ?? []).contains($0) } : s.db.expenseCategories.filter { !(s.db.hiddenExpenseCategories ?? []).contains($0) }
        let current = category(row)
        return list.contains(current) ? list : [current] + list
    }
    func category(_ row: BankRow) -> String {
        let k = kind(row); guard k.isReportCategory else {return "Без категорії"}
        if let chosen = chosenCategories[row.id] { return chosen }
        let byName = s.smartCategory(row.note, kind: k)
        if byName != "Без категорії" {return byName}
        let allowed = k == .income ? s.db.incomeCategories.filter { !(s.db.hiddenIncomeCategories ?? []).contains($0) } : s.db.expenseCategories.filter { !(s.db.hiddenExpenseCategories ?? []).contains($0) }
        if let c = row.categoryHint, allowed.contains(c) {return c}
        if let c = mccCategory(row.mcc,incoming:row.signed>0),allowed.contains(c) {return c}
        return "Без категорії"
    }
    private struct ImportProposal {
        let operations: [Operation]
        let added: Int
        let matched: Int
        let paired: Int
        let updated: Int
        let moved: Int
        let unresolved: Int
    }
    private func prepareImport() -> ImportProposal? {
        guard let selectedAccount = s.db.accounts.first(where: { $0.id == account && $0.code == "UAH" }),
              !finamiStatementConflict(batch, account: selectedAccount, accounts: s.db.accounts) else { return nil }
        // Recompute against the live ledger immediately before committing.
        let index = FinamiStatementMatchIndex(operations:s.historyForAccount(account),account:account)
        let rows = index.newRows(batch.rows)
        let moves=repairAccounts ? reassignments:[:]
        let moveIDs=Set(moves.values)
        let moved=s.db.operations.map { o -> Operation in var copy=o;if moveIDs.contains(o.id){copy.account=account};return copy }
        let enriched=finamiEnrichStatementMetadata(batch,operations:moved,account:account)
        var operations = enriched.operations
        let positions = Dictionary(operations.enumerated().map { ($0.element.id,$0.offset) },uniquingKeysWith:{first,_ in first})
        let otherKeys=otherAccountKeys
        let earlierIndex = FinamiEarlierImportIndex(operations: s.historyForAccount(account), account: account, batch: batch)
        let batchID = UUID().uuidString
        var added = 0, matched = 0, paired = 0
        var usedLegs = Set<String>()
        for row in rows {
            if otherKeys.contains(row.key) {continue}
            if let id = transferPairs[row.id] {
                // Step B: the recorded leg must still be exactly what the screen showed; otherwise the whole import stops.
                guard row.signed != 0, row.signed >= -FinamiLedgerBounds.amountLimit, row.signed <= FinamiLedgerBounds.amountLimit,
                      usedLegs.insert(id).inserted, let i = positions[id], operations[i].account != account,
                      !(s.db.paidRecords ?? []).contains(where: { $0.operationID == id }),
                      let merged = finamiStatementTransfer(base: importedOperation(row, batchID: batchID), row: row, account: account, otherAccount: operations[i].account, counterpart: operations[i]) else { return nil }
                operations[i] = merged
                paired += 1
            } else if let id = linked[row.id] {
                guard let i = positions[id], finamiAttachStatement(row,to:&operations[i],account:account) else { return nil }
                matched += 1
            } else if isSelected(row,matches:index.candidates(row) + earlierIndex.matches(row),otherKeys:otherKeys) {
                guard row.signed != 0, row.signed >= -FinamiLedgerBounds.amountLimit, row.signed <= FinamiLedgerBounds.amountLimit else { return nil }
                var o = importedOperation(row, batchID: batchID)
                if let other = pendingTransfers[row.id] {
                    guard s.db.accounts.contains(where: { $0.id == other && $0.code == "UAH" }),
                          let transfer = finamiStatementTransfer(base: o, row: row, account: account, otherAccount: other, counterpart: nil) else { return nil }
                    o = transfer
                }
                operations.append(o);added += 1
            }
        }
        let unresolved = max(0, rows.count - added - matched - paired - moves.count)
        return ImportProposal(operations: operations, added: added, matched: matched, paired: paired, updated: enriched.count, moved: moveIDs.count, unresolved: unresolved)
    }
    func save() {
        guard !saving else { return }
        let version = s.databaseVersion
        guard confirmedVersion == version else { s.error = "Дані змінилися після перегляду. Підтвердь імпорт повторно."; return }
        guard let proposal = prepareImport() else { s.error = "Операції або рахунок змінилися. Перевір звірку ще раз."; return }
        guard proposal.added + proposal.matched + proposal.paired + proposal.updated + proposal.moved > 0 else { s.error = "Немає нових або вибраних рядків."; return }
        let installmentRows = batch.rows.filter { installmentLinks[$0.id] != nil || newInstallments[$0.id] != nil }
        let links = installmentLinks, drafts = newInstallments
        let subscriptionRows = batch.rows.filter { subscriptionLinks[$0.id] != nil || newSubscriptions[$0.id] != nil }
        let subLinks = subscriptionLinks, subDrafts = newSubscriptions, answers = unlinkedAnswers
        let code = s.db.accounts.first(where: { $0.id == account })?.code ?? "UAH"
        let waiting = batch.rows.compactMap { row -> (key: String, name: String)? in
            guard subLinks[row.id] == nil, case .match(let r, let unlinked)? = subscriptionHints[row.id], !unlinked.isEmpty,
                  finamiSubscriptionLinkable(r, accountCode: code), !subLinks.values.contains(r.id) else { return nil }
            return (row.key, r.name)
        }
        saving = true
        Task { @MainActor in
            defer { saving = false }
            if await s.replaceOperationsForImport(proposal.operations, expectedVersion: version, recordUndo: proposal.moved > 0) {
                // I4: after the import is saved, the owner's choices become merchant rules (a separate, small write).
                let learned = batch.rows.compactMap { row -> (String, Kind, String)? in
                    guard let chosen = chosenCategories[row.id], proposal.operations.contains(where: { $0.bankKey == row.key && $0.category == chosen }) else { return nil }
                    return (row.note, kind(row), chosen)
                }
                if !learned.isEmpty {
                    s.change { d in
                        var rules = d.merchantRules ?? [:]
                        for (note, k, chosen) in learned { finamiRememberMerchant(note, kind: k, category: chosen, rules: &rules) }
                        d.merchantRules = rules
                    }
                }
                var summary = "Додано: \(proposal.added). Звірено без зміни балансу: \(proposal.matched). Перенесено: \(proposal.moved). Оновлено реквізитів: \(proposal.updated)."
                if proposal.paired > 0 { summary += " Об’єднано в перекази: \(proposal.paired)." }
                // A confirmation waits in the store's queue, and while it is saving a direct change is refused.
                // So every direct change (new contracts, history, new subscriptions) is written first, the queue only after.
                var queue: [FinamiStatementLink<FinamiPaymentRequest>] = []
                summary += linkInstallments(installmentRows, links: links, drafts: drafts, queue: &queue)
                summary += linkSubscriptions(subscriptionRows, links: subLinks, drafts: subDrafts, answers: answers, queue: &queue)
                for item in waiting where s.db.operations.contains(where: { $0.account == account && $0.bankKey == item.key && $0.importBatch != nil }) {
                    summary += " Оплата «\(item.name)» чекає на твоє рішення: витрату записано, підписку не змінено. Відкрий її деталі й прив’яжи списання."
                }
                // Each line is written after its own save, so a refused link is never shown as done.
                for note in await finamiStatementLinkNotes(queue, perform: { request, done in s.perform(.confirmPayment(request), completion: done) }) {
                    summary += " " + note
                }
                s.error = summary
                onSaved?(summary)
                dismiss()
            }
        }
    }
    /// Step B: after the import is saved, each chosen payment is linked by the same rules as a payment confirmed by hand.
    /// A payment that cannot be linked stays an ordinary credit repayment; the summary says so.
    private func linkInstallments(_ rows: [BankRow], links: [String: FinamiInstallmentChoice], drafts: [String: InstallmentDraft], queue: inout [FinamiStatementLink<FinamiPaymentRequest>]) -> String {
        var notes: [String] = []
        for row in rows {
            guard let op = s.db.operations.first(where: { $0.account == account && $0.bankKey == row.key && $0.kind == .creditRepayment }) else { continue }
            if let draft = drafts[row.id] {
                guard let contract = finamiInstallmentFromPayment(name: draft.name, amount: op.amount, date: op.date, total: draft.total, paidCount: draft.paidCount, row: row),
                      let record = finamiHistoricalPaymentRecord(obligation: contract, operation: op, accounts: s.db.accounts, records: s.db.paidRecords ?? []),
                      s.change({ d in d.obligations.append(contract); d.paidRecords = (d.paidRecords ?? []) + [record] }) else {
                    notes.append("Розстрочку «\(draft.name)» не створено. Створи її вручну в розділі розстрочок."); continue
                }
                notes.append("Створено розстрочку «\(contract.name)».")
            } else if let choice = links[row.id], let contract = s.db.obligations.first(where: { $0.id == choice.contract }) {
                let id = contract.id
                let tracked = (s.db.paidRecords ?? []).filter { $0.paymentID == id }.reduce(Int64(0)) { $0 + $1.amount }
                // Checked again with what the earlier rows have just written. The answer itself is never replaced by another one.
                let marks = finamiInstallmentMarks(contract, amount: op.amount, date: op.date, records: s.db.paidRecords ?? [])
                let possible = marks.map { FinamiInstallmentMode.marked($0.id) } + finamiInstallmentModes(contract, amount: op.amount, date: op.date, tracked: tracked)
                switch possible.first(where: { $0 == choice.mode }) {
                case .marked(let id)?:
                    var linked = s.db
                    guard let record = marks.first(where: { $0.id == id }), (try? finamiAttachMarkedPayment(FinamiSimilarRecord(record), to: op, in: &linked)) != nil,
                          s.change({ d in d.paidRecords = linked.paidRecords }) else { notes.append("Платіж не прив’язано до «\(contract.name)»."); continue }
                    notes.append("Списання додано до позначеної оплати «\(contract.name)», борг не змінився.")
                case .historical?:
                    guard let record = finamiHistoricalPaymentRecord(obligation: contract, operation: op, accounts: s.db.accounts, records: s.db.paidRecords ?? []),
                          s.change({ d in d.paidRecords = (d.paidRecords ?? []) + [record] }) else { notes.append("Платіж не прив’язано до «\(contract.name)»."); continue }
                    notes.append("Платіж прив’язано до «\(contract.name)» як уже врахований.")
                case .current?:
                    guard let payment = finamiUpcomingPayments(s.db).first(where: { $0.id == id && !$0.subscription }) else { notes.append("Платіж не прив’язано до «\(contract.name)»."); continue }
                    let request = FinamiPaymentRequest(payment: payment, mode: .existing, paidDate: op.date, accountID: account, existing: op, kind: .creditRepayment, amount: op.amount,
                                                       separate: [FinamiSimilarRecord(op)], marked: marks.isEmpty ? nil : .different(Set(marks.map { FinamiSimilarRecord($0) })))
                    queue.append(.init(request: request, success: "Платіж зараховано до «\(contract.name)».",
                                       failure: "Платіж не зараховано до «\(contract.name)». Операцію записано, прив’яжи її в розстрочці вручну."))
                case nil:
                    notes.append("Платіж не прив’язано до «\(contract.name)»: сума або дата не відповідають графіку.")
                }
            }
        }
        return notes.isEmpty ? "" : " " + notes.joined(separator: " ")
    }
    /// Step V: the same after-save order as for installments. A failed link leaves an ordinary expense.
    private func linkSubscriptions(_ rows: [BankRow], links: [String: String], drafts: [String: SubscriptionDraft], answers: [String: FinamiUnlinkedAnswer], queue: inout [FinamiStatementLink<FinamiPaymentRequest>]) -> String {
        var notes: [String] = []
        let code = s.db.accounts.first(where: { $0.id == account })?.code ?? "UAH"
        for row in rows {
            guard let op = s.db.operations.first(where: { $0.account == account && $0.bankKey == row.key && $0.kind == .expense }) else { continue }
            if let draft = drafts[row.id] {
                guard let charge = finamiSubscriptionCharge(row),
                      let record = finamiSubscriptionFromCharge(name: draft.name, amount: charge.amount, currency: charge.currency, period: draft.period, date: op.date) else {
                    notes.append("Підписку «\(draft.name)» не створено. Створи її вручну."); continue
                }
                // The charge is the first payment; it is linked to the operation only in the account currency.
                let paid = record.currency == code && (op.sourceMinor ?? op.amount) == record.amount && !(s.db.paidRecords ?? []).contains(where: { $0.operationID == op.id })
                    ? FinamiPaidRecord(paymentID: record.id, scheduledDate: op.date, paidDate: op.date, amount: record.amount, currency: code, accountID: account, operationID: op.id) : nil
                guard s.change({ d in d.subscriptions = (d.subscriptions ?? []) + [record]; if let paid { d.paidRecords = (d.paidRecords ?? []) + [paid] } }) else {
                    notes.append("Підписку «\(draft.name)» не створено. Створи її вручну."); continue
                }
                notes.append("Створено підписку «\(record.name)».")
            } else if let id = links[row.id], let r = s.db.subscriptions?.first(where: { $0.id == id }), finamiSubscriptionLinkable(r, accountCode: code) {
                guard let payment = finamiUpcomingPayments(s.db).first(where: { $0.id == id && $0.subscription }) else { notes.append("Оплату не прив’язано до «\(r.name)»."); continue }
                let request = FinamiPaymentRequest(payment: payment, mode: .existing, paidDate: op.date, accountID: account, existing: op, kind: .expense, unlinked: answers[row.id])
                var done = "Оплату зараховано до «\(r.name)»."
                if case .same? = answers[row.id] { done = "Списання прив’язано до записаної оплати «\(r.name)», наступна дата не змінилася." }
                queue.append(.init(request: request, success: done, failure: "Оплату не зараховано до «\(r.name)». Витрату записано, прив’яжи її в деталях підписки."))
            }
        }
        return notes.isEmpty ? "" : " " + notes.joined(separator: " ")
    }
}

/// Step V: the name and period of a new subscription; the amount comes from the statement.
private struct SubscriptionDraftForm: View {
    @Environment(\.dismiss) private var dismiss
    let amount: String
    let done: (BankReview.SubscriptionDraft) -> Void
    @State private var name: String
    @State private var period = SubscriptionPeriod.month
    init(name: String, amount: String, done: @escaping (BankReview.SubscriptionDraft) -> Void) {
        self.amount = amount; self.done = done
        _name = State(initialValue: name)
    }
    var body: some View {
        FinamiForm {
            TextField("Назва", text: $name).accessibilityIdentifier("qa.subscriptionDraft.name")
            LabeledContent("Сума", value: amount)
            Picker("Період", selection: $period) { ForEach(SubscriptionPeriod.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            Text("Цей платіж стане першою оплатою підписки. Наступну дату буде пораховано від нього.").font(.caption)
        }.finamiPage().navigationTitle("Нова підписка")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово") { done(.init(name: bankClean(name), period: period)); dismiss() }
                    .disabled(bankClean(name).isEmpty)
            }
        }
    }
}

/// Step B: the two facts the statement does not know.
private struct InstallmentDraftForm: View {
    @Environment(\.dismiss) private var dismiss
    let row: BankRow
    let amount: String
    let done: (BankReview.InstallmentDraft) -> Void
    @State private var name: String
    @State private var total = 12
    @State private var paidCount = 1
    init(row: BankRow, amount: String, done: @escaping (BankReview.InstallmentDraft) -> Void) {
        self.row = row; self.amount = amount; self.done = done
        let note = row.note.components(separatedBy: "·").first.map(bankClean) ?? ""
        _name = State(initialValue: note.isEmpty ? "Розстрочка" : String(note.prefix(60)))
    }
    var body: some View {
        FinamiForm {
            TextField("Назва", text: $name).accessibilityIdentifier("qa.installmentDraft.name")
            LabeledContent("Платіж щомісяця", value: amount)
            Stepper("Усього платежів: \(total)", value: $total, in: 1...600).onChange(of: total) { value in paidCount = min(paidCount, value) }
            Stepper("Сплачено разом із цим: \(paidCount)", value: $paidCount, in: 1...max(1, total))
            Text("Ці дані не видно у виписці. Розстрочку буде створено після збереження імпорту, а цей платіж стане її історією.").font(.caption)
        }.finamiPage().navigationTitle("Нова розстрочка")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово") { done(.init(name: bankClean(name), total: total, paidCount: paidCount)); dismiss() }
                    .disabled(bankClean(name).isEmpty)
            }
        }
    }
}
struct ReceiptScanView: View {
    @EnvironmentObject var s:Store
    @State private var item:PhotosPickerItem?;@State private var recognized="";@State private var amount="";@State private var merchant="";@State private var busy=false;@State private var edit:Operation?
    var body: some View {
        FinamiForm {
            PhotosPicker(selection:$item,matching:.images){Label("Обрати фото або скриншот",systemImage:"photo.on.rectangle")}
            if busy {ProgressView()};TextField("Магазин",text:$merchant);TextField("Сума, грн",text:$amount).keyboardType(.decimalPad)
            if !recognized.isEmpty {Section("Розпізнаний текст"){Text(recognized).font(.caption).textSelection(.enabled)}}
            Button("Перевірити та створити витрату"){guard let n=cents(amount),n>0 else{return};edit=Operation(kind:.expense,amount:n,category:s.smartCategory(merchant, kind: .expense),note:merchant,account:s.db.accounts.first(where:{$0.code == "UAH"})?.id ?? cash)}.disabled((cents(amount) ?? 0)<=0)
            Text("Розпізнавання Vision на пристрої. Перевір суму та дату перед збереженням. Якщо платіж уже є у виписці, не створюй другий.").font(.caption)
        }.finamiPage().navigationTitle("Сканер чеків").sheet(item:$edit){OpEditor(.new($0))}.onChange(of:item){new in guard let new else{return};busy=true;Task{defer{busy=false};do{guard let data=try await new.loadTransferable(type:Data.self),data.count<=25_000_000 else{throw BankFailure.format};let lines=try await Task.detached(priority:.userInitiated){() throws -> [String] in let req=VNRecognizeTextRequest();req.recognitionLevel = .accurate;let available=try req.supportedRecognitionLanguages();req.recognitionLanguages=["uk-UA","en-US","ru-RU"].filter{available.contains($0)};try VNImageRequestHandler(data:data,options:[:]).perform([req]);return (req.results ?? []).compactMap{$0.topCandidates(1).first?.string}}.value;recognized=lines.joined(separator:"\n");merchant=lines.first ?? "";amount="";for line in lines where ["сума","разом","total","всього","усього","до сплати"].contains(where:{line.lowercased().contains($0)}) {if let match=line.range(of:#"\d+[,.]\d{2}(?!\d)"#,options:.regularExpression){amount=String(line[match])}}}catch{s.error=error.localizedDescription}} }
    }
}

struct BankImportHistory: View {
    @EnvironmentObject var s:Store
    @State private var pending:String?;@State private var confirm=false;@State private var saving=false
    private func removeBatch(_ id:String) {
        guard !saving else {return}
        if s.startSaving({$0.operations.removeAll{$0.importBatch==id}},completion:{_ in saving=false}) {saving=true}
    }
    /// I5: only the list entry goes; the operations, their bank keys and the batch id stay, so nothing is imported twice.
    private func setClosed(_ id:String, _ closed:Bool) {
        guard !saving else {return}
        s.change { d in
            var list = d.closedImportBatches ?? []
            if closed { if !list.contains(id) { list.append(id) } } else { list.removeAll { $0 == id } }
            d.closedImportBatches = list.isEmpty ? nil : list
        }
    }
    struct BatchGroup:Identifiable {let id:String;let operations:[Operation]}
    private var allBatches:[BatchGroup] { Dictionary(grouping:s.db.operations.filter{$0.importBatch != nil},by:{$0.importBatch ?? ""}).map{BatchGroup(id:$0.key,operations:$0.value)}.sorted{($0.operations.map(\.date).max() ?? .distantPast)>($1.operations.map(\.date).max() ?? .distantPast)} }
    var body:some View {
        let closed = Set(s.db.closedImportBatches ?? [])
        let all = allBatches
        let batches = all.filter { !closed.contains($0.id) }
        let hidden = all.filter { closed.contains($0.id) }
        FinamiList {
            if batches.isEmpty {Text("Немає імпортованих пакетів")}
            ForEach(batches) { batch in
                let group=batch.operations
                if let first=group.first,let id=first.importBatch {
                    VStack(alignment:.leading,spacing:8){
                        Text(first.sourceBank ?? first.captureSource ?? "Виписка").font(.headline);Text("\(group.count) операцій · \(s.accountName(first.account))").font(.caption);if let d=group.map(\.date).max(){Text("Остання операція: \(d.formatted(FinamiDateText.day))").font(.caption)}
                        Button { setClosed(id, true) } label: { Label("Прибрати виписку, операції залишити", systemImage: "tray.and.arrow.up") }.frame(minHeight: 44).accessibilityIdentifier("qa.import.close." + id)
                        Button("Видалити виписку разом з операціями",role:.destructive){pending=id;confirm=true}.frame(minHeight: 44)
                    }
                }
            }
            if !hidden.isEmpty {
                Section {
                    DisclosureGroup("Прибрані виписки: \(hidden.count)") {
                        ForEach(hidden) { batch in
                            if let first = batch.operations.first {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(first.sourceBank ?? first.captureSource ?? "Виписка").font(.subheadline.weight(.medium))
                                        Text("\(batch.operations.count) операцій · \(s.accountName(first.account))").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 8)
                                    Button("Повернути") { setClosed(batch.id, false) }.buttonStyle(.borderless)
                                }.frame(minHeight: 44)
                            }
                        }
                    }
                } footer: { Text("Операції прибраних виписок залишаються в обліку. Повторний імпорт тієї самої виписки їх не продублює.") }
            }
        }.finamiSaving(saving).finamiPage().navigationTitle("Історія імпорту").confirmationDialog("Видалити всі операції пакета, включно з відредагованими?",isPresented:$confirm){Button("Видалити пакет",role:.destructive){if let id=pending { if s.db.operations.contains(where:{($0.mergedImportBatches ?? []).contains(id)}) {s.error="Пакет містить звірений переказ. Щоб не видалити обидві сторони, віднови попередню копію або перевір операцію окремо."} else {removeBatch(id)} };pending=nil};Button("Скасувати",role:.cancel){pending=nil}}
    }
}
