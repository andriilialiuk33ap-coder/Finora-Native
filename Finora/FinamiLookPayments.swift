import SwiftUI
import PhotosUI

// «Усі платежі» and «Деталі платежу» of the new look (owner's choice 2А and 10В, 2026-12-22). They show the same payments and
// run the same commands, editors and questions as the screens of the earlier styles in FinamiUpcomingPaymentsView and
// FinamiPayments. Nothing here changes a sum or a date itself.

// MARK: - All payments

/// М2 (owner, 2026-12-26): the calendar and the regular payments are one page with a switch at the top.
struct FinamiLookPaymentsHub: View {
    @State private var regular: Bool
    init(regular: Bool = false) { _regular = State(initialValue: regular) }
    var body: some View {
        if regular { FinamiLookAllPayments(regular: true, switcher: $regular) } else { FinamiLookCalendar(switcher: $regular) }
    }
}
struct FinamiLookPaymentsSwitch: View {
    @Binding var regular: Bool
    var body: some View { FinamiLookSegments(options: [(false, "Календар"), (true, "Регулярні")], selection: $regular, identifier: "qa.look.payments.mode") }
}

struct FinamiLookAllPayments: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    var filter = "all"
    var maskAmounts = false
    /// РП2 (owner, 2026-12-23): «Регулярні платежі» — subscriptions, installments and the rest by date, months folded.
    var regular = false
    /// Shows the calendar instead; only in «Платежі й календар».
    var switcher: Binding<Bool>? = nil
    @State private var kind = FinamiRegularFilter.all
    /// Months whose state differs from the usual one.
    @State private var toggled: Set<FinamiLookPaymentPeriod> = []
    @State private var adding: FinamiLookNew?
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var search = ""
    @State private var calendarMode = false
    @State private var selected: FinamiPayment?
    @State private var removing: Obligation?

    /// The kinds of the block that opened the list. nil: every payment.
    private var kinds: Set<String>? {
        switch regular ? "recurring" : filter {
        case "installments": return [ObligationKind.installment.title]
        case "subscriptions": return ["Підписка"]
        case "recurring": return ["Підписка", ObligationKind.recurring.title, ObligationKind.installment.title]
        default: return nil
        }
    }
    private var term: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func keep(_ payment: FinamiPayment) -> Bool {
        guard kinds?.contains(payment.kind) ?? true else { return false }
        if regular && !kind.keeps(subscription: payment.subscription, installment: payment.kind == ObligationKind.installment.title) { return false }
        return term.isEmpty || payment.name.localizedCaseInsensitiveContains(term) || payment.kind.localizedCaseInsensitiveContains(term)
    }
    /// Every date up to the end of the next month (half a year of regular payments), and each payment once. complete is false when a schedule cannot be
    /// calculated: then only the first dates are known and no sum is shown.
    private var plan: (groups: [FinamiLookPaymentGroup<FinamiDuePayment>], complete: Bool) {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .month, for: today)?.start ?? today
        let end = calendar.date(byAdding: .month, value: regular ? 6 : 2, to: start) ?? today
        let every = s.upcomingPayments.filter(keep).map { payment in
            FinamiDuePayment(payment: payment, occurrence: .init(id: "first-" + payment.id, paymentID: payment.id, date: payment.firstDate, amount: payment.amount, projected: false))
        }
        let known = s.duePayments(before: end)
        let due = known?.filter { keep($0.payment) } ?? every.filter { $0.occurrence.date < end }
        return (finamiLookPaymentGroups(due, every: every, today: today, date: { $0.occurrence.date }, payment: { $0.payment.id }), known != nil)
    }
    private func total(_ rows: [FinamiDuePayment], complete: Bool) -> String {
        maskAmounts || s.aggregatesMasked ? "••••" : complete ? s.lookSum(rows) ?? "Недоступно" : "Недоступно"
    }
    private func title(_ period: FinamiLookPaymentPeriod) -> String {
        switch period {
        case .overdue: return "Прострочено"
        case .later: return "Пізніше"
        case .month(let date):
            let name = finamiMonthName(date).capitalized
            return Calendar.current.isDate(date, equalTo: today, toGranularity: .year) ? name : name + " " + String(Calendar.current.component(.year, from: date))
        }
    }

    // MARK: Rows

    @ViewBuilder private func icon(_ payment: FinamiPayment) -> some View {
        if let data = s.db.paymentPhotos?[payment.id], let image = FinamiImageCache.shared.image(data) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).accessibilityHidden(true)
        } else if let count = payment.subscription ? nil : s.db.obligations.first(where: { $0.id == payment.id })?.lookCount {
            FinamiLookRing(paid: count.paid, total: count.total, side: 42)
        } else {
            let paint = look.palette.fill(1)
            Image(systemName: payment.subscription ? "arrow.triangle.2.circlepath" : "calendar").font(.system(size: 17, weight: .semibold)).foregroundStyle(paint.ink)
                .frame(width: 42, height: 42).background(paint.color, in: Circle()).accessibilityHidden(true)
        }
    }
    private func detail(_ row: FinamiDuePayment, late: Bool) -> String {
        let date = row.occurrence.date
        var parts = late ? [finamiLookDay(date), finamiLookOverdueText(date, now: today)] : [finamiDaysUntilText(date, now: today), finamiLookDay(date)]
        if row.payment.subscription { parts.insert("підписка", at: 0) } else if regular { parts.insert(row.payment.kind.lowercased(), at: 0) }
        if row.payment.confirmedSchedule != nil { parts.append("за графіком банку") }
        return parts.joined(separator: " · ")
    }
    @ViewBuilder private func rowView(_ row: FinamiDuePayment, late: Bool) -> some View {
        let payment = row.payment
        let face = FinamiLookLine(payment.name, detail: detail(row, late: late),
                                  value: maskAmounts || s.paymentMasked(payment.id) ? "••••" : finamiShortMoney(row.occurrence.amount, payment.currency),
                                  detailColor: late ? look.danger : nil) { icon(payment) }
            .frame(minHeight: 56).contentShape(Rectangle())
        // A later date of the same payment waits for the earliest one: the details and the payment are about that date.
        if row.isFirstUnpaid {
            Button { selected = payment } label: { face }.buttonStyle(.plain).accessibilityIdentifier("qa.upcoming.row." + payment.id)
                .contextMenu {
                    if let contract = installment(payment) {
                        Button(role: .destructive) { removing = contract } label: { Label("Видалити в архів", systemImage: "archivebox") }
                    }
                }
        } else { face.accessibilityElement(children: .combine) }
    }
    private func installment(_ payment: FinamiPayment) -> Obligation? {
        payment.subscription ? nil : s.db.obligations.first { $0.id == payment.id && $0.kind == .installment }
    }
    private func header(_ group: FinamiLookPaymentGroup<FinamiDuePayment>, sum: String?, late: Bool) -> some View {
        FinamiLookPair(sum ?? "", color: late ? look.danger : look.ink, weight: .semibold) {
            Text(title(group.period)).fontWeight(.semibold).foregroundColor(late ? look.danger : look.ink).accessibilityAddTraits(.isHeader)
        }.font(.headline)
    }
    private func groupCard(_ group: FinamiLookPaymentGroup<FinamiDuePayment>, complete: Bool, first: Date?) -> some View {
        // A search shows all it has found.
        let folds = regular && term.isEmpty, open = !folds || finamiOpensByItself(group.period, first: first) != toggled.contains(group.period)
        let late = group.period == .overdue
        // «Пізніше» lists every payment once, so it has no sum of its own.
        let sum: String? = group.period == .later ? nil : total(group.rows, complete: complete)
        return FinamiLookCard {
            VStack(alignment: .leading, spacing: 6) {
                if folds {
                    Button { if toggled.contains(group.period) { toggled.remove(group.period) } else { toggled.insert(group.period) } } label: {
                        HStack(spacing: 8) {
                            header(group, sum: sum, late: late)
                            Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityHint(open ? "Згорнути" : "Розгорнути")
                } else { header(group, sum: sum, late: late) }
                if open {
                    ForEach(group.rows, id: \.occurrence.id) { row in
                        if row.occurrence.id != group.rows.first?.occurrence.id { Divider().overlay(look.line) }
                        rowView(row, late: late)
                    }
                }
            }
        }.overlay { if late { RoundedRectangle(cornerRadius: look.corner, style: .continuous).strokeBorder(look.danger, lineWidth: 1).allowsHitTesting(false) } }
    }

    // MARK: Page

    private func summary(_ groups: [FinamiLookPaymentGroup<FinamiDuePayment>], complete: Bool) -> some View {
        let month = Calendar.current.dateInterval(of: .month, for: today)?.start ?? today
        let late = groups.first { $0.period == .overdue }?.rows ?? []
        let rows = late + (groups.first { $0.period == .month(month) }?.rows ?? [])
        return FinamiLookCard(.toPay, padding: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text("До кінця \(finamiLookMonthGenitive(today))" + (late.isEmpty ? "" : ", разом із простроченими")).font(.footnote).foregroundStyle(look.muted)
                Text(total(rows, complete: complete)).font(.largeTitle.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                Text(finamiLookDueSummary(rows.count, overdue: late.count)).font(.footnote).foregroundStyle(look.muted)
                if !complete { Text("Перевір дати й суми в графіках платежів").font(.footnote).foregroundStyle(look.warning) }
            }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.upcoming.count")
        }
    }
    @ViewBuilder private var list: some View {
        let plan = self.plan
        if term.isEmpty { summary(plan.groups, complete: plan.complete) }
        if plan.groups.isEmpty { FinamiLookCard { FinamiLookEmpty(text: term.isEmpty ? "Запланованих платежів немає." : "Нічого не знайдено.", icon: term.isEmpty ? "checkmark.circle" : "magnifyingglass") } }
        let first = plan.groups.compactMap { group -> Date? in if case .month(let date) = group.period { return date }; return nil }.first
        ForEach(plan.groups) { groupCard($0, complete: plan.complete, first: first) }
        if regular { regularLinks }
        else if filter == "all" || filter == "installments" {
            FinamiLookCard(padding: 12) {
                FinamiLookLink(title: "Архів розстрочок", symbol: "archivebox") { FinamiLookInstallmentArchive().environment(\.finamiMask, maskAmounts) }
            }
        }
    }
    @ViewBuilder private var regularLinks: some View {
        let found = s.recurringSuggestions.count
        FinamiLookCard(padding: 12) {
            VStack(alignment: .leading, spacing: 4) {
                FinamiLookLink(title: found > 0 ? "Можливі регулярні платежі: \(found)" : "Знайти регулярні платежі", symbol: "sparkles") { FinamiRecurringSuggestionsView() }
                    .accessibilityIdentifier("qa.recurring.suggestions")
                FinamiLookLink(title: "План по місяцях", symbol: "calendar") { FinamiCommitmentsView() }
                FinamiLookLink(title: "Усі записи, включно зі сплаченими", symbol: "checkmark.circle") { Obligations(kind: .recurring) }
            }
        }
    }
    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let switcher { FinamiLookPaymentsSwitch(regular: switcher) }
                if regular { FinamiLookChips(options: FinamiRegularFilter.allCases.map { ($0, $0.title) }, selection: $kind, mark: .blue, identifier: "qa.regular.filter") }
                else { FinamiLookSegments(options: [(false, "Список"), (true, "Календар")], selection: $calendarMode, identifier: "qa.upcoming.mode") }
                // A search looks through the whole list, not through one month.
                if calendarMode && term.isEmpty { FinamiLookCalendar(embedded: true, kinds: kinds).environment(\.finamiMask, maskAmounts) }
                else { list }
            }.foregroundStyle(look.ink).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
    }
    var body: some View {
        page.finamiPage().navigationTitle(regular ? "Регулярні платежі" : "Усі платежі").searchable(text: $search, prompt: "Назва або тип платежу")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if regular { Button { adding = .paymentChoice } label: { Image(systemName: "plus") }.accessibilityLabel("Додати платіж").accessibilityIdentifier("qa.regular.add") }
                }
            }
            .finamiLookAdd($adding)
            .finamiDay($today)
            .sheet(item: $selected) { payment in FinamiPaymentDetails(payment: payment).environment(\.finamiMask, maskAmounts || s.paymentMasked(payment.id)).environmentObject(s) }
            .confirmationDialog("Видалити розстрочку з активного плану?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { contract in
                Button("Видалити в архів", role: .destructive) { s.perform(.removeObligation(contract.id, FinamiEditConflictGuard(saved: contract))) }
                Button("Скасувати", role: .cancel) { removing = nil }
            } message: { _ in Text("Майбутні платежі буде прибрано. Банківські операції та історія оплат залишаться.") }
    }
}

