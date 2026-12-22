import SwiftUI
import PhotosUI
import UIKit

extension Store {
    /// Store keeps the result until a schedule changes.
    func makeUpcomingPayments() -> [FinamiPayment] { finamiUpcomingPayments(db) }
    /// The one list of unpaid dates behind the monthly total, planning and future obligations. Missed dates keep their own
    /// date and are never treated as paid. nil when any schedule cannot be calculated completely.
    func duePayments(before end: Date, currency: String? = nil) -> [FinamiDuePayment]? {
        var result: [FinamiDuePayment] = []
        for payment in upcomingPayments where payment.amount > 0 && (currency == nil || payment.currency == currency) {
            guard FinamiRecurrence.valid(payment.firstDate) else { return nil }
            guard payment.firstDate < end else { continue }
            guard let rows = payment.occurrences(in: DateInterval(start: payment.firstDate, end: end)) else { return nil }
            result += rows.filter { $0.amount > 0 }.map { FinamiDuePayment(payment: payment, occurrence: $0) }
            guard result.count <= 100_000 else { return nil }
        }
        return result
    }
    func dueThisMonth(currency: String, now: Date = Date()) -> FinamiDueTotals? {
        guard let end = Calendar.current.dateInterval(of: .month, for: now)?.end, let due = duePayments(before: end, currency: currency) else { return nil }
        return FinamiDueTotals(due.map(\.occurrence), today: Calendar.current.startOfDay(for: now))
    }
    func scheduledThisMonth(currency: String, now: Date = Date()) -> Int64? { dueThisMonth(currency: currency, now: now)?.planned }
    /// Confirming and undoing are commands, so they also wait for another save. See finamiConfirmPayment.
    func canUndoObligationPayment(_ id: String) -> Bool { finamiUndoablePayment(id, in: db) != nil }
}
// END_PAYMENT_STORE_CORE
extension Store {
    func paidRecordMasked(_ record: FinamiPaidRecord) -> Bool {
        if paymentMasked(record.paymentID) || accountMasked(record.accountID) { return true }
        guard let id = record.operationID else { return false }
        if privacyPolicy.maskedOperations.contains(id) { return true }
        guard !privacyPolicy.maskedAccounts.isEmpty else { return false }
        guard let operation = db.operations.first(where: { $0.id == id }) else { return true }
        return operationAmountsMasked(operation)
    }
    func paidRecordAmount(_ record: FinamiPaidRecord, masked: Bool) -> String {
        masked || paidRecordMasked(record) ? "••••" : visibleMoney(record.amount, record.currency)
    }
}

