import SwiftUI

// The windows of «Ще» in the new look: payments and debts. A window shows and explains; every change of money or of a record
// goes through the same commands and editors as before, with the same conflict check. One row opens in place, the rest stay short.

extension Store {
    /// The history and the dates of a payment, or nil when the record has no coming payment.
    func lookPayment(_ id: String, subscription: Bool) -> FinamiPayment? { upcomingPayments.first { $0.id == id && $0.subscription == subscription } }
    /// The account of the last recorded payment. The record itself does not name an account.
    func lookLastAccount(_ id: String) -> Account? {
        let last = finamiLastPaymentAccount(id, records: db.paidRecords ?? [], accounts: Set(db.accounts.map(\.id)))
        return last.flatMap { account in db.accounts.first { $0.id == account } }
    }
    func lookReminder(_ id: String) -> PersonalReminder? { finamiReminderToEdit(db.reminders ?? [], for: id, now: Date()).flatMap { $0.enabled ? $0 : nil } }
    /// «за 1 день», «у день оплати» or the date itself when the reminder has nothing to do with this payment date.
    func lookReminderText(_ id: String, before due: Date) -> String {
        guard let reminder = lookReminder(id), let date = reminderNextDates(now: Date())[reminder.id] else { return "не налаштовано" }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: due)).day ?? -1
        if days == 0 { return "у день оплати" }
        if days > 0 && days <= 31 { return "за \(days) " + finamiUkrainianCount(days, "день", "дні", "днів") }
        return finamiLookDay(date)
    }
    /// The linked reminder, or a new one a day before the date at 10:00, never in the past.
    func lookReminderEdit(_ id: String, title: String, due: Date) -> FinamiEdit<PersonalReminder> {
        if let saved = finamiReminderToEdit(db.reminders ?? [], for: id, now: Date()) { return .saved(saved) }
        let calendar = Calendar.current, eve = calendar.date(byAdding: .day, value: -1, to: due) ?? due
        let morning = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: eve) ?? eve
        return .new(.init(title: title, date: max(Date().addingTimeInterval(3600), morning), linkedID: id, hideDetails: true))
    }
}
/// A reminder editor is a pushed page elsewhere; here it gets a navigation bar of its own.
struct FinamiLookReminderSheet: View {
    let edit: FinamiEdit<PersonalReminder>
    var body: some View { NavigationStack { ReminderEditor(edit) } }
}
/// Two or three buttons in a row, or one under another when the texts do not fit.
struct FinamiLookButtons<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { content.lineLimit(1) }
            VStack(spacing: 8) { content }
        }
    }
}
/// A note under the rows.
struct FinamiLookNote: View {
    @Environment(\.finamiLook) private var look
    let text: String
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
    }
}
/// A page behind a window.
struct FinamiLookLink<Destination: View>: View {
    @Environment(\.finamiLook) private var look
    let title: String, symbol: String
    @ViewBuilder let destination: () -> Destination
    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 24).accessibilityHidden(true)
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            }.font(.subheadline).foregroundStyle(look.ink).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
/// Shares of a whole as one strip. No numbers on it: they are in the rows.
struct FinamiLookStrip: View {
    let values: [Int64]
    let colors: [Color]
    var body: some View {
        let total = values.reduce(0.0) { $0 + Double(max(0, $1)) }
        GeometryReader { box in
            let width = max(0, box.size.width - CGFloat(max(0, values.count - 1)) * 2)
            HStack(spacing: 2) {
                ForEach(values.indices, id: \.self) { index in
                    colors[index % max(1, colors.count)].frame(width: total > 0 ? width * CGFloat(Double(max(0, values[index])) / total) : 0)
                }
            }
        }.frame(height: 8).clipShape(Capsule()).accessibilityHidden(true)
    }
}

// MARK: - Subscriptions