// MARK: - Details of a payment

/// A round button with its name under it.
private struct FinamiLookQuickFace: View {
    @Environment(\.finamiLook) private var look
    let title: String, symbol: String
    var main = false
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).foregroundStyle(main ? look.filled.ink : look.palette.fill(1).ink)
                .frame(width: 50, height: 50).background(main ? look.filled.fill : look.palette.fill(1).color, in: Circle())
            Text(title).font(.caption).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity).contentShape(Rectangle()).accessibilityElement(children: .ignore).accessibilityLabel(title)
    }
}

struct FinamiLookPaymentDetails: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiMask) private var maskAmounts
    @Environment(\.dismiss) private var dismiss
    private let opened: FinamiPayment
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var photo: PhotosPickerItem?
    @State private var choosingPhoto = false
    @State private var photoLoading = false
    // A copy for the confirmation. It must not change while a person is looking at it.
    @State private var checkout: FinamiPayment?
    @State private var paymentSaved = false
    @State private var archive: Obligation?
    @State private var editSubscription: SubscriptionRecord?
    @State private var editObligation: Obligation?
    @State private var reminder: FinamiEdit<PersonalReminder>?
    init(payment: FinamiPayment) { opened = payment }

    // Edited on this screen too, so it always shows the saved payment.
    private var payment: FinamiPayment { s.upcomingPayments.first { $0.id == opened.id && $0.subscription == opened.subscription } ?? opened }
    private var contract: Obligation? { payment.subscription ? nil : s.db.obligations.first { $0.id == payment.id } }
    private var hidePayment: Bool { maskAmounts || s.privateAmounts || !FinamiWidgetPrivacyPolicy.showsPayment(subscription: payment.subscription, id: payment.id, hiddenSubscriptions: s.db.preferences?.designHiddenSubscriptions ?? []) }
    private func money(_ value: Int64) -> String { hidePayment ? "••••" : finamiShortMoney(value, payment.currency) }
    private func longDay(_ date: Date) -> String {
        if Calendar.current.isDate(date, equalTo: today, toGranularity: .year) { return date.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))) }
        return date.formatted(.finamiDate.day().month(.abbreviated).year().locale(Locale(identifier: "uk_UA")))
    }

    // MARK: The payment

    @ViewBuilder private var progress: some View {
        if let count = contract?.lookCount {
            FinamiLookSteps(paid: count.paid, total: count.total).padding(.top, 8)
            FinamiLookPair(payment.remaining.map { "лишилось " + money($0) } ?? "", color: look.muted) { Text("Сплачено \(count.paid) з \(count.total)") }.font(.footnote)
        } else if let remaining = payment.remaining {
            Text("Лишилось " + money(remaining) + (payment.confirmedSchedule == nil ? "" : " · за графіком банку")).font(.footnote).foregroundStyle(look.muted).padding(.top, 4)
        }
    }
    private var card: some View {
        let late = payment.overdue
        let when = late ? "прострочено, " + finamiLookOverdueText(payment.date, now: today) : finamiDaysUntilText(payment.date, now: today)
        return FinamiLookCard(.toPay, padding: 18) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 10) {
                    if let data = s.db.paymentPhotos?[payment.id], let image = FinamiImageCache.shared.image(data) {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
                    }
                    FinamiLookPair(payment.kind, color: look.muted) { Text(payment.name).font(.headline).fixedSize(horizontal: false, vertical: true) }.font(.footnote)
                }
                Text(money(payment.amount)).font(.largeTitle.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("qa.payment.amount")
                Text(longDay(payment.date) + " · " + when).font(.footnote).foregroundStyle(late ? look.danger : look.muted).fixedSize(horizontal: false, vertical: true)
                progress
                if photoLoading { ProgressView("Обробка фото…").font(.footnote).padding(.top, 6) }
                buttons.padding(.top, 14)
            }
        }
    }
    private var buttons: some View {
        HStack(alignment: .top, spacing: 4) {
            Button { checkout = payment } label: { FinamiLookQuickFace(title: "Сплачено", symbol: "checkmark", main: true) }
                .accessibilityHint("Знайти списання або записати нове").accessibilityIdentifier("qa.payment.pay")
            Button {
                if payment.subscription { editSubscription = s.db.subscriptions?.first { $0.id == payment.id } } else { editObligation = contract }
            } label: { FinamiLookQuickFace(title: "Змінити", symbol: "pencil") }.accessibilityIdentifier("qa.payment.edit")
            Button { reminder = s.lookReminderEdit(payment.id, title: payment.name, due: payment.date) } label: { FinamiLookQuickFace(title: "Нагадати", symbol: "bell") }
                .accessibilityIdentifier("qa.payment.remind")
            Menu {
                Button { choosingPhoto = true } label: { Label("Вибрати фотографію", systemImage: "photo") }.disabled(photoLoading)
                if s.db.paymentPhotos?[payment.id] != nil {
                    Button(role: .destructive) { s.change { $0.paymentPhotos?.removeValue(forKey: payment.id) } } label: { Label("Видалити фотографію", systemImage: "trash") }
                }
                if let contract, contract.kind == .installment {
                    Button(role: .destructive) { archive = contract } label: { Label("Видалити розстрочку", systemImage: "archivebox") }.accessibilityIdentifier("qa.installment.archive.details")
                }
            } label: { FinamiLookQuickFace(title: "Ще", symbol: "ellipsis") }.accessibilityIdentifier("qa.payment.more")
        }.buttonStyle(.plain)
    }

    // MARK: Figures and pages

    private var period: String? {
        guard payment.subscription, let record = s.db.subscriptions?.first(where: { $0.id == payment.id }) else { return nil }
        return record.period == .week ? "щотижня" : record.period == .month ? "щомісяця" : "щороку"
    }
    private var facts: some View {
        let paid = (s.db.paidRecords ?? []).filter { $0.paymentID == payment.id }.count
        let reminders = (s.db.reminders ?? []).filter { $0.linkedID == payment.id }
        let next = reminders.compactMap { s.reminderNextDates(now: Date())[$0.id] }.min()
        let shown = reminders.isEmpty ? "немає" : next.map(finamiLookDay) ?? (reminders.contains { $0.enabled } ? "дата минула" : "вимкнено")
        return FinamiLookCard {
            VStack(spacing: 0) {
                if let contract {
                    if s.db.preferences?.modernPaymentTotal != false { FinamiLookField(label: "Загальна сума", value: money(contract.target), chevron: false) }
                    if s.db.preferences?.modernPaymentMonthly != false, contract.monthly > 0, contract.monthly != payment.amount {
                        FinamiLookField(label: contract.confirmedSchedule == nil ? "Щомісячний платіж" : "Регулярний внесок (довідково)", value: money(contract.monthly), chevron: false)
                    }
                }
                if let period { FinamiLookField(label: "Повторюється", value: period, chevron: false) }
                if let last = payment.lastDate { FinamiLookField(label: "Останній платіж", value: longDay(last), chevron: false) }
                NavigationLink { FinamiLookPaymentReminders(id: payment.id, title: payment.name, due: payment.date) } label: {
                    FinamiLookField(label: "Нагадування", value: reminders.count > 1 ? shown + " · \(reminders.count)" : shown, last: paid == 0)
                }.accessibilityIdentifier("qa.payment.reminders")
                if paid > 0 {
                    NavigationLink { FinamiLookPaymentHistory(id: payment.id, masked: hidePayment) } label: { FinamiLookField(label: "Історія оплат", value: "\(paid)", last: true) }
                        .accessibilityIdentifier("qa.payment.history")
                }
            }.buttonStyle(.plain)
        }
    }
    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                card
                facts
                if let facts = contract?.bankContractSnapshot {
                    FinamiLookCard { VStack(alignment: .leading, spacing: 10) { FinamiBankFactsView(facts: facts, masked: hidePayment) }.font(.subheadline) }
                }
            }.foregroundStyle(look.ink).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .finamiPage().navigationTitle("Деталі платежу")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel("Закрити").accessibilityIdentifier("qa.payment.close") } }
    }
    private var sheets: some View {
        NavigationStack { page }
            .finamiDay($today)
            .sheet(item: $checkout, onDismiss: { if paymentSaved { dismiss() } }) { FinamiPaymentCheckout(payment: $0, onComplete: { paymentSaved = true; checkout = nil }).environment(\.finamiMask, hidePayment).environmentObject(s) }
            .sheet(item: $editSubscription) { SubscriptionEditor(.saved($0)).environment(\.finamiMask, hidePayment).environmentObject(s) }
            .sheet(item: $editObligation) { ObligationEditor(.saved($0)).environment(\.finamiMask, hidePayment).environmentObject(s) }
            .sheet(item: $reminder) { FinamiLookReminderSheet(edit: $0).environmentObject(s) }
    }
    var body: some View {
        sheets
            .confirmationDialog("Прибрати розстрочку з активного плану?", isPresented: Binding(get: { archive != nil }, set: { if !$0 { archive = nil } }), titleVisibility: .visible, presenting: archive) { contract in
                Button("Видалити в архів", role: .destructive) {
                    s.perform(.removeObligation(contract.id, FinamiEditConflictGuard(saved: contract))) { removed in if removed { dismiss() } }
                }
                Button("Скасувати", role: .cancel) {}
            } message: { _ in Text("Банківські операції та історія сплати залишаться. Розстрочку можна відновити з архіву.") }
            .photosPicker(isPresented: $choosingPhoto, selection: $photo, matching: .images)
            .onChange(of: photo) { item in
                guard let item, !photoLoading else { return }
                photoLoading = true
                let id = payment.id
                Task { @MainActor in
                    await s.savePaymentPhoto(item, for: id)
                    photoLoading = false; photo = nil
                }
            }
    }
}

