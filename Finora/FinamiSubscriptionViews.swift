import SwiftUI
import UserNotifications

struct SubscriptionEditor: View {
    @Environment(\.finamiMask) private var masked
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var historyOpen = false
    @EnvironmentObject var s: Store; @Environment(\.dismiss) var dismiss
    @State var r: SubscriptionRecord; @State var amount: String; @State private var payment = ""; @State private var paidDate = Date(); @State private var confirm = false; @State private var saving = false
    @State private var conflicts: FinamiEditConflictGuard<SubscriptionRecord>
    init(_ edit: FinamiEdit<SubscriptionRecord>) { let original = edit.record; _conflicts = State(initialValue: FinamiEditConflictGuard(edit)); _r = State(initialValue:original); _amount = State(initialValue:amountText(original.amount)) }
    private var draft: FinamiEditorDraft<SubscriptionRecord> {
        FinamiEditorDraft(value: r, fields: [amount, payment, String(paidDate.timeIntervalSinceReferenceDate)])
    }
    var valid: Bool { !r.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && (cents(amount) ?? 0)>0 }
    @State private var moveReminders = true
    @ViewBuilder private var reminderMove: some View {
        if let opened = conflicts.opened, !Calendar.current.isDate(opened.next, inSameDayAs: r.next), (s.db.reminders ?? []).contains(where: { $0.linkedID == r.id }) {
            Toggle("Перенести нагадування на стільки ж днів", isOn: $moveReminders).accessibilityIdentifier("qa.subscription.moveReminders")
        }
    }
    // A date chosen by hand starts a new billing day.
    private var nextBinding: Binding<Date> { Binding(get: { r.next }, set: { r.next = $0; r.billingDay = nil }) }
    private var overduePeriods: Int? {
        r.active ? FinamiRecurrence.overduePeriods(from: r.next, adding: r.period.component, step: r.period.step, day: r.billingDay) : 0
    }
    private func save() {
        guard !saving, let n = cents(amount), valid else { return }
        var record = r
        record.amount = n
        saving = s.perform(.saveSubscription(record, moveReminders: moveReminders, conflicts)) { saved in
            saving = false
            if saved { dismiss() }
        }
    }
    private func remove() {
        guard !saving else { return }
        saving = s.perform(.removeSubscription(r.id, conflicts)) { removed in
            saving = false
            // The photo is kept on the device only; it goes with the subscription.
            if removed { UserDefaults.standard.removeObject(forKey: finamiSubscriptionPhotoKey(r.id)); dismiss() }
        }
    }
    /// An entry written by hand. Like the rest of this page it is only a draft until «Зберегти».
    @State private var removing: SubscriptionPayment?
    private var removalText: String {
        guard let entry = removing, let after = finamiRemoveWrittenPayment(entry.id, from: r) else { return "" }
        let date = after.next == r.next ? "Дата наступної оплати не зміниться." : "Наступна оплата знову буде \(after.next.formatted(FinamiDateText.day))."
        return date + " Операцій і балансу це не змінює. Натисни «Зберегти», щоб записати."
    }
    // The same rule as a payment confirmed from the calendar: one payment closes one period.
    @State private var confirmAnotherPeriod = false
    private func recordPayment(anotherPeriod: Bool = false) {
        guard !saving, paidDate <= Date(), let n = cents(payment.isEmpty ? amount : payment), n > 0,
              let end = FinamiRecurrence.nextDue(after: r.next, adding: r.period.component, step: r.period.step, day: r.billingDay) else { return }
        if !anotherPeriod && r.payments.contains(where: {
            $0.amount == n && $0.currency == r.currency && Calendar.current.isDate($0.date, inSameDayAs: paidDate)
        }) {
            confirmAnotherPeriod = true
            return
        }
        r.billingDay = FinamiRecurrence.dayToKeep(r.billingDay, for: r.next)
        r.payments.append(.init(date: paidDate, amount: n, currency: r.currency, through: end))
        r.next = end
        payment = ""
    }
    // The parts of the window.
    private var priceField: some View {
        FinamiField("Тариф", text: $amount, keyboard: .decimalPad, hidden: (masked || s.paymentMasked(r.id)) && conflicts.opened != nil)
    }
    private var currencyField: some View {
        FinamiStringSelection(title: "Валюта", identifier: "qa.subscription.currency", options: [FinamiSelectionOption(id: "UAH", title: "Гривня · UAH", icon: "hryvniasign.circle"), FinamiSelectionOption(id: "USD", title: "Долар · USD", icon: "dollarsign.circle")], selection: $r.currency)
    }
    @ViewBuilder private var appearanceFields: some View {
        Picker("Іконка", selection: Binding(get: { s.db.preferences?.designSubscriptionIcons?[r.id] ?? "auto" }, set: { v in s.changeAppearance { p in var values = p.designSubscriptionIcons ?? [:]; values[r.id] = v; p.designSubscriptionIcons = values } })) {
            Text("Автоматично").tag("auto")
            ForEach(["repeat", "tv", "music.note", "cloud", "play.rectangle", "gamecontroller", "book", "star"], id: \.self) { Label($0, systemImage: $0).tag($0) }
        }
        Picker("Колір", selection: Binding(get: { s.db.preferences?.designSubscriptionColors?[r.id] ?? "auto" }, set: { v in s.changeAppearance { p in var values = p.designSubscriptionColors ?? [:]; values[r.id] = v; p.designSubscriptionColors = values } })) {
            Text("Автоматично").tag("auto")
            ForEach(FinamiDesignPolicy.accents, id: \.self) { Text($0).tag($0) }
        }
    }
    @ViewBuilder private var historyFields: some View {
        let hiddenRecords = (s.db.paidRecords ?? []).filter { $0.paymentID == r.id && s.paidRecordMasked($0) }
        let hiddenDates = Set(hiddenRecords.map(\.paidDate))
        // An entry written by hand can have another day than the debit that is linked to it.
        let hiddenEntries = Set(hiddenRecords.map(\.id))
        ForEach(r.payments.sorted{$0.date > $1.date}) { p in VStack(alignment:.leading){Text(masked || s.paymentMasked(r.id) || hiddenDates.contains(p.date) || hiddenEntries.contains(p.id) ? "••••" : s.visibleMoney(p.amount,p.currency)).bold();Text("Сплачено: \(p.date.formatted(FinamiDateText.day)) · До: \(p.through.formatted(FinamiDateText.day))").font(.caption);if let record = s.paidRecord(for: p, subscription: r.id) { FinamiPaidRecordActions(record: record, saving: $saving) { dismiss() }.font(.caption) } else { Button("Прибрати запис", role: .destructive) { removing = p }.font(.caption).buttonStyle(.borderless).accessibilityIdentifier("qa.subscription.entry.remove." + p.id) }} }
        DatePicker("Дата фактичної оплати",selection:$paidDate,in:...Date(),displayedComponents:.date)
        FinamiField("Фактична сума (необов’язково)", text: $payment, keyboard: .decimalPad)
        Button("Записати оплату") { recordPayment() }.disabled(!valid || (!payment.isEmpty && (cents(payment) ?? 0)<=0))
    }
    @ViewBuilder private var overdueNote: some View {
        if overduePeriods == nil {
            Text("Не вдалося порахувати пропущені періоди. Перевір дату наступної оплати.").font(.caption).foregroundStyle(Color.finamiWarning)
        } else if let count = overduePeriods, count > 0 {
            Text("Прострочено періодів: \(count). Кожна оплата закриває один період. Якщо за пропущені періоди ти не платив, зміни дату наступної оплати.").font(.caption).foregroundStyle(Color.finamiWarning).accessibilityIdentifier("qa.subscription.overdue")
        }
    }
    private var historyNote: some View {
        Text("Натисни «Зберегти», щоб оновити історію підписки й дату. Баланс рахунку не зміниться. Щоб прив’язати списання, відкрий деталі платежу.").font(.caption)
    }
    private var stored: Bool { s.db.subscriptions?.contains(where: { $0.id == r.id }) == true }