struct FinamiLookSubscriptions: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @State private var paused = false
    @State private var opened: String?
    @State private var adding: FinamiLookNew?
    @State private var edit: SubscriptionRecord?
    @State private var details: FinamiPayment?
    @State private var reminder: FinamiEdit<PersonalReminder>?
    @State private var remove: SubscriptionRecord?
    @State private var saving = false

    private static let strip: [UInt32] = [0x2FBF7F, 0xFF6B72, 0x6F9BFF, 0xFFB36B, 0xB9A8FF, 0x3CBED2]
    private var records: [SubscriptionRecord] { (s.db.subscriptions ?? []).sorted { ($0.next, $0.name) < ($1.next, $1.name) } }
    private func perYear(_ period: SubscriptionPeriod) -> Int64 { period == .week ? 52 : period == .month ? 12 : 1 }
    private func name(_ period: SubscriptionPeriod) -> String { period == .week ? "щотижня" : period == .month ? "щомісяця" : "щороку" }
    /// «450 ₴ + 10 $»; currencies are never added together. nil: a price does not fit.
    private func total(_ records: [SubscriptionRecord], yearly: Bool) -> String? {
        var parts: [String] = []
        for code in ["UAH", "USD"] {
            let prices = records.filter { $0.currency == code }.map { record -> Int64? in
                if !yearly { return finamiMonthlyPrice(record.amount, perYear: perYear(record.period)) }
                let year = record.amount.multipliedReportingOverflow(by: perYear(record.period))
                return record.amount >= 0 && !year.overflow ? year.partialValue : nil
            }
            guard !prices.contains(nil), let sum = finamiSafeSum(prices.compactMap { $0 }) else { return nil }
            if sum > 0 { parts.append(finamiShortMoney(sum, code)) }
        }
        return parts.isEmpty ? finamiShortMoney(0) : parts.joined(separator: " + ")
    }
    @ViewBuilder private func summary(_ active: [SubscriptionRecord]) -> some View {
        let masked = s.privateAmounts || active.contains { s.paymentMasked($0.id) }
        let month = masked ? "••••" : total(active, yearly: false) ?? "Недоступно"
        let year = masked ? "•••• на рік" : total(active, yearly: true).map { $0 + " на рік" } ?? ""
        FinamiLookPair(year, color: look.muted) {
            (Text(month).font(.title.weight(.bold)) + Text(" / міс").font(.subheadline).foregroundColor(look.muted)).monospacedDigit()
        }.font(.subheadline)
        if !masked, active.count > 1 {
            let shares = active.map { finamiMonthlyPrice($0.amount, perYear: perYear($0.period)) ?? 0 }
            let same = active.allSatisfy { $0.currency == active[0].currency }
            if same, shares.allSatisfy({ $0 > 0 }) { FinamiLookStrip(values: shares, colors: Self.strip.map(finamiPaletteColor)) }
        }
    }
    /// Paid further ahead than one ordinary period.
    private func prepaid(_ record: SubscriptionRecord) -> Bool {
        guard record.active, let usual = FinamiRecurrence.nextDue(after: Date(), adding: record.period.component, step: record.period.step) else { return false }
        return record.next > usual
    }
    private func detail(_ record: SubscriptionRecord) -> String {
        if !record.active { return name(record.period) + " · на паузі" }
        if prepaid(record) { return "оплачено наперед · до " + finamiLookDay(record.next) }
        let late = record.next < Calendar.current.startOfDay(for: Date())
        return name(record.period) + " · " + (late ? "прострочено " : "") + finamiLookDay(record.next)
    }
    private func store(_ record: SubscriptionRecord, _ update: (inout SubscriptionRecord) -> Void) {
        guard !saving else { return }
        var next = record
        update(&next)
        guard next != record else { return }
        saving = s.perform(.saveSubscription(next, FinamiEditConflictGuard(saved: record))) { _ in saving = false }
    }
    private func delete(_ record: SubscriptionRecord) {
        s.perform(.removeSubscription(record.id, FinamiEditConflictGuard(saved: record))) { removed in
            // The photo is kept on the device only; it goes with the subscription.
            if removed { UserDefaults.standard.removeObject(forKey: finamiSubscriptionPhotoKey(record.id)) }
        }
        remove = nil
    }
    private func toggleHidden(_ id: String) {
        s.changeAppearance { p in
            var ids = Set(p.designHiddenSubscriptions ?? [])
            if !ids.insert(id).inserted { ids.remove(id) }
            p.designHiddenSubscriptions = ids.isEmpty ? nil : ids.sorted()
        }
    }
    private func price(_ record: SubscriptionRecord) -> String { s.paymentMasked(record.id) ? "••••" : finamiShortMoney(record.amount, record.currency) }
    private func fields(_ record: SubscriptionRecord) -> some View {
        let hidden = (s.db.preferences?.designHiddenSubscriptions ?? []).contains(record.id) // finami-privacy-allow: shows the per-subscription switch
        return VStack(alignment: .leading, spacing: 0) {
            Button { edit = record } label: { FinamiLookField(label: "Ціна й період", value: price(record) + " · " + name(record.period)) }
            if record.active {
                Button { edit = record } label: { FinamiLookField(label: "Наступна оплата", value: finamiLookDay(record.next)) }
                Button { reminder = s.lookReminderEdit(record.id, title: record.name, due: record.next) } label: { FinamiLookField(label: "Нагадати", value: s.lookReminderText(record.id, before: record.next)) }
                    .accessibilityIdentifier("qa.look.subscription.reminder")
            }
            if let account = s.lookLastAccount(record.id) { FinamiLookField(label: "Востаннє з рахунку", value: account.name, chevron: false) }
            Button { toggleHidden(record.id) } label: { FinamiLookField(label: "Сума", value: hidden ? "приховано · показати" : "видно · приховати", last: true, chevron: false) }
        }.buttonStyle(.plain)
    }
    private func actions(_ record: SubscriptionRecord) -> some View {
        FinamiLookButtons {
            Button { store(record) { $0.active.toggle() } } label: { Label(record.active ? "Пауза" : "Поновити", systemImage: record.active ? "pause.fill" : "play.fill") }
                .buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.look.subscription.pause")
            Button { if let payment = s.lookPayment(record.id, subscription: true) { details = payment } else { edit = record } } label: { Label("Історія", systemImage: "clock.arrow.circlepath") }
                .buttonStyle(FinamiLookButtonStyle())
            Button { remove = record } label: { Label("Видалити", systemImage: "trash") }
                .buttonStyle(FinamiLookButtonStyle(role: .danger)).accessibilityIdentifier("qa.look.subscription.delete")
        }.disabled(saving)
    }
    private func row(_ record: SubscriptionRecord) -> some View {
        FinamiLookExpandable(record.id, opened: $opened) {
            FinamiLookLine(record.name, detail: detail(record), value: price(record)) {
                FinamiSubscriptionTile(id: record.id, name: record.name, tint: look.accent, side: 34)
            }
        } details: {
            VStack(alignment: .leading, spacing: 10) { fields(record); actions(record) }
        }
    }
    private var list: some View {
        let all = records, active = all.filter(\.active), resting = all.filter { !$0.active }, shown = paused ? resting : active
        return FinamiLookWindow("Підписки", addLabel: "Додати підписку", add: { adding = .subscription }) {
            summary(active)
            FinamiLookChips(options: [(false, "Активні \(active.count)"), (true, "Призупинені \(resting.count)")], selection: $paused, identifier: "qa.look.subscriptions.filter")
            if shown.isEmpty { FinamiLookEmpty(text: paused ? "Призупинених підписок немає." : "Активних підписок немає. Натисни «＋», щоб додати.", icon: "repeat") }
            ForEach(shown) { row($0) }
            FinamiLookLink(title: "Знайти підписки серед операцій", symbol: "sparkle.magnifyingglass") { FinamiRecurringSuggestionsView() }
            FinamiLookNote(text: "Натисни підписку — вона розкриється тут же.")
        }
    }
    var body: some View {
        list
            .onChange(of: paused) { _ in opened = nil }
            .finamiLookAdd($adding)
            .sheet(item: $edit) { SubscriptionEditor(.saved($0)).environmentObject(s) }
            .sheet(item: $details) { FinamiPaymentDetails(payment: $0).environmentObject(s) }
            .sheet(item: $reminder) { FinamiLookReminderSheet(edit: $0).environmentObject(s) }
            .confirmationDialog("Видалити підписку?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }), titleVisibility: .visible, presenting: remove) { record in
                Button("Видалити «\(record.name)»", role: .destructive) { delete(record) }
                Button("Скасувати", role: .cancel) { remove = nil }
            } message: { _ in Text("Операції залишаться. Щоб лише зупинити нагадування й оплати, вибери «Пауза».") }
    }
}

