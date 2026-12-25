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
                    Button("QA: ордер USDT") {
                        mode = .transactions; photos = [ScanPhoto(id: "qa-order", lines: ["Тип ордера Продаж USDT", "Сума фіату ₴10 250,41", "Ціна USDT ₴41,00", "Загальна кількість 250,08 USDT", "Сума переказу 250,01 USDT", "Комісія 0,07 USDT"], image: nil)]
                    }.disabled(busy).accessibilityIdentifier("qa.scan.fixture.order")
                    Button("QA: один запис без знака") {
                        mode = .transactions; photos = [ScanPhoto(id: "qa-one", lines: ["Test Shop", "250,00 ₴"], image: nil)]
                    }.disabled(busy).accessibilityIdentifier("qa.scan.fixture.one")
                    if let o = s.db.obligations.first(where: { $0.kind == .installment && $0.monthly > 0 && $0.remaining > $0.monthly }) {
                        Button("QA: оновлення розстрочки") {
                            var draft = ScanInstallmentDraft(); draft.total = o.target; draft.monthly = o.monthly; draft.remaining = o.remaining - o.monthly
                            mode = .installment; photos = [ScanPhoto(id: "qa-update", lines: ["Залишок"], image: nil, mergedDraft: draft)]
                        }.disabled(busy).accessibilityIdentifier("qa.scan.fixture.update")
                    }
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
    // The new look: the question about the money is answered, the money has arrived, the money of that day is other money.
    var answered = false
    var arrived = false
    var otherMoney = false
    var dateKnown = false
    let order: ScanOrderDraft?
    /// Digits of the name may have joined the sum. The person confirms it or types another one.
    var doubtful: Bool
    /// Counting from dollars: the sum before the fee, the fee and the rate. Empty when the money came in hryvnias.
    var gross = ""
    var fee = ""
    init(_ d: ScanLineDraft) {
        id = d.id; note = d.note; amount = d.money.map { amountText(abs($0.minor)) } ?? ""
        currency = d.money?.currency ?? ""
        direction = d.money?.signed == true ? (d.money!.minor < 0 ? Kind.expense.rawValue : Kind.unclassifiedCredit.rawValue) : ""
        date = d.date ?? Date()
        chosen = FinamiScanParser.startsChosen(d, alone: false)
        doubtful = d.doubtful
        order = d.order; dateKnown = d.date != nil
        if d.incoming { direction = Kind.unclassifiedCredit.rawValue }
        if let order = d.order {
            if d.incoming { gross = order.gross.map(amountText) ?? ""; fee = order.fee > 0 ? amountText(order.fee) : ""; rate = order.rate ?? "" }
            else { direction = Kind.unclassifiedDebit.rawValue }
        }
    }
    var kind: Kind? { Kind(rawValue: direction) }
    var minor: Int64? { bankMinor(amount).flatMap { $0 > 0 ? $0 : nil } }
    var counted: Bool { !gross.trimmingCharacters(in: .whitespaces).isEmpty }
    var feeMinor: Int64? { fee.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : bankMinor(fee) }
    /// The sum before the fee, when all three numbers make sense.
    var countedGross: Int64? {
        guard let total = bankMinor(gross), let fee = feeMinor, fee >= 0, total > fee, fxRate(rate) != nil else { return nil }
        return total
    }
    /// The sum follows the quantity, the fee and the rate.
    mutating func recount() {
        guard let total = countedGross, let fee = feeMinor, let r = fxRate(rate) else { return }
        if currency == "USD" { amount = amountText(total - fee) }
        else if let received = finamiPayout(gross: total, fee: fee, rate: r) { amount = amountText(received) }
    }
    /// A corrected sum changes the rate in hryvnias and the quantity in dollars, so the numbers still agree.
    mutating func recountRate() {
        if counted, currency == "USD", let net = minor, let fee = feeMinor, fee >= 0 { gross = amountText(net + fee); return }
        guard counted, currency == "UAH", let total = bankMinor(gross), let fee = feeMinor, let received = minor,
              let r = finamiPayoutRate(gross: total, fee: fee, received: received) else { return }
        rate = finamiFXRateText(r)
    }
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
    @State private var opened: Set<String> = []
    @State private var details: Set<String> = []
    @Environment(\.finamiLook) private var look
    private let kinds: [Kind] = [.expense,.income,.receipt,.refund,.creditDraw,.creditRepayment,.creditRepaymentIncoming,.movementIn,.movementOut,.unclassifiedCredit,.unclassifiedDebit]
    init(photo: ScanPhoto) {
        self.photo = photo
        let scan = FinamiScanParser.transactionScan(photo.lines)
        let parsed = scan.rows
        unread = scan.unread
        _rows = State(initialValue: (parsed.isEmpty ? [ScanLineDraft(id: "manual-0", note: "", money: nil, date: nil)] : parsed).map(ScanTransactionEdit.init))
    }
    private func fingerprint(_ row: ScanTransactionEdit) -> String { photo.id + ":" + row.id }
    private func exact(_ row: ScanTransactionEdit) -> Bool { s.scanJournal.saved(fingerprint(row)) }
    private func similar(_ row: ScanTransactionEdit) -> Bool {
        guard let m = row.minor, let k = row.kind else { return false }
        let signed = k.incoming ? m : -m
        return s.scanJournal.hasSame(account: row.account, signed: signed, date: row.date) || rows.contains { other in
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
    private func valid(_ row: ScanTransactionEdit) -> Bool { row.chosen && (s.usesNewLook ? missing(row) == nil : blockers(row).isEmpty) }
    private func categories(_ row: ScanTransactionEdit) -> [String] {
        if row.kind == .receipt { return s.db.availableReceiptCategories }
        let incoming = row.kind == .income
        let list = incoming ? s.db.incomeCategories : s.db.expenseCategories
        let hidden = incoming ? s.db.hiddenIncomeCategories : s.db.hiddenExpenseCategories
        return Array(Set(list.filter { !(hidden ?? []).contains($0) } + ["Без категорії", row.category])).sorted()
    }
    private var masked: Bool { s.privacyPolicy.masksAggregates }
    private func parts(_ row: ScanTransactionEdit) -> [Operation] {
        // The same sum has its own question, so it is not asked about twice.
        guard row.order != nil, row.kind?.incoming == true, !similar(row), let minor = row.minor else { return [] }
        return s.scanJournal.parts(of: minor, account: row.account, date: row.date)
    }
    /// What «Зберегти» still waits for in this record. The window itself is the check, so there is no separate tick for the date.
    private func missing(_ row: ScanTransactionEdit) -> String? {
        let rateReady = row.currency != "USD" || fxRate(row.rate) != nil
        return finamiFirstMissing([
            (row.order?.unsettled != true || row.arrived, "Гроші ще не надійшли"),
            (row.minor != nil, "Введи суму"),
            (!row.doubtful, "Перевір суму"),
            (!row.currency.isEmpty, "Вибери валюту"),
            (!row.counted || row.kind?.incoming != true || row.countedGross != nil, "Перевір комісію й курс"),
            (row.kind != nil && (row.kind != .unclassifiedCredit || row.answered), "Вибери, що це за гроші"),
            (s.db.accounts.contains { $0.id == row.account && $0.code == row.currency }, "Вибери рахунок"),
            (rateReady, "Введи курс"),
            ((row.uah ?? 0) > 0, "Перевір суму та валюту"),
            (!row.createMonthlySubscription || row.date <= Date(), "Перевір дату підписки"),
            (!exact(row), "Цей запис уже збережено"),
            (!similar(row) || row.duplicateOverride, "Перевір, чи це не дубль"),
            (parts(row).isEmpty || row.otherMoney, "Перевір надходження за цей день"),
        ])
    }
    private func setKind(_ row: Binding<ScanTransactionEdit>, _ value: String) {
        row.wrappedValue.direction = value
        row.wrappedValue.answered = true; row.wrappedValue.duplicateOverride = false; row.wrappedValue.createMonthlySubscription = false
        if let kind = row.wrappedValue.kind, kind.isReportCategory { row.wrappedValue.category = s.smartCategory(row.wrappedValue.note, kind: kind) }
        else { row.wrappedValue.category = "Без категорії" }
    }
    private func choose(_ row: Binding<ScanTransactionEdit>, _ choice: FinamiIncomingChoice) {
        setKind(row, choice.kind.rawValue)
        row.wrappedValue.category = choice.category
    }
    /// A row counted from dollars can go to an account of either currency; any other sum stays in the currency it was read in.
    private func accounts(_ row: ScanTransactionEdit) -> [Account] { s.db.accounts.filter { row.counted || row.currency.isEmpty || $0.code == row.currency } }
    private func setAccount(_ row: Binding<ScanTransactionEdit>, _ id: String) {
        row.wrappedValue.account = id; row.wrappedValue.duplicateOverride = false; row.wrappedValue.otherMoney = false
        guard let code = s.db.accounts.first(where: { $0.id == id })?.code, code != row.wrappedValue.currency else { return }
        row.wrappedValue.currency = code
        if row.wrappedValue.rate.isEmpty { row.wrappedValue.rate = s.db.currencyPreferences?.usdRate ?? "" }
        row.wrappedValue.recount()
    }
    private func counting(_ row: Binding<ScanTransactionEdit>, _ key: WritableKeyPath<ScanTransactionEdit, String>) -> Binding<String> {
        Binding(get: { row.wrappedValue[keyPath: key] }, set: { value in
            guard value != row.wrappedValue[keyPath: key] else { return }
            row.wrappedValue[keyPath: key] = value
            row.wrappedValue.duplicateOverride = false; row.wrappedValue.recount()
        })
    }
    private func expanded(_ ids: Binding<Set<String>>, _ id: String) -> Binding<Bool> {
        Binding(get: { ids.wrappedValue.contains(id) }, set: { value in
            ids.wrappedValue = value ? ids.wrappedValue.union([id]) : ids.wrappedValue.subtracting([id])
        })
    }
    private func signed(_ row: ScanTransactionEdit) -> String {
        guard let minor = row.minor else { return "" }
        if masked { return "••••" }
        let sum = s.visibleMoney(minor, row.currency.isEmpty ? "UAH" : row.currency)
        guard let kind = row.kind else { return sum }
        return (kind.incoming ? "+" : "−") + sum
    }
    /// Under the sum of the bottom bar: what the money is and where it goes.
    private func summary(_ rows: [ScanTransactionEdit]) -> String {
        guard rows.count == 1, let row = rows.first else { return "" }
        var parts: [String] = []
        if let kind = row.kind, !kind.needsReview || row.answered { parts.append(FinamiIncomingChoice(kind: kind, category: row.category).title) }
        if !row.account.isEmpty { parts.append(s.accountName(row.account)) }
        return parts.joined(separator: " · ")
    }
    /// СК1 (owner, 2026-12-23): one record is one short card. A list of a bank shows its records closed, one line each.
    private var lookForm: some View {
        let chosen = rows.filter(\.chosen), single = rows.count == 1
        let wait = chosen.isEmpty ? "Вибери записи" : chosen.lazy.compactMap { missing($0) }.first
        return FinamiForm {
            if unread > 0 {
                Section {
                    Label("Не прочитано сум: \(unread)", systemImage: "exclamationmark.triangle").font(.subheadline.weight(.semibold))
                    Text("Звір зі скриншотом і додай їх вручну.").font(.caption).foregroundStyle(look.muted)
                }
            }
            ForEach($rows) { $row in
                if single { lookRow($row) } else {
                    Section {
                        HStack(spacing: 10) {
                            Button { row.chosen.toggle() } label: {
                                Image(systemName: row.chosen ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(row.chosen ? look.positive : look.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(row.chosen ? "Не зберігати цей запис" : "Зберегти цей запис")
                            DisclosureGroup(isExpanded: expanded($opened, row.id)) { EmptyView() } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    FinamiLookPair(signed(row), weight: .semibold) { Text(row.note.isEmpty ? "Без назви" : row.note).lineLimit(1) }
                                    if row.chosen, let need = missing(row) { Text(need).font(.caption).foregroundStyle(look.warning) }
                                }
                            }
                        }
                    }
                    if opened.contains(row.id) { lookRow($row) }
                }
            }
            Section {
                Button { var row = ScanTransactionEdit(.init(id: UUID().uuidString, note: "", money: nil, date: nil)); row.chosen = true; rows.append(row); opened.insert(row.id) } label: { Label("Додати ще запис", systemImage: "plus.circle") }.disabled(rows.count >= 100)
                DisclosureGroup("Скриншот і текст") {
                    if let data = photo.image, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit() }
                    Text(photo.lines.joined(separator: "\n")).font(.caption).textSelection(.enabled)
                }
                if photo.image != nil { Toggle("Прикріпити скриншот", isOn: $attach) }
                if !message.isEmpty { Text(message).foregroundStyle(look.warning) }
            }
        }.accessibilityIdentifier("qa.scan.transactions.scroll").safeAreaInset(edge: .bottom, spacing: 0) {
            FinamiSaveBar(sum: chosen.count == 1 ? signed(chosen[0]) : "Записів: \(chosen.count)",
                          detail: summary(chosen),
                          ready: wait == nil, missing: wait, saving: saving, identifier: "qa.scan.save", action: save)
        }
    }
    @ViewBuilder private func lookRow(_ row: Binding<ScanTransactionEdit>) -> some View {
        let value = row.wrappedValue
        Section {
            TextField("Назва", text: row.note).font(.subheadline)
            FinamiField("Сума, " + (value.currency.isEmpty ? "UAH" : value.currency), text: Binding(get: { row.wrappedValue.amount }, set: { typed in
                guard typed != row.wrappedValue.amount else { return }
                row.wrappedValue.amount = typed
                if row.wrappedValue.currency.isEmpty { row.wrappedValue.currency = "UAH" }
                row.wrappedValue.doubtful = false
                row.wrappedValue.duplicateOverride = false; row.wrappedValue.recountRate()
            }), keyboard: .decimalPad, hidden: masked)
            if value.doubtful {
                Label("Цифра з назви могла приєднатися до суми. Звір зі скриншотом.", systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(look.warning)
                Button("Сума правильна") { row.wrappedValue.doubtful = false }.accessibilityIdentifier("qa.scan.sum.confirm")
            }
            if value.order?.unsettled == true {
                Label("На скриншоті гроші ще не надійшли або ордер скасовано.", systemImage: "clock").font(.footnote).foregroundStyle(look.warning)
                Toggle("Гроші вже на рахунку", isOn: row.arrived)
            }
        }
        lookQuestion(row)
        Section {
            FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.scan.account." + value.id, accounts: accounts(value), selection: Binding(get: { row.wrappedValue.account }, set: { setAccount(row, $0) }), allowEmpty: true, showsBalances: false, emptyTitle: "Вибрати")
            DatePicker("Коли", selection: Binding(get: { row.wrappedValue.date }, set: { row.wrappedValue.date = $0; row.wrappedValue.dateKnown = true; row.wrappedValue.duplicateOverride = false; row.wrappedValue.otherMoney = false }))
            if !value.dateKnown { Text("Дати на скриншоті немає. Перевір її.").font(.caption).foregroundStyle(look.warning) }
            if value.kind?.incoming == true { lookCounting(row) }
            else if value.currency == "USD" { FinamiField("Курс гривні за USD", text: row.rate, keyboard: .decimalPad) }
        }
        lookWarnings(row)
    }
    /// Money received asks what it is; a payment asks for its type and category.
    private func lookQuestion(_ row: Binding<ScanTransactionEdit>) -> some View {
        let value = row.wrappedValue
        return Section {
            if value.kind?.incoming ?? true {
                FinamiIncomingMenu(selected: value.answered ? value.kind.map { FinamiIncomingChoice(kind: $0, category: value.category) } : nil,
                                   outgoing: { setKind(row, Kind.expense.rawValue) }) { choose(row, $0) }
            } else {
                FinamiStringSelection(title: "Тип", identifier: "qa.scan.type." + value.id, options: kinds.map { FinamiSelectionOption(id: $0.rawValue, title: $0.title) },
                                      selection: Binding(get: { row.wrappedValue.direction }, set: { setKind(row, $0) }))
                if value.kind?.isReportCategory == true {
                    FinamiStringSelection(title: "Категорія", identifier: "qa.scan.category." + value.id, options: categories(value).map { FinamiSelectionOption(id: $0, title: $0) }, selection: row.category, searchable: true)
                }
                if value.kind == .expense, let service = FinamiScanParser.monthlySubscription(value.note),
                   !(s.db.subscriptions ?? []).contains(where: { FinamiScanParser.monthlySubscription($0.name) == service }) {
                    Toggle("Створити щомісячну підписку " + service, isOn: row.createMonthlySubscription)
                }
            }
        }
    }
    private func lookCounting(_ row: Binding<ScanTransactionEdit>) -> some View {
        let value = row.wrappedValue
        let fee = value.fee.isEmpty ? "без комісії" : (masked ? "••••" : value.fee + " USD")
        return DisclosureGroup(isExpanded: expanded($details, value.id)) {
            FinamiField("Сума до комісії, USD", text: counting(row, \.gross), keyboard: .decimalPad, hidden: masked)
            FinamiField("Комісія, USD", text: counting(row, \.fee), keyboard: .decimalPad, hidden: masked)
            FinamiField("Курс, грн за 1 USD", text: counting(row, \.rate), keyboard: .decimalPad)
            Text("USDT рахуємо як долар. Зміниш число, і сума перерахується; зміниш суму, і перерахується курс.").font(.caption).foregroundStyle(look.muted)
        } label: { LabeledContent("Комісія і курс", value: value.counted ? fee : "немає") }.accessibilityIdentifier("qa.scan.counting")
    }
    @ViewBuilder private func lookWarnings(_ row: Binding<ScanTransactionEdit>) -> some View {
        let value = row.wrappedValue, found = parts(value), again = !exact(value) && similar(value)
        if again || !found.isEmpty {
            Section {
                if again {
                    Label("Така сама сума цього дня вже є на рахунку.", systemImage: "exclamationmark.circle").foregroundStyle(look.warning)
                    Toggle("Це окрема операція, не дубль", isOn: row.duplicateOverride)
                }
                if !found.isEmpty {
                    Label("Цього дня вже є надходження", systemImage: "exclamationmark.circle").foregroundStyle(look.warning)
                    if !masked { ForEach(found) { o in FinamiLookPair("+" + s.visibleMoney(o.signedNative, value.currency)) { Text(o.note.isEmpty ? o.categoryText(nil) : o.note).lineLimit(1) }.font(.subheadline) } }
                    Text("Покупець міг заплатити частинами. Якщо це гроші цього ордера, не зберігай його вдруге.").font(.caption).foregroundStyle(look.muted)
                    Toggle("Це інші гроші", isOn: row.otherMoney)
                }
            }
        }
    }
    var body: some View {
        Group { if s.usesNewLook { lookForm } else { plainForm } }
            .finamiSaving(saving).finamiPage().navigationTitle(s.usesNewLook ? "Перевірка" : "Перевірка операцій").onAppear(perform: prepare)
    }
    private var plainForm: some View {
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
        }
    }
    private func prepare() {
        guard !initialized else { return }; initialized = true
        let accounts = s.db.accounts.map { a in
            (id: a.id, name: a.name, bankName: a.bankName ?? "", currency: a.code, masks: finamiAccountMasks(a))
        }
        let memory = FinamiAnswerMemory(s.db.operations)
        // One record has no tick to put, and it stays chosen after another one is added.
        if s.usesNewLook, rows.count == 1 { rows[0].chosen = true }
        for i in rows.indices {
            if rows[i].rate.isEmpty { rows[i].rate = s.db.currencyPreferences?.usdRate ?? "" }
            if let kind = rows[i].kind, kind.isReportCategory { rows[i].category = s.smartCategory(rows[i].note, kind: kind) }
            if let account = FinamiScanParser.matchingAccount(bank: photo.bank, lines: photo.lines, currency: rows[i].currency, accounts: accounts) {
                rows[i].account = account
            }
            // The last answer for the same words fills in the form. It is seen and can be changed before saving.
            if s.usesNewLook, rows[i].kind?.incoming == true, let last = finamiLastIncoming(rows[i].note, in: s.db.operations) {
                rows[i].direction = last.kind.rawValue; rows[i].category = last.category; rows[i].answered = true
                if rows[i].account.isEmpty, s.db.accounts.contains(where: { $0.id == last.account && $0.code == rows[i].currency }) { rows[i].account = last.account }
            } else if s.usesNewLook, let kind = rows[i].kind, kind.needsReview, let answer = memory.answer(for: rows[i].note, incoming: kind.incoming),
                      !answer.kind.isReportCategory || finamiAllowedCategories(answer.kind, database: s.db).contains(answer.category) {
                rows[i].direction = answer.kind.rawValue; rows[i].category = answer.category; rows[i].answered = true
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
            if k.incoming, let gross = row.countedGross, let fee = row.feeMinor {
                // Counted from dollars: the editor opens the same quantity, fee and received sum, and all of them can be changed there.
                op.sourceBank = nil; op.entryCurrency = "USD"; op.originalCurrency = "USD"; op.originalAmount = gross; op.entryFee = fee > 0 ? fee : nil
                op.exchangeRate = row.currency == "UAH" ? finamiPayoutRate(gross: gross, fee: fee, received: native).map(finamiFXRateText) : row.rate
            }
            if k == .receipt { op.receiptTreatment = FinamiReceiptTreatment.suggestion(row.category) }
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
    // РО4: an update of a known contract.
    private enum ExpenseAnswer { case link, add, skip }
    @Environment(\.finamiLook) private var look
    @State private var matched = false
    @State private var alternatives: [String] = []
    @State private var answer: ExpenseAnswer?
    @State private var linked: Set<String> = []
    @State private var expenseAccount = ""
    @State private var expenseDate = Date()
    @State private var expenseKind = Kind.creditRepayment
    @State private var details = false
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
    private var contract: Obligation? { existing.first { $0.id == targetID && $0.kind == .installment } }
    private var news: FinamiInstallmentNews? {
        guard let contract, let left = parsedRemaining, left >= 0 else { return nil }
        return finamiInstallmentNews(contract, remaining: left)
    }
    private var paidNow: Int64 { if case .paid(let amount, _)? = news { return amount }; return 0 }
    private var debits: [FinamiScanDebit] {
        guard let contract, paidNow > 0 else { return [] }
        // A hidden expense in this list would tell its sum, unless the sums of the contract are hidden too.
        return finamiInstallmentDebits(contract, paid: paidNow, operations: s.db.operations, records: s.db.paidRecords ?? [], accounts: s.db.accounts,
                                       fees: Set([scanDraft.monthlyBankFee, contract.bankContractSnapshot?.monthlyBankFee].compactMap { $0 }.filter { $0 > 0 }))
            .filter { savedHidden || !s.operationAmountsMasked($0.operation) }
    }
    private var linkedSum: Int64 { debits.filter { linked.contains($0.id) }.reduce(Int64(0)) { $0 + $1.covers } }
    private var linkedParts: [String: Int64] {
        Dictionary(debits.filter { linked.contains($0.id) }.map { ($0.id, $0.covers) }, uniquingKeysWith: { first, _ in first })
    }
    private func debitTitle(_ debit: FinamiScanDebit) -> String {
        let o = debit.operation, name = o.note.isEmpty ? "Без назви" : o.note
        if savedHidden || s.operationAmountsMasked(o) { return name + " · ••••" }
        let taken = s.visibleMoney(o.sourceMinor ?? o.amount, debit.dollars ? "USD" : "UAH")
        return name + " · " + taken + (debit.dollars ? " ≈ " + s.visibleMoney(o.amount) : "")
    }
    /// The day and the account, and why the sum differs from the payment.
    private func debitDetail(_ debit: FinamiScanDebit) -> String {
        let o = debit.operation, place = o.date.formatted(FinamiDateText.day) + " · " + s.accountName(o.account)
        if savedHidden || s.operationAmountsMasked(o) { return place }
        if debit.dollars { return place + "\nДолари, близько до платежу за курсом. Перевір, чи це він." }
        guard debit.extra > 0 else { return place }
        let parts = s.visibleMoney(debit.covers) + " платіж + " + s.visibleMoney(debit.extra)
        return place + "\n" + parts + (debit.sure ? " комісія, як минулого разу" : " різниця, схоже на комісію")
    }
    /// Whole paid months leave a confirmed schedule by themselves; anything else needs an answer about it.
    private var scheduleLeft: [FinamiScheduleRow]? {
        guard let contract, let left = parsedRemaining, parsedTotal == contract.target else { return nil }
        return finamiScheduleLeft(contract, remaining: left)
    }
    /// Fills the window from the contract; what the screenshot has not said stays as it was.
    private func adopt(_ old: Obligation) {
        name = old.name
        total = amountText(scanDraft.total ?? old.target)
        monthly = amountText(scanDraft.monthlyEstimated ? old.monthly : scanDraft.monthly ?? old.monthly)
        remaining = finamiInstallmentRemaining(scanDraft, contract: old).map(amountText) ?? ""
        details = remaining.isEmpty
        due = scanDraft.due ?? old.due
        linked = []; answer = nil
        renew()
    }
    /// The date after the paid months, on the payment day of the contract.
    private var countedDue: Date? {
        guard let contract, case .paid(_, let count?)? = news, count > 0 else { return nil }
        return FinamiRecurrence.nextDue(after: contract.due, adding: .month, step: count, day: contract.dueDay)
    }
    /// The date and the offered expense follow the debt, also when it is corrected by hand.
    private func renew() {
        guard let contract else { return }
        if let first = scheduleLeft?.first { due = first.date }
        else if !recognizedDue {
            due = countedDue ?? contract.due
        }
        linked = finamiInstallmentLikely(debits, contract: contract, paid: paidNow)
        answer = linked.isEmpty ? nil : .link
        expenseDate = min(contract.due, Date())
        let accounts = s.db.accounts.filter { $0.code == "UAH" }
        expenseAccount = finamiLastPaymentAccount(contract.id, records: s.db.paidRecords ?? [], accounts: Set(accounts.map(\.id))) ?? (accounts.count == 1 ? accounts[0].id : "")
    }
    private func prepare() {
        guard s.usesNewLook, !matched else { return }
        matched = true
        let found = finamiInstallmentMatch(scanDraft, bank: photo.bank, photoIDs: Set((photo.sourceIDs ?? []) + [photo.id]), obligations: s.db.obligations)
        alternatives = found.others
        if let id = found.id { targetID = id }
    }
    private var addedExpense: Operation? {
        guard answer == .add, paidNow > 0, let account = s.db.accounts.first(where: { $0.id == expenseAccount }) else { return nil }
        return finamiNewPaymentOperation(name: name, account: account, currency: "UAH", amount: paidNow, date: expenseDate, kind: expenseKind, rate: nil, categories: s.db.expenseCategories)
    }
    /// What «Зберегти» of the update still waits for.
    private var missing: String? {
        let paid = paidNow > 0
        let numbers = FinamiScanParser.validInstallment(total: parsedTotal ?? -1, remaining: parsedRemaining ?? -1, monthly: parsedMonthly ?? -1)
        let scheduled = contract?.confirmedSchedule == nil || scheduleLeft != nil || replaceSchedule
        return finamiFirstMissing([
            (contract != nil, "Вибери розстрочку"),
            (!foreign, "Підтримується лише гривня"),
            (!exact, "Скриншот уже в іншому договорі"),
            (parsedRemaining != nil, "Введи новий залишок"),
            (numbers, "Перевір суми договору"),
            (scheduled, "Перевір графік платежів"),
            (!paid || answer != nil, "Вибери витрату"),
            (!paid || answer != .link || !linked.isEmpty, "Вибери витрату"),
            (answer != .link || linkedSum <= paidNow, "Витрати більші за оплату"),
            (!paid || answer != .add || addedExpense != nil, "Вибери рахунок"),
            (answer != .add || expenseDate <= Date(), "Перевір дату витрати"),
        ])
    }
    private func shown(_ amount: Int64) -> String { savedHidden ? "••••" : s.visibleMoney(amount) }
    /// «платіж», «платежі», «платежів».
    private func payments(_ count: Int) -> String {
        let last = count % 10, two = count % 100
        if last == 1 && two != 11 { return "\(count) платіж" }
        return (2...4).contains(last) && !(12...14).contains(two) ? "\(count) платежі" : "\(count) платежів"
    }
    private func newsText(_ old: Obligation) -> String {
        switch news {
        case .paid(let amount, let count)?:
            let what = count.map { payments($0) + ": " } ?? ""
            return "Схоже, оплачено \(what)\(shown(amount)). Залишок був \(shown(old.remaining)), став \(shown(parsedRemaining ?? 0))."
        case .more(let amount)?: return "Залишок на скриншоті більший, ніж у застосунку, на \(shown(amount)). Можливо, оплату вже записано, а банк її ще не показав."
        case .same?: return "Нової оплати не видно: залишок такий самий."
        case nil: return "Залишок не прочитано. Введи його нижче."
        }
    }
    @ViewBuilder private func progress(_ old: Obligation) -> some View {
        let count = scanDraft.paymentCount ?? old.bankContractSnapshot?.paymentCount ?? 0
        let left = parsedRemaining ?? old.remaining, target = parsedTotal ?? old.target
        let before = finamiSafeProgressFraction(paid: old.paid, target: target, masked: savedHidden)
        let after = finamiSafeProgressFraction(paid: max(0, target - left), target: target, masked: savedHidden)
        VStack(alignment: .leading, spacing: 8) {
            if let paid = scanDraft.paidCount, count > 0 {
                HStack {
                    Text("\(paid) з \(count) сплачено")
                    Spacer(minLength: 8)
                    if case .paid(_, let added?)? = news { Text("+" + payments(added)).foregroundStyle(look.positive) }
                }.font(.subheadline)
            }
            GeometryReader { box in
                ZStack(alignment: .leading) {
                    Capsule().fill(look.control)
                    if paidNow > 0 { Capsule().fill(look.positive).frame(width: box.size.width * after) }
                    Capsule().fill(look.action(.blue).fill).frame(width: box.size.width * min(before, after))
                }
            }.frame(height: 8).accessibilityHidden(true)
            FinamiLookPair(shown(old.remaining) + " → " + (parsedRemaining.map(shown) ?? "?"), weight: .semibold) { Text("Залишок").foregroundStyle(look.muted) }
        }.padding(.vertical, 4)
    }
    /// РО4 (owner, 2026-12-23): the strip of payments, what was paid and the expense it belongs to.
    private var lookUpdate: some View {
        let wait = missing
        return FinamiForm {
            if let old = contract {
                Section {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(old.name).font(.headline)
                            if let bank = photo.bank { Text(bank).font(.footnote).foregroundStyle(look.muted) }
                        }
                        Spacer(minLength: 8)
                        Menu("Змінити") {
                            ForEach(existing.filter { $0.kind == .installment && $0.id != targetID }) { o in Button(o.name) { targetID = o.id } }
                            Button("Це нова розстрочка") { targetID = "" }
                        }.frame(minHeight: 44).accessibilityIdentifier("qa.scan.update.contract")
                    }
                    progress(old)
                    Text(newsText(old)).font(.subheadline).foregroundStyle(paidNow > 0 ? look.ink : look.warning).accessibilityIdentifier("qa.scan.update.news")
                }
                if paidNow > 0 { expenseQuestion }
                Section {
                    DatePicker("Наступний платіж", selection: $due, displayedComponents: .date).disabled(parsedRemaining == 0 || scheduleLeft != nil)
                    if !recognizedDue && scheduleLeft == nil { Text("Дати на скриншоті немає. Перевір її.").font(.caption).foregroundStyle(look.warning) }
                    if old.confirmedSchedule != nil && scheduleLeft == nil {
                        Text("Ця сума не збігається з підтвердженим графіком.").font(.caption).foregroundStyle(look.warning)
                        Toggle("Вимкнути попередній графік", isOn: $replaceSchedule)
                    }
                    DisclosureGroup("Змінити суми", isExpanded: $details) {
                        FinamiField("Новий залишок", text: $remaining, keyboard: .decimalPad, hidden: savedHidden)
                        FinamiField("Щомісячний платіж", text: $monthly, keyboard: .decimalPad, hidden: savedHidden)
                        FinamiField("Загальний кредит", text: $total, keyboard: .decimalPad, hidden: savedHidden)
                    }
                }
                Section {
                    DisclosureGroup("Скриншот і текст") {
                        if let data = photo.image, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit() }
                        Text(photo.lines.joined(separator: "\n")).font(.caption).textSelection(.enabled)
                    }
                    if photo.image != nil { Toggle("Зберегти скриншот у договорі", isOn: $attach) }
                }
            }
        }.accessibilityIdentifier("qa.scan.update.scroll").safeAreaInset(edge: .bottom, spacing: 0) {
            FinamiSaveBar(sum: "Залишок " + (parsedRemaining.map(shown) ?? ""), detail: name, ready: wait == nil, missing: wait, saving: busy, identifier: "qa.scan.update.save", action: save)
        }
    }
    private func choice(_ title: String, _ detail: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? look.positive : look.muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(look.ink)
                    if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(look.muted) }
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private var expenseQuestion: some View {
        Section("Яка це витрата?") {
            ForEach(debits) { o in
                choice(debitTitle(o), debitDetail(o), on: answer == .link && linked.contains(o.id)) {
                    if answer != .link { linked = [] }
                    if linked.contains(o.id) { linked.remove(o.id) } else { linked.insert(o.id) }
                    answer = linked.isEmpty ? nil : .link
                }
            }
            if debits.isEmpty { Text("Записаної витрати на цю суму не знайдено.").font(.caption).foregroundStyle(look.muted) }
            if !savedHidden && s.privacyPolicy.masksAggregates { Text("Витрати з прихованими сумами тут не показано.").font(.caption).foregroundStyle(look.muted) }
            choice("Додати нову витрату", "Гроші спишуться з рахунку в застосунку", on: answer == .add) { answer = .add; linked = [] }
            if answer == .add {
                FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.scan.update.account", accounts: s.db.accounts.filter { $0.code == "UAH" }, selection: $expenseAccount, allowEmpty: true, showsBalances: false, emptyTitle: "Вибрати")
                DatePicker("Коли", selection: $expenseDate, in: ...Date())
                Picker("Тип списання", selection: $expenseKind) { Text("Погашення кредиту / боргу").tag(Kind.creditRepayment); Text("Витрата").tag(Kind.expense) }
                if !debits.isEmpty { Text("Схожа витрата вже є вище. Нова буде ще однією.").font(.caption).foregroundStyle(look.warning) }
            }
            choice("Лише оновити залишок", "Без витрати", on: answer == .skip) { answer = .skip; linked = [] }
        }
    }
    // Apart from the chain below: one long expression is too slow for the compiler.
    private var window: some View {
        Group { if s.usesNewLook && contract != nil { lookUpdate } else { plainForm } }
            .finamiSaving(busy).finamiPage().navigationTitle(s.usesNewLook && contract != nil ? "Оновлення розстрочки" : "Перевірка розстрочки").onAppear(perform: prepare)
    }
    /// «Це нова розстрочка»: the names and sums of the other contract do not stay in the form.
    private func startNew() {
        name = scanDraft.name; total = scanDraft.total.map(amountText) ?? ""; remaining = scanDraft.remaining.map(amountText) ?? ""
        monthly = scanDraft.monthly.map(amountText) ?? ""; due = scanDraft.due ?? Date(); linked = []; answer = nil
    }
    var body: some View {
        window.onChange(of: targetID) { id in
            duplicateOverride = false; checked = false; dateChecked = false; useSchedule = false; replaceSchedule = false
            if s.usesNewLook, let old = existing.first(where: { $0.id == id && $0.kind == .installment }) { adopt(old) }
            else if s.usesNewLook, id.isEmpty { startNew() }
            else if let old = existing.first(where: { $0.id == id }) {
                if name.isEmpty { name = old.name }; if total.isEmpty { total = amountText(old.target) }; if remaining.isEmpty { remaining = amountText(old.remaining) }; if monthly.isEmpty { monthly = amountText(old.monthly) }
            }
        }.onChange(of: keepBankFacts) { _ in checked = false }.onChange(of: useSchedule) { _ in checked = false }.onChange(of: replaceSchedule) { _ in checked = false }.onChange(of: due) { _ in dateChecked = false }.onChange(of: name) { _ in checked = false; duplicateOverride = false }.onChange(of: total) { _ in checked = false; duplicateOverride = false }.onChange(of: remaining) { _ in checked = false; if s.usesNewLook { renew() } }.onChange(of: monthly) { _ in checked = false; duplicateOverride = false }
    }
    private var plainForm: some View {
        FinamiForm {
            ScanSourceSection(photo: photo)
            Section("Новий запис або оновлення") {
                if s.usesNewLook && !alternatives.isEmpty { Text("Схожих розстрочок кілька. Вибери свою, щоб оновити її.").font(.caption).foregroundStyle(Color.finamiWarning) }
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
        }.accessibilityIdentifier("qa.scan.installment.scroll")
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
        let updating = s.usesNewLook && contract != nil
        guard !busy, updating ? missing == nil : valid, let t = bankMinor(total), let r = bankMinor(remaining), let m = bankMinor(monthly) else { return }
        busy = true
        let previous = existing.first { $0.id == targetID }
        var o = previous ?? Obligation(kind: .installment)
        o.name = name.trimmingCharacters(in: .whitespacesAndNewlines); o.target = t; o.paid = t-r; o.monthly = m; o.due = due; o.scanFingerprint = photo.id
        if let previous, previous.paid != o.paid || previous.monthly != o.monthly || previous.due != o.due { o.currentDuePaid = nil }
        if let previous, previous.due != o.due { o.dueDay = updating && due == countedDue ? FinamiRecurrence.dayToKeep(previous.dueDay, for: previous.due) : nil }
        if scanDraft.pumbParts, let next = scanDraft.nextAmount, next > 0, due == scanDraft.bankNextDue, next < min(m, r), m - next <= o.paid { o.currentDuePaid = m - next }
        else if scanDraft.pumbParts { o.currentDuePaid = nil }
        // A part of this month was paid and the date is the same: the rest of the month stays due.
        else if updating, let previous, previous.due == o.due, paidNow > 0, paidNow < previous.nextCharge { o.currentDuePaid = max(0, previous.currentDuePaid ?? 0) + paidNow }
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
        } else if updating, let rows = scheduleLeft {
            o.confirmedSchedule = rows; o.currentDuePaid = nil; o.dueDay = previous?.dueDay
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
        // The expense is checked before anything is written, so a refusal changes nothing.
        var expense = s.db
        if updating, paidNow > 0, answer != .skip, let previous, let i = expense.obligations.firstIndex(where: { $0.id == o.id }) {
            expense.obligations[i] = o
            do { try finamiRecordScanned(before: previous, after: o, linked: answer == .link ? linkedParts : [:], added: addedExpense, in: &expense) }
            catch { busy = false; s.error = error.localizedDescription; return }
        }
        let attachmentHash: String?
        do { attachmentHash = try (attach ? photo.image.map { try s.stageScanImage($0) } : nil) }
        catch { busy = false; s.error = error.localizedDescription; return }
        let started = s.startSaving(forceSnapshot: true, { d in
            if let i = d.obligations.firstIndex(where: { $0.id == o.id }) { d.obligations[i] = o } else { d.obligations.append(o) }
            d.operations = expense.operations; d.paidRecords = expense.paidRecords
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
