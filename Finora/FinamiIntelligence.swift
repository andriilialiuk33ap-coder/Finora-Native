import SwiftUI

@MainActor extension Store {
    var recurringPriceChanges: [FinamiRecurringCandidate] {
        // One pass over each list. Comparing every candidate with every subscription normalized the same names many times.
        func key(_ name: String, _ currency: String) -> String { currency + "|" + finamiMerchantKey(name) }
        let records = Dictionary(grouping: (db.subscriptions ?? []).filter(\.active), by: { key($0.name, $0.currency) })
        let groups = Dictionary(grouping: recurringCandidates, by: { key($0.merchant, $0.currency) })
        return recurringCandidates.filter { candidate in
            // A bill that differs every month has no price to grow.
            guard !candidate.variable else { return false }
            let name = key(candidate.merchant, candidate.currency)
            guard groups[name]?.count == 1, let matches = records[name], matches.count == 1, let record = matches.first, record.amount > 0 else { return false }
            return candidate.amount > record.amount && Double(candidate.amount - record.amount) / Double(record.amount) >= 0.05
        }
    }
    var recurringSuggestions: [FinamiRecurringCandidate] {
        let existing = Set((db.subscriptions ?? []).map { finamiMerchantKey($0.name) })
        let obligations = Set(db.obligations.filter { $0.kind == .recurring || $0.kind == .installment }.map { finamiMerchantKey($0.name) })
        let dismissed = Set(db.dismissedRecurringSuggestions ?? [])
        return recurringCandidates.filter { candidate in
            guard !dismissed.contains(candidate.id) else { return false }
            let merchant = finamiMerchantKey(candidate.merchant)
            return !existing.contains(merchant) && !obligations.contains(merchant)
        }
    }
    func acceptRecurringSuggestion(_ suggestion: FinamiRecurringCandidate) -> Bool {
        guard recurringSuggestions.contains(where: { $0 == suggestion }) else { error = "Пропозиція змінилася. Онови список."; return false }
        return change { d in
            var record = SubscriptionRecord(name: suggestion.merchant, amount: suggestion.amount, currency: suggestion.currency, period: suggestion.cadence == "week" ? .week : suggestion.cadence == "year" ? .year : .month, next: suggestion.next, active: true, automatic: false, notes: suggestion.variable ? "Виявлено за історією оплат; сума щоразу інша, тут вказано орієнтовну." : "Виявлено за історією оплат; перевір тариф і наступну дату.")
            record.billingDay = suggestion.billingDay
            d.subscriptions = (d.subscriptions ?? []) + [record]
            d.dismissedRecurringSuggestions = (d.dismissedRecurringSuggestions ?? []) + [suggestion.id]
        }
    }
}
struct FinamiRecurringSuggestionsView: View {
    @EnvironmentObject private var s: Store
    @State private var selected: FinamiRecurringCandidate?
    private func cadence(_ suggestion: FinamiRecurringCandidate) -> String {
        suggestion.cadence == "week" ? "Щотижня" : suggestion.cadence == "year" ? "Щороку" : "Щомісяця"
    }
    private func basis(_ suggestion: FinamiRecurringCandidate) -> String {
        if suggestion.variable { return "Підстава: по одному списанню в кожному з останніх 4 місяців. Сума щоразу інша, показано звичайну." }
        if suggestion.cadence == "year" { return "Підстава: списання приблизно раз на рік, знайдено \(suggestion.count)." }
        return "Підстава: останні 3 списання мають однаковий інтервал і близьку суму."
    }
    private func amount(_ suggestion: FinamiRecurringCandidate) -> String {
        if s.recurringMasked(suggestion) { return "••••" }
        return (suggestion.variable ? "≈ " : "") + s.visibleMoney(suggestion.amount, suggestion.currency)
    }
    var body: some View {
        let suggestions = s.recurringSuggestions
        FinamiList {
            Section { Text("Finami шукає щотижневі, щомісячні та щорічні списання одного продавця на одному рахунку, зокрема рахунки зі змінною сумою. Це лише пропозиції: гроші не списуються, історія не змінюється.").font(.caption).foregroundStyle(.secondary) }
            Section("Знайдено: \(suggestions.count)") {
                if suggestions.isEmpty { Text("Поки немає нових пропозицій.").foregroundStyle(.secondary).accessibilityIdentifier("qa.recurring.empty") }
                ForEach(suggestions) { suggestion in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(suggestion.merchant).font(.headline)
                        Text(s.accountName(suggestion.account) + " · " + cadence(suggestion)).font(.caption).foregroundStyle(.secondary)
                        Text(amount(suggestion)).font(.title3.bold())
                        Text(basis(suggestion)).font(.caption).foregroundStyle(.secondary)
                        Text("Наступна орієнтовна дата: " + suggestion.next.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA")))).font(.caption)
                        if suggestion.changedPrice && !s.recurringMasked(suggestion) { Label("Можлива зміна тарифу", systemImage: "exclamationmark.circle").foregroundStyle(Color.finamiWarning).font(.caption) }
                        HStack {
                            Button("Додати підписку") { selected = suggestion }.buttonStyle(.borderedProminent).accessibilityIdentifier("qa.recurring.accept")
                            Button("Пропустити") { s.change { d in d.dismissedRecurringSuggestions = Array(Set((d.dismissedRecurringSuggestions ?? []) + [suggestion.id])).sorted() } }.buttonStyle(.bordered)
                        }
                    }.padding(.vertical, 5)
                }
            }
            if !(s.db.dismissedRecurringSuggestions ?? []).isEmpty { Button("Повернути пропущені пропозиції") { s.change { $0.dismissedRecurringSuggestions = [] } } }
        }.finamiPage().navigationTitle("Виявлення платежів").alert("Додати підписку?", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })) {
            Button("Додати") { if let selected { _ = s.acceptRecurringSuggestion(selected) }; selected = nil }
            Button("Скасувати", role: .cancel) { selected = nil }
        } message: { Text("Буде створено лише графік. Існуючі операції залишаться без змін. Тариф і дату можна відредагувати.") }
    }
}

