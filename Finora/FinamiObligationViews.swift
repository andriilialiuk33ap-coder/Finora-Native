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
          NavigationLink { SubscriptionsView() } label: { Label("Підписки", systemImage: "repeat") }
          NavigationLink { FinamiRecurringSuggestionsView() } label: { Label("Виявлення регулярних платежів", systemImage: "sparkles") }
            .accessibilityIdentifier("qa.recurring.suggestions")
        }
      }
      Section("Загальний залишок") {
        let contracts = s.db.obligations.filter { $0.kind == kind }
        let hideTotal = masked || contracts.contains { s.paymentMasked($0.id) }
        Text(hideTotal ? "••••" : s.visibleMoney(contracts.reduce(0) { $0 + $1.remaining }))
          .font(.title.bold())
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
      }
    }.sheet(item: $edit) { ObligationEditor($0).environment(\.finamiMask, masked) }
      .sheet(item: $paymentDetails) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, masked) }
  }
}
struct ObligationEditor: View {
  @Environment(\.finamiMask) private var masked
  private var hideContract: Bool { masked || s.paymentMasked(o.id) }
  @EnvironmentObject var s: Store
  @Environment(\.dismiss) var dismiss
  @State var o: Obligation
  @State var target: String
  @State var paid: String
  @State var monthly: String
  @State var remainingText: String
  @State var payment = ""
  @State var log = false
  @State var account = cash
  @State var confirm = false
  @State private var saving = false
  @State private var undoRecord: String?
  @State private var conflicts: FinamiEditConflictGuard<Obligation>
  init(_ edit: FinamiEdit<Obligation>) {
    let original = edit.record
    _conflicts = State(initialValue: FinamiEditConflictGuard(edit))
    _o = State(initialValue: original)
    _target = State(initialValue: amountText(original.target))
    _paid = State(initialValue: amountText(original.paid))
    _monthly = State(initialValue: amountText(original.monthly))
    _remainingText = State(initialValue: amountText(original.remaining))
  }
  private var draft: FinamiEditorDraft<Obligation> {
    FinamiEditorDraft(value: o, fields: [target, paid, monthly, remainingText, payment, account, log ? "1" : "0"])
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
  var basePaid: Int64? { o.kind == .installment ? cents(remainingText).flatMap { r in baseTarget.map { $0 - r } } : cents(paid) }
  // A date chosen by hand starts a new agreed day.
  private var dueBinding: Binding<Date> { Binding(get: { o.due }, set: { o.due = $0; o.dueDay = nil }) }
  private var scheduleEditable: Bool {
    guard o.confirmedSchedule != nil else { return true }
    return baseTarget == o.target && basePaid == o.paid && cents(monthly) == o.monthly && o.confirmedScheduleValid && payment.isEmpty
  }
  var valid: Bool {
    !o.name.trimmingCharacters(in: .whitespaces).isEmpty && (baseTarget ?? 0) > 0
      && (o.kind != .installment || (cents(remainingText) ?? -1) >= 0)
      && (basePaid ?? -1) >= 0 && (basePaid ?? 0) <= (baseTarget ?? 0)
      && (cents(monthly) ?? -1) >= 0
      && scheduleEditable
      && (payment.isEmpty
        || ((cents(payment) ?? 0) > 0
          && (cents(payment) ?? 0) <= (baseTarget ?? 0) - (basePaid ?? 0)))
  }
  private func save() {
    guard !saving, valid, let t = baseTarget, let p = basePaid, let m = cents(monthly) else { return }
    // Only this copy changes. After a failed save, the next attempt must not move the date once more.
    var o = self.o
    let extra = cents(payment) ?? 0
    if o.target != t || o.paid != p || o.monthly != m || conflicts.opened?.due != o.due { o.currentDuePaid = nil }
    o.target = t
    o.paid = p
    o.monthly = m
    // The contract without the payment: the payment can be cancelled later.
    let before = o
    if extra > 0 { o.currentDuePaid = nil }
    o.paid = p + extra
    if extra > 0 && o.kind == .owe && before.monthly > 0 && extra == before.nextCharge {
      var advanced = before
      guard finamiAdvanceObligation(&advanced, scheduled: before.due, amount: extra) else { return }
      o = advanced
    } else if extra > 0 && (o.kind == .installment || o.kind == .recurring) {
      let agreedDay = FinamiRecurrence.dayToKeep(o.dueDay, for: o.due)
      o.due = FinamiRecurrence.nextDue(after: o.due, adding: .month, step: 1, day: o.dueDay) ?? o.due
      o.dueDay = agreedDay
    }
    var operation: FinamiEditorPayment?
    if extra > 0 && log && o.kind != .goal {
      let kind: Kind = o.kind == .owed ? .movementIn : o.kind == .recurring ? .expense : .creditRepayment
      operation = FinamiEditorPayment(before: before, operation: Operation(kind: kind, amount: extra, category: "Інше", note: o.name, account: account))
    }
    saving = s.perform(.saveObligation(o, payment: operation, conflicts)) { saved in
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
  private func undoPayment(_ id: String) {
    guard !saving else { return }
    undoRecord = nil
    saving = s.perform(.undoPayment(id)) { undone in
      saving = false
      if undone { dismiss() }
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
            TextField("Останні 4 цифри договору (необов’язково)",text:Binding(get:{o.creditContractSuffix ?? ""},set:{o.creditContractSuffix=String($0.filter{$0.isASCII && $0.isNumber}.prefix(4))})).keyboardType(.numberPad)
            contractBankPicker
            FinamiField("Загальний кредит, ₴", text: $target, keyboard: .decimalPad)
            FinamiField("Поточний залишок розстрочки, ₴", text: $remainingText, keyboard: .decimalPad)
            Text("Введи залишок боргу, не суму вже сплачених платежів.").font(.caption)
          } else {
            FinamiField("Загальна сума, ₴", text: $target, keyboard: .decimalPad)
            FinamiField("Вже сплачено / накопичено", text: $paid, keyboard: .decimalPad)
          }
          FinamiField("Регулярний платіж, ₴", text: $monthly, keyboard: .decimalPad)
          DatePicker("Наступна дата / термін", selection: dueBinding, displayedComponents: [.date, .hourAndMinute])
          if let imageID = o.scanImageID { NavigationLink("Вкладений скриншот") { FinamiScanAttachment(imageID: imageID) } }
          if s.db.obligations.contains(where: { $0.id == o.id }) {
            NavigationLink("Нагадування") { ReminderEditor(.new(PersonalReminder(title: o.name, date: o.due, linkedID: o.id))) }
          }
        }
        if !(s.db.paidRecords ?? []).filter({$0.paymentID == o.id}).isEmpty {
          Section("Історія оплат") { ForEach((s.db.paidRecords ?? []).filter{$0.paymentID==o.id}.sorted{$0.paidDate>$1.paidDate}) { record in VStack(alignment:.leading) { LabeledContent(record.paidDate.formatted(FinamiDateText.day) + " · " + (record.accountID.map{s.accountName($0)} ?? "Без списання"),value:s.paidRecordAmount(record, masked: hideContract)); if s.canUndoObligationPayment(record.id) { Button("Скасувати зв’язок оплати",role:.destructive) { undoRecord=record.id }.font(.caption) } } } }
        }
        if o.kind == .installment, s.db.obligations.contains(where: { $0.id == o.id }) {
          Section("Оплата") { Text("Для часткової або дострокової оплати відкрий розстрочку та натисни «Сплатив з картки / рахунку».").font(.caption) }
        } else { Section("Додати платіж або накопичення") {
          FinamiField("Сума", text: $payment, keyboard: .decimalPad)
          if o.kind != .goal {
            Toggle("Також записати операцію", isOn: $log)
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
      }.finamiSaving(saving).finamiPage().navigationTitle(o.kind.title).navigationBarTitleDisplayMode(.inline).toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Зберегти", action: save).disabled(!valid || saving)
        }
      }
      .finamiEditor(draft, saving: saving) { dismiss() }
      .confirmationDialog("Скасувати лише зв’язок? Банківська операція залишиться в обліку.",isPresented:Binding(get:{undoRecord != nil},set:{if !$0 {undoRecord=nil}}),presenting:undoRecord) { id in Button("Відновити графік",role:.destructive) { undoPayment(id) } }
      .confirmationDialog("Видалити запис?", isPresented: $confirm) {
        Button("Видалити", role: .destructive, action: remove)
      }
    }
  }
}
