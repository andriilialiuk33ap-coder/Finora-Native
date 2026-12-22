import SwiftUI

// Full live list, not a truncated snapshot of the dashboard. Archived contracts
// are removed from future planning while preserving ledger and paid history.
struct FinamiAllUpcomingPayments: View {
    @EnvironmentObject private var s: Store
    var filter: String = "all"
    var maskAmounts = false
    var body: some View {
        if s.usesNewLook { FinamiLookAllPayments(filter: filter, maskAmounts: maskAmounts) } else { FinamiClassicUpcomingPayments(filter: filter, maskAmounts: maskAmounts) }
    }
}
private struct FinamiClassicUpcomingPayments: View {
    @EnvironmentObject private var s: Store
    var filter: String = "all"
    var maskAmounts = false
    @State private var selected: FinamiPayment?
    @State private var removing: Obligation?
    @State private var search = ""
    @State private var selectedDay = Date()
    @State private var calendarMode = false

    init(filter: String = "all", maskAmounts: Bool = false) {
        self.filter = filter
        self.maskAmounts = maskAmounts
    }
    private var payments: [FinamiPayment] {
        s.upcomingPayments.filter { p in
            switch filter {
            case "installments": return !p.subscription && p.kind == ObligationKind.installment.title
            case "subscriptions": return p.subscription
            case "recurring": return p.subscription || p.kind == ObligationKind.recurring.title || p.kind == ObligationKind.installment.title
            default: return true
            }
        }
    }
    var body: some View {
        let all = payments
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched = term.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(term) || $0.kind.localizedCaseInsensitiveContains(term) }
        let visible = calendarMode ? searched.filter { Calendar.current.isDate($0.date, inSameDayAs: selectedDay) } : searched
        FinamiList {
            FinamiScreenIntro(title: "План оплат", detail: "Переглядай найближчі платежі списком або за датою.", icon: "calendar.badge.clock")
            Section {
                Picker("Вигляд", selection: $calendarMode) { Text("Список").tag(false); Text("За датою").tag(true) }.pickerStyle(.segmented)
                if calendarMode { DatePicker("Дата", selection: $selectedDay, displayedComponents: .date).datePickerStyle(.graphical).environment(\.locale, Locale(identifier: "uk_UA")) }
            }
            Section {
                if visible.isEmpty { Text(calendarMode ? "На обрану дату немає платежів у цьому списку" : term.isEmpty ? "Немає запланованих платежів" : "Нічого не знайдено").foregroundStyle(.secondary) }
                ForEach(visible) { p in
                    Button { selected = p } label: {
                        HStack {
                            if let data = s.db.paymentPhotos?[p.id], let image = FinamiImageCache.shared.image(data) { Image(uiImage: image).resizable().scaledToFill().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 8)) } else { FinamiBrandTile(name: p.name, icon: p.subscription ? "repeat" : "creditcard.fill", tint: .indigo, side: 36) }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.name).font(.headline)
                                Text(p.kind + " · " + p.date.formatted(FinamiDateText.day)).font(.caption).foregroundStyle(.secondary)
                                if p.confirmedSchedule != nil { Text("За графіком банку").font(.caption).foregroundStyle(.secondary) }
                                if p.overdue { Text("Прострочено").font(.caption).foregroundStyle(Color.finamiWarning) }
                            }
                            Spacer()
                            Text(maskAmounts || s.paymentMasked(p.id) ? "••••" : s.visibleMoney(p.amount, p.currency)).monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("qa.upcoming.row." + p.id)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if !p.subscription && p.kind == ObligationKind.installment.title {
                            Button(role: .destructive) {
                                removing = s.db.obligations.first { $0.id == p.id && $0.kind == .installment }
                            } label: {
                                Label("Видалити", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text(calendarMode ? "На обрану дату: \(visible.count)" : term.isEmpty ? "Усього: \(all.count)" : "Знайдено: \(visible.count) з \(all.count)")
                    .accessibilityIdentifier("qa.upcoming.count")
            }
            if filter == "all" || filter == "installments" { NavigationLink("Усі розстрочки, включно зі сплаченими") { Obligations(kind: .installment).environment(\.finamiMask, maskAmounts) } }
            NavigationLink("Календар платежів") { CalendarView().environment(\.finamiMask, maskAmounts) }
        }.finamiPage().navigationTitle("Усі платежі").searchable(text: $search, prompt: "Назва або тип платежу")
        .sheet(item: $selected) { p in FinamiPaymentDetails(payment: p).environment(\.finamiMask, maskAmounts || s.paymentMasked(p.id)) }
        .confirmationDialog(
            "Видалити розстрочку з активного плану?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { contract in
            Button("Видалити в архів", role: .destructive) {
                s.perform(.removeObligation(contract.id, FinamiEditConflictGuard(saved: contract)))
            }
            Button("Скасувати", role: .cancel) { removing = nil }
        } message: { _ in Text("Майбутні платежі буде прибрано. Банківські операції та історія оплат залишаться.") }
    }
}
struct FinamiAllPaymentsLink: View {
    var count: Int
    var filter: String = "all"
    var masked = false
    var body: some View {
        NavigationLink { FinamiAllUpcomingPayments(filter: filter, maskAmounts: masked) } label: {
            HStack { Text("Усього: \(count)").font(.subheadline.weight(.medium)); Spacer(); Text("Відкрити всі").font(.caption); Image(systemName: "chevron.right").font(.caption.weight(.semibold)) }
                .foregroundStyle(Color.accentColor).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.upcoming.all." + filter)
    }
}
