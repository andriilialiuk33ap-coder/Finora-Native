import SwiftUI
import PhotosUI
import Vision
import CryptoKit
import ImageIO
import CoreImage
import UIKit

enum FinamiScanMode: String, CaseIterable, Identifiable {
    case transactions = "Операції", installment = "Розстрочка", balance = "Рахунок"
    var id: String { rawValue }
}
struct FinamiScanView: View {
    @EnvironmentObject private var s: Store
    @State private var mode: FinamiScanMode
    @State private var selections: [PhotosPickerItem] = []
    @State private var photos: [ScanPhoto] = []
    @State private var busy = false
    @State private var singleReview = false
    @State private var errors: [String] = []
    @State private var manualText = ""
    @State private var chosenBank = ""
    init(initialMode: FinamiScanMode = .transactions) { _mode = State(initialValue: initialMode) }
    var body: some View {
        VStack(spacing: 0) {
            scanStatus
            scanList
        }
        .finamiPage().navigationTitle("Finami Scan")
        .navigationDestination(isPresented: $singleReview) {
            if let photo = photos.first { reviewDestination(photo) }
        }
        .onChange(of: selections) { items in
            loadSelections(items)
        }
    }
    private var scanList: some View {
        FinamiList {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "doc.viewfinder").font(.system(size: 36)).foregroundStyle(.purple)
                    Text("Finami Scan").font(.title.bold())
                    Text("Додай скриншот банку. Перевір розпізнані дані перед збереженням.").foregroundStyle(.secondary)
                }.padding(.vertical, 12)
                FinamiOperationSelection(title: "Тип імпорту", identifier: "qa.scan.mode", groups: [FinamiSelectionGroup(id: "modes", title: "", options: FinamiScanMode.allCases.map { FinamiSelectionOption(id: $0, title: $0.rawValue, icon: "doc.viewfinder") })], selection: $mode).disabled(busy)
                if mode == .installment {
                    FinamiStringSelection(title: "Банк для OCR", identifier: "qa.scan.bank", options: [FinamiSelectionOption(id: "", title: "Автоматично", icon: "sparkles")] + FinamiOCRProfiles.banks.map { FinamiSelectionOption(id: $0, title: $0, icon: "building.columns") }, selection: $chosenBank, searchable: true).disabled(busy)
                    NavigationLink("Вивчені підписи OCR") { FinamiOCRRulesView() }
                }
                PhotosPicker(selection: $selections, maxSelectionCount: 10, matching: .images) { Label("Обрати скриншоти", systemImage: "photo.on.rectangle.angled") }.disabled(busy)
                #if DEBUG && targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("--finami-qa") {
                    Button("QA: тестове фото розстрочки") { runQAImage() }.disabled(busy).accessibilityIdentifier("qa.scan.fixture.installment")
                    Button("QA: розстрочка у двох колонках") { runQAImage(stacked: true) }.disabled(busy).accessibilityIdentifier("qa.scan.fixture.installment.columns")
                    Button("QA: ПУМБ — нульовий внесок") { runQAImage(pumb: true) }.disabled(busy).accessibilityIdentifier("qa.scan.fixture.pumb.zero")
                }
                #endif
                DisclosureGroup("Резервний імпорт тексту") {
                    Text("Якщо фото не читається, скопіюй текст з фото через Live Text і встав сюди. Перевір дані перед збереженням.").font(.caption)
                    TextEditor(text: $manualText).frame(minHeight: 110).accessibilityLabel("Текст зі скриншота")
                    Button("Розпізнати вставлений текст") {
                        let text = manualText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty, text.count <= 40_000 else { return }
                        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                        let digest = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
                        if !photos.contains(where: { $0.id == digest }) { photos.append(ScanPhoto(id: digest, lines: lines, image: nil, bankHint: chosenBank.isEmpty ? nil : chosenBank)) }; manualText = ""
                    }.disabled(busy || manualText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manualText.count > 40_000)
                }
                if !photos.isEmpty { Button("Очистити список") { photos = []; errors = [] }.disabled(busy) }
            }
            if !photos.isEmpty {
                Section("Перевірити скриншоти") {
                    if mode == .installment && photos.count > 1 {
                        NavigationLink { ScanInstallmentReview(photo: mergedPhoto()) } label: {
                            Label("Об’єднати всі фото одного договору", systemImage: "rectangle.on.rectangle")
                        }.disabled(busy)
                        Text("Об’єднуй тільки фото одного договору. Суперечливі поля залишаться порожніми.").font(.caption)
                    }

                    ForEach(photos) { photo in
                        NavigationLink {
                            reviewDestination(photo)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Label(photo.bank ?? "Банк не визначено", systemImage: "doc.text.viewfinder")
                                Text("\(photo.lines.count) рядків · \(mode.rawValue)").font(.caption).foregroundStyle(.secondary)
                                if let warning = photo.warning { Text(warning).font(.caption).foregroundStyle(Color.finamiWarning) }
                                Label("Відкрити та перевірити", systemImage: "chevron.right").font(.caption)
                                if s.db.operations.contains(where: { $0.scanFingerprint?.hasPrefix(photo.id + ":") == true }) || s.db.obligations.contains(where: { $0.scanFingerprint == photo.id }) { Text("Раніше імпортовано повністю або частково").font(.caption).foregroundStyle(Color.finamiWarning) }
                            }
                        }.disabled(busy).accessibilityIdentifier("qa.scan.review." + photo.id)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { photos.removeAll { $0.id == photo.id } } label: { Label("Прибрати фото", systemImage: "trash") }
                        }
                    }
                }
            }
            if !errors.isEmpty { Section("Не вдалося розпізнати") { ForEach(Array(errors.enumerated()), id: \.offset) { entry in Text(entry.element).font(.caption) } } }
            Section("Як це працює") {
                Text("Vision читає текст локально. Не всі банки мають однаковий формат. Нерозпізнані дати, суми та категорії можна ввести вручну. Збереження виконується тільки після підтвердження.")
                Text("Не додавай знімки з PIN, CVV чи повними номерами карток. Збережені вкладення входять до JSON-копії та можуть залишитися у старих резервних копіях.")
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
    private func loadSelections(_ items: [PhotosPickerItem]) {
            guard !items.isEmpty, !busy else { return }
            busy = true; errors = []
            Task { @MainActor in
                defer { busy = false; selections = [] }
                for (index, item) in items.enumerated() {
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else { throw ScanFailure.image }
                        guard data.count <= 25_000_000 else { throw ScanFailure.image }
                        let known = Set(photos.map(\.id))
                        let isInstallment = mode == .installment
                        let hint: String? = isInstallment && !chosenBank.isEmpty ? chosenBank : nil
                        let photo = try await Task.detached(priority: .userInitiated) { () throws -> ScanPhoto? in
                            let digest = SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
                            guard !known.contains(digest) else { return nil }
                            return try recognizeScan(data, knownDigest:digest, installment: isInstallment, bankHint: hint)
                        }.value
                        if let photo, !photos.contains(where: { $0.id == photo.id }) { photos.append(photo) }
                    } catch { errors.append("Фото \(index + 1): \(error.localizedDescription)") }
                }
            }
    }
    // Keep the result of a single import visible even when the list's review
    // section has not been materialized by SwiftUI. Same destination for both
    // entry points; never bypass the actual OCR pipeline or confirmation form.
    @ViewBuilder private var scanStatus: some View {
        if busy {
            ProgressView("Розпізнавання на пристрої…")
                .accessibilityIdentifier("qa.scan.processing")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12).background(.regularMaterial)
        } else if photos.count == 1, let photo = photos.first {
            VStack(alignment: .leading, spacing: 6) {
                Button { singleReview = true } label: {
                    HStack {
                        Image(systemName: "doc.text.viewfinder")
                        Text("Відкрити та перевірити").fontWeight(.semibold)
                        Spacer()
                        Image(systemName: "chevron.right")
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("qa.scan.open.single")
                Text("\(photo.lines.count) рядків · \(mode.rawValue)")
                    .font(.caption).foregroundStyle(.secondary)
                if let warning = photo.warning {
                    Text(warning).font(.caption).foregroundStyle(Color.finamiWarning)
                }
                if !errors.isEmpty { Text("Не всі фото оброблено. Деталі — у списку нижче.").font(.caption).foregroundStyle(Color.finamiWarning) }
            }.padding(.horizontal, 16).padding(.vertical, 8).background(.regularMaterial)
        } else if !errors.isEmpty {
            Label("Не вдалося обробити фото. Перевір повідомлення у списку нижче.", systemImage: "exclamationmark.triangle")
                .font(.caption).foregroundStyle(Color.finamiWarning)
                .accessibilityIdentifier("qa.scan.failed")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12).background(.regularMaterial)
        } else if photos.count > 1 {
            Text("Оброблено фото: \(photos.count). Перевір їх у списку або об’єднай фото одного договору.")
                .font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                .padding(12).background(.regularMaterial)
        }
    }
    @ViewBuilder private func reviewDestination(_ photo: ScanPhoto) -> some View {
        if mode == .transactions { ScanTransactionsReview(photo: photo) }
        else if mode == .installment { ScanInstallmentReview(photo: photo) }
        else { ScanBalanceReview(photo: photo) }
    }
    private func mergedPhoto() -> ScanPhoto {
        let merged = finamiMergeInstallments(photos.map { photo in
            let rules = FinamiOCRProfiles.rules(photo.bank)
            return photo.mergedDraft ?? FinamiScanParser.installment(photo.lines.map { FinamiOCRProfiles.rewrite($0, rules: rules) }, regions: photo.ocrRegions)
        })
        let banks = Set(photos.compactMap(\.bank))
        let ids = photos.map(\.id).sorted()
        let id = SHA256.hash(data: Data(ids.joined(separator: "|").utf8)).map { String(format: "%02x", $0) }.joined()
        return ScanPhoto(id: id, lines: photos.flatMap(\.lines), image: nil, warning: merged.conflicts.isEmpty ? "Перевір, що всі фото належать одному договору." : "Суперечливі поля: " + merged.conflicts.joined(separator: ", "), mergedDraft: merged.draft, sourceIDs: ids, bankHint: banks.count == 1 ? banks.first : nil)
    }
    #if DEBUG && targetEnvironment(simulator)
    private func runQAImage(stacked: Bool = false, pumb: Bool = false) {
        mode = .installment; busy = true; photos = []; errors = []
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let size = CGSize(width: 1000, height: 1250)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(origin: .zero, size: size))
            if pumb {
                UIColor.black.setFill(); context.fill(CGRect(origin: .zero, size: size))
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 36), .foregroundColor: UIColor.white]
                let rows: [(String, CGFloat, CGFloat)] = [
                    ("Сплачуйте частинами", 230, 55), ("ПУМБ", 430, 160),
                    ("12 000,00 ₴", 330, 290), ("Оформлено 15.10.2026", 250, 355),
                    ("Внесено 2 з 3 щомісячних платежів", 45, 495),
                    ("Наступний платіж", 45, 650), ("Залишилося", 680, 650),
                    ("0,00 ₴", 45, 705), ("4 000,00 ₴", 680, 705),
                    ("до 15.12.2026", 45, 765), ("до 15.01.2027", 680, 765),
                    ("Внести платіж", 45, 950), ("Сплатити повністю", 600, 950)
                ]
                for (text, x, y) in rows { (text as NSString).draw(at: CGPoint(x:x, y:y), withAttributes:attrs) }
                return
            }
            if stacked {
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 38), .foregroundColor: UIColor.black]
                let rows: [(String, CGFloat, CGFloat)] = [
                    ("ПУМБ", 45, 35), ("Назва: Тестовий телефон", 45, 115),
                    ("Загальна сума", 45, 250), ("Залишилось", 550, 250),
                    ("30 000,00 ₴", 45, 310), ("15 000,00 ₴", 550, 310),
                    ("Щомісячний платіж", 45, 500), ("2 500,00 ₴", 45, 560),
                    ("Дата наступного платежу", 45, 750), ("07.12.2026", 45, 810),
                    ("Вносьте платіж до 18:00", 45, 990)
                ]
                for (text, x, y) in rows { (text as NSString).draw(at: CGPoint(x:x, y:y), withAttributes:attrs) }
                return
            }
            let text = ["Тестовий телефон", "Розстрочка на 30 000 ₴", "6 із 12", "Платежів сплачено", "Подивитися графік платежів", "7 грудня", "2 500 ₴", "Наступний платіж"]
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 48), .foregroundColor: UIColor.black]
            for (i, line) in text.enumerated() { (line as NSString).draw(at: CGPoint(x: 45, y: 35 + i*125), withAttributes: attrs) }
            ("15 000 ₴" as NSString).draw(at: CGPoint(x: 570, y: 285), withAttributes: attrs)
            ("Залишилось" as NSString).draw(at: CGPoint(x: 570, y: 410), withAttributes: attrs)
        }
        guard let data = image.pngData() else { busy = false; errors = ["QA: не вдалося створити фото"]; return }
        Task { @MainActor in
            defer { busy = false }
            do { photos = [try await Task.detached(priority: .userInitiated) { try recognizeScan(data, installment: true) }.value] }
            catch { errors = [error.localizedDescription] }
        }
    }
    #endif
}
private struct ScanSourceSection: View {
    let photo: ScanPhoto
    @State private var show = false
    var body: some View {
        Section("Джерело") {
            LabeledContent("Банк", value: photo.bank ?? "Не визначено")
            if let warning = photo.warning { Text(warning).font(.caption).foregroundStyle(Color.finamiWarning) }
            DisclosureGroup("Показати текст та скриншот", isExpanded: $show) {
                if let data = photo.image, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit() }
                Text(photo.lines.joined(separator: "\n")).font(.caption).textSelection(.enabled)
            }
        }
    }
}
private struct ScanTransactionEdit: Identifiable {
    var id: String
    var note: String
    var amount: String
    var currency: String
    var direction: String
    var date: Date
    var account = ""
    var category = "Без категорії"
    var rate = ""
    var chosen = false
    var dateChecked = false
    var duplicateOverride = false
    var createMonthlySubscription = false
    init(_ d: ScanLineDraft) {
        id = d.id; note = d.note; amount = d.money.map { amountText(abs($0.minor)) } ?? ""
        currency = d.money?.currency ?? ""
        direction = d.money?.signed == true ? (d.money!.minor < 0 ? Kind.expense.rawValue : Kind.unclassifiedCredit.rawValue) : ""
        date = d.date ?? Date()
        chosen = d.money != nil && d.date != nil && d.money?.signed == true
    }
    var kind: Kind? { Kind(rawValue: direction) }
    var minor: Int64? { bankMinor(amount).flatMap { $0 > 0 ? $0 : nil } }
    var uah: Int64? {
        guard let m = minor else { return nil }
        if currency == "UAH" { return m }
        if currency == "USD", let r = fxRate(rate) { return fxMinor(m, rate: r) }
        return nil
    }
}
private struct ScanTransactionsReview: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let photo: ScanPhoto
    private let unread: Int
    @State private var rows: [ScanTransactionEdit]
    @State private var attach = false
    @State private var message = ""
    @State private var commonAccount = ""
    @State private var initialized = false
    @State private var saving = false
    private let kinds: [Kind] = [.expense,.income,.receipt,.refund,.creditDraw,.creditRepayment,.creditRepaymentIncoming,.movementIn,.movementOut,.unclassifiedCredit,.unclassifiedDebit]
    init(photo: ScanPhoto) {
        self.photo = photo
        let scan = FinamiScanParser.transactionScan(photo.lines)
        let parsed = scan.rows
        unread = scan.unread
        _rows = State(initialValue: (parsed.isEmpty ? [ScanLineDraft(id: "manual-0", note: "", money: nil, date: nil)] : parsed).map(ScanTransactionEdit.init))
    }
    private func fingerprint(_ row: ScanTransactionEdit) -> String { photo.id + ":" + row.id }
    private func exact(_ row: ScanTransactionEdit) -> Bool { s.db.operations.contains { $0.scanFingerprint == fingerprint(row) } }
    private func similar(_ row: ScanTransactionEdit) -> Bool {
        guard let m = row.minor, let k = row.kind else { return false }
        let signed = k.incoming ? m : -m
        return s.db.operations.contains { o in
            let native = o.account == row.account ? o.signedNative : (o.kind == .transfer && o.destination == row.account ? o.destinationMinor ?? o.amount : 0)
            let account = o.account == row.account || (o.kind == .transfer && o.destination == row.account) ? row.account : o.account
            return FinamiScanParser.samePayment(account: row.account, signed: signed, date: row.date, otherAccount: account, otherSigned: native, otherDate: o.date)
        } || rows.contains { other in
            other.id != row.id && other.chosen && other.account == row.account && other.minor == m && other.kind?.incoming == k.incoming &&
                FinamiScanParser.samePayment(account: row.account, signed: signed, date: row.date, otherAccount: other.account, otherSigned: signed, otherDate: other.date)
        }
    }
    private func blockers(_ row: ScanTransactionEdit) -> [String] {
        var result: [String] = []
        if !row.dateChecked { result.append("підтвердити дату") }
        if row.createMonthlySubscription && row.date > Date() { result.append("перевірити дату оплати підписки") }
        if row.kind == nil { result.append("вибрати тип операції") }
        if row.minor == nil { result.append("ввести суму") }
        if row.currency.isEmpty { result.append("вибрати валюту") }
        if row.currency == "USD" && fxRate(row.rate) == nil { result.append("ввести курс USD") }
        if !s.db.accounts.contains(where: { $0.id == row.account && $0.code == row.currency }) { result.append("вибрати рахунок відповідної валюти") }
        if exact(row) { result.append("рядок уже імпортовано") }
        else if similar(row) && !row.duplicateOverride { result.append("перевірити можливий дубль") }
        if result.isEmpty && (row.uah ?? 0) <= 0 { result.append("перевірити суму та валюту") }
        return result
    }
    private func valid(_ row: ScanTransactionEdit) -> Bool { row.chosen && blockers(row).isEmpty }
    private func categories(_ row: ScanTransactionEdit) -> [String] {
        if row.kind == .receipt { return s.db.availableReceiptCategories }
        let incoming = row.kind == .income
        let list = incoming ? s.db.incomeCategories : s.db.expenseCategories
        let hidden = incoming ? s.db.hiddenIncomeCategories : s.db.hiddenExpenseCategories
        return Array(Set(list.filter { !(hidden ?? []).contains($0) } + ["Без категорії", row.category])).sorted()
    }
    var body: some View {
        FinamiForm {
            ScanSourceSection(photo: photo)
            if unread > 0 {
                Section {
                    Label("Не прочитано сум: \(unread)", systemImage: "exclamationmark.triangle").font(.subheadline.weight(.semibold)).accessibilityIdentifier("qa.scan.unread")
                    Text("Це може бути інша валюта або дві суми в одному рядку. Звір зі скриншотом і додай ці операції вручну.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Text("Вибери операції для імпорту та підтвердь їхні дату, суму, тип і рахунок. Перекази між власними рахунками краще записувати через звичайний редактор переказів.").font(.caption)
                FinamiOperationAccountPicker(title: "Рахунок для всіх сум цієї валюти", identifier: "qa.scan.common.account", accounts: s.db.accounts, selection: $commonAccount, allowEmpty: true, showsBalances: false, emptyTitle: "Не застосовувати")
                Button("Застосувати рахунок до чернеток") {
                    guard let account = s.db.accounts.first(where: { $0.id == commonAccount }) else { return }
                    for i in rows.indices where rows[i].currency == account.code || rows[i].currency.isEmpty {
                        rows[i].currency = account.code; rows[i].account = account.id; rows[i].duplicateOverride = false
                    }
                }.disabled(commonAccount.isEmpty)
            }
            ForEach($rows) { $row in
                Section {
                    Toggle("Імпортувати цю операцію", isOn: $row.chosen)
                    TextField("Магазин / примітка", text: $row.note)
                    FinamiField("Сума", text: $row.amount, keyboard: .decimalPad)
                    FinamiStringSelection(title: "Валюта", identifier: "qa.scan.row.currency." + row.id, options: [FinamiSelectionOption(id: "", title: "Вибрати"), FinamiSelectionOption(id: "UAH", title: "Гривня · UAH"), FinamiSelectionOption(id: "USD", title: "Долар · USD")], selection: $row.currency)
                    if row.currency == "USD" { FinamiField("Курс гривні за USD", text: $row.rate, keyboard: .decimalPad) }
                    FinamiStringSelection(title: "Тип", identifier: "qa.scan.row.type." + row.id, options: [FinamiSelectionOption(id: "", title: "Вибрати")] + kinds.map { FinamiSelectionOption(id: $0.rawValue, title: $0.title) }, selection: $row.direction)
                    FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.scan.row.account." + row.id, accounts: s.db.accounts.filter { $0.code == row.currency }, selection: $row.account, allowEmpty: true, showsBalances: false, emptyTitle: "Вибрати")
                    if row.kind?.isReportCategory == true {
                        FinamiStringSelection(title: "Категорія", identifier: "qa.scan.row.category." + row.id, options: categories(row).map { FinamiSelectionOption(id: $0, title: $0) }, selection: $row.category, searchable: true)
                        Button("Запропонувати категорію") { if let k = row.kind, let found = finamiSuggestedCategory(s.smartCategory(row.note, kind: k), current: row.category) { row.category = found } }
                    }
                    if row.kind == .expense, let service = FinamiScanParser.monthlySubscription(row.note) {
                        Label("Ймовірна підписка · " + service, systemImage: "repeat")
                        if (s.db.subscriptions ?? []).contains(where: { FinamiScanParser.monthlySubscription($0.name) == service }) {
                            Text("Підписка вже існує. Імпортується лише операція; оплату можна прив’язати у календарі платежів.").font(.caption)
                        } else {
                            Toggle("Створити щомісячну підписку", isOn: $row.createMonthlySubscription)
                        }
                        Text("Підтверди період. Поточна оплата буде записана один раз; наступна дата — через місяць. Наявна підписка не дублюється.").font(.caption).foregroundStyle(.secondary)
                    }
                    DatePicker("Дата і час", selection: $row.date)
                    Toggle("Дата перевірена", isOn: $row.dateChecked)
                    if row.chosen { let pending = blockers(row); if pending.isEmpty { Label("Готово до імпорту", systemImage: "checkmark.circle").foregroundStyle(Color.finamiPositive) } else { Text("Потрібно: " + pending.joined(separator: "; ")).font(.caption).foregroundStyle(Color.finamiWarning) } }
                    if exact(row) { Label("Цей рядок уже імпортовано", systemImage: "checkmark.shield").foregroundStyle(Color.finamiWarning) }
                    else if similar(row) {
                        Label("Можливий дубль: така сума й напрям на рахунку в той самий день.", systemImage: "exclamationmark.triangle").foregroundStyle(Color.finamiWarning)
                        Toggle("Це окрема операція, не дубль", isOn: $row.duplicateOverride)
                    }
                } header: { Text("Операція \((rows.firstIndex { $0.id == row.id } ?? 0) + 1)") }
                .onChange(of: row.currency) { _ in if !s.db.accounts.contains(where: { $0.id == row.account && $0.code == row.currency }) { row.account = "" }; row.duplicateOverride = false }
                .onChange(of: row.account) { _ in row.duplicateOverride = false }
                .onChange(of: row.amount) { _ in row.duplicateOverride = false }
                .onChange(of: row.note) { _ in row.createMonthlySubscription = false }
                .onChange(of: row.direction) { _ in row.createMonthlySubscription = false; row.duplicateOverride = false; if let kind = row.kind, kind.isReportCategory { row.category = s.smartCategory(row.note, kind: kind) } else { row.category = "Без категорії" } }
                .onChange(of: row.date) { _ in row.dateChecked = false; row.duplicateOverride = false }
            }
            Button { rows.append(ScanTransactionEdit(.init(id: UUID().uuidString, note: "", money: nil, date: nil))) } label: { Label("Додати нерозпізнаний рядок", systemImage: "plus.circle") }.disabled(rows.count >= 100)
            Section("Підтвердження") {
                if photo.image != nil { Toggle("Прикріпити скриншот до записів", isOn: $attach) }
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                let chosen = rows.filter(\.chosen)
                if chosen.isEmpty { Text("Увімкни «Імпортувати цю операцію» для потрібних записів.").font(.caption).foregroundStyle(.secondary) }
                else { Text("Готово: \(chosen.filter(valid).count) із \(chosen.count). Виправ позначені поля.").font(.caption).foregroundStyle(.secondary) }
                Button("Імпортувати обрані (\(chosen.count))", action: save).disabled(saving || chosen.isEmpty || chosen.contains { !valid($0) })
                Text("Однакові рядки того самого скриншота повторно не зберігаються. Інший знімок або виписка можуть вимагати ручної звірки.").font(.caption)
            }
        }.finamiSaving(saving).finamiPage().navigationTitle("Перевірка операцій").onAppear {
            guard !initialized else { return }; initialized = true
            let accounts = s.db.accounts.map { a in
                (id: a.id, name: a.name, bankName: a.bankName ?? "", currency: a.code, masks: finamiAccountMasks(a))
            }
            for i in rows.indices {
                if rows[i].rate.isEmpty { rows[i].rate = s.db.currencyPreferences?.usdRate ?? "" }
                if let kind = rows[i].kind, kind.isReportCategory { rows[i].category = s.smartCategory(rows[i].note, kind: kind) }
                if let account = FinamiScanParser.matchingAccount(bank: photo.bank, lines: photo.lines, currency: rows[i].currency, accounts: accounts) {
                    rows[i].account = account
                }
            }
        }
    }
    private func save() {
        let chosen = rows.filter(\.chosen)
        guard !saving, !chosen.isEmpty, chosen.allSatisfy(valid) else { return }
        let batch = UUID().uuidString
        let operations = chosen.compactMap { row -> Operation? in
            guard let k = row.kind, let n = row.uah, let native = row.minor else { return nil }
            var op = Operation(kind: k, amount: n, date: row.date, category: k.isReportCategory ? row.category : "Без категорії", note: bankRedact(row.note), account: row.account)
            op.sourceMinor = native; op.entryCurrency = row.currency; op.originalCurrency = row.currency; op.originalAmount = native
            op.exchangeRate = row.currency == "USD" ? row.rate : nil; op.captureSource = "Finami Scan"; op.sourceBank = photo.bank; op.importBatch = batch; op.scanFingerprint = fingerprint(row)
            if attach && photo.image != nil { op.scanImageID = photo.id }
            return op
        }
        guard operations.count == chosen.count else { return }
        let attachmentHash: String?
        do { attachmentHash = try (attach ? photo.image.map { try s.stageScanImage($0) } : nil) }
        catch { message = error.localizedDescription; return }
        let failed = "Запис не збережено. Перевір повідомлення про помилку."
        if s.startSaving(forceSnapshot: true, { d in
            d.operations.append(contentsOf: operations)
            for (row, op) in zip(chosen, operations) where row.createMonthlySubscription && row.kind == .expense {
                guard let name = FinamiScanParser.monthlySubscription(row.note), let amount = row.minor,
                      let next = FinamiScanParser.nextMonthlySubscriptionDate(row.date), row.date <= Date(),
                      !(d.subscriptions ?? []).contains(where: { FinamiScanParser.monthlySubscription($0.name) == name }) else { continue }
                var subscription = SubscriptionRecord()
                subscription.name = name; subscription.amount = amount; subscription.currency = row.currency
                subscription.period = .month; subscription.next = next
                subscription.billingDay = FinamiRecurrence.dayToKeep(nil, for: row.date)
                subscription.payments = [.init(date: row.date, amount: amount, currency: row.currency, through: next)]
                d.subscriptions = (d.subscriptions ?? []) + [subscription]
                let record = FinamiPaidRecord(paymentID: subscription.id, scheduledDate: row.date, paidDate: row.date, amount: amount, currency: row.currency, accountID: row.account, operationID: op.id)
                d.paidRecords = (d.paidRecords ?? []) + [record]
            }
            if let attachmentHash {
                var hashes = d.scanFileHashes ?? [:]; hashes[photo.id] = attachmentHash; d.scanFileHashes = hashes
                d.scanImages?.removeValue(forKey: photo.id)
            }
        }, completion: { saved in
            saving = false
            if saved { dismiss() } else { message = failed }
        }) { saving = true } else { message = failed }
    }
}
private struct ScanInstallmentReview: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let photo: ScanPhoto
    @State private var name: String
    @State private var total: String
    @State private var remaining: String
    @State private var monthly: String
    @State private var due: Date
    @State private var targetID = ""
    @State private var checked = false
    @State private var dateChecked = false
    @State private var attach = false
    @State private var remind = false
    @State private var lead = 1
    @State private var duplicateOverride = false
    @State private var busy = false
    private let foreign: Bool
    private let recognizedDue: Bool
    private let scanDraft: ScanInstallmentDraft
    @State private var keepBankFacts = true
    @State private var keepSchedule = false
    @State private var useSchedule = false
    @State private var replaceSchedule = false
    private var parsedTotal: Int64? { bankMinor(total) }
    private var parsedRemaining: Int64? { bankMinor(remaining) }
    private var parsedMonthly: Int64? { bankMinor(monthly) }
    private var proposedSchedule: [FinamiScheduleRow]? {
        guard let r = parsedRemaining else { return nil }
        return Obligation.outstandingSchedule(from: scheduleRows, remaining: r, firstDue: due)
    }
    private var hasActiveSchedule: Bool { existing.first(where: { $0.id == targetID })?.confirmedSchedule != nil }

    private var scheduleRows: [FinamiScheduleRow] { finamiScheduleRows(photo.lines) }
    @State private var sourceAssignment = "total"
    @State private var learnLabels = false
    @State private var training: [FinamiOCRField: String] = [:]
    @State private var geometryTraining: [FinamiOCRField: ScanTextRegion] = [:]
    private let positionSuggestions: [FinamiOCRField: Int64]
    init(photo: ScanPhoto) {
        self.photo = photo; let rules = FinamiOCRProfiles.rules(photo.bank); let d = photo.mergedDraft ?? FinamiScanParser.installment(photo.lines.map { FinamiOCRProfiles.rewrite($0, rules: rules) }, regions: photo.ocrRegions)
        scanDraft = d
        positionSuggestions = FinamiOCRLayoutMemory.suggestions(bank: photo.bank, regions: photo.ocrRegions)
        _name = State(initialValue: d.name); _total = State(initialValue: d.total.map(amountText) ?? "")
        _remaining = State(initialValue: d.remaining.map(amountText) ?? ""); _monthly = State(initialValue: d.monthly.map(amountText) ?? "")
        _due = State(initialValue: d.due ?? Date()); foreign = d.foreignCurrency; recognizedDue = d.due != nil
    }
    private var existing: [Obligation] { s.db.obligations.filter { $0.kind == .installment || $0.kind == .owe } }
    private var exact: Bool { (existing + (s.db.removedInstallments ?? [])).contains { o in
        let incoming = Set((photo.sourceIDs ?? []) + [photo.id]); let prior = Set((o.scanSourceIDs ?? []) + [o.scanFingerprint].compactMap { $0 })
        return o.id != targetID && !incoming.isDisjoint(with: prior)
    } }
    private var similar: Bool {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let targetVal = parsedTotal
        let monthlyVal = parsedMonthly
        return existing.contains { o in
            o.id != targetID && (o.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedName || (o.target == targetVal && o.monthly == monthlyVal))
        }
    }
    private var reminderDate: Date? { Calendar.current.date(byAdding: .day, value: -lead, to: due).flatMap { Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: $0) } }
    private var blockers: [String] {
        let totalVal = parsedTotal
        let remainingVal = parsedRemaining
        let monthlyVal = parsedMonthly
        var reasons = FinamiScanParser.installmentBlockers(name: name, total: totalVal, remaining: remainingVal, monthly: monthlyVal,
            dateChecked: dateChecked, checked: checked, foreign: foreign,
            targetExists: targetID.isEmpty || existing.contains(where: { $0.id == targetID }),
            exact: exact, similar: similar, duplicateOverride: duplicateOverride,
            reminderValid: !remind || ((reminderDate ?? .distantPast) > Date() && (remainingVal ?? 0) > 0))
        if useSchedule && proposedSchedule == nil { reasons.append("Дати або сума графіка не відповідають залишку. Перевір першу дату та всі внески.") }
        if useSchedule && existing.first(where: { $0.id == targetID })?.kind == .owe { reasons.append("Підтверджений графік доступний лише для розстрочок.") }
        if hasActiveSchedule && !useSchedule && !replaceSchedule { reasons.append("Для оновлення підтвердженого графіка обери новий графік або явно вимкни попередній.") }
        return reasons
    }
    private var valid: Bool { blockers.isEmpty }
    /// Empty fields are filled from the chosen contract, so with hidden amounts they are covered.
    private var savedHidden: Bool { !targetID.isEmpty && s.paymentMasked(targetID) }
    var body: some View {
        FinamiForm {
            ScanSourceSection(photo: photo)
            Section("Новий запис або оновлення") {
                Picker("Запис", selection: $targetID) { Text("Створити розстрочку").tag(""); ForEach(existing) { Text($0.name).tag($0.id) } }
                Text("Оновлення змінює дані договору, але не створює операцію списання. Історія рахунків не змінюється.").font(.caption)
                if exact { Label("Скриншот вже пов’язаний з іншим договором. Вибери його для оновлення або спочатку віднови з архіву.", systemImage: "exclamationmark.triangle").foregroundStyle(Color.finamiWarning) }
                else if similar { Toggle("Це інший договір, не дубль", isOn: $duplicateOverride) }
            }
            pumbDetails
            bankFactsDetails
            Section("Дані договору · UAH") {
                let filled = [total, remaining, monthly].filter { !$0.isEmpty }.count
                Label("Заповнено сум: \(filled) із 3", systemImage: filled == 3 ? "checkmark.circle" : "exclamationmark.circle").font(.caption).foregroundStyle(filled == 3 ? Color.finamiPositive : Color.finamiWarning)
                FinamiField("Назва", text: $name)
                FinamiField("Загальний кредит", text: $total, keyboard: .decimalPad, hidden: savedHidden)
                FinamiField("Поточний залишок", text: $remaining, keyboard: .decimalPad, hidden: savedHidden)
                FinamiField("Щомісячний платіж", text: $monthly, keyboard: .decimalPad, hidden: savedHidden)
                if let t = bankMinor(total), let r = bankMinor(remaining), t >= r, r >= 0 { LabeledContent("Вже погашено", value: savedHidden ? "••••" : s.visibleMoney(t-r)) }
                DatePicker(scanDraft.pumbParts ? "Наступний ненульовий платіж" : "Наступний платіж", selection: $due)
                if foreign { Text("Виявлено іноземну валюту. Модель розстрочок поки підтримує лише гривню; імпорт цього договору заблоковано.").foregroundStyle(Color.finamiWarning) }
                if photo.bank != nil && photo.sourceIDs == nil {
                    Toggle("Запам’ятати виправлені підписи та позиції", isOn: $learnLabels)
                    Text("Підписи й позиції запам’ятовуються лише після підтвердження. Позиції працюють на екрані з тією самою структурою. Суми не зберігаються у правилах.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Розпізнано зі скриншота") {
                Text("Заповнено \([name, total, remaining, monthly].filter { !$0.isEmpty }.count) із 4 текстових полів. \(recognizedDue ? "Дату знайдено." : "Дату потрібно вибрати вручну.")").font(.caption)
                if photo.lines.isEmpty { Text("Vision не повернув текст. Спробуй інший скриншот або введи дані вручну.").foregroundStyle(Color.finamiWarning) }
                else {
                    Picker("Куди підставити значення", selection: $sourceAssignment) {
                        Text("Загальний кредит").tag("total"); Text("Поточний залишок").tag("remaining"); Text("Щомісячний платіж").tag("monthly"); Text("Наступна дата").tag("due"); Text("Назва").tag("name")
                    }
                    ForEach(Array((sourceAssignment == "name" ? photo.lines : FinamiScanParser.installmentCandidates(photo.lines)).enumerated()), id: \.offset) { entry in
                        let line = entry.element
                        if sourceAssignment == "name" || (sourceAssignment == "due" ? FinamiScanParser.nextPaymentDate(line) != nil : FinamiScanParser.installmentCandidateAmount(line) != nil) {
                            Button { assign(line) } label: { Label(line, systemImage: "arrow.down.circle").font(.subheadline) }
                        }
                    }
                    Text("Обери поле, потім натисни потрібну суму. Якщо скриншот не містить підпису або решти даних, додай фото з деталями договору. Суми без чіткого підпису не підставляються навмання.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if !positionSuggestions.isEmpty {
                Section("Вивчені позиції · перевір перед використанням") {
                    ForEach(FinamiOCRField.allCases, id: \.rawValue) { field in
                        if let value = positionSuggestions[field] {
                            Button { setAmount(value, field: field) } label: { LabeledContent(field.canonical, value: amountText(value)) }
                        }
                    }
                    Text("Підказки з попереднього підтвердженого макета. Не замінюють перевірку даних.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let field = FinamiOCRField(rawValue: sourceAssignment), !photo.ocrRegions.isEmpty, photo.sourceIDs == nil {
                let candidates = photo.ocrRegions.filter { FinamiOCRLayoutMemory.amount($0) != nil }
                if !candidates.isEmpty {
                    Section("Суми на зображенні · " + field.canonical) {
                        ForEach(Array(candidates.enumerated()), id: \.offset) { entry in
                            let region = entry.element
                            if let value = FinamiOCRLayoutMemory.amount(region) {
                                Button { setAmount(value, field: field); geometryTraining[field] = region; training.removeValue(forKey: field) } label: {
                                    LabeledContent(amountText(value), value: "x \(Int(region.bounds.midX * 100))% · y \(Int((1 - region.bounds.midY) * 100))%")
                                }
                            }
                        }
                        Text("Обери відповідну суму за позицією на скриншоті. За ввімкненого навчання запам’ятаємо місце лише для такого макета.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if !scheduleRows.isEmpty {
                Section("Графік зі скриншота") {
                    ForEach(scheduleRows) { row in LabeledContent(row.date.formatted(FinamiDateText.day), value: s.visibleMoney(row.amount)) }
                    Toggle("Зберегти як довідковий графік", isOn: $keepSchedule)
                    Toggle("Використовувати підтверджений графік", isOn: $useSchedule)
                    if useSchedule { Text(proposedSchedule == nil ? "Не збігається з датою чи залишком боргу." : "Сума внесків від вибраної дати збігається із залишком. Перевір, що це перший несплачений внесок і всі наступні. Нульові внески не створять списання.").font(.caption) }
                    Text("Перевір всі дати та суми. Це знайдені рядки, не підтвердження оплати і не автоматичне списання.").font(.caption)
                }
            }
            Section("Додатково") {
                if photo.image != nil { Toggle("Зберегти скриншот у договорі", isOn: $attach) }
                Toggle("Створити нагадування", isOn: $remind)
                if remind { Picker("Нагадати за", selection: $lead) { Text("У день платежу").tag(0); Text("1 день").tag(1); Text("3 дні").tag(3); Text("7 днів").tag(7) }; Text("Час: 09:00").font(.caption); if (reminderDate ?? .distantPast) <= Date() { Text("Час нагадування минув. Обери інший термін або вимкни нагадування.").foregroundStyle(Color.finamiWarning) } }
                if !targetID.isEmpty { Text("Якщо дата змінилася, одноразові пов’язані нагадування будуть перенесені або вимкнені, якщо вже минули. Повторювані перевір у меню нагадувань.").font(.caption) }
            }
            Section("Підтвердження та збереження") {
                if hasActiveSchedule && !useSchedule { Toggle("Вимкнути попередній підтверджений графік", isOn: $replaceSchedule) }
                Toggle("Дату перевірено", isOn: $dateChecked).accessibilityIdentifier("qa.scan.confirm.date")
                Toggle("Я перевірив усі дані", isOn: $checked).accessibilityIdentifier("qa.scan.confirm.all")
                if blockers.isEmpty {
                    Label("Готово до збереження", systemImage: "checkmark.circle").foregroundStyle(Color.finamiPositive)
                } else {
                    Text(blockers.joined(separator: "\n")).font(.caption).foregroundStyle(Color.finamiWarning)
                        .accessibilityIdentifier("qa.scan.blockers")
                }
                Button(targetID.isEmpty ? "Додати розстрочку" : "Оновити договір") { save() }
                    .disabled(!valid || busy).accessibilityIdentifier("qa.scan.save.installment")
            }
        }.accessibilityIdentifier("qa.scan.installment.scroll").finamiSaving(busy).finamiPage().navigationTitle("Перевірка розстрочки").onChange(of: targetID) { id in
            duplicateOverride = false; checked = false; dateChecked = false; useSchedule = false; replaceSchedule = false
            if let old = existing.first(where: { $0.id == id }) {
                if name.isEmpty { name = old.name }; if total.isEmpty { total = amountText(old.target) }; if remaining.isEmpty { remaining = amountText(old.remaining) }; if monthly.isEmpty { monthly = amountText(old.monthly) }
            }
        }.onChange(of: keepBankFacts) { _ in checked = false }.onChange(of: useSchedule) { _ in checked = false }.onChange(of: replaceSchedule) { _ in checked = false }.onChange(of: due) { _ in dateChecked = false }.onChange(of: name) { _ in checked = false; duplicateOverride = false }.onChange(of: total) { _ in checked = false; duplicateOverride = false }.onChange(of: remaining) { _ in checked = false }.onChange(of: monthly) { _ in checked = false; duplicateOverride = false }
    }
    @ViewBuilder private var pumbDetails: some View {
            if scanDraft.pumbParts {
                Section("ПУМБ · Сплачуйте частинами") {
                    if let paid = scanDraft.paidCount, let count = scanDraft.paymentCount { LabeledContent("Внесено платежів", value: "\(paid) з \(count)") }
                    if let opened = scanDraft.opened { LabeledContent("Оформлено", value: opened.formatted(FinamiDateText.day)) }
                    if let next = scanDraft.nextAmount { LabeledContent("Найближчий внесок банку", value: s.visibleMoney(next)) }
                    if let next = scanDraft.bankNextDue { LabeledContent("Дата найближчого внеску банку", value: next.formatted(FinamiDateText.day)) }
                    if let end = scanDraft.finalDue { LabeledContent("Кінцевий термін", value: end.formatted(FinamiDateText.day)) }
                    if scanDraft.monthlyEstimated { Text("Щомісячний внесок розраховано з суми та кількості платежів; перевір за договором.").font(.caption).foregroundStyle(Color.finamiWarning) }
                    if scanDraft.nextAmount == 0 && (scanDraft.remaining ?? 0) > 0 { Text("Найближчий внесок банку нульовий. Вкажи дату першого ненульового платежу, а не дату нульового внеску.").font(.caption).foregroundStyle(Color.finamiWarning) }
                }
            }
    }
    private var hasBankFacts: Bool {
        scanDraft.firstContribution != nil || scanDraft.totalBankFee != nil || scanDraft.monthlyBankFee != nil ||
        scanDraft.paymentCount != nil || scanDraft.paidCount != nil || scanDraft.nextAmount != nil ||
        scanDraft.bankNextDue != nil || scanDraft.opened != nil || scanDraft.finalDue != nil
    }
    @ViewBuilder private var bankFactsDetails: some View {
        if hasBankFacts {
            Section("Дані банку на момент імпорту") {
                if let value = scanDraft.firstContribution { LabeledContent("Перший внесок", value: s.visibleMoney(value)) }
                if let value = scanDraft.totalBankFee { LabeledContent("Загальна комісія", value: s.visibleMoney(value)) }
                if let value = scanDraft.monthlyBankFee { LabeledContent("Щомісячна комісія", value: s.visibleMoney(value)) }
                if !scanDraft.pumbParts {
                    if let count = scanDraft.paymentCount { LabeledContent("Кількість платежів", value: String(count)) }
                    if let paid = scanDraft.paidCount { LabeledContent("Сплачено платежів", value: String(paid)) }
                    if let value = scanDraft.nextAmount { LabeledContent("Найближчий внесок", value: s.visibleMoney(value)) }
                    if let date = scanDraft.opened { LabeledContent("Оформлено", value: date.formatted(FinamiDateText.day)) }
                    if let date = scanDraft.finalDue { LabeledContent("Кінцева дата", value: date.formatted(FinamiDateText.day)) }
                }
                Toggle("Зберегти ці довідкові дані", isOn: $keepBankFacts)
                Text("Перевір значення. Комісія та перший внесок не додаються до боргу або списань автоматично. Якщо дані помилкові, вимкни їх збереження.").font(.caption)
            }
        }
    }
    private func assign(_ line: String) {
        checked = false; duplicateOverride = false
        if sourceAssignment == "name" { name = bankRedact(line); return }
        if sourceAssignment == "due" { if let d = FinamiScanParser.nextPaymentDate(line) { due = d; dateChecked = false }; return }
        guard let amount = FinamiScanParser.installmentCandidateAmount(line) else { return }
        if let field = FinamiOCRField(rawValue: sourceAssignment) { training[field] = line; geometryTraining.removeValue(forKey: field) }
        switch sourceAssignment { case "total": total = amountText(amount); case "remaining": remaining = amountText(amount); case "monthly": monthly = amountText(amount); default: break }
    }
    private func setAmount(_ value: Int64, field: FinamiOCRField) {
        checked = false; duplicateOverride = false
        training.removeValue(forKey: field); geometryTraining.removeValue(forKey: field)
        switch field { case .total: total = amountText(value); case .remaining: remaining = amountText(value); case .monthly: monthly = amountText(value) }
    }
    private func save() {
        guard !busy, valid, let t = bankMinor(total), let r = bankMinor(remaining), let m = bankMinor(monthly) else { return }
        busy = true
        let previous = existing.first { $0.id == targetID }
        var o = previous ?? Obligation(kind: .installment)
        o.name = name.trimmingCharacters(in: .whitespacesAndNewlines); o.target = t; o.paid = t-r; o.monthly = m; o.due = due; o.scanFingerprint = photo.id
        if let previous, previous.paid != o.paid || previous.monthly != o.monthly || previous.due != o.due { o.currentDuePaid = nil }
        if let previous, previous.due != o.due { o.dueDay = nil }
        if scanDraft.pumbParts, let next = scanDraft.nextAmount, next > 0, due == scanDraft.bankNextDue, next < min(m, r), m - next <= o.paid { o.currentDuePaid = m - next }
        else if scanDraft.pumbParts { o.currentDuePaid = nil }
        if hasBankFacts && keepBankFacts {
            o.bankContractSnapshot = .init(capturedAt: Date(), firstContribution: scanDraft.firstContribution,
                totalBankFee: scanDraft.totalBankFee, monthlyBankFee: scanDraft.monthlyBankFee,
                paymentCount: scanDraft.paymentCount, paidCount: scanDraft.paidCount, nextAmount: scanDraft.nextAmount,
                bankNextDue: scanDraft.bankNextDue, opened: scanDraft.opened, finalDue: scanDraft.finalDue)
        }
        o.scanSourceIDs = Array(Set((previous?.scanSourceIDs ?? []) + [previous?.scanFingerprint].compactMap { $0 } + (photo.sourceIDs ?? []) + [photo.id])).sorted()
        if keepSchedule || useSchedule { o.importedSchedule = scheduleRows }
        if useSchedule {
            guard let rows = proposedSchedule else { busy = false; return }
            o.confirmedSchedule = rows; o.currentDuePaid = nil
        } else {
            o.confirmedSchedule = nil
        }
        if attach && photo.image != nil { o.scanImageID = photo.id }
        let oldReminders = (s.db.reminders ?? []).filter { $0.linkedID == o.id }
        var changed: [PersonalReminder] = []
        if let previous = previous, previous.due != due || r == 0 {
            changed = oldReminders.filter { $0.recurrence == .once || r == 0 }.map { old in
                var item = old; item.date = due.addingTimeInterval(old.date.timeIntervalSince(previous.due)); if r == 0 || item.date <= Date() { item.enabled = false }; return item
            }
        }
        if remind && r > 0, let day = Calendar.current.date(byAdding: .day, value: -lead, to: due), let when = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day), when > Date(), !oldReminders.contains(where: { $0.date == when }), !changed.contains(where: { $0.date == when }) {
            changed.append(PersonalReminder(title: o.name, date: when, linkedID: o.id))
        }
        let attachmentHash: String?
        do { attachmentHash = try (attach ? photo.image.map { try s.stageScanImage($0) } : nil) }
        catch { busy = false; s.error = error.localizedDescription; return }
        let started = s.startSaving(forceSnapshot: true, { d in
            if let i = d.obligations.firstIndex(where: { $0.id == o.id }) { d.obligations[i] = o } else { d.obligations.append(o) }
            if let attachmentHash {
                var hashes = d.scanFileHashes ?? [:]; hashes[photo.id] = attachmentHash; d.scanFileHashes = hashes
                d.scanImages?.removeValue(forKey: photo.id)
            }
            var reminders = d.reminders ?? []; let ids = Set(changed.map(\.id)); reminders.removeAll { ids.contains($0.id) }; reminders.append(contentsOf: changed); d.reminders = reminders
        }, completion: { saved in
            busy = false
            guard saved else { return }
            if learnLabels, photo.sourceIDs == nil, let bank = photo.bank {
                let finalValues: [FinamiOCRField: Int64] = [.total: t, .remaining: r, .monthly: m]
                for (field, raw) in training where FinamiScanParser.installmentCandidateAmount(raw) == finalValues[field] {
                    FinamiOCRProfiles.learn(bank: bank, raw: raw, field: field)
                }
                for (field, region) in geometryTraining where FinamiOCRLayoutMemory.amount(region) == finalValues[field] {
                    FinamiOCRLayoutMemory.learn(bank: bank, regions: photo.ocrRegions, chosen: region, field: field)
                }
            }
            // The notifications follow the saved reminders by themselves, also after a failure.
            dismiss()
        })
        if !started { busy = false }
    }
}
struct FinamiScanAttachment: View {
    @EnvironmentObject private var s: Store
    let imageID: String
    @State private var reveal = false
    var body: some View {
        ScrollView {
            if !reveal { Button("Показати конфіденційний скриншот") { reveal = true }.padding() }
            else if let data = s.scanImageData(imageID), let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit().padding() }
            else { Text("Вкладення недоступне").padding() }
        }.finamiPage().navigationTitle("Скриншот").onDisappear { reveal = false }
    }
}

private struct ScanBalanceReview: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let photo: ScanPhoto
    @State private var accountID = ""
    @State private var mode = "net"
    @State private var net = ""
    @State private var own = ""
    @State private var used = ""
    @State private var limit = ""
    @State private var changeLimit = false
    @State private var confirmed = false
    private var account: Account? { s.db.accounts.first { $0.id == accountID } }
    private var proposed: Int64? {
        if mode == "net" || account?.isCredit != true { return bankMinor(net) }
        guard let x = bankMinor(own), let y = bankMinor(used) else { return nil }
        return CardPosition.netFrom(own: x, used: y)
    }
    @State private var saving = false
    private func shown(_ amount: Int64, _ a: Account) -> String { s.accountMasked(a.id) ? "••••" : s.visibleMoney(amount, a.code) }
    @ViewBuilder private func result(_ value: Int64, _ a: Account) -> some View {
        // The bank knows nothing about operations that are recorded for later, but the cards of Finami include them.
        let current = s.balance(a, at: Date()), later = s.nativeBalance(a) - current
        LabeledContent("Новий чистий баланс", value: shown(value, a))
        LabeledContent("Різниця", value: shown(value - current, a))
        if later != 0 { LabeledContent("Разом із майбутніми операціями", value: shown(value + later, a)) }
    }
    private var proposedValid: Bool { proposed.map { (-1_000_000_000_000...1_000_000_000_000).contains($0) } ?? false }
    private var valid: Bool { confirmed && account != nil && proposedValid && (!changeLimit || (account?.isCredit == true && (bankMinor(limit) ?? -1) >= 0)) }
    var body: some View {
        FinamiForm {
            ScanSourceSection(photo: photo)
            Section("Рахунок для звірки") {
                FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.scan.balance.account", accounts: s.db.accounts, selection: $accountID, allowEmpty: true, showsBalances: false, emptyTitle: "Вибрати")
                if let a = account { LabeledContent("Чистий баланс Finami на зараз", value: shown(s.balance(a, at: Date()), a)) }
            }
            if let a = account {
                Section("Фактичні дані банку · \(a.code)") {
                    if a.isCredit { Picker("Тип суми", selection: $mode) { Text("Чистий баланс").tag("net"); Text("Власні кошти / борг").tag("parts") } }
                    if mode == "parts" && a.isCredit {
                        FinamiField("Власні кошти", text: $own, keyboard: .decimalPad)
                        FinamiField("Використано кредиту", text: $used, keyboard: .decimalPad)
                        Text("На одному чистому балансі власні кошти або борг мають бути нульовими.").font(.caption)
                    } else { FinamiField("Чистий баланс (+ кошти / − борг)", text: $net, keyboard: .numbersAndPunctuation) }
                    if a.isCredit { Toggle("Оновити кредитний ліміт", isOn: $changeLimit); if changeLimit { FinamiField("Кредитний ліміт", text: $limit, keyboard: .decimalPad) } }
                    if let value = proposed, proposedValid { result(value, a) }
                    Text("Невикористаний кредит і загальна доступна сума не є власними коштами. Значення «доступно» не підставляється автоматично.").font(.caption)
                }
                Section {
                    Toggle("Перевірив валюту та актуальність скриншота", isOn: $confirmed)
                    Button("Скоригувати залишок", action: save).disabled(!valid)
                    if let a = account, a.reconciliationDate != nil { Text("Цей рахунок має контрольний баланс, тому його буде оновлено на поточний момент.").font(.caption) }
                    Text("Це коригування початкового залишку з урахуванням записаної історії. Воно не створює дохід або витрату. Старі скриншоти можуть спотворити актуальний баланс.").font(.caption)
                }
            }
        }.finamiSaving(saving).finamiPage().navigationTitle("Звірка зі скриншота")
            .onChange(of: accountID) { _ in
                confirmed = false; changeLimit = false; mode = "net"; net = ""; own = ""; used = ""; limit = ""
                guard let a = account else { return }
                let draft = FinamiScanParser.balance(photo.lines)
                func field(_ m: ScanMoney?) -> String { guard let m = m, m.currency == nil || m.currency == a.code else { return "" }; return amountText(m.minor) }
                net = field(draft.net); own = field(draft.own); used = field(draft.used); limit = field(draft.limit)
                if a.isCredit && net.isEmpty && (!own.isEmpty || !used.isEmpty) { mode = "parts" }
                if !a.isCredit && net.isEmpty { net = own }
            }.onChange(of: mode) { _ in confirmed = false }.onChange(of: net) { _ in confirmed = false }.onChange(of: own) { _ in confirmed = false }.onChange(of: used) { _ in confirmed = false }.onChange(of: limit) { _ in confirmed = false }.onChange(of: changeLimit) { _ in confirmed = false }
    }
    private func save() {
        guard !saving, valid, let net = proposed, let a = account else { return }
        saving = s.perform(.correctBalance(a, net: net, date: Date(), limit: changeLimit ? bankMinor(limit) : nil)) { saved in
            saving = false
            if saved { dismiss() }
        }
    }
}
