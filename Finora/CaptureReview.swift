import SwiftUI
import UIKit

// Review of one captured bank event before it is saved (moved from AutomationView.swift).
struct CaptureReview: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    let event: CapturedPayment
    @State private var kind: Kind = .expense
    @State private var accountID = ""
    @State private var category = ""
    @State private var remember = true
    @State private var rememberAnswer = true
    @State private var bindCard = true
    @State private var prepared = false
    @State private var matchToConfirm: Operation?
    @State private var enteredAmount = ""
    /// The currency the typed amount was entered in. Another account currency asks for the amount again.
    @State private var enteredCurrency: String?
    @State private var chosenIncoming: Bool?
    private var needsAmount: Bool { event.amountMissing == true }
    private var needsDirection: Bool { event.directionUnknown == true }
    private var incoming: Bool { needsDirection ? chosenIncoming ?? false : event.incoming }
    private var enteredMinor: Int64? {
        guard let value = finamiTypedMinor(enteredAmount), value <= 1_000_000_000_000 else { return nil }
        return value
    }
    private var complete: Bool { (!needsAmount || enteredMinor != nil) && (!needsDirection || chosenIncoming != nil) }
    // The received event plus the answers given here. Nothing is stored until the user saves it.
    private var selectedEvent: CapturedPayment {
        var e = event
        e.account = accountID
        e.incoming = incoming
        if chosenIncoming != nil { e.directionUnknown = nil }
        if needsAmount, let enteredMinor {
            e.minor = enteredMinor
            e.amountMissing = nil
        }
        // An amount without its own currency is in the currency of the chosen account.
        if needsAmount || event.currencyAssumed == true, let account = s.db.accounts.first(where: { $0.id == accountID }) { e.changeCurrency(to: account.code) }
        return e
    }
    private var accountChoices: [Account] {
        needsAmount || event.currencyAssumed == true ? s.db.accounts : s.db.accounts.filter { $0.code == event.currency }
    }
    private var hint: FinamiCaptureLearning.Suggestion? { s.captureSuggestion(event) }
    // An earlier answer fills in the form once. Everything stays editable and nothing is saved by itself.
    private func prepare() {
        // The form can appear again. That must not replace what the user has already chosen.
        guard !prepared else { return }
        prepared = true
        accountID = event.account
        kind = event.incoming ? (event.incomeHint == true ? .income : .unclassifiedCredit) : (event.clearPurchase || event.source == "Apple Pay") ? .expense : .unclassifiedDebit
        guard let hint else { return }
        if needsDirection { chosenIncoming = hint.kind.incoming }
        if accountID.isEmpty && event.ambiguousCard != true { accountID = hint.account ?? "" }
        kind = hint.kind
        category = hint.category ?? ""
    }
    private func save() {
        guard var o = s.capturedOperation(selectedEvent, kind: kind) else { return }
        if kind.isReportCategory && categories.contains(category) { o.category = category }
        if kind == .receipt { o.receiptTreatment = receiptTreatment }
        finish(FinamiCaptureAnswer(event: selectedEvent, operation: o, separate: accepted, repeated: acceptedRepeat,
                                   learn: remember && !category.isEmpty && category != "Без категорії",
                                   remember: rememberAnswer, bindCard: bindCard && event.walletKey != nil))
    }
    private func finish(_ answer: FinamiCaptureAnswer) {
        guard !saving else { return }
        saving = s.answerCapture(answer, completion: { saved in
            saving = false
            if saved { dismiss() }
        })
    }
    @ViewBuilder private var suggestionRow: some View {
        if let hint {
            VStack(alignment: .leading, spacing: 4) {
                Label("Як минулого разу", systemImage: "sparkles").font(.subheadline.weight(.semibold))
                Text([hint.kind.title, hint.category, hint.account.map { s.accountName($0) }].compactMap { $0 }.joined(separator: " · ")).font(.caption)
                Text("Підтверджено: \(hint.confirmations). Перевір і зміни, якщо цього разу інакше.").font(.caption).foregroundStyle(.secondary)
            }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.capture.suggestion")
        }
    }
    @ViewBuilder private var learningRows: some View {
        if !kind.needsReview && FinamiCaptureLearning.key(for: event) != nil {
            Toggle("Запам’ятати відповідь для схожих подій", isOn: $rememberAnswer).accessibilityIdentifier("qa.capture.remember")
            Text("Наступного разу Finami підкаже цей самий варіант. Текст повідомлення й суми не зберігаються.").font(.caption).foregroundStyle(.secondary)
        }
        if event.walletKey != nil && !accountID.isEmpty {
            Toggle("Прив’язати цю картку Apple Pay до рахунку", isOn: $bindCard)
        }
    }
    private var captureMasked: Bool { s.privacyPolicy.masksAggregates }
    private func captureMoney(_ minor: Int64, _ currency: String = "UAH") -> String { captureMasked ? "••••" : s.visibleMoney(minor, currency) }
    private var categories: [String] { kind == .receipt ? s.db.availableReceiptCategories : kind == .income ? s.db.incomeCategories : s.db.expenseCategories }
    @State private var receiptTreatment: FinamiReceiptTreatment = .pending
    @State private var confirm=false
    @State private var discard=false
    // What the person has called a different purchase. Anything else that is similar needs a new answer.
    @State private var accepted: Set<FinamiSimilarRecord> = []
    @State private var acceptedRepeat = false
    @State private var saving = false
    private func clearAccepted() { accepted = []; acceptedRepeat = false }
    private var allowed: [Kind] {Kind.allCases.filter{$0 != .transfer && $0.incoming==incoming}}
    @ViewBuilder private var amountRow: some View {
        if needsAmount {
            if let hint = event.amountHint { LabeledContent("Отримано", value: captureMasked ? "••••" : hint) }
            // A possible duplicate is about a purchase: a credit has none.
            if !incoming, let match = FinamiCaptureBatch.possibleBankMatch(event, in: s.db), accountID == event.account {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Можлива вже записана покупка", systemImage: "exclamationmark.circle")
                    LabeledContent("Сума за банком", value: captureMoney(match.sourceMinor ?? match.amount, event.currency))
                    Text("Збігаються рахунок, продавець і близький час. Звір з банком: якщо це та сама покупка, відхили цю подію без повторного списання. Якщо інша — введи її фактичну суму.").font(.caption).foregroundStyle(.secondary)
                }.accessibilityIdentifier("qa.capture.bankMatch")
            }
            FinamiField((incoming ? "Сума зарахування, " : "Сума списання, ") + selectedEvent.currency, text: $enteredAmount, keyboard: .decimalPad)
                .onChange(of: enteredAmount) { value in clearAccepted(); enteredCurrency = value.isEmpty ? nil : selectedEvent.currency }
            Text(event.amountHint == nil ? "Сума не надійшла. Введи її з повідомлення банку або чека." : (incoming ? "Отримана сума в іншій валюті або форматі. Введи суму, яку банк зарахував на рахунок." : "Отримана сума в іншій валюті або форматі. Введи суму, яку банк списав із рахунку.")).font(.caption).foregroundStyle(.secondary)
        } else {
            LabeledContent("Сума", value: captureMoney(event.minor, selectedEvent.currency))
        }
    }
    @ViewBuilder private var directionRow: some View {
        if needsDirection {
            Picker("Напрям", selection: $chosenIncoming) {
                Text("Вибрати").tag(Bool?.none)
                Text("Списання").tag(Bool?.some(false))
                Text("Зарахування").tag(Bool?.some(true))
            }.accessibilityIdentifier("qa.capture.direction")
                .onChange(of: chosenIncoming) { value in
                    if let hint, hint.kind.incoming == value { kind = hint.kind }
                    else { kind = value == true ? .unclassifiedCredit : .unclassifiedDebit }
                    clearAccepted()
                }
            if chosenIncoming == nil { Text("У повідомленні не вказано напрям. Звір його з банком.").font(.caption).foregroundStyle(Color.finamiWarning) }
        }
    }
    private func categorySelection(automatic: String) -> some View {
        let options = [FinamiSelectionOption(id: "", title: "Автоматично: " + automatic, icon: "sparkles")] + categories.map {
            FinamiSelectionOption(id: $0, title: $0, icon: finamiCategoryDisplayIcon($0, kind: kind))
        }
        return FinamiOperationSelection(title: "Категорія", identifier: "qa.capture.category",
            groups: [FinamiSelectionGroup(id: "categories", title: "", options: options)],
            selection: $category, searchable: true, navigate: true, compactGrid: true)
    }
    private func matchRow(_ candidate: Operation) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(candidate.note.isEmpty ? candidate.category : candidate.note).font(.subheadline.weight(.medium))
            Text(candidate.date.formatted(FinamiDateText.dayTime) + " · " + candidate.sourceLabel)
                .font(.caption).foregroundStyle(.secondary)
            Text(s.accountName(candidate.account)).font(.caption)
            if complete && kind == .expense && FinamiCaptureAnswer.canMatch(selectedEvent, to: candidate) {
                Button("Це та сама покупка") { matchToConfirm = candidate }
                    .buttonStyle(.bordered).accessibilityIdentifier("qa.capture.match." + candidate.id)
            }
        }
    }
    var body: some View {
        let reviewCandidates = s.captureReviewCandidates(selectedEvent)
        let similar = Set(reviewCandidates.map { FinamiSimilarRecord($0) })
        let repeated = s.captureRepeat(event)
        let duplicate = repeated || !similar.isEmpty
        let separate = duplicate && similar.isSubset(of: accepted) && (!repeated || acceptedRepeat)
        NavigationStack {
            FinamiForm {
                suggestionRow
                LabeledContent("Джерело",value:event.source)
                FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.capture.account", accounts: accountChoices, selection: $accountID, allowEmpty: true, showsBalances: false)
                if accountID.isEmpty { Text("Рахунок не визначено однозначно. Вибери його вручну.").foregroundStyle(Color.finamiWarning) }
                amountRow
                directionRow
                LabeledContent("Дата",value:event.date.formatted(FinamiDateText.dayTime))
                if let available = event.reportedAvailable { LabeledContent("Доступно за даними банку", value: captureMoney(available, event.currency)); Text(event.balanceAccount == accountID ? "Це довідкова сума, а не витрата." : "Це довідкова сума іншого або невизначеного рахунку. Для вибраного рахунку її не буде збережено.").font(.caption).foregroundStyle(event.balanceAccount == accountID ? Color.primary : Color.finamiWarning) }
                if !event.merchant.isEmpty {LabeledContent("Продавець",value:event.merchant)}
                if event.incoming && event.incomeHint == true { Text("Явний тип доходу розпізнано. Підтвердьте, що це не переказ власних коштів.").font(.caption).foregroundStyle(.secondary) }
                Picker("Тип",selection:$kind){ForEach(allowed){k in Text(k.title).tag(k)}}
                if duplicate {
                    Text(repeated ? "Такий самий текст повідомлення вже оброблено. Повтор не змінить баланс автоматично." : "Перевір схожі записи. Ту саму витрату можна пов’язати зі списанням на цьому рахунку.").foregroundStyle(Color.finamiWarning)
                    if !captureMasked {
                        ForEach(reviewCandidates) { candidate in matchRow(candidate) }
                    } else if !reviewCandidates.isEmpty {
                        Text("Приховано деталі схожих списань. Щоб зіставити покупку, відкрий суми в налаштуваннях приватності.").font(.caption)
                    }
                    Toggle("Це інша, окрема покупка", isOn: Binding(get: { separate }, set: { value in
                        accepted = value ? similar : []
                        acceptedRepeat = value && repeated
                    }))
                }
                if let o=s.capturedOperation(selectedEvent,kind:kind) {
                    if kind.isReportCategory {
                        categorySelection(automatic: o.category)
                        if category.isEmpty, let reason = s.categoryReason(event.merchant, kind: kind) { Text(reason).font(.caption).foregroundStyle(.secondary) }
                        if !event.merchant.isEmpty { Toggle("Запам’ятати категорію продавця", isOn: $remember) }
                    }
                    if kind == .receipt { Picker("У звітах", selection: $receiptTreatment) { ForEach(FinamiReceiptTreatment.unlinkedChoices) { Text($0.title).tag($0) } } }
                    if let rate=o.exchangeRate {LabeledContent("Курс UAH/USD (поточний)",value:captureMasked ? "••••" : rate);LabeledContent("Еквівалент",value:captureMoney(o.amount));Text("Після збереження можна виправити курс у редакторі операції.").font(.caption)}
                }
                else if complete && !accountID.isEmpty {Text("Рахунок видалено, валюта не збігається або немає курсу. Перевірте рахунок і курс. За потреби внесіть платіж вручну.").foregroundStyle(Color.finamiWarning)}
                learningRows
                Button("Зберегти операцію"){confirm=true}.disabled(!complete || s.capturedOperation(selectedEvent,kind:kind)==nil || (duplicate && !separate))
                Button("Відхилити подію",role:.destructive){discard=true}
            }.accessibilityIdentifier("qa.capture.scroll").finamiSaving(saving).finamiPage().navigationTitle("Перевірка платежу").navigationBarTitleDisplayMode(.inline)
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("Закрити"){dismiss()}.disabled(saving)}}
                .interactiveDismissDisabled(saving)
                .onAppear(perform: prepare).onChange(of: kind) { value in category = hint?.kind == value ? hint?.category ?? "" : ""; receiptTreatment = .pending }.onChange(of: category) { value in if kind == .receipt { receiptTreatment = FinamiReceiptTreatment.suggestion(value) } }.onChange(of: accountID) { _ in
                    clearAccepted()
                    // 100 typed for a hryvnia account is not 100 dollars: the same digits are never moved to another currency.
                    if let typed = enteredCurrency, typed != selectedEvent.currency { enteredAmount = ""; enteredCurrency = nil }
                }
                .confirmationDialog("Пов’язати з наявною витратою?", isPresented: Binding(
                    get: { matchToConfirm != nil }, set: { if !$0 { matchToConfirm = nil } }
                ), titleVisibility: .visible, presenting: matchToConfirm) { saved in
                    Button("Пов’язати без нового списання") {
                        finish(FinamiCaptureAnswer(event: selectedEvent, operation: nil, bindCard: bindCard && event.walletKey != nil, matched: saved))
                    }
                    Button("Скасувати", role: .cancel) {}
                } message: { saved in
                    Text(saved.date.formatted(FinamiDateText.dayTime) + " · " + saved.sourceLabel + ". Подія зникне з Вхідних. Баланс залишиться тим самим.")
                }
                .confirmationDialog("Зберегти платіж?",isPresented:$confirm){Button("Зберегти", action: save)}
                .confirmationDialog("Відхилити без запису?",isPresented:$discard){Button("Відхилити",role:.destructive){finish(FinamiCaptureAnswer(event:event,operation:nil))}}
        }
    }
}