struct FinamiPaymentCard:View {
    @EnvironmentObject var s:Store
    @Environment(\.finamiMask) private var masked
    private var hidePayment: Bool { masked || !FinamiWidgetPrivacyPolicy.showsPayment(subscription: payment.subscription, id: payment.id, hiddenSubscriptions: s.db.preferences?.designHiddenSubscriptions ?? []) }
    var payment:FinamiPayment
    var showRemaining = true
    var showDate = true
    var showImage = true
    var dashboardSize: DashboardSize? = nil
    var body:some View { VStack(alignment:.leading,spacing:dashboardSize == .small ? 5 : dashboardSize == .large ? 16 : 10) {
        HStack(alignment:.top) { VStack(alignment:.leading,spacing:5) { Text(payment.kind).font(.caption).foregroundStyle(.secondary);Text(payment.name).font(.headline).fixedSize(horizontal:false,vertical:true) };Spacer(minLength:8);if showImage && dashboardSize != .small { if let data=s.db.paymentPhotos?[payment.id],let image=FinamiImageCache.shared.image(data) {Image(uiImage:image).resizable().scaledToFill().frame(width:62,height:62).clipShape(RoundedRectangle(cornerRadius:14)).accessibilityHidden(true)}else{FinamiBrandTile(name:payment.name,icon:payment.subscription ? "repeat" : "creditcard.fill",tint:.indigo,side:62,paymentStyle:true)} } }
        if let loan=s.db.obligations.first(where:{$0.id==payment.id}) {
            if s.db.preferences?.modernPaymentTotal != false { LabeledContent("Загальна сума",value:hidePayment ? "••••" : s.visibleMoney(loan.target,payment.currency)).font(.caption) }
            if s.db.preferences?.modernPaymentMonthly != false && loan.monthly > 0 { LabeledContent(loan.confirmedSchedule == nil ? "Щомісячний платіж" : "Регулярний внесок (довідково)",value:hidePayment ? "••••" : s.visibleMoney(loan.monthly,payment.currency)).font(.caption) }
        }
        Text("До сплати").font(.caption).foregroundStyle(.secondary)
        Text(hidePayment ? "••••" : s.visibleMoney(payment.amount,payment.currency)).accessibilityIdentifier("qa.payment.amount").font(dashboardSize == .small ? .title3.bold() : dashboardSize == .medium ? .title.bold() : .largeTitle.bold()).monospacedDigit().fixedSize(horizontal:false,vertical:true)
        if showDate { Label(payment.date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier:"uk_UA"))),systemImage:"calendar").foregroundStyle(payment.overdue ? Color.orange : Color.secondary) }
        if payment.overdue {Label("Прострочено",systemImage:"exclamationmark.circle").font(.caption).foregroundStyle(.orange)}
        if showRemaining, let remaining=payment.remaining {FinamiMetric(title:"Залишок",value:hidePayment ? "••••" : s.visibleMoney(remaining,payment.currency))}
        HStack {Text("Деталі платежу").font(.subheadline.weight(.medium));Spacer();Image(systemName:"chevron.right")}.foregroundStyle(.tint)
    }.padding(dashboardSize == .small ? 6 : dashboardSize == .large ? 20 : 14).frame(maxWidth:.infinity,alignment:.leading).modifier(FinamiCardStyle(tint:.indigo)) }
}
struct FinamiMonthPayments:View {
    @EnvironmentObject var s:Store
    @Environment(\.finamiMask) private var masked
    var dashboardSize: DashboardSize? = nil
    private var privateTotal: Bool { masked || s.aggregatesMasked }
    var body:some View { VStack(alignment:.leading,spacing:dashboardSize == .small ? 4 : dashboardSize == .large ? 12 : 8) {if dashboardSize != .small { Text("Заплановано до кінця місяця").font(.headline) };ForEach(["UAH","USD"],id:\.self) { currency in let total=s.scheduledThisMonth(currency:currency); if total != 0 || currency=="UAH" {Text(privateTotal ? "••••" : total.map{s.visibleMoney($0,currency)} ?? "Перевір графіки").font(dashboardSize == .small ? .title3.bold() : dashboardSize == .large ? .largeTitle.bold() : .title.bold()).monospacedDigit()} };if dashboardSize != .small { Text("Прогноз за графіком; прострочені платежі показано окремо.").font(.caption).foregroundStyle(.secondary) } }.padding(dashboardSize == .small ? 6 : dashboardSize == .large ? 20 : 14).frame(maxWidth:.infinity,alignment:.leading).modifier(FinamiCardStyle(tint:.indigo)) }
}
struct FinamiPaymentDetails:View {
    @Environment(\.finamiMask) private var maskAmounts
    @EnvironmentObject var s:Store; @Environment(\.dismiss) var dismiss
    private let opened: FinamiPayment
    // Edited on this screen too, so it always shows the saved payment.
    private var payment: FinamiPayment { s.upcomingPayments.first { $0.id == opened.id && $0.subscription == opened.subscription } ?? opened }
    init(payment: FinamiPayment) { opened = payment }
    private var hidePayment: Bool { maskAmounts || s.privateAmounts || !FinamiWidgetPrivacyPolicy.showsPayment(subscription: payment.subscription, id: payment.id, hiddenSubscriptions: s.db.preferences?.designHiddenSubscriptions ?? []) }
    @State private var photo:PhotosPickerItem?
    // A copy for the confirmation. It must not change while a person is looking at it.
    @State private var checkout: FinamiPayment?
    @State private var paymentSaved=false
    @State private var archiveInstallment: Obligation?
    @State private var photoLoading=false
    @State private var historyOperation: Operation?
    @State private var editSubscription: SubscriptionRecord?
    @State private var editObligation: Obligation?
    var body:some View { NavigationStack { FinamiForm {
        Section {FinamiPaymentCard(payment:payment).environment(\.finamiMask, hidePayment)}
        if let facts = s.db.obligations.first(where: { $0.id == payment.id })?.bankContractSnapshot {
            FinamiBankFactsView(facts: facts, masked: hidePayment)
        }
        Section("Керування") {
            Button {checkout=payment} label: { Label("Сплатив з картки / рахунку", systemImage:"creditcard.fill") }.accessibilityIdentifier("qa.payment.pay")
            if payment.subscription,let r=s.db.subscriptions?.first(where:{$0.id==payment.id}) {Button("Редагувати підписку") {editSubscription=r}}
            else if let o=s.db.obligations.first(where:{$0.id==payment.id}) {Button("Редагувати платіж / дату") {editObligation=o}}
            PhotosPicker(selection:$photo,matching:.images) {Label("Вибрати фотографію",systemImage:"photo")}.disabled(photoLoading)
            if photoLoading { ProgressView("Обробка фото…") }
            if s.db.paymentPhotos?[payment.id] != nil {Button("Видалити фотографію",role:.destructive){s.change{$0.paymentPhotos?.removeValue(forKey:payment.id)}}}
            if !payment.subscription, let contract = s.db.obligations.first(where: { $0.id == payment.id && $0.kind == .installment }) {
                Button("Видалити розстрочку", role: .destructive) { archiveInstallment = contract }
                    .accessibilityIdentifier("qa.installment.archive.details")
            }
        }
        if !(s.db.paidRecords ?? []).filter({$0.paymentID == payment.id}).isEmpty {
            Section("Історія оплат") {
                ForEach((s.db.paidRecords ?? []).filter{$0.paymentID == payment.id}.sorted{$0.paidDate > $1.paidDate}) { record in
                    VStack(alignment:.leading, spacing:4) { Text(s.paidRecordAmount(record, masked: hidePayment)).accessibilityIdentifier("qa.payment.history.amount." + record.id).bold(); Text(record.paidDate.formatted(FinamiDateText.day) + " · " + (record.accountID.map{s.accountName($0)} ?? "Без списання")).font(.caption); if let id = record.operationID {
                        if let op=s.db.operations.first(where:{$0.id == id}) { Button("Відкрити списання") { historyOperation=op } }
                        else { Text("Пов’язану операцію видалено").font(.caption).foregroundStyle(.orange) }
                    } }
                }
            }
        }
        Section("Нагадування") {
            ForEach((s.db.reminders ?? []).filter{$0.linkedID==payment.id}) {r in NavigationLink {ReminderEditor(.saved(r))} label:{Label(r.date.formatted(FinamiDateText.dayTime),systemImage:r.enabled ? "bell.fill" : "bell.slash")}}
            .onDelete { offsets in let all=(s.db.reminders ?? []).filter{$0.linkedID==payment.id};s.perform(.removeReminders(offsets.map{all[$0]})) }
            NavigationLink {ReminderEditor(.new(.init(title:payment.name,date:max(Date().addingTimeInterval(3600),payment.date.addingTimeInterval(-86400)),linkedID:payment.id,hideDetails:true)))} label:{Label("Додати нагадування",systemImage:"bell.badge")}
            Text("Можна створити кілька нагадувань із власними датою та часом.").font(.caption)
        }
    }.finamiPage().navigationTitle("Деталі платежу").toolbar{ToolbarItem(placement:.cancellationAction){Button("Готово"){dismiss()}}}.sheet(item:$checkout,onDismiss:{if paymentSaved {dismiss()}}) { FinamiPaymentCheckout(payment:$0,onComplete:{paymentSaved=true;checkout=nil}).environment(\.finamiMask, hidePayment) }
        .sheet(item:$historyOperation) { OpEditor(.saved($0)) }
        .sheet(item:$editSubscription) { SubscriptionEditor(.saved($0)).environment(\.finamiMask, hidePayment) }
        .sheet(item:$editObligation) { ObligationEditor(.saved($0)).environment(\.finamiMask, hidePayment) }
        .confirmationDialog("Прибрати розстрочку з активного плану?", isPresented: Binding(get: { archiveInstallment != nil }, set: { if !$0 { archiveInstallment = nil } }), titleVisibility: .visible, presenting: archiveInstallment) { contract in
            Button("Видалити в архів", role: .destructive) {
                s.perform(.removeObligation(contract.id, FinamiEditConflictGuard(saved: contract))) { removed in if removed { dismiss() } }
            }
            Button("Скасувати", role: .cancel) {}
        } message: { _ in Text("Банківські операції та історія сплати залишаться. Розстрочку можна відновити з архіву.") }
        .onChange(of:photo) { item in
            guard let item, !photoLoading else {return};photoLoading=true
            Task { @MainActor in
                defer { photoLoading=false;photo=nil }
                guard let data=try? await item.loadTransferable(type:Data.self),
                      let jpeg=await Task.detached(priority:.userInitiated, operation:{finamiThumbnailJPEG(data,maxPixels:800)}).value else {s.error="Не вдалося обробити фото.";return}
                s.change { d in var all=d.paymentPhotos ?? [:];all[payment.id]=jpeg;d.paymentPhotos=all }
            }
        }
    } }
}