struct FinamiCalendarEvent: Identifiable {
    let id: String
    let paymentID: String
    let date: Date
    let name: String
    let currency: String
    let amount: Int64
    let kind: String
    let projected: Bool
    let paid: Bool
    let payment: FinamiPayment?
    var accountID: String? = nil
    var bankSchedule: Bool = false
    /// A paid date: the operation that paid it, when one is linked.
    var operationID: String? = nil
    var statusTitle: String { paid ? "Сплачено" : bankSchedule ? "За графіком банку" : projected ? "Прогноз" : "Очікує оплати" }
    var tint: Color { paid ? .green : kind == "Підписка" ? .purple : kind == ObligationKind.installment.title ? .blue : .teal }
}
@MainActor extension Store {
    /// complete is false when a schedule could not be calculated. Its dates are missing, so no planned total may be shown.
    func calendarEvents(interval: DateInterval) -> (events: [FinamiCalendarEvent], complete: Bool) {
        var events: [FinamiCalendarEvent] = [], complete = true
        for p in upcomingPayments {
            guard let rows = p.occurrences(in: interval) else { complete = false; continue }
            for row in rows {
                events.append(.init(id: row.id, paymentID: p.id, date: row.date, name: p.name, currency: p.currency, amount: row.amount, kind: p.kind, projected: row.projected, paid: false, payment: row.projected ? nil : p, bankSchedule: p.confirmedSchedule != nil))
            }
        }
        for r in db.paidRecords ?? [] where r.paidDate >= interval.start && r.paidDate < interval.end {
            let sub = db.subscriptions?.first { $0.id == r.paymentID }
            // A contract in the archive keeps its name and kind.
            let obligation = (db.obligations + (db.removedInstallments ?? [])).first { $0.id == r.paymentID }
            let name = sub?.name ?? obligation?.name ?? "Архівний платіж"
            events.append(.init(id: "paid-" + r.id, paymentID: r.paymentID, date: r.paidDate, name: name, currency: r.currency, amount: r.amount, kind: sub != nil ? "Підписка" : obligation?.kind.title ?? "Платіж", projected: false, paid: true, payment: nil, accountID: r.accountID, operationID: r.operationID))
        }
        return (events.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }, complete)
    }
}
struct FinamiCalendarGrid: View {
    @EnvironmentObject private var s: Store
    var compact = false
    var masked = false
    @State private var month = Date()
    @State private var selected = Date()
    @State private var payment: FinamiPayment?
    @State private var filter = "all"
    @State private var status = "all"
    @State private var account = "all"
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.locale = Locale(identifier: "uk_UA"); c.firstWeekday = 2; c.timeZone = .current; return c }
    private func show(_ value: Int64, _ currency: String) -> String { masked ? "••••" : s.visibleMoney(value, currency) }
    private func move(_ step: Int) { if let next = cal.date(byAdding: .month, value: step, to: cal.dateInterval(of: .month, for: month)?.start ?? month) { month = next; selected = next } }
    var body: some View {
        let interval = cal.dateInterval(of: .month, for: month)!
        let calendar = s.calendarEvents(interval: interval)
        let complete = calendar.complete
        let events = calendar.events.filter { event in
            (filter == "all" || event.kind == filter) && (status == "all" || (status == "paid" ? event.paid : !event.paid)) && (account == "all" || (account == "unknown" ? event.accountID == nil : event.accountID == account))
        }
        let p = s.db.preferences ?? .init()
        let style = p.designStyle(for: "calendar") ?? "original"
        let isCompact = compact || p.componentSizes?["calendar"] == "S"
        let isAgenda = style == "agendaTimeline" || style == "cashFlow"
        let hiddenSubscriptions = Set(p.designHiddenSubscriptions ?? [])
        let privateValue = masked || s.aggregatesMasked
        let offset = (cal.component(.weekday, from: interval.start) + 5) % 7
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let cells = ((count + offset + 6) / 7) * 7
        let overdue = s.upcomingPayments.filter { $0.overdue && (filter == "all" || $0.kind == filter) && status != "paid" && (account == "all" || account == "unknown") }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Попередній місяць")
                Spacer(); Text(finamiSentenceCase(monthName(month))).font(.headline); Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Наступний місяць")
            }.buttonStyle(.plain)
            if !compact {
                HStack {
                    Picker("Тип",selection:$filter) { Text("Усі типи").tag("all"); Text("Розстрочки").tag(ObligationKind.installment.title); Text("Підписки").tag("Підписка"); Text("Регулярні").tag(ObligationKind.recurring.title); Text("Борги").tag(ObligationKind.owe.title) }
                    Picker("Стан",selection:$status) { Text("Усі стани").tag("all"); Text("Очікуються").tag("open"); Text("Сплачено").tag("paid") }
                }.pickerStyle(.menu).font(.caption)
                Picker("Рахунок", selection: $account) { Text("Усі рахунки").tag("all"); Text("Не визначено").tag("unknown"); ForEach(s.db.accounts) { Text($0.name).tag($0.id) } }.pickerStyle(.menu).font(.caption)
                if account != "all" { Text("Рахунок майбутнього платежу не визначено до оплати.").font(.caption2).foregroundStyle(.secondary) }
            }
            ForEach(Array(Set(events.filter { !$0.paid }.map(\.currency))).sorted(), id: \.self) { code in
                LabeledContent("Заплановано", value: privateValue ? "••••" : !complete ? "—" : show(events.filter { !$0.paid && $0.currency == code }.reduce(0) { $0 + $1.amount }, code)).font(.caption)
            }
            if style != "original" {
                ForEach(Array(Set(events.map(\.currency))).sorted(), id: \.self) { code in
                    let total = events.filter { $0.currency == code }.reduce(0.0) { $0 + Double($1.amount) }
                    let paid = events.filter { $0.currency == code && $0.paid }.reduce(0.0) { $0 + Double($1.amount) }
                    LabeledContent("Сплачено · " + code, value: privateValue ? "••••" : show(FinamiDesignPolicy.safeMinor(paid),code)).font(.caption)
                    if !privateValue && complete && total > 0 { ProgressView(value: max(0,min(1,paid/total))) }
                }
            }
            if !complete {
                Text("Не вдалося порахувати всі графіки, тому підсумок не показано. Перевір суми й дати платежів.").font(.caption).foregroundStyle(Color.finamiWarning)
                NavigationLink("Знайти причину") { FinamiHealthView() }.font(.caption)
            }
            if style == "cashFlow" && !privateValue && complete {
                ForEach(Array(Set(events.map(\.currency))).sorted(), id: \.self) { code in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("За тижнями · " + code).font(.caption.bold())
                        ForEach(0..<((count + 6) / 7), id: \.self) { week in
                            let amount = events.filter { !$0.paid && $0.currency == code && (cal.component(.day, from: $0.date)-1)/7 == week }.reduce(0) { $0 + Double($1.amount) }
                            let total = events.filter { !$0.paid && $0.currency == code }.reduce(0) { $0 + Double($1.amount) }
                            HStack { Text("\(week*7+1)–\(min(count,(week+1)*7))").font(.caption2); ProgressView(value: total > 0 ? max(0,min(1,amount/total)) : 0); Text(show(FinamiDesignPolicy.safeMinor(amount),code)).font(.caption2) }
                        }
                    }
                }
            }
            if !isCompact && !isAgenda {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                    ForEach(["Пн","Вт","Ср","Чт","Пт","Сб","Нд"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
                    ForEach(0..<cells, id: \.self) { index in
                        let day = index - offset + 1
                        if day >= 1 && day <= count, let date = cal.date(byAdding: .day, value: day-1, to: interval.start) {
                            let matches = events.filter { cal.isDate($0.date, inSameDayAs: date) }
                            Button { selected = date } label: {
                                VStack(spacing: 4) {
                                    Text("\(day)").font(.subheadline.weight(cal.isDate(selected, inSameDayAs: date) ? .bold : .regular))
                                    if style == "calendarPro" && !privateValue && complete {
                                        ForEach(Array(Set(matches.map(\.currency))).sorted(), id: \.self) { code in
                                            Text(show(FinamiDesignPolicy.safeMinor(matches.filter { $0.currency == code }.reduce(0) { $0 + Double($1.amount) }), code)).font(.system(size: 8)).lineLimit(1).minimumScaleFactor(0.6)
                                        }
                                    } else { HStack(spacing: 2) { ForEach(Array(matches.prefix(3))) { event in Circle().fill(event.tint).frame(width: 5, height: 5) } }.frame(height: 6) }
                                }.frame(maxWidth: .infinity, minHeight: 40).background(cal.isDate(selected, inSameDayAs: date) ? Color.accentColor.opacity(0.18) : style == "heatmap" && !privateValue && complete ? Color.orange.opacity(heat(matches, events: events)) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain).accessibilityLabel("\(day), платежів: \(matches.count)")
                        } else { Color.clear.frame(height: 40) }
                    }
                }
                Text("\(selected.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))))").font(.headline)
            }
            let shown = isCompact ? Array(events.filter { !$0.paid }.prefix(3)) : isAgenda ? events : events.filter { cal.isDate($0.date, inSameDayAs: selected) }
            // 2026-12-10: overdue payments come first, and the empty list names the chosen day,
            // so «Немає платежів» no longer reads as a contradiction of «Прострочено» under it.
            if !overdue.isEmpty {
                Text("Прострочено: \(overdue.count)").font(.caption.weight(.medium)).foregroundStyle(Color.finamiWarning)
                ForEach(Array(overdue.prefix(compact ? 1 : 3))) { p in Button { payment = p } label: { HStack { Text(p.name).lineLimit(1); Spacer(); Text(hiddenSubscriptions.contains(p.id) ? "••••" : show(p.amount,p.currency)) }.font(.caption) }.buttonStyle(.plain) }
            }
            Button { s.changeAppearance { $0.designCalendarListCollapsed = !(p.designCalendarListCollapsed ?? false) } } label: { Label(p.designCalendarListCollapsed == true ? "Розгорнути платежі" : "Згорнути платежі", systemImage: p.designCalendarListCollapsed == true ? "chevron.down" : "chevron.up").font(.caption) }.buttonStyle(.plain)
            if p.designCalendarListCollapsed != true {
            if shown.isEmpty { Text(isCompact || isAgenda ? "Немає платежів" : "Немає платежів на цей день").font(.caption).foregroundStyle(.secondary) }
            ForEach(shown) { event in
                if let p = event.payment { Button { payment = p } label: { eventRow(event) }.buttonStyle(.plain) }
                else { eventRow(event) }
            }
            }
            if !compact { Text("Майбутні повторення — прогноз, не операції. Сплатити можна найближчий платіж договору.").font(.caption2).foregroundStyle(.secondary) }
        }.sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, masked || s.paymentMasked($0.id)) }.accessibilityIdentifier("qa.calendar.grid")
    }
    private func heat(_ matches: [FinamiCalendarEvent], events: [FinamiCalendarEvent]) -> Double {
        // Compare within each currency, never add amounts of unlike currencies.
        let fractions = Set(matches.map(\.currency)).map { code -> Double in
            let day = matches.filter { $0.currency == code }.reduce(0) { $0 + Double($1.amount) }
            let month = events.filter { $0.currency == code }.reduce(0) { $0 + Double($1.amount) }
            return month > 0 ? max(0,min(0.8,day/month*2)) : 0
        }
        return fractions.max() ?? 0
    }
    private func eventRow(_ e: FinamiCalendarEvent) -> some View {
        let loan = s.db.obligations.first { $0.id == e.paymentID }
        return FinamiModernPaymentRow(name:e.name,kind:e.kind,date:e.date,currency:e.currency,due:e.amount,total:loan?.target,monthly:loan?.monthly,remaining:loan?.remaining,status:e.statusTitle,masked:masked || s.paymentMasked(e.paymentID) || s.accountMasked(e.accountID))
    }
}