/// Paid dates, the latest first. A linked debit opens; a removed one says so.
private struct FinamiLookPaymentHistory: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let id: String
    let masked: Bool
    @State private var operation: Operation?
    private func row(_ record: FinamiPaidRecord) -> some View {
        let linked = record.operationID.flatMap { id in s.db.operations.first { $0.id == id } }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                FinamiLookIcon(symbol: "checkmark", mark: .green, side: 38, paid: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.paidDate.formatted(FinamiDateText.day)).font(.subheadline)
                    Text(record.accountID.map { s.accountName($0) } ?? "Без списання").font(.footnote).foregroundStyle(look.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(s.paidRecordAmount(record, masked: masked)).font(.subheadline.weight(.semibold)).monospacedDigit().multilineTextAlignment(.trailing).accessibilityIdentifier("qa.payment.history.amount." + record.id)
            }
            if let linked { Button("Відкрити списання") { operation = linked }.buttonStyle(FinamiLookButtonStyle()) }
            else if record.operationID != nil { Text("Пов’язану операцію видалено").font(.footnote).foregroundStyle(look.warning) }
        }.padding(.vertical, 6)
    }
    var body: some View {
        let records = (s.db.paidRecords ?? []).filter { $0.paymentID == id }.sorted { $0.paidDate > $1.paidDate }
        ScrollView {
            FinamiLookCard {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if records.isEmpty { FinamiLookEmpty(text: "Оплат ще немає.", icon: "clock") }
                    ForEach(records) { record in
                        if record.id != records.first?.id { Divider().overlay(look.line) }
                        row(record)
                    }
                }
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .finamiPage().navigationTitle("Історія оплат")
        .sheet(item: $operation) { OpEditor(.saved($0)).environmentObject(s) }
    }
}