/// The same words wherever a debit may already be part of the paid amount.
enum FinamiCountedText {
    static let notCounted = "Ця оплата ще не врахована"
    static let detail = "Це списання може вже входити до сплаченої суми. Увімкни перемикач, лише якщо потрібно зарахувати нову оплату."
}
/// A debit of a payment that was only marked as paid. The same question in the payment sheet and in the operation.
struct FinamiMarkedQuestion: View {
    let found: [FinamiPaidRecord]
    let amount: String
    @Binding var answer: FinamiMarkedAnswer?
    @State private var showsAll = false
    /// The chosen payment was changed or got another debit meanwhile, e.g. in a second window.
    private var stale: Bool {
        guard case .same? = answer else { return false }
        return !finamiMarkedSettled(answer, found)
    }
    private var question: String {
        guard found.count == 1, let record = found.first else { return "Уже позначено сплаченими кілька оплат по \(amount). Яка з них ця?" }
        return "Оплату \(amount) за \(record.scheduledDate.formatted(FinamiDateText.day)) уже позначено сплаченою. Це та сама оплата?"
    }
    private func same(_ record: FinamiPaidRecord) -> String {
        found.count == 1 ? "Це та сама оплата" : "За \(record.scheduledDate.formatted(FinamiDateText.day)), позначено \(record.paidDate.formatted(FinamiDateText.day))"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if stale {
                Text("Вибрану позначену оплату вже змінено або пов’язано з іншим списанням. Вибери ще раз.").font(.caption).foregroundStyle(.orange).accessibilityIdentifier("qa.marked.stale")
            }
            if !found.isEmpty {
                Text(question).font(.subheadline.weight(.medium))
                ForEach(showsAll ? found : Array(found.prefix(3))) { record in choice(same(record), .same(FinamiSimilarRecord(record)), id: "qa.marked.same." + record.id) }
                if !showsAll && found.count > 3 {
                    Button("Показати ще \(found.count - 3)") { showsAll = true }.buttonStyle(.borderless).accessibilityIdentifier("qa.marked.more")
                }
            }
            choice("Це інша оплата", .different(Set(found.map { FinamiSimilarRecord($0) })), id: "qa.marked.different")
            Text("Та сама: списання додасться до позначеної оплати, борг і дата не зміняться. Інша: зарахується ще один платіж.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func choice(_ title: String, _ value: FinamiMarkedAnswer, id: String) -> some View {
        let chosen = answer == value
        return Button { answer = value } label: {
            Label(title, systemImage: chosen ? "checkmark.circle.fill" : "circle").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }.buttonStyle(.borderless).accessibilityIdentifier(id).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
/// The same words wherever a debit can belong to a payment that was already written by hand.
enum FinamiUnlinkedText {
    static func question(_ found: [SubscriptionPayment], amount: String) -> String {
        guard found.count == 1, let entry = found.first else { return "Уже записано кілька оплат по \(amount). Яка з них ця?" }
        return "\(entry.date.formatted(FinamiDateText.day)) вже записано оплату \(amount). Це та сама оплата?"
    }
    static func same(_ entry: SubscriptionPayment, of count: Int) -> String {
        count == 1 ? "Це та сама оплата" : "За \(entry.date.formatted(FinamiDateText.day)), період до \(entry.through.formatted(FinamiDateText.day))"
    }
    static let different = "Це інша оплата"
    static func result(next: Date, after: Date?) -> String {
        let kept = "Та сама: наступна оплата залишиться \(next.formatted(FinamiDateText.day))."
        return after.map { kept + " Інша: закриється ще один період, наступна оплата буде \($0.formatted(FinamiDateText.day))." } ?? kept
    }
    static func after(_ payment: FinamiPayment) -> Date? {
        FinamiRecurrence.nextDue(after: payment.date, adding: payment.component, step: payment.step, day: payment.agreedDay)
    }
}
/// The question inside a form. The answer is kept only while it fits what is on the screen.
struct FinamiUnlinkedQuestion: View {
    let found: [SubscriptionPayment]
    let amount: String
    let next: Date
    let after: Date?
    @Binding var answer: FinamiUnlinkedAnswer?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FinamiUnlinkedText.question(found, amount: amount)).font(.subheadline.weight(.medium))
            ForEach(found) { entry in
                choice(FinamiUnlinkedText.same(entry, of: found.count), .same(entry), id: "qa.unlinked.same." + entry.id)
            }
            choice(FinamiUnlinkedText.different, .different(found), id: "qa.unlinked.different")
            Text(FinamiUnlinkedText.result(next: next, after: after)).font(.caption).foregroundStyle(.secondary)
        }
    }
    private func choice(_ title: String, _ value: FinamiUnlinkedAnswer, id: String) -> some View {
        let chosen = answer == value
        return Button { answer = value } label: {
            Label(title, systemImage: chosen ? "checkmark.circle.fill" : "circle").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }.buttonStyle(.borderless).accessibilityIdentifier(id).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct FinamiPaymentCheckout: View {
    @Environment(\.finamiMask) private var masked
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let payment: FinamiPayment
    /// Opened as an early repayment: the whole remainder is already in the field (never when amounts are hidden).
    var early = false
    let onComplete: () -> Void
    @State private var prepared = false
    @State private var accountID = ""
    @State private var selectedMode = ""
    // Exactly as it was chosen. If it changes later, it has to be chosen again.
    @State private var chosen: Operation?
    @State private var paidDate = Date()
    @State private var paymentKind = Kind.creditRepayment
    // The similar records that the person has called different payments.
    @State private var accepted: Set<FinamiSimilarRecord> = []
    // The answer about payments of this contract that were only marked as paid.
    @State private var markedAnswer: FinamiMarkedAnswer?
    @State private var saving = false
    @State private var enteredAmount = ""
    /// The remainder the app put in the field itself. Anything typed makes the field the person's own again.
    @State private var filledAmount: String?
    @State private var searchDays = 7
    @State private var openedOperation: Operation?
    // Payments written by hand that can be this one. Filled when the person confirms, for the question about them.
    @State private var unlinked: [SubscriptionPayment] = []
    @State private var askingUnlinked = false
    private var recentPayments: [FinamiPaidRecord] {
        guard payment.subscription else { return [] }
        return s.paymentLookup.recent(paymentID:payment.id, currency:payment.currency, amount:amount, date:paidDate)
    }
    private var usedOperations: [Operation] {
        s.paymentLookup.matches(account:accountID, currency:payment.currency, amount:amount, date:paidDate, used:true, searchDays:searchDays)
    }
    private func paymentName(_ id: String) -> String {
        s.db.subscriptions?.first(where:{$0.id == id})?.name ?? s.db.obligations.first(where:{$0.id == id})?.name ?? "Платіж з історії"
    }
    private var hidePayment: Bool { masked || s.paymentMasked(payment.id) || s.accountMasked(accountID) }
    /// The field still holds the remainder the app filled in. It is hidden once amounts are, e.g. after choosing a hidden account.
    private var amountFilledByApp: Bool { filledAmount != nil && filledAmount == enteredAmount }
    private func displayedAmount(_ amount: Int64, currency: String, account: String?, operation: Operation? = nil, linkedID: String? = nil) -> String {
        if hidePayment || s.accountMasked(account) { return "••••" }
        if let linkedID, s.paymentMasked(linkedID) { return "••••" }
        if let operation, s.operationAmountsMasked(operation) { return "••••" }
        return s.visibleMoney(amount,currency)
    }
    // Everything that looks like this payment now.
    private var similar: Set<FinamiSimilarRecord> {
        let operations = mode == .newOperation ? candidates : []
        // A payment only marked as paid is asked about when the payment is confirmed (same or different), as finamiConfirmPayment does.
        let asked = payment.subscription ? finamiAskedMarkedRecords(subscription: payment.id, currency: payment.currency, amount: amount, date: paidDate, in: s.db) : []
        return Set(recentPayments.filter { !asked.contains($0.id) }.map { FinamiSimilarRecord($0) }).union(operations.map { FinamiSimilarRecord($0) })
    }
    private var selected: Operation? { chosen.flatMap { candidates.contains($0) ? $0 : nil } }
    /// A debit that the editor of this contract may have counted already. Nothing is linked before the answer.
    private var maybeCounted: FinamiSimilarRecord? {
        guard !sameAsMarked, mode == .existing, let selected, finamiMaybeCounted(selected, for: payment, in: s.db) else { return nil }
        return FinamiSimilarRecord(selected)
    }
    /// Payments only marked as paid that this debit can belong to.
    private var markedPayments: [FinamiPaidRecord] {
        guard !payment.subscription, mode != .markOnly, let date = mode == .existing ? selected?.date : paidDate else { return [] }
        return finamiMarkedPayments(payment.id, currency: payment.currency, amount: amount, date: date, records: s.db.paidRecords ?? [])
    }
    private var markedSettled: Bool {
        finamiMarkedSettled(markedAnswer, markedPayments)
    }
    private var sameAsMarked: Bool {
        guard case .same? = markedAnswer else { return false }
        return markedSettled
    }
    @ViewBuilder private var markedQuestion: some View {
        let found = markedPayments
        if !found.isEmpty || !markedSettled { FinamiMarkedQuestion(found: found, amount: displayedAmount(amount, currency: payment.currency, account: accountID), answer: $markedAnswer) }
    }
    private var notCounted: Binding<Bool> {
        Binding(get: { maybeCounted.map { accepted.contains($0) } ?? false }, set: { value in accepted = value ? Set([maybeCounted].compactMap { $0 }) : [] })
    }
    @ViewBuilder private var countedQuestion: some View {
        if maybeCounted != nil {
            if let selected, finamiCanAttachHistory(selected, for: payment, in: s.db) {
                Button("Уже враховано — додати лише до історії") { confirm(alreadyCounted: true) }
                    .disabled(saving || notCounted.wrappedValue || !markedSettled)
                    .accessibilityIdentifier("qa.payment.historyOnly")
                Text("Сума боргу й дата наступної оплати залишаться без змін.").font(.caption)
            }
            Toggle(FinamiCountedText.notCounted, isOn: notCounted).accessibilityIdentifier("qa.payment.notCounted")
            Text(FinamiCountedText.detail).font(.caption).foregroundStyle(.orange)
        }
    }
    private var selection: Binding<String> {
        Binding(get: { selected?.id ?? "" }, set: { id in chosen = candidates.first(where: { $0.id == id }); markedAnswer = nil })
    }
    // It switches itself off when something new and similar appears.
    private var separate: Binding<Bool> {
        Binding(get: { !similar.isEmpty && similar.isSubset(of: accepted) }, set: { value in accepted = value ? similar : [] })
    }
    private func confirm(_ answer: FinamiUnlinkedAnswer? = nil, alreadyCounted: Bool = false) {
        guard !saving, let mode, valid || (alreadyCounted && mode == .existing && selected != nil && !notCounted.wrappedValue) else { return }
        if payment.subscription {
            let date = mode == .existing ? selected?.date ?? paidDate : paidDate
            let found = finamiUnlinkedPayments(subscription: payment.id, currency: payment.currency, amount: amount, date: date, in: s.db)
            if !found.isEmpty && answer?.settles(found) != true {
                unlinked = found
                askingUnlinked = true
                return
            }
            // It is in the history already, so there is nothing to save.
            if mode == .markOnly, case .same? = answer { dismiss(); return }
        }
        let request = FinamiPaymentRequest(payment: payment, mode: mode, paidDate: paidDate, accountID: accountID, existing: mode == .existing ? selected : nil,
                                           kind: paymentKind, amount: amount, searchDays: searchDays, separate: alreadyCounted ? [] : accepted, unlinked: answer, alreadyCounted: alreadyCounted,
                                           marked: markedAnswer)
        saving = s.perform(.confirmPayment(request)) { saved in
            saving = false
            if saved { onComplete() }
        }
    }

    private var confirmSection: some View {
        Section {
            Button("Підтвердити оплату") { confirm() }.disabled(!valid || saving).accessibilityIdentifier("qa.payment.confirm")
                .confirmationDialog(FinamiUnlinkedText.question(unlinked, amount: displayedAmount(amount, currency: payment.currency, account: nil)),
                                    isPresented: $askingUnlinked, titleVisibility: .visible) {
                    ForEach(unlinked) { entry in
                        Button(FinamiUnlinkedText.same(entry, of: unlinked.count)) { confirm(.same(entry)) }.accessibilityIdentifier("qa.payment.unlinked.same")
                    }
                    Button(FinamiUnlinkedText.different) { confirm(.different(unlinked)) }.accessibilityIdentifier("qa.payment.unlinked.different")
                    Button("Скасувати", role: .cancel) {}.accessibilityIdentifier("qa.payment.unlinked.cancel")
                } message: { Text(FinamiUnlinkedText.result(next: payment.date, after: FinamiUnlinkedText.after(payment))) }
            Text("Finami записує фактичну оплату в облік, але не здійснює банківський платіж.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var amount: Int64 { payment.kind == "Розстрочка" && !enteredAmount.isEmpty ? (finamiTypedMinor(enteredAmount) ?? 0) : payment.amount }
    private var mode: FinamiPaymentMode? { FinamiPaymentMode(rawValue:selectedMode) }
    private var accounts: [Account] { s.db.accounts.filter { $0.code == payment.currency } }
    private var candidates: [Operation] { s.paymentLookup.matches(account:accountID, currency:payment.currency, amount:amount, date:paidDate, used:false, searchDays:mode == .existing ? searchDays : 7) }
    private var valid: Bool {
        guard let mode,amount>0,amount <= (payment.remaining ?? payment.amount) else { return false }
        if payment.confirmedSchedule != nil && amount > payment.amount && amount != payment.remaining { return false }
        if mode == .markOnly { return similar.isSubset(of: accepted) }
        guard accounts.contains(where:{$0.id==accountID}) else { return false }
        guard markedSettled else { return false }
        if mode == .existing { return selected != nil && (maybeCounted == nil || notCounted.wrappedValue) }
        return (payment.currency != "USD" || s.currentRate != nil) && similar.isSubset(of: accepted)
    }
    var body: some View {
        NavigationStack { FinamiForm {
            Section { LabeledContent("Платіж",value:payment.name); LabeledContent("Плановий платіж",value:displayedAmount(payment.amount,currency:payment.currency,account:accountID)); if payment.kind == "Розстрочка" { if hidePayment && amountFilledByApp { LabeledContent("Фактично сплачено", value: "•••• · уся сума боргу").accessibilityElement(children: .ignore).accessibilityLabel("Фактично сплачено: уся сума боргу, сума прихована").accessibilityIdentifier("qa.payment.filledHidden"); Button("Ввести суму вручну") { enteredAmount = ""; filledAmount = nil } } else { FinamiField("Фактично сплачено (порожньо = планова сума)",text:$enteredAmount,keyboard:.decimalPad) }; Text(payment.confirmedSchedule == nil ? "Часткова оплата залишає поточну дату; дострокова оплата зменшує борг. Графік банку перевір окремо." : "Підтверджений графік: сплати частину внеску, поточний внесок або весь борг. Для іншої дострокової суми спочатку онови графік банку.").font(.caption) }; DatePicker("Дата оплати",selection:$paidDate,in:...Date(),displayedComponents:.date) }
            if payment.kind == "Розстрочка", let remaining = payment.remaining, remaining > 0, !hidePayment {
                Section("Залишок за договором") {
                    if amount <= 0 || amount > remaining {
                        Text("Вкажи суму від 0,01 до " + s.visibleMoney(remaining, payment.currency)).foregroundStyle(.orange)
                    } else if payment.confirmedSchedule != nil && amount > payment.amount && amount != remaining {
                        Text("Для такої суми спочатку онови графік банку.").foregroundStyle(.orange)
                    } else {
                        LabeledContent("Після сплати", value: s.visibleMoney(sameAsMarked ? remaining : remaining - amount, payment.currency))
                            .accessibilityIdentifier("qa.payment.preview")
                    }
                    if remaining != amount {
                        Button("Підставити всю суму боргу") { enteredAmount = amountText(remaining); filledAmount = enteredAmount }
                            .accessibilityIdentifier("qa.payment.fullAmount")
                    }
                    Text("Оцінка за даними Finami. Перед достроковим погашенням звір суму з банком.").font(.caption)
                }
            }
            if !recentPayments.isEmpty {
                Section("Уже записані оплати") {
                    ForEach(recentPayments) { record in
                        VStack(alignment:.leading,spacing:5) {
                            Label("Оплату вже записано",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                            LabeledContent("Фактична дата",value:record.paidDate.formatted(FinamiDateText.day))
                            LabeledContent("Сума",value:s.paidRecordAmount(record, masked: hidePayment))
                            LabeledContent("Період платежу",value:record.scheduledDate.formatted(FinamiDateText.day))
                            if let id=record.operationID, let operation=s.db.operations.first(where:{$0.id == id}) {
                                Button("Відкрити пов’язане списання") { openedOperation=operation }.accessibilityIdentifier("qa.payment.alreadyLinked")
                            } else { Text("Оплата вже є в історії графіка.").font(.caption) }
                        }
                    }
                    Text("Наступний платіж за графіком: " + payment.date.formatted(FinamiDateText.day) + ". Не записуй попередню оплату повторно.").font(.caption)
                    Button("Готово — оплату вже записано") { dismiss() }
                }
            }
            Section("Звідки сплачено") {
                Picker("Рахунок", selection:$accountID) { Text("Обрати рахунок").tag(""); ForEach(accounts) { a in Text(a.name + (a.lastFour.map { " ••" + $0 } ?? "")).tag(a.id) } }.accessibilityIdentifier("qa.payment.account")
                if let a = accounts.first(where:{$0.id == accountID}), mode == .newOperation, !hidePayment {
                    LabeledContent("Доступно", value: s.visibleMoney(s.available(a), a.code))
                    if s.available(a) < amount {
                        Text("Доступного залишку недостатньо за даними Finami. Перевір фактичну оплату.").foregroundStyle(.orange).font(.caption)
                    }
                }
                Picker("Як записати",selection:$selectedMode) { Text("Обрати спосіб").tag(""); ForEach(FinamiPaymentMode.allCases) { Text($0.rawValue).tag($0.rawValue) } }.accessibilityIdentifier("qa.payment.mode")
                if mode == .existing {
                    Picker("Період пошуку", selection: $searchDays) {
                        Text("±7 днів").tag(7); Text("±30 днів").tag(30); Text("±90 днів").tag(90)
                    }
                    Text("Зіставлення за сумою та рахунком. Перевір фактичну дату списання, особливо за ширшого періоду.").font(.caption).foregroundStyle(.secondary)
                    if !candidates.isEmpty {
                        Picker("Операція",selection:selection) {
                            Text("Обрати існуючу").tag("")
                            ForEach(candidates) { o in Text((o.note.isEmpty ? "Списання" : o.note) + " · " + displayedAmount(o.sourceMinor ?? o.amount,currency:payment.currency,account:o.account,operation:o) + " · " + o.date.formatted(FinamiDateText.dayTime)).tag(o.id) }
                        }.accessibilityIdentifier("qa.payment.existing")
                        markedQuestion
                        countedQuestion
                        Button("Показати вибране списання") { openedOperation=selected }.disabled(selected == nil)
                        if chosen != nil && selected == nil { Text("Вибране списання змінилося. Перевір його та обери ще раз.").font(.caption).foregroundStyle(.orange) }
                    } else if accountID.isEmpty { Text("Спочатку обери рахунок, з якого списано кошти.").font(.caption) }
                    else if usedOperations.isEmpty { Text("Немає вільних списань на цю суму за \(searchDays) днів до/після дати оплати. Перевір рахунок, дату та фактичну суму.").font(.caption) }
                    else { Text("Знайдені списання вже прив’язані до платежів. Повторно використати їх не можна.").font(.caption) }
                    ForEach(usedOperations) { operation in
                        if let record=s.paymentLookup.record(for:operation.id) {
                            Button { openedOperation=operation } label: {
                                VStack(alignment:.leading,spacing:4) {
                                    Label(record.paymentID == payment.id ? "Уже оплачено: " + payment.name : "Пов’язано: " + paymentName(record.paymentID),systemImage:"link")
                                    Text(operation.date.formatted(FinamiDateText.day) + " · " + displayedAmount(operation.sourceMinor ?? operation.amount,currency:payment.currency,account:operation.account,operation:operation,linkedID:record.paymentID)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if mode == .newOperation {
                    markedQuestion
                    if !candidates.isEmpty {
                        Button("Вибрати наявне списання замість нового") {
                            searchDays = 7
                            selectedMode = FinamiPaymentMode.existing.rawValue
                        }.accessibilityIdentifier("qa.payment.useExisting")
                        Text("Є збіг за рахунком і сумою в межах семи днів. Перевір дату та одержувача.").font(.caption)
                    }
                    Picker("Тип списання",selection:$paymentKind) { Text("Витрата").tag(Kind.expense); Text("Погашення кредиту / боргу").tag(Kind.creditRepayment) }
                    Text("Обери погашення, якщо покупку вже враховано як витрату. Це не повторює витрату у звітах.").font(.caption).foregroundStyle(.secondary)

                }
                if mode == .markOnly { Text("Зміниться лише графік і залишок. Баланс картки не зміниться.").font(.caption) }
                if mode != nil && mode != .existing && !similar.isEmpty {
                    Toggle("Це інша, окрема оплата",isOn:separate)
                    Text("Знайдено схожу або вже записану оплату. Підтвердь лише якщо це справді інший платіж.").font(.caption).foregroundStyle(.orange)
                }
            }
            confirmSection
        }.accessibilityIdentifier("qa.payment.scroll").finamiSaving(saving).finamiPage().navigationTitle("Записати оплату").toolbar { ToolbarItem(placement:.cancellationAction){Button("Скасувати"){dismiss()}.disabled(saving)} }
        .interactiveDismissDisabled(saving)
        .onAppear {
            paymentKind = payment.subscription || payment.kind == "Регулярний платіж" ? .expense : .creditRepayment
            if !prepared, early, !hidePayment, payment.kind == "Розстрочка", let remaining = payment.remaining, remaining > 0 { enteredAmount = amountText(remaining); filledAmount = enteredAmount }
            prepared = true
        }
        .onChange(of:accountID) { _ in chosen=nil;accepted=[];markedAnswer=nil }
        .onChange(of:paidDate) { _ in chosen=nil;accepted=[];markedAnswer=nil }
        .onChange(of:enteredAmount) { _ in chosen=nil;accepted=[];markedAnswer=nil }
        .onChange(of:searchDays) { _ in chosen=nil;accepted=[];markedAnswer=nil }
        .onChange(of:selectedMode) { _ in chosen=nil;accepted=[];markedAnswer=nil }
        .sheet(item:$openedOperation) { OpEditor(.saved($0)) }
        }
    }
}
