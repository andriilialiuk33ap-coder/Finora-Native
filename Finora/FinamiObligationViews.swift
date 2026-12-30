import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct Obligations: View {
  @EnvironmentObject var s: Store
  @Environment(\.finamiMask) private var masked
  var kind: ObligationKind
  @State private var paymentDetails: FinamiPayment?
  @State private var edit: FinamiEdit<Obligation>?
  @State private var remove: Obligation?
  @State private var archiveExpanded = false
  @State private var purge: Obligation?
  private func visibleMoney(_ amount: Int64, for id: String) -> String {
    masked || s.paymentMasked(id) ? "••••" : s.visibleMoney(amount)
  }
  private func archiveActions(_ o: Obligation) -> some View {
    Group {
      Button("Відновити") { s.perform(.restoreInstallment(o)) }.buttonStyle(.borderless).frame(minHeight: 44)
      Button("Видалити назавжди", role: .destructive) { purge = o }.buttonStyle(.borderless).frame(minHeight: 44)
    }
  }
  private func agreementTitle(_ o: Obligation) -> some View {
    let remaining = visibleMoney(o.remaining, for: o.id)
    return ViewThatFits(in: .horizontal) {
      HStack {
        if kind == .installment { FinamiBrandTile(name: o.name, icon: "creditcard.fill", tint: .indigo, side: 30, paymentStyle: true) }
        Text(o.name).bold().fixedSize(horizontal: true, vertical: false)
        Spacer(minLength: 8)
        Text(remaining).monospacedDigit().fixedSize(horizontal: true, vertical: false)
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(o.name).bold().fixedSize(horizontal: false, vertical: true)
        Text(remaining).monospacedDigit().fixedSize(horizontal: false, vertical: true)
      }
    }
  }
  private func moveToArchive(_ o: Obligation) {
    s.perform(.removeObligation(o.id, FinamiEditConflictGuard(saved: o)))
  }
  var body: some View {
    FinamiList {
      FinamiScreenIntro(title: kind == .recurring ? "Регулярні платежі" : kind.title, detail: "Графіки, залишки й історія оплат. Натисни запис, щоб переглянути деталі.", icon: "creditcard")
      if kind == .installment { NavigationLink { FinamiScanView(initialMode: .installment) } label: { Label("Додати зі скриншота", systemImage: "doc.viewfinder") } }
      if kind == .recurring {
        Section {
          NavigationLink { FinamiRecurringSuggestionsView() } label: { Label("Виявлення регулярних платежів", systemImage: "sparkles") }
            .accessibilityIdentifier("qa.recurring.suggestions")
        }
      }
      if kind != .recurring {
      Section("Загальний залишок") {
        let contracts = s.db.obligations.filter { $0.kind == kind }
        let hideTotal = masked || contracts.contains { s.paymentMasked($0.id) }
        Text(hideTotal ? "••••" : s.visibleMoney(contracts.reduce(0) { $0 + $1.remaining }))
          .font(.title.bold())
      }
      }
      ForEach(s.db.obligations.filter { $0.kind == kind }) { o in
        let collapsed = kind == .installment && (s.db.preferences?.isDesignCardCollapsed(o.id, subscription: false) ?? false)
        HStack(spacing: 10) {
        Button {
          if let payment = s.upcomingPayments.first(where: { $0.id == o.id && !$0.subscription }) { paymentDetails = payment }
          else { edit = .saved(o) }
        } label: {
          VStack(alignment: .leading, spacing: 8) {
            agreementTitle(o)
            if !collapsed {
              if kind == .installment { FinamiInstallmentDesign(obligation: o).environment(\.finamiMask, masked || s.paymentMasked(o.id)) }
              else if !s.paymentMasked(o.id) && !masked { ProgressView(value: finamiSafeProgressFraction(paid: o.paid, target: o.target, masked: false)) }
              Text(
                "\(visibleMoney(o.paid, for: o.id)) із \(visibleMoney(o.target, for: o.id)) · \(o.due.formatted(FinamiDateText.day))"
              ).font(.caption).foregroundStyle(.secondary)
            }
          }
        }.buttonStyle(.plain)
        if kind == .installment {
          Button { s.changeAppearance { $0.toggleDesignCard(o.id, subscription: false) } } label: {
            Image(systemName: collapsed ? "chevron.down" : "chevron.up").frame(minWidth: 44,minHeight: 44)
          }.buttonStyle(.borderless).accessibilityLabel(collapsed ? "Розгорнути розстрочку" : "Згорнути розстрочку").accessibilityIdentifier("qa.installment.collapse." + o.id)
        }
        }.swipeActions(edge: .trailing, allowsFullSwipe: false) {
          if kind == .installment { Button(role: .destructive) { remove = o } label: { Label("Видалити", systemImage: "trash") }.tint(.red) }
        }
      }
      if kind == .installment, let archived = s.db.removedInstallments, !archived.isEmpty {
        Section {
          DisclosureGroup("Архів розстрочок · \(archived.count)", isExpanded: $archiveExpanded) {
            ForEach(archived) { o in
              VStack(alignment: .leading, spacing: 6) {
                Text(o.name).font(.headline); Text(visibleMoney(o.remaining, for: o.id)).font(.caption).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                  HStack(spacing: 20) { archiveActions(o) }.fixedSize(horizontal: true, vertical: false)
                  VStack(alignment: .leading, spacing: 0) { archiveActions(o) }
                }
                Text("Проведені операції та історія оплат залишаться.").font(.caption).foregroundStyle(.secondary)
              }
            }
            Text("Відновлення повертає графік. Нагадування та прив’язку до партнерської групи налаштуй повторно.").font(.caption).foregroundStyle(.secondary)
          }
        }
      }
    }.modifier(FinamiOriginalListSurface()).confirmationDialog("Прибрати розстрочку з активного плану?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }), titleVisibility: .visible, presenting: remove) { o in
      Button("Видалити в архів", role: .destructive) { moveToArchive(o); remove = nil }
      Button("Скасувати", role: .cancel) { remove = nil }
    } message: { _ in Text("Банківські операції та історія сплати залишаться. Майбутні платежі й нагадування буде прибрано. Розстрочку можна відновити з архіву.") }
    .alert("Видалити запис з архіву назавжди?", isPresented: Binding(get: { purge != nil }, set: { if !$0 { purge = nil } }), presenting: purge) { record in
        Button("Видалити назавжди", role: .destructive) {
            s.perform(.purgeInstallment(record), forceSnapshot: true)
            purge = nil
        }
        Button("Скасувати", role: .cancel) { purge = nil }
    } message: { _ in Text("Буде видалено архівний договір і можливість його відновлення. Проведені операції, історія оплат та баланси не змінюються. Скасувати оплату через видалений графік більше не можна.") }
    .finamiPage().navigationTitle(kind == .recurring ? "Регулярні платежі" : kind.title).toolbar {
      Button {
        edit = .new(Obligation(kind: kind))
      } label: {
        Image(systemName: "plus")
      }.accessibilityLabel("Додати")
    }.sheet(item: $edit) { ObligationEditor($0).environment(\.finamiMask, masked) }
      .sheet(item: $paymentDetails) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, masked) }
  }
}
struct ObligationEditor: View {
  @Environment(\.finamiMask) private var masked
  private var hideContract: Bool { masked || s.paymentMasked(o.id) }
  private var amountsHidden: Bool { hideContract && conflicts.opened != nil }
  @EnvironmentObject var s: Store
  @Environment(\.dismiss) var dismiss
  @State var o: Obligation
  @State var target: String
  @State var paid: String
  @State var monthly: String
  @State var remainingText: String
  @State var payment = ""
  @State private var closesRounding = false
  @State private var wholeMonth: Bool?
  @State var log = false
  @State var account = cash
  @State var confirm = false
  @State private var saving = false
  @State private var moveReminders = true
  /// A payment without an end is kept as a subscription.
  @State private var endless: FinamiEdit<SubscriptionRecord>?
  @State private var conflicts: FinamiEditConflictGuard<Obligation>
  init(_ edit: FinamiEdit<Obligation>) {
    let original = edit.record
    _conflicts = State(initialValue: FinamiEditConflictGuard(edit))
    _o = State(initialValue: original)
    _target = State(initialValue: amountText(original.target))
    _paid = State(initialValue: amountText(original.paid))
    _monthly = State(initialValue: amountText(original.monthly))
    _remainingText = State(initialValue: original.target == 0 ? "" : amountText(original.remaining))
  }
  private var draft: FinamiEditorDraft<Obligation> {
    FinamiEditorDraft(value: o, fields: [target, paid, monthly, remainingText, payment, account, log ? "1" : "0", closesRounding ? "1" : "0"])
  }
  // Typed separately: the body of this editor is already long for the compiler.
  @ViewBuilder private var contractBankPicker: some View {
    let names = ["pumb": "ПУМБ", "privat": "ПриватБанк", "mono": "monobank", "abank": "А-Банк", "otp": "ОТП Банк"]
    Picker("Банк договору", selection: Binding(get: { o.creditBank ?? "" }, set: { o.creditBank = $0.isEmpty ? nil : $0 })) {
      Text("Не вказано").tag("")
      ForEach(FinamiContractIdentity.banks, id: \.self) { Text(names[$0] ?? $0).tag($0) }
      Text("Інший банк").tag(FinamiContractIdentity.otherBank)
    }.accessibilityIdentifier("qa.obligation.bank")
    Text("Грошовий потік впізнає оплату кредиту лише за банком і цифрами договору разом.").font(.caption).foregroundStyle(.secondary)
  }
  var baseTarget: Int64? { cents(target) }
  private var remainingEmpty: Bool { remainingText.trimmingCharacters(in: .whitespaces).isEmpty }
  var basePaid: Int64? {
    guard o.kind == .installment else { return cents(paid) }
    return finamiInstallmentPaid(target: baseTarget, remaining: cents(remainingText), isEmpty: remainingEmpty, isNew: conflicts.opened == nil)
  }
  // A date chosen by hand starts a new agreed day.
  private var dueBinding: Binding<Date> { Binding(get: { o.due }, set: { o.due = $0; o.dueDay = nil }) }
  @ViewBuilder private var reminderMove: some View {
    if let opened = conflicts.opened, !Calendar.current.isDate(opened.due, inSameDayAs: o.due), (s.db.reminders ?? []).contains(where: { $0.linkedID == o.id }) {
      Toggle("Перенести нагадування на стільки ж днів", isOn: $moveReminders).accessibilityIdentifier("qa.obligation.moveReminders")
    }
  }
  private var scheduleEditable: Bool {
    guard o.confirmedSchedule != nil else { return true }
    return baseTarget == o.target && basePaid == o.paid && cents(monthly) == o.monthly && o.confirmedScheduleValid && payment.isEmpty
  }
  var valid: Bool {
    !o.name.trimmingCharacters(in: .whitespaces).isEmpty && (baseTarget ?? 0) > 0
      && (basePaid ?? -1) >= 0 && (basePaid ?? 0) <= (baseTarget ?? 0)
      && (cents(monthly) ?? -1) >= 0
      && scheduleEditable
      && (payment.isEmpty
        || ((cents(payment) ?? 0) > 0
          && (entered?.needsTermChoice(cents(payment) ?? 0) != true || wholeMonth != nil)
          && ((cents(payment) ?? 0) <= (baseTarget ?? 0) - (basePaid ?? 0)
              || (closesRounding && entered?.canAdjustLast(cents(payment) ?? 0) == true))))
  }
  /// Why «Зберегти» is not active. One reason at a time, in the order of the fields.
  private var saveBlocker: String? {
    guard !valid else { return nil }
    if o.name.trimmingCharacters(in: .whitespaces).isEmpty { return "Впиши назву." }
    guard let total = baseTarget, total > 0 else { return o.kind == .installment ? "Впиши загальний кредит." : "Впиши загальну суму." }
    guard let done = basePaid, done >= 0, done <= total else { return o.kind == .installment ? "Перевір залишок: він має бути від 0 до суми кредиту." : "Сплачено не може бути більше за загальну суму." }
    guard (cents(monthly) ?? -1) >= 0 else { return "Перевір регулярний платіж." }
    if entered?.needsTermChoice(cents(payment) ?? 0) == true && wholeMonth == nil { return hideContract ? "Відкрий суми для перевірки." : "Вибери, що сплачено." }
    if !payment.isEmpty, (cents(payment) ?? 0) <= 0 || (cents(payment) ?? 0) > total - done { return "Внесок має бути більшим за 0 і не більшим за залишок." }
    return "Перевір дату та підтверджений графік."
  }
  /// The account that paid this contract last time, then the one used last, then cash.
  private var usualAccount: String {
    let known = Set(s.db.accounts.filter { $0.code == "UAH" }.map(\.id))
    let last = (s.db.paidRecords ?? []).filter { $0.paymentID == o.id && $0.accountID.map(known.contains) == true }.max { $0.paidDate < $1.paidDate }?.accountID
    return last ?? s.db.preferences?.designEditorLastAccount.flatMap { known.contains($0) ? $0 : nil } ?? (known.contains(cash) ? cash : known.sorted().first ?? cash)
  }
  /// Rent or the internet has no total. Such a payment repeats without an end, and that is a subscription: it is in the
  /// calendar, the forecast and the statement in the same way. A zero total must not mean that it is paid.
  @ViewBuilder private var endlessPayment: some View {
    if o.kind == .recurring, conflicts.opened == nil, (baseTarget ?? 0) == 0, let amount = cents(monthly), amount > 0 {
      Text("Для оренди, інтернету чи іншого платежу без кінцевої суми загальна сума не потрібна.").font(.caption).foregroundStyle(.secondary)
      Button("Повторювати щомісяця без кінця") {
        endless = .new(SubscriptionRecord(name: o.name, amount: amount, currency: "UAH", period: .month, next: o.due))
      }.accessibilityIdentifier("qa.obligation.endless")
    }
  }
  /// The contract with the typed sums, without the payment.
  private var entered: Obligation? {
    guard let t = baseTarget, let p = basePaid, let m = cents(monthly) else { return nil }
    var o = self.o
    if o.target != t || o.paid != p || o.monthly != m || conflicts.opened?.due != o.due { o.currentDuePaid = nil }
    o.target = t
    o.paid = p
    o.monthly = m
    return o
  }
  private var roundingRest: Int64? {
    guard valid, [.owe, .recurring, .installment].contains(o.kind), let extra = cents(payment), extra > 0 else { return nil }
    return entered?.roundingRest(after: extra)
  }
  private func save() {
    // Only this copy changes. After a failed save, the next attempt must not move the date once more.
    guard !saving, valid, var o = entered else { return }
    let extra = cents(payment) ?? 0
    // The contract without the payment: the payment can be cancelled later.
    let before = o
    if extra > 0 {
      guard finamiApplyEditorPayment(&o, amount: extra, closesRounding: closesRounding, wholeMonth: wholeMonth) else {
        s.error = "Не вдалося врахувати платіж. Перевір суму й дату."
        return
      }
    }
    var operation: FinamiEditorPayment?
    if extra > 0 && log && o.kind != .goal {
      let kind: Kind = o.kind == .owed ? .movementIn : o.kind == .recurring ? .expense : .creditRepayment
      operation = FinamiEditorPayment(before: before, operation: Operation(kind: kind, amount: extra, category: "Інше", note: o.name, account: account))
    }
    saving = s.perform(.saveObligation(o, payment: operation, moveReminders: moveReminders, conflicts)) { saved in
      saving = false
      if saved { dismiss() }
    }
  }
  private func remove() {
    guard !saving else { return }
    saving = s.perform(.removeObligation(o.id, conflicts)) { removed in
      saving = false
      if removed { dismiss() }
    }
  }
  var body: some View {
    NavigationStack {
      FinamiForm {
      if let rows = o.confirmedSchedule {
        Section("Підтверджений залишок графіка") {
          ForEach(rows) { row in LabeledContent(row.date.formatted(FinamiDateText.day), value: hideContract ? "••••" : s.visibleMoney(row.amount)) }
          Text("Для зміни фінансових параметрів спочатку вимкни графік або імпортуй оновлений договір. Історія списань не змінюється.").font(.caption)
          Button("Вимкнути підтверджений графік", role: .destructive) { o.confirmedSchedule = nil }
        }
      }
      if let rows = o.importedSchedule, !rows.isEmpty {
        Section("Графік з банківського скриншота") {
          ForEach(rows) { row in LabeledContent(row.date.formatted(FinamiDateText.day), value: hideContract ? "••••" : s.visibleMoney(row.amount)) }
          Text("Довідкові дані імпорту; можуть застаріти після зміни договору.").font(.caption)
          Button("Видалити довідковий графік", role: .destructive) { o.importedSchedule = nil }
        }
      }

        Section("Параметри") {
          FinamiField("Назва", text: $o.name)
          if o.kind == .installment {
            TextField("Останні 4 цифри договору (необов’язково)",text:Binding(get:{o.creditContractSuffix ?? ""},set:{o.creditContractSuffix=finamiLastFour($0,previous:o.creditContractSuffix ?? "")})).keyboardType(.numberPad)
            contractBankPicker
            FinamiField("Загальний кредит, ₴", text: $target, keyboard: .decimalPad, hidden: amountsHidden)
            FinamiField("Поточний залишок розстрочки, ₴", text: $remainingText, keyboard: .decimalPad, hidden: amountsHidden)
            Text(conflicts.opened == nil
              ? "Введи залишок боргу, не суму вже сплачених платежів. Порожнє поле означає, що ще нічого не сплачено, 0 — що розстрочку погашено."
              : "Введи залишок боргу, не суму вже сплачених платежів.").font(.caption)
          } else {
            FinamiField("Загальна сума, ₴", text: $target, keyboard: .decimalPad, hidden: amountsHidden)
            FinamiField("Вже сплачено / накопичено", text: $paid, keyboard: .decimalPad, hidden: amountsHidden)
          }
          FinamiField("Регулярний платіж, ₴", text: $monthly, keyboard: .decimalPad, hidden: amountsHidden)
          endlessPayment
          DatePicker("Наступна дата / термін", selection: dueBinding, displayedComponents: [.date, .hourAndMinute])
          if Calendar.current.component(.hour, from: o.due) == 3 {
            Text("О третій ночі переводять годинник, тому новий час стане 04:00.").font(.caption).foregroundStyle(.secondary)
          }
          reminderMove
          if let imageID = o.scanImageID { NavigationLink("Вкладений скриншот") { FinamiScanAttachment(imageID: imageID) } }
          if s.db.obligations.contains(where: { $0.id == o.id }) {
            NavigationLink("Нагадування") { ReminderEditor(.new(PersonalReminder(title: o.name, date: o.due, linkedID: o.id))) }
          }
        }
        if !(s.db.paidRecords ?? []).filter({$0.paymentID == o.id}).isEmpty {
          Section("Історія оплат") { ForEach((s.db.paidRecords ?? []).filter{$0.paymentID==o.id}.sorted{$0.paidDate>$1.paidDate}) { record in VStack(alignment:.leading) { LabeledContent(record.paidDate.formatted(FinamiDateText.day) + " · " + (record.accountID.map{s.accountName($0)} ?? "Без списання"),value:s.paidRecordAmount(record, masked: hideContract)); FinamiPaidRecordActions(record: record, saving: $saving) { dismiss() }.font(.caption) } } }
        }
        if o.kind == .installment, s.db.obligations.contains(where: { $0.id == o.id }) {
          Section("Оплата") { Text("Для часткової або дострокової оплати відкрий розстрочку та натисни «Сплатив з картки / рахунку».").font(.caption) }
        } else { Section("Додати платіж або накопичення") {
          FinamiField("Сума", text: $payment, keyboard: .decimalPad, hidden: hideContract)
            .onChange(of: [payment, target, paid, monthly, remainingText]) { _ in closesRounding = false; wholeMonth = nil }
          if o.kind == .installment, let entered, let extra = cents(payment), !hideContract {
            FinamiTermAnswer(contract: entered, amount: extra, whole: $wholeMonth, closes: $closesRounding)
          } else if let rest = roundingRest, !hideContract { FinamiRoundingChoice(rest: s.visibleMoney(rest), closes: $closesRounding) }
          if o.kind != .goal {
            Toggle("Також записати операцію", isOn: $log).onChange(of: log) { on in if on { account = usualAccount } }
            if log {
              FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.obligation.account", accounts: s.db.accounts.filter { $0.code == "UAH" }, selection: $account, showsBalances: false)
            }
          }
          Text(
            "Для цілей прогрес не змінює залишків рахунків. Для боргів і розстрочок облік платежу в операціях — за вибором."
          ).font(.caption)
        }
        }
        if s.db.obligations.contains(where: { $0.id == o.id }) {
          Button("Видалити", role: .destructive) { confirm = true }
        }
        if let saveBlocker { Text(saveBlocker).font(.caption).foregroundStyle(Color.finamiWarning).accessibilityIdentifier("qa.obligation.blocker") }
      }.finamiSaving(saving).finamiPage().navigationTitle(o.kind.title).navigationBarTitleDisplayMode(.inline).finamiSave(amountsHidden ? "••••" : baseTarget.map { s.visibleMoney($0) } ?? "—", o.name.isEmpty ? o.kind.title : o.name, ready: valid, missing: saveBlocker, saving: saving, action: save)
      .finamiEditor(draft, saving: saving) { dismiss() }
      .confirmationDialog("Видалити запис?", isPresented: $confirm) {
        Button("Видалити", role: .destructive, action: remove)
      }
      .sheet(item: $endless) { edit in
        // Saved there: this draft is not needed any more.
        SubscriptionEditor(edit).onDisappear { if (s.db.subscriptions ?? []).contains(where: { $0.id == edit.record.id }) { dismiss() } }
      }
    }
  }
}
