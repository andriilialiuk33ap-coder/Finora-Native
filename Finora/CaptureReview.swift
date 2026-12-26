import SwiftUI
import UIKit

// Review of one captured bank event before it is saved (moved from AutomationView.swift).
struct CaptureReview: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.finamiLook) private var look
    @State private var moreOpen = false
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
    /// The answer just chosen in «Що це за гроші?». The type changes first and would clear the category.
    @State private var picked: FinamiIncomingChoice?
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
        kind = event.incoming ? (event.incomeHint == true ? .income : .unclassifiedCredit) : (event.clearPurchase || event.plainDebit == true || event.source == "Apple Pay") ? .expense : .unclassifiedDebit
        // A type that is not known yet is a question, so it is not folded. Money received has its question in the window itself.
        moreOpen = kind.needsReview && !incoming
        // A name that may be a person is remembered only when it is asked for.
        if event.shopGuessed == true { remember = false }
        guard let hint else { return }
        if needsDirection { chosenIncoming = hint.kind.incoming }
        if accountID.isEmpty && event.ambiguousCard != true { accountID = hint.account ?? "" }
        kind = hint.kind
        category = hint.category ?? ""
        moreOpen = kind.needsReview && !incoming
    }
    private func save() { save(accepting: accepted, repeated: acceptedRepeat) }
    private func save(accepting similar: Set<FinamiSimilarRecord>, repeated: Bool) {
        guard var o = s.capturedOperation(selectedEvent, kind: kind) else { return }
        if kind.isReportCategory && categories.contains(category) { o.category = category }
        if kind == .receipt { o.receiptTreatment = receiptTreatment }
        finish(FinamiCaptureAnswer(event: selectedEvent, operation: o, separate: similar, repeated: repeated,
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
    private func removeCharge(_ charge: Operation) {
        guard !saving else { return }
        saving = s.removeCancelledCharge(charge, event: selectedEvent) { saved in
            saving = false
            if saved { dismiss() }
        }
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
    @State private var discard=false
    // What the person has called a different purchase. Anything else that is similar needs a new answer.
    @State private var accepted: Set<FinamiSimilarRecord> = []
    @State private var acceptedRepeat = false
    @State private var notTransfer = false
    @State private var chosenLeg: String?
    @State private var notRefund = false
    @State private var askRepeat = false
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
            if complete && FinamiCaptureAnswer.canMatch(selectedEvent, to: candidate) {
                Button("Це та сама операція") { matchToConfirm = candidate }
                    .buttonStyle(.bordered).accessibilityIdentifier("qa.capture.match." + candidate.id)
            }
        }
    }
    // The parts of the window.
    @ViewBuilder private var availableRow: some View {
        if let available = event.reportedAvailable { LabeledContent("Доступно за даними банку", value: captureMoney(available, event.currency)); Text(event.balanceAccount == accountID ? "Це довідкова сума, а не витрата." : "Це довідкова сума іншого або невизначеного рахунку. Для вибраного рахунку її не буде збережено.").font(.caption).foregroundStyle(event.balanceAccount == accountID ? Color.primary : Color.finamiWarning) }
    }
    @ViewBuilder private var incomeNote: some View {
        if event.incoming && event.incomeHint == true { Text("Явний тип доходу розпізнано. Підтвердьте, що це не переказ власних коштів.").font(.caption).foregroundStyle(.secondary) }
    }
    private var typePicker: some View {
        Picker("Тип",selection:$kind){ForEach(allowed){k in Text(k.title).tag(k)}}
    }
    @ViewBuilder private var receiptPicker: some View {
        if kind == .receipt { Picker("У звітах", selection: $receiptTreatment) { ForEach(FinamiReceiptTreatment.unlinkedChoices) { Text($0.title).tag($0) } } }
    }
    @ViewBuilder private func rateRows(_ o: Operation) -> some View {
        if let rate=o.exchangeRate {LabeledContent("Курс UAH/USD (поточний)",value:captureMasked ? "••••" : rate);LabeledContent("Еквівалент",value:captureMoney(o.amount));Text("Після збереження можна виправити курс у редакторі операції.").font(.caption)}
    }
    @ViewBuilder private var missingNote: some View {
        if complete && !accountID.isEmpty {Text("Рахунок видалено, валюта не збігається або немає курсу. Перевірте рахунок і курс. За потреби внесіть платіж вручну.").foregroundStyle(Color.finamiWarning)}
    }
    private var hiddenNote: some View {
        Text("Приховано деталі схожих списань. Щоб зіставити покупку, відкрий суми в налаштуваннях приватності.").font(.caption)
    }
    private func repeatText(_ repeated: Bool) -> String { repeated ? "Такий самий текст повідомлення вже оброблено. Повтор не змінить баланс автоматично." : "Перевір схожі записи. Ту саму витрату можна пов’язати зі списанням на цьому рахунку." }

    /// ПП3 (owner, 2026-12-23): the purchase, then the question when something similar is already written, then what is ready.
    private func lookForm(_ candidates: [Operation], similar: Set<FinamiSimilarRecord>, repeated: Bool, duplicate: Bool, separate: Bool) -> some View {
        let operation = s.capturedOperation(selectedEvent, kind: kind)
        let missing = finamiCaptureBlock(unanswered: duplicate && !separate, direction: !needsDirection || chosenIncoming != nil,
                                         amount: !needsAmount || enteredMinor != nil, account: !accountID.isEmpty, ready: operation != nil)
        // «Зберегти» asks the open question itself instead of staying silent.
        let asks = duplicate && !separate && operation != nil && complete && !accountID.isEmpty
        let same = candidates.first { FinamiCaptureAnswer.canMatch(selectedEvent, to: $0) }
        return FinamiForm {
            Section {
                FinamiLookPair(needsAmount ? "" : captureMasked ? "••••" : (incoming ? "+" : "−") + s.visibleMoney(event.minor, selectedEvent.currency), weight: .bold) {
                    Text(event.merchant.isEmpty ? "Без назви" : event.merchant)
                }.font(.title3)
                Text(event.date.formatted(FinamiDateText.dayTime) + " · " + event.source).font(.footnote).foregroundStyle(look.muted)
                if needsAmount { amountRow }
                directionRow
            }
            cancelledQuestion
            refundQuestion
            transferQuestion
            if duplicate && event.cancelled != true { question(candidates, similar: similar, repeated: repeated, separate: separate) }
            Section {
                ready(!accountID.isEmpty) {
                    FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.capture.account", accounts: accountChoices, selection: $accountID, allowEmpty: true, showsBalances: false)
                }
                if accountID.isEmpty { Text("Рахунок не визначено однозначно. Вибери його вручну.").font(.caption).foregroundStyle(Color.finamiWarning) }
                if event.cancelled == true {
                    EmptyView()
                } else if incoming {
                    FinamiIncomingMenu(selected: incomingChoice(operation)) { choice in
                        picked = choice
                        if kind == choice.kind { category = choice.category } else { kind = choice.kind }
                    }
                    if !captureMasked, let order = finamiSavedOrder(accountID, near: event.date, in: s.db.operations), !s.operationAmountsMasked(order) {
                        Text("Поруч уже записано «\(order.note)» на \(s.visibleMoney(order.sourceMinor ?? order.amount, event.currency)). Якщо це його частина, відхили подію, щоб гроші не порахувались двічі.").font(.caption).foregroundStyle(look.warning)
                    }
                } else if let operation, kind.isReportCategory {
                    ready(!(category.isEmpty ? operation.category : category).hasPrefix("Без категорії")) { categorySelection(automatic: operation.category) }
                    if category.isEmpty, let reason = s.categoryReason(event.merchant, kind: kind) { Text(reason).font(.caption).foregroundStyle(look.muted) }
                }
                if event.cancelled != true {
                    if operation != nil { receiptPicker } else { missingNote }
                    suggestionRow
                }
            }
            if event.cancelled != true { Section {
                DisclosureGroup(isExpanded: $moreOpen) {
                    typePicker
                    incomeNote
                    if kind.isReportCategory && !event.merchant.isEmpty { Toggle("Запам’ятати категорію продавця", isOn: $remember) }
                    learningRows
                    if let operation { rateRows(operation) }
                    availableRow
                } label: { LabeledContent("Тип і додаткове", value: kind.title) }.accessibilityIdentifier("qa.capture.more")
            } }
            Section { Button("Відхилити подію", role: .destructive) { discard = true } }
        }.accessibilityIdentifier("qa.capture.scroll")
        .confirmationDialog("Схожа операція вже записана", isPresented: $askRepeat, titleVisibility: .visible) {
            if let same { Button("Це повтор, не записувати") { finish(FinamiCaptureAnswer(event: selectedEvent, operation: nil, bindCard: bindCard && event.walletKey != nil, matched: same)) } }
            else { Button("Це повтор, не записувати") { finish(FinamiCaptureAnswer(event: event, operation: nil)) } }
            Button("Це інша операція, зберегти") { accepted = similar; acceptedRepeat = repeated; save(accepting: similar, repeated: repeated) }
            Button("Скасувати", role: .cancel) {}
        } message: { Text("Повтор не змінить залишок рахунку, а подія зникне з «Вхідних».") }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The window itself is the check, so one touch saves and no second question comes out from the top.
            if event.cancelled != true { FinamiSaveBar(sum: captureMasked ? "••••" : (incoming ? "+" : "−") + s.visibleMoney(selectedEvent.minor, selectedEvent.currency),
                          detail: [kind.isReportCategory ? (category.isEmpty ? operation?.category ?? "" : category) : kind.title, accountID.isEmpty ? "" : s.accountName(accountID)].filter { !$0.isEmpty }.joined(separator: " · "),
                          ready: missing == nil || asks, missing: asks ? nil : missing, saving: saving) { if asks { askRepeat = true } else { save() } } }
        }
    }
    private func incomingChoice(_ operation: Operation?) -> FinamiIncomingChoice? {
        if kind.needsReview { return picked?.kind == kind ? picked : nil }
        guard kind.isReportCategory, kind != .refund else { return FinamiIncomingChoice(kind: kind) }
        let name = category.isEmpty ? operation?.category ?? "" : category
        return name.isEmpty || name == "Без категорії" ? nil : FinamiIncomingChoice(kind: kind, category: name)
    }
    private func ready<Row: View>(_ done: Bool, @ViewBuilder row: () -> Row) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? look.positive : look.muted).accessibilityHidden(true)
            row()
        }
    }
    private func answerButton(_ title: String, _ detail: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) { Text(title); Text(detail).font(.caption) }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.borderedProminent).accessibilityIdentifier(id)
    }
    private func described(_ o: Operation) -> String { finamiOperationTitle(o, accounts: s.db.accounts) + " · " + o.date.formatted(FinamiDateText.dayTime) }
    /// The money of a recorded debit was given back, as after a cancelled taxi. A cancellation is never a payment itself.
    @ViewBuilder private var cancelledQuestion: some View {
        if event.cancelled == true {
            let charges = FinamiCaptureBatch.cancelledCharges(selectedEvent, in: s.db)
            Section {
                Label(charges.isEmpty ? "Платіж скасовано" : "Списання скасовано?", systemImage: "arrow.uturn.backward").font(.headline)
                Text(charges.isEmpty ? "Відповідного списання ще немає. Подія почекає на нього. Якщо воно не потрібне, відхили подію."
                     : "Обране списання зникне з витрат. Доходу не буде. Щоб вирішити пізніше, просто закрий вікно.").font(.caption).foregroundStyle(look.muted)
                ForEach(charges) { charge in
                    answerButton("Так, прибрати списання", described(charge), "qa.capture.cancelled." + charge.id) { removeCharge(charge) }
                    if finamiShopsDiffer(event.merchant, charge.note) { Text("Назви магазинів різні. Перевір, чи це те саме замовлення.").font(.caption).foregroundStyle(Color.finamiWarning) }
                }
                if !charges.isEmpty {
                    Button { finish(FinamiCaptureAnswer(event: event, operation: nil)) } label: { Text("Ні, лишити списання").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(.bordered).accessibilityIdentifier("qa.capture.notCancelled")
                }
            }
        }
    }
    /// The return of a real purchase. Both records stay.
    @ViewBuilder private var refundQuestion: some View {
        let purchases = notRefund ? [] : FinamiCaptureBatch.returnedPurchases(selectedEvent, in: s.db)
        if !purchases.isEmpty {
            Section {
                Label("Це повернення за покупку?", systemImage: "arrow.uturn.backward").font(.headline)
                Text("Обидва записи лишаться. Покупка коштуватиме менше, а повернення не стане доходом.").font(.caption).foregroundStyle(look.muted)
                ForEach(purchases) { purchase in
                    answerButton("Так, за цю покупку", described(purchase), "qa.capture.refund." + purchase.id) {
                        guard !saving else { return }
                        saving = s.refundPurchase(purchase, event: selectedEvent) { saved in
                            saving = false
                            if saved { dismiss() }
                        }
                    }
                }
                Button { notRefund = true } label: { Text("Ні").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.bordered).accessibilityIdentifier("qa.capture.notRefund")
            }
        }
    }
    private func transferLeg(_ leg: Operation, chosen: Bool) -> some View {
        let own = s.accountName(accountID), far = s.accountName(leg.account)
        let amount = captureMasked || s.operationAmountsMasked(leg) ? "••••" : s.visibleMoney(leg.amount)
        return HStack(spacing: 10) {
            Image(systemName: chosen ? "checkmark.circle.fill" : "circle").foregroundStyle(chosen ? look.positive : look.muted).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(incoming ? far + " → " + own : own + " → " + far).font(.subheadline.weight(.semibold))
                    .accessibilityLabel("З рахунку " + (incoming ? far : own) + " на рахунок " + (incoming ? own : far))
                Text(finamiOperationTitle(leg, accounts: s.db.accounts) + " · " + leg.date.formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(look.muted)
            }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Text(amount).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    /// The same sum on another own account at nearly the same time. «Ні» only closes the question.
    @ViewBuilder private var transferQuestion: some View {
        // ПС3: every record that fits, as «з рахунку → на рахунок». The only one is chosen already; one more tap confirms it.
        let legs = notTransfer ? [] : FinamiCaptureBatch.ownTransferLegs(selectedEvent, in: s.db)
        if !legs.isEmpty {
            let leg = legs.count == 1 ? legs[0] : legs.first { $0.id == chosenLeg }
            Section {
                Label("Це переказ між своїми?", systemImage: "arrow.left.arrow.right").font(.headline)
                Text("Така сама сума щойно пройшла на іншому твоєму рахунку. Якщо це переказ, два записи стануть одним, і він не потрапить ні у витрати, ні в доходи.")
                    .font(.caption).foregroundStyle(look.muted)
                ForEach(legs) { one in
                    Button { chosenLeg = one.id } label: { transferLeg(one, chosen: one.id == leg?.id) }
                        .buttonStyle(.plain).accessibilityAddTraits(one.id == leg?.id ? .isSelected : []).accessibilityIdentifier("qa.capture.transfer.leg." + one.id)
                }
                Button { if let leg { finish(FinamiCaptureAnswer(event: selectedEvent, operation: nil, ownTransfer: leg)) } } label: { Text("Так, це переказ").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.borderedProminent).disabled(leg == nil).accessibilityIdentifier("qa.capture.transfer")
                Button { notTransfer = true } label: { Text(legs.count == 1 ? "Ні" : "Жоден із цих").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.bordered).accessibilityIdentifier("qa.capture.notTransfer")
            }
        }
    }
    private func question(_ candidates: [Operation], similar: Set<FinamiSimilarRecord>, repeated: Bool, separate: Bool) -> some View {
        Section {
            if separate {
                HStack {
                    Label("Це інша, окрема операція", systemImage: "checkmark.circle.fill").foregroundStyle(look.positive)
                    Spacer(minLength: 8)
                    Button("Змінити") { clearAccepted() }.buttonStyle(.borderless)
                }
            } else {
                Label(candidates.isEmpty ? "Це повідомлення вже було" : "Схожа операція вже є", systemImage: "exclamationmark.circle").font(.headline).foregroundStyle(look.warning)
                Text(repeatText(repeated)).font(.caption).foregroundStyle(look.muted)
                if !captureMasked { ForEach(candidates) { matchRow($0) } } else if !candidates.isEmpty { hiddenNote }
                Button { accepted = similar; acceptedRepeat = repeated } label: { Text("Інша операція").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.bordered).accessibilityIdentifier("qa.capture.separate")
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
            lookForm(reviewCandidates, similar: similar, repeated: repeated, duplicate: duplicate, separate: separate).finamiSaving(saving).finamiPage().navigationTitle("Перевірка платежу").navigationBarTitleDisplayMode(.inline)
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("Закрити"){dismiss()}.disabled(saving)}}
                .interactiveDismissDisabled(saving)
                .onAppear(perform: prepare).onChange(of: kind) { value in
                    if let picked, picked.kind == value { category = picked.category }
                    else { picked = nil; category = hint?.kind == value ? hint?.category ?? "" : "" }
                    receiptTreatment = kind == .receipt ? FinamiReceiptTreatment.suggestion(category) : .pending
                }.onChange(of: category) { value in if kind == .receipt { receiptTreatment = FinamiReceiptTreatment.suggestion(value) } }.onChange(of: accountID) { _ in
                    clearAccepted()
                    // 100 typed for a hryvnia account is not 100 dollars: the same digits are never moved to another currency.
                    if let typed = enteredCurrency, typed != selectedEvent.currency { enteredAmount = ""; enteredCurrency = nil }
                }
                .confirmationDialog("Це та сама операція?", isPresented: Binding(
                    get: { matchToConfirm != nil }, set: { if !$0 { matchToConfirm = nil } }
                ), titleVisibility: .visible, presenting: matchToConfirm) { saved in
                    Button("Так, не записувати вдруге") {
                        finish(FinamiCaptureAnswer(event: selectedEvent, operation: nil, bindCard: bindCard && event.walletKey != nil, matched: saved))
                    }
                    Button("Скасувати", role: .cancel) {}
                } message: { saved in
                    Text(saved.date.formatted(FinamiDateText.dayTime) + " · " + saved.sourceLabel + ". Подія зникне з Вхідних. Баланс залишиться тим самим.")
                }
                .confirmationDialog("Відхилити без запису?",isPresented:$discard){Button("Відхилити",role:.destructive){finish(FinamiCaptureAnswer(event:event,operation:nil))}}
        }
    }
}