// MARK: - Instalments

struct FinamiLookInstallments: View {
    private struct Checkout: Identifiable { let payment: FinamiPayment, early: Bool; var id: String { payment.id + (early ? "-early" : "") } }
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @State private var opened: String?
    @State private var prepared = false
    @State private var adding: FinamiLookNew?
    @State private var checkout: Checkout?
    @State private var details: FinamiPayment?
    @State private var edit: Obligation?
    @State private var reminder: FinamiEdit<PersonalReminder>?
    @State private var archive: Obligation?
    @State private var purge: Obligation?
    @State private var showArchive = false

    private var rows: [Obligation] { s.db.obligations.filter { $0.kind == .installment }.sorted(by: finamiLookOpenFirst) }
    private func money(_ value: Int64, _ o: Obligation) -> String { s.paymentMasked(o.id) ? "••••" : finamiShortMoney(value) }
    private func until(_ o: Obligation) -> String? {
        s.lookPayment(o.id, subscription: false)?.lastDate.map {
            "до " + $0.formatted(.finamiDate.day().month(.abbreviated).year().locale(Locale(identifier: "uk_UA")))
        }
    }
    @ViewBuilder private func icon(_ o: Obligation, side: CGFloat) -> some View {
        // The number of payments is not a sum, so it stays visible when amounts are hidden.
        if let count = o.lookCount { FinamiLookRing(paid: count.paid, total: count.total, side: side) }
        else { FinamiBrandTile(name: o.name, icon: "creditcard.fill", tint: look.accent, side: min(side, 40), paymentStyle: true).frame(width: side) }
    }
    private func open(_ o: Obligation) { if let payment = s.lookPayment(o.id, subscription: false) { details = payment } else { edit = o } }
    private func headline(_ o: Obligation) -> some View {
        let parts = [until(o), o.monthly > 0 ? money(o.monthly, o) + " / міс" : nil].compactMap { $0 }
        return HStack(spacing: 14) {
            icon(o, side: 76)
            VStack(alignment: .leading, spacing: 2) {
                Text("Лишилось").font(.footnote).foregroundStyle(look.muted)
                Text(money(o.remaining, o)).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Text(parts.joined(separator: " · ")).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.accessibilityElement(children: .combine)
    }
    private func fields(_ o: Obligation) -> some View {
        VStack(spacing: 0) {
            FinamiLookField(label: "Сплачено", value: money(o.paid, o), chevron: false)
            FinamiLookField(label: "Усього", value: money(o.target, o), chevron: false)
            if o.remaining > 0 {
                Button { open(o) } label: { FinamiLookField(label: "Наступний внесок", value: finamiLookDay(o.due) + " · " + money(o.nextCharge, o)) }
                Button { reminder = s.lookReminderEdit(o.id, title: o.name, due: o.due) } label: { FinamiLookField(label: "Нагадати", value: s.lookReminderText(o.id, before: o.due)) }
            }
            if let account = s.lookLastAccount(o.id) { FinamiLookField(label: "Востаннє з рахунку", value: account.name, chevron: false) }
            Button { open(o) } label: { FinamiLookField(label: "Деталі й історія оплат", value: "", last: true) }
        }.buttonStyle(.plain)
    }
    @ViewBuilder private func actions(_ o: Obligation) -> some View {
        if let payment = s.lookPayment(o.id, subscription: false) {
            FinamiLookButtons {
                Button("Сплачено") { checkout = .init(payment: payment, early: false) }.buttonStyle(FinamiLookButtonStyle(role: .main(.violet))).accessibilityIdentifier("qa.look.installment.pay")
                Button("Достроково") { checkout = .init(payment: payment, early: true) }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.look.installment.early")
            }
        }
        FinamiLookButtons {
            Button("Змінити") { edit = o }.buttonStyle(FinamiLookButtonStyle())
            Button("В архів") { archive = o }.buttonStyle(FinamiLookButtonStyle(role: .danger))
        }
    }
    private func row(_ o: Obligation) -> some View {
        let late = o.remaining > 0 && o.due < Calendar.current.startOfDay(for: Date())
        let detail = o.remaining == 0 ? "сплачено повністю" : (late ? "прострочено · " : "наступний ") + finamiLookDay(o.due)
        return FinamiLookExpandable(o.id, opened: $opened) {
            FinamiLookLine(o.name, detail: detail, value: money(o.remaining, o)) { icon(o, side: 40) }
        } details: {
            VStack(alignment: .leading, spacing: 10) { headline(o); fields(o); actions(o) }
        }
    }
    @ViewBuilder private var archived: some View {
        let old = s.db.removedInstallments ?? []
        if !old.isEmpty {
            Button { showArchive.toggle() } label: { FinamiLookField(label: "Архів розстрочок", value: "\(old.count) " + (showArchive ? "⌃" : "⌄"), chevron: false) }
                .buttonStyle(.plain).accessibilityValue(showArchive ? "Розгорнуто" : "Згорнуто")
            if showArchive {
                ForEach(old) { o in
                    VStack(alignment: .leading, spacing: 8) {
                        FinamiLookLine(o.name, detail: "Операції та історія оплат збережені", value: money(o.remaining, o)) { FinamiLookIcon(symbol: "archivebox", mark: .blue) }
                        FinamiLookButtons {
                            Button("Відновити") { s.perform(.restoreInstallment(o)) }.buttonStyle(FinamiLookButtonStyle())
                            Button("Видалити назавжди") { purge = o }.buttonStyle(FinamiLookButtonStyle(role: .danger))
                        }
                    }.padding(.vertical, 6)
                }
                FinamiLookNote(text: "Відновлення повертає графік. Нагадування та прив’язку до партнерської групи налаштуй повторно.")
            }
        }
    }
    @ViewBuilder private func summary(_ open: [Obligation]) -> some View {
        if !open.isEmpty {
            let masked = open.contains { s.paymentMasked($0.id) }
            HStack(spacing: 10) {
                FinamiLookFigure(label: "На місяць", value: masked ? "••••" : finamiSafeSum(open.map(\.lookMonthly)).map { finamiShortMoney($0) } ?? "Недоступно")
                FinamiLookFigure(label: "Лишилось", value: masked ? "••••" : finamiSafeSum(open.map(\.remaining)).map { finamiShortMoney($0) } ?? "Недоступно")
            }
        }
    }
    private var list: some View {
        let all = rows
        return FinamiLookWindow("Розстрочки", addLabel: "Додати розстрочку", add: { adding = .installment }) {
            summary(all.filter { $0.remaining > 0 })
            if all.isEmpty { FinamiLookEmpty(text: "Розстрочок немає. Натисни «＋» або додай зі скриншота.", icon: "creditcard") }
            ForEach(all) { row($0) }
            FinamiLookLink(title: "Додати зі скриншота", symbol: "doc.viewfinder") { FinamiScanView(initialMode: .installment) }
            archived
            FinamiLookNote(text: "«Сплачено» знаходить списання або записує нове. «Достроково» підставляє весь залишок — звір його з банком.")
        }
    }
    private var sheets: some View {
        list
            .onAppear { if !prepared { prepared = true; opened = rows.first { $0.remaining > 0 }?.id } }
            .finamiLookAdd($adding)
            .sheet(item: $checkout) { item in FinamiPaymentCheckout(payment: item.payment, early: item.early) { checkout = nil }.environmentObject(s) }
            .sheet(item: $details) { FinamiPaymentDetails(payment: $0).environmentObject(s) }
            .sheet(item: $edit) { ObligationEditor(.saved($0)).environmentObject(s) }
            .sheet(item: $reminder) { FinamiLookReminderSheet(edit: $0).environmentObject(s) }
    }
    var body: some View {
        sheets
            .confirmationDialog("Прибрати розстрочку з активного плану?", isPresented: Binding(get: { archive != nil }, set: { if !$0 { archive = nil } }), titleVisibility: .visible, presenting: archive) { o in
                Button("Видалити в архів", role: .destructive) { s.perform(.removeObligation(o.id, FinamiEditConflictGuard(saved: o))); archive = nil }
                Button("Скасувати", role: .cancel) { archive = nil }
            } message: { _ in Text("Банківські операції та історія сплати залишаться. Майбутні платежі й нагадування буде прибрано. Розстрочку можна відновити з архіву.") }
            .alert("Видалити запис з архіву назавжди?", isPresented: Binding(get: { purge != nil }, set: { if !$0 { purge = nil } }), presenting: purge) { o in
                Button("Видалити назавжди", role: .destructive) { s.perform(.purgeInstallment(o), forceSnapshot: true); purge = nil }
                Button("Скасувати", role: .cancel) { purge = nil }
            } message: { _ in Text("Буде видалено архівний договір і можливість його відновлення. Проведені операції, історія оплат та баланси не змінюються.") }
    }
}
extension Obligation {
    /// Paid and all payments of a contract, when its numbers give them exactly. A count is not a sum: it stays when sums are hidden.
    var lookCount: (paid: Int, total: Int)? {
        finamiPaymentCount(target: target, paid: paid, monthly: monthly, confirmedSchedule: confirmedSchedule != nil)
    }
}
/// Open records first, then by date and name; closed ones at the end.
func finamiLookOpenFirst(_ a: Obligation, _ b: Obligation) -> Bool {
    (a.remaining == 0 ? 1 : 0, a.due, a.name) < (b.remaining == 0 ? 1 : 0, b.due, b.name)
}

// MARK: - Debts

struct FinamiLookDebts: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @State private var opened: String?
    @State private var prepared = false
    @State private var adding: FinamiLookNew?
    @State private var edit: Obligation?
    @State private var details: FinamiPayment?
    @State private var checkout: FinamiPayment?
    @State private var reminder: FinamiEdit<PersonalReminder>?

    private func debts(_ kind: ObligationKind) -> [Obligation] { s.db.obligations.filter { $0.kind == kind }.sorted(by: finamiLookOpenFirst) }
    private func signed(_ o: Obligation) -> String {
        if s.paymentMasked(o.id) { return "••••" }
        return o.remaining == 0 ? finamiShortMoney(0) : (o.kind == .owed ? "+" : "−") + finamiShortMoney(o.remaining)
    }
    private func total(_ rows: [Obligation], sign: String) -> String {
        if rows.contains(where: { s.paymentMasked($0.id) }) { return "••••" }
        guard let sum = finamiSafeSum(rows.map(\.remaining)) else { return "Недоступно" }
        return (sum > 0 ? sign : "") + finamiShortMoney(sum)
    }
    private func avatar(_ o: Obligation) -> some View {
        let paint = look.mark(o.kind == .owed ? .green : .orange)
        return Text(finamiNameInitial(o.name)).font(.system(size: 15, weight: .bold)).foregroundStyle(paint.ink).frame(width: 34, height: 34).background(paint.fill, in: Circle()).accessibilityHidden(true)
    }
    @ViewBuilder private func progress(_ o: Obligation) -> some View {
        if !s.paymentMasked(o.id), o.target > 0 {
            FinamiLookPair("\(finamiPercent(o.paid, of: o.target) ?? 0)%", color: look.muted) {
                Text("Повернуто \(finamiShortMoney(o.paid)) з \(finamiShortMoney(o.target))")
            }.font(.footnote)
            FinamiLookBar(share: finamiShare(o.paid, of: o.target), color: look.incomeBar)
        }
    }
    private func fields(_ o: Obligation) -> some View {
        VStack(spacing: 0) {
            Button { edit = o } label: { FinamiLookField(label: "Повернути до", value: finamiLookDay(o.due)) }
            Button { if let payment = s.lookPayment(o.id, subscription: false) { details = payment } else { edit = o } } label: { FinamiLookField(label: "Деталі й історія", value: "", last: true) }
        }.buttonStyle(.plain)
    }
    @ViewBuilder private func actions(_ o: Obligation) -> some View {
        let owed = o.kind == .owed
        if o.remaining > 0 {
            FinamiLookButtons {
                Button(owed ? "Повернули частину" : "Повернути") {
                    // A debt of mine is an ordinary payment; money that comes back to me is written in the editor.
                    if !owed, let payment = s.lookPayment(o.id, subscription: false) { checkout = payment } else { edit = o }
                }.buttonStyle(FinamiLookButtonStyle(role: .main(.green))).accessibilityIdentifier("qa.look.debt.return")
                Button("Нагадати") { reminder = s.lookReminderEdit(o.id, title: (owed ? "Мають повернути борг: " : "Повернути борг: ") + o.name, due: o.due) }
                    .buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.look.debt.remind")
            }
        } else { Button("Змінити або видалити") { edit = o }.buttonStyle(FinamiLookButtonStyle()) }
    }
    private func row(_ o: Obligation) -> some View {
        let owed = o.kind == .owed, late = o.remaining > 0 && o.due < Calendar.current.startOfDay(for: Date())
        let state = o.remaining == 0 ? "закрито" : (late ? "прострочено · " : "до ") + finamiLookDay(o.due)
        return FinamiLookExpandable(o.id, opened: $opened) {
            FinamiLookLine(o.name, detail: (owed ? "мені винні · " : "я винен · ") + state, value: signed(o), valueColor: owed ? look.positive : look.warning) { avatar(o) }
        } details: {
            VStack(alignment: .leading, spacing: 10) { progress(o); fields(o); actions(o) }
        }
    }
    private var list: some View {
        let owed = debts(.owed), owe = debts(.owe)
        return FinamiLookWindow("Борги", mark: .green, addLabel: "Додати борг", add: { adding = .debtChoice }) {
            HStack(spacing: 10) {
                FinamiLookFigure(label: "Мені винні", value: total(owed, sign: "+"), color: look.positive)
                FinamiLookFigure(label: "Я винен", value: total(owe, sign: "−"), color: look.warning)
            }
            if owed.isEmpty && owe.isEmpty { FinamiLookEmpty(text: "Боргів немає. Натисни «＋», щоб записати.", icon: "person.2") }
            ForEach(owed) { row($0) }
            ForEach(owe) { row($0) }
            FinamiLookNote(text: "«Нагадати» — сповіщення тобі, а не боржнику.")
        }
    }
    var body: some View {
        list
            .onAppear { if !prepared { prepared = true; opened = (debts(.owed) + debts(.owe)).first { $0.remaining > 0 }?.id } }
            .finamiLookAdd($adding)
            .sheet(item: $edit) { ObligationEditor(.saved($0)).environmentObject(s) }
            .sheet(item: $details) { FinamiPaymentDetails(payment: $0).environmentObject(s) }
            .sheet(item: $checkout) { payment in FinamiPaymentCheckout(payment: payment) { checkout = nil }.environmentObject(s) }
            .sheet(item: $reminder) { FinamiLookReminderSheet(edit: $0).environmentObject(s) }
    }
}