    /// П2 (owner, 2026-12-23): one page where the price and the date come first and the rare things are folded.
    private var lookForm: some View {
        FinamiForm {
            Section {
                HStack(spacing: 12) {
                    FinamiSubscriptionTile(id: r.id, name: r.name, tint: .accentColor, side: 44)
                    TextField("Назва сервісу", text: $r.name).font(.headline)
                }
                DisclosureGroup("Іконка, фото й колір") { FinamiSubscriptionPhotoRow(id: r.id, name: r.name); appearanceFields }
                    .accessibilityIdentifier("qa.subscription.face")
            }
            Section {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
                layout { periodMenu; priceField.font(.title2.weight(.bold)).multilineTextAlignment(.trailing); Text(r.currency == "USD" ? "$" : "₴").font(.title2.weight(.bold)) }
            }
            Section {
                DatePicker("Наступна оплата", selection: nextBinding, displayedComponents: .date)
                reminderMove
                overdueNote
                Toggle("Списується сама", isOn: $r.automatic)
                Toggle("Активна", isOn: $r.active)
            }
            Section {
                DisclosureGroup(isExpanded: $historyOpen) { historyFields; historyNote } label: { LabeledContent("Історія оплат", value: r.payments.isEmpty ? "немає" : String(r.payments.count)) }
                    .accessibilityIdentifier("qa.subscription.history")
                if stored {
                    NavigationLink { ReminderEditor(s.lookReminderEdit(r.id, title: r.name, due: r.next)) } label: {
                        LabeledContent("Нагадування", value: s.lookReminderText(r.id, before: r.next))
                    }
                }
                DisclosureGroup("Примітка й валюта") { TextField("Примітка", text: $r.notes); currencyField }
                    .accessibilityIdentifier("qa.subscription.more")
            }
            if stored { Section { Button("Видалити підписку", role: .destructive) { confirm = true } } }
        }
    }
    private var periodMenu: some View {
        Menu {
            Picker("Період", selection: $r.period) { ForEach(SubscriptionPeriod.allCases, id: \.self) { Text($0.every).tag($0) } }
        } label: {
            HStack(spacing: 6) {
                Text(r.period.every)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }.font(.subheadline).foregroundStyle(look.ink).padding(.horizontal, 12).frame(minHeight: 44)
                .background(look.control, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).fixedSize()
        }.accessibilityLabel("Період").accessibilityValue(r.period.every).accessibilityIdentifier("qa.subscription.period")
    }
    var body: some View {
        NavigationStack {
            lookForm.accessibilityIdentifier("qa.subscription.scroll").modifier(FinamiOriginalListSurface()).finamiSaving(saving).finamiPage().navigationTitle("Підписка")
                .finamiSave((masked || s.paymentMasked(r.id)) && conflicts.opened != nil ? "••••" : cents(amount).map { s.visibleMoney($0, r.currency) } ?? "—", r.name, ready: valid, missing: finamiFirstMissing([
                    (!r.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Впиши назву"), ((cents(amount) ?? 0) > 0, "Введи суму"),
                ]), saving: saving, action: save)
            .finamiEditor(draft, saving: saving) { dismiss() }
            .confirmationDialog("Така сума вже є за цей день. Закрити ще один період?", isPresented: $confirmAnotherPeriod, titleVisibility: .visible) {
                Button("Так, це інша оплата") { recordPayment(anotherPeriod: true) }
                Button("Скасувати", role: .cancel) {}.accessibilityIdentifier("qa.subscription.duplicate.cancel")
            }
            .confirmationDialog("Прибрати запис з історії?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button("Прибрати", role: .destructive) { if let entry = removing, let after = finamiRemoveWrittenPayment(entry.id, from: r) { r = after }; removing = nil }
                Button("Скасувати", role: .cancel) { removing = nil }
            } message: { Text(removalText) }
            .confirmationDialog("Видалити підписку?",isPresented:$confirm){Button("Видалити",role:.destructive,action:remove)}
        }
    }
}