/// All reminders of one payment, each with its own date and time.
private struct FinamiLookPaymentReminders: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let id: String, title: String
    let due: Date
    @State private var removing: PersonalReminder?
    private var fresh: PersonalReminder {
        .init(title: title, date: max(Date().addingTimeInterval(3600), due.addingTimeInterval(-86_400)), linkedID: id, hideDetails: true)
    }
    var body: some View {
        let reminders = (s.db.reminders ?? []).filter { $0.linkedID == id }.sorted { $0.date < $1.date }
        ScrollView {
            FinamiLookCard {
                VStack(alignment: .leading, spacing: 6) {
                    if reminders.isEmpty { FinamiLookEmpty(text: "Нагадувань ще немає.", icon: "bell.slash") }
                    ForEach(reminders) { reminder in
                        HStack(spacing: 8) {
                            NavigationLink { ReminderEditor(.saved(reminder)) } label: {
                                FinamiLookLine(reminder.date.formatted(FinamiDateText.dayTime), detail: reminder.enabled ? reminder.recurrence.rawValue : "вимкнено") {
                                    FinamiLookDateLeaf(date: reminder.date)
                                }.contentShape(Rectangle())
                            }
                            Button { removing = reminder } label: { FinamiLookRound(symbol: "trash", side: 36) }
                                .accessibilityLabel("Видалити нагадування " + reminder.date.formatted(FinamiDateText.dayTime))
                        }.buttonStyle(.plain)
                    }
                    NavigationLink { ReminderEditor(.new(fresh)) } label: { Text("Додати нагадування") }.buttonStyle(FinamiLookButtonStyle(role: .main(.blue))).padding(.top, 6)
                    FinamiLookNote(text: "Можна створити кілька нагадувань із власними датою та часом.")
                }
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .finamiPage().navigationTitle("Нагадування")
        .confirmationDialog("Видалити нагадування?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { reminder in
            Button("Видалити", role: .destructive) { s.perform(.removeReminders([reminder])) }
            Button("Скасувати", role: .cancel) {}
        }
    }
}
