import SwiftUI

// The payments calendar of the new look: filters, overdue payments on top, the month with sums by day, the chosen day and the
// next reminders. The dates and sums come from Store.calendarEvents, the same source as the old calendar.

/// A day's sum as short as it can be read in a small cell: «2 450», «12 тис». Whole hryvnias, never more than shown.
func finamiLookDaySum(_ minor: Int64, _ code: String) -> String {
    let units = minor / 100
    let text = units >= 10_000 ? "\(units / 1000) тис" : units.formatted(.number.grouping(.automatic).locale(Locale(identifier: "uk_UA")))
    return code == "UAH" ? text : (code == "USD" ? "$" : code + " ") + text
}

struct FinamiLookCalendar: View {
    private enum DayState { case none, paid, planned, overdue }
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The eye of the block on Home.
    @Environment(\.finamiMask) private var blockMask
    /// On Home: the month and the chosen day, without filters. A compact block has only the sums of the month.
    var home = false
    var compact = false
    /// Inside «Усі платежі»: missed payments, the month and its payments under it, on the page of the list.
    var embedded = false
    /// Only these kinds; nil shows all of them.
    var kinds: Set<String>? = nil
    /// Shows the regular payments instead; only in «Платежі й календар».
    var switcher: Binding<Bool>? = nil
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var month = Date()
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var kind = "all"
    @State private var status = "all"
    @State private var account = "all"
    @State private var dayOpen = false
    @State private var info = false
    @State private var payment: FinamiPayment?
    @State private var operation: Operation?
    @State private var adding: FinamiLookNew?

    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.locale = Locale(identifier: "uk_UA"); c.firstWeekday = 2; c.timeZone = .current; return c }
    private static let kinds: [(String, String)] = [("all", "Усі типи"), (ObligationKind.installment.title, "Розстрочки"), ("Підписка", "Підписки"),
                                                    (ObligationKind.recurring.title, "Регулярні"), (ObligationKind.owe.title, "Борги")]
    private static let states: [(String, String)] = [("all", "Усі стани"), ("open", "До сплати"), ("paid", "Сплачено")]

    private func masked(_ event: FinamiCalendarEvent) -> Bool { blockMask || s.privateAmounts || s.paymentMasked(event.paymentID) || s.accountMasked(event.accountID) }
    private func keep(_ event: FinamiCalendarEvent) -> Bool {
        (kinds?.contains(event.kind) ?? true) && (kind == "all" || event.kind == kind) && (status == "all" || (status == "paid") == event.paid)
            && (account == "all" || (account == "unknown" ? event.accountID == nil : event.accountID == account))
    }
    private func move(_ step: Int) {
        guard let start = cal.dateInterval(of: .month, for: month)?.start, let next = cal.date(byAdding: .month, value: step, to: start) else { return }
        month = next
        selected = cal.isDate(next, equalTo: today, toGranularity: .month) ? today : next
    }
    /// «400 ₴» or «400 ₴ + $10». nil: a sum does not fit.
    private func sum(_ events: [FinamiCalendarEvent]) -> String? {
        var parts: [String] = []
        for code in Array(Set(events.map(\.currency))).sorted(by: { $0 == "UAH" || ($1 != "UAH" && $0 < $1) }) {
            guard let total = finamiSafeSum(events.filter { $0.currency == code }.map(\.amount)) else { return nil }
            parts.append(finamiShortMoney(total, code))
        }
        return parts.isEmpty ? finamiShortMoney(0) : parts.joined(separator: " + ")
    }

    // MARK: Filters and overdue payments

    private func filter<Options: View>(_ name: String, _ title: String, active: Bool, id: String, @ViewBuilder options: @escaping () -> Options) -> some View {
        FinamiLookFilterMenu(name: name, title: title, active: active, id: id, options: options)
    }
    /// Types, states and accounts in one line of the screen, nothing to scroll (owner, 2026-12-23). Very large text puts them one under another.
    private var filters: some View {
        let accountName = account == "all" ? "Усі рахунки" : account == "unknown" ? "Не визначено" : s.db.accounts.first { $0.id == account }?.name ?? "Усі рахунки"
        let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 6))
        return line {
            filter("Тип платежів", Self.kinds.first { $0.0 == kind }?.1 ?? "Усі типи", active: kind != "all", id: "qa.look.calendar.kind") {
                Picker("Тип", selection: $kind) { ForEach(Self.kinds, id: \.0) { Text($0.1).tag($0.0) } }
            }
            filter("Стан платежів", Self.states.first { $0.0 == status }?.1 ?? "Усі стани", active: status != "all", id: "qa.look.calendar.status") {
                Picker("Стан", selection: $status) { ForEach(Self.states, id: \.0) { Text($0.1).tag($0.0) } }
            }
            filter("Рахунок", accountName, active: account != "all", id: "qa.look.calendar.account") {
                Picker("Рахунок", selection: $account) {
                    Text("Усі рахунки").tag("all"); Text("Не визначено").tag("unknown")
                    ForEach(finamiOrderedAccounts(s.db.accounts)) { Text($0.name).tag($0.id) }
                }
            }
        }
    }
    private func overdueRow(_ item: FinamiDuePayment, opens: Bool) -> some View {
        let hidden = blockMask || s.privateAmounts || s.paymentMasked(item.payment.id)
        return HStack(spacing: 10) {
            FinamiLookIcon(symbol: "exclamationmark", mark: .red, side: 28)
            Text("Прострочено: \(item.payment.name) · \(finamiLookDay(item.occurrence.date))").font(.subheadline).foregroundStyle(look.mark(.red).ink).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Text(hidden ? "••••" : finamiShortMoney(item.occurrence.amount, item.payment.currency)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(look.mark(.red).ink)
            if opens { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.mark(.red).ink).accessibilityHidden(true) }
        }.padding(.horizontal, 14).frame(minHeight: 52)
            .background(look.mark(.red).fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(look.danger.opacity(0.5)) }
    }
    @ViewBuilder private var overdue: some View {
        let late = s.lookOverdue(today).filter { (kinds?.contains($0.payment.kind) ?? true) && (kind == "all" || $0.payment.kind == kind) && status != "paid" && (account == "all" || account == "unknown") }
        ForEach(Array(late.prefix(3)), id: \.occurrence.id) { item in
            // A later missed date of the same payment waits for the earliest one, so it opens nothing.
            if item.isFirstUnpaid { Button { payment = item.payment } label: { overdueRow(item, opens: true) }.buttonStyle(.plain).accessibilityIdentifier("qa.look.calendar.overdue") }
            else { overdueRow(item, opens: false).accessibilityIdentifier("qa.look.calendar.overdue") }
        }
        if late.count > 3 { Text("Ще прострочено: \(late.count - 3)").font(.footnote).foregroundStyle(look.danger) }
    }

    // MARK: The month

    private func state(_ events: [FinamiCalendarEvent]) -> DayState {
        if events.isEmpty { return .none }
        if events.contains(where: { !$0.paid && $0.date < today }) { return .overdue }
        return events.allSatisfy(\.paid) ? .paid : .planned
    }
    private func cellSum(_ events: [FinamiCalendarEvent]) -> String? {
        guard !events.isEmpty else { return nil }
        if events.contains(where: masked) { return "•" }
        let code = events.contains { $0.currency == "UAH" } ? "UAH" : events[0].currency
        guard let total = finamiSafeSum(events.filter { $0.currency == code }.map(\.amount)) else { return "•" }
        return (state(events) == .paid ? "✓ " : "") + finamiLookDaySum(total, code)
    }
    private func cell(_ date: Date, events: [FinamiCalendarEvent]) -> some View {
        let chosen = cal.isDate(date, inSameDayAs: selected), isToday = cal.isDate(date, inSameDayAs: today), state = state(events)
        let fill: Color = chosen ? look.filled.fill : state == .overdue ? look.mark(.red).fill : state == .paid ? look.paid.fill : state == .planned ? look.row : .clear
        // Numbers on a red or a green day take the ink of that fill: red on red could not be read.
        let ink: Color = chosen ? look.filled.ink : state == .overdue ? look.mark(.red).ink : state == .paid ? look.paid.ink : look.ink
        let note: Color = chosen ? look.filled.ink : state == .overdue || state == .paid ? ink : look.muted
        let mark: String = state == .overdue ? "прострочено" : state == .paid ? "сплачено" : "до сплати"
        let spoken: String = events.isEmpty ? "" : ", платежів: \(events.count), " + mark
        return Button { selected = date } label: {
            VStack(spacing: 1) {
                Text("\(cal.component(.day, from: date))").font(.subheadline.weight(chosen || isToday ? .bold : .regular)).foregroundStyle(ink)
                Text(cellSum(events) ?? " ").font(.caption2.weight(.medium)).monospacedDigit().foregroundStyle(note).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity, minHeight: 48).background(fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay { if isToday && !chosen { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(look.today, lineWidth: 2) } }
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(date.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))) + spoken + (isToday ? ", сьогодні" : ""))
            .accessibilityAddTraits(chosen ? .isSelected : [])
    }
    private func grid(_ interval: DateInterval, events: [FinamiCalendarEvent]) -> some View {
        let offset = (cal.component(.weekday, from: interval.start) + 5) % 7
        let count = cal.range(of: .day, in: .month, for: interval.start)?.count ?? 30
        let cells = ((count + offset + 6) / 7) * 7
        let byDay = Dictionary(grouping: events) { cal.component(.day, from: $0.date) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 3) {
            ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"], id: \.self) { Text($0).font(.footnote).foregroundStyle(look.muted).accessibilityHidden(true) }
            ForEach(0..<cells, id: \.self) { index in
                let day = index - offset + 1
                if day >= 1 && day <= count, let date = cal.date(byAdding: .day, value: day - 1, to: interval.start) { cell(date, events: byDay[day] ?? []) }
                else { Color.clear.frame(minHeight: 48).accessibilityHidden(true) }
            }
        }
    }
    @ViewBuilder private func totals(_ events: [FinamiCalendarEvent], complete: Bool) -> some View {
        let hidden = s.aggregatesMasked || events.contains(where: masked)
        let paid = events.filter(\.paid), open = events.filter { !$0.paid }
        HStack(alignment: .firstTextBaseline) {
            (Text("Сплачено ").foregroundColor(look.muted) + Text(hidden ? "••••" : sum(paid) ?? "—").fontWeight(.semibold).foregroundColor(look.positive))
            Spacer(minLength: 8)
            (Text("до сплати ").foregroundColor(look.muted) + Text(hidden ? "••••" : !complete ? "—" : sum(open) ?? "—").fontWeight(.semibold).foregroundColor(look.ink))
        }.font(.subheadline).monospacedDigit()
        if !hidden && complete && Set(events.map(\.currency)).count == 1, let paidSum = finamiSafeSum(paid.map(\.amount)), let all = finamiSafeSum(events.map(\.amount)), all > 0 {
            FinamiLookBar(share: finamiShare(paidSum, of: all), color: look.incomeBar)
        }
        if !complete {
            NavigationLink { FinamiHealthView() } label: {
                Text("Не вдалося порахувати всі графіки, тому суму до сплати не показано. Знайти причину ›").font(.footnote).foregroundStyle(look.warning).multilineTextAlignment(.leading)
            }.buttonStyle(.plain)
        }
    }
    private var legend: some View {
        HStack(spacing: 12) {
            Label { Text("сплачено") } icon: { Circle().fill(look.positive).frame(width: 8, height: 8) }
            Label { Text("прострочено") } icon: { Circle().fill(look.danger).frame(width: 8, height: 8) }
            Label { Text("до сплати") } icon: { Circle().fill(look.muted).frame(width: 8, height: 8) }
            Spacer(minLength: 0)
            Button { info = true } label: { Image(systemName: "info.circle").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel("Що означають суми")
        }.font(.footnote).foregroundStyle(look.muted).labelStyle(.titleAndIcon)
    }
    private func monthCard(_ interval: DateInterval, events: [FinamiCalendarEvent], complete: Bool) -> some View {
        FinamiLookCard {
            VStack(alignment: .leading, spacing: 10) {
                if home {
                    NavigationLink { FinamiLookCalendar() } label: {
                        FinamiLookHeading(title: "Календар платежів", value: compact ? finamiMonthName(interval.start).capitalized + " ›" : "Відкрити ›").frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("qa.look.calendar.open")
                }
                if !compact { HStack {
                    Button { move(-1) } label: { FinamiLookRound(symbol: "chevron.left", side: 40) }.accessibilityLabel("Попередній місяць")
                    Spacer()
                    Text(finamiMonthName(interval.start).capitalized + " " + String(cal.component(.year, from: interval.start))).font(.headline).foregroundStyle(look.ink)
                    Spacer()
                    Button { move(1) } label: { FinamiLookRound(symbol: "chevron.right", side: 40) }.accessibilityLabel("Наступний місяць")
                }.buttonStyle(.plain) }
                totals(events, complete: complete)
                if !compact { grid(interval, events: events); legend }
            }
        }
    }

    // MARK: The chosen day and reminders

    private func eventRow(_ event: FinamiCalendarEvent) -> some View {
        let hidden = masked(event)
        let detail = [event.kind, event.statusTitle.lowercased(), event.accountID.flatMap { id in s.db.accounts.first { $0.id == id }?.name }].compactMap { $0 }.joined(separator: " · ")
        let face = FinamiLookLine(event.name, detail: detail, value: hidden ? "••••" : finamiShortMoney(event.amount, event.currency), valueColor: event.paid ? look.positive : nil) {
            FinamiLookIcon(symbol: event.paid ? "checkmark" : event.kind == "Підписка" ? "repeat" : "calendar", mark: event.paid ? .green : event.kind == "Підписка" ? .violet : .blue, side: 36, paid: event.paid)
        }.frame(minHeight: 56).contentShape(Rectangle())
        // Like the old calendar: only the earliest unpaid date opens the payment, because its details and payment are about
        // that date. A paid date opens the operation that paid it; a forecast opens nothing.
        return Group {
            if let target = event.payment { Button { payment = target } label: { face }.buttonStyle(.plain) }
            else if let id = event.operationID, let paid = s.db.operations.first(where: { $0.id == id }) { Button { operation = paid } label: { face }.buttonStyle(.plain) }
            else { face }
        }
    }
    private func day(_ events: [FinamiCalendarEvent]) -> some View {
        let rows = events.filter { cal.isDate($0.date, inSameDayAs: selected) }, hidden = rows.contains(where: masked)
        let title = selected.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA")))
        let count = rows.isEmpty ? "немає платежів" : "\(rows.count) " + finamiUkrainianCount(rows.count, "платіж", "платежі", "платежів")
        return FinamiLookCard(padding: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Button { dayOpen.toggle() } label: {
                    HStack(spacing: 8) {
                        (Text(title).foregroundColor(look.ink) + Text(" · " + count).foregroundColor(look.muted)).font(.subheadline)
                        Spacer(minLength: 8)
                        if !rows.isEmpty { Text(hidden ? "••••" : sum(rows) ?? "—").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(look.ink) }
                        if !rows.isEmpty { Image(systemName: dayOpen ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true) }
                    }.padding(.horizontal, 8).frame(minHeight: 52).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(rows.isEmpty).accessibilityValue(rows.isEmpty ? "" : dayOpen ? "Розгорнуто" : "Згорнуто").accessibilityIdentifier("qa.look.calendar.day")
                if dayOpen { ForEach(rows) { event in Divider().overlay(look.line).padding(.horizontal, 8); eventRow(event).padding(.horizontal, 8) } }
            }
        }
    }
    /// Under the month of «Усі платежі»: the payments of the chosen day, or of the whole month when that day has none, so the
    /// calendar is never an empty page beside a list with payments.
    private func monthRows(_ events: [FinamiCalendarEvent]) -> some View {
        let chosen = events.filter { cal.isDate($0.date, inSameDayAs: selected) }, rows = chosen.isEmpty ? events : chosen
        let title = chosen.isEmpty ? "Платежі місяця" : selected.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA")))
        return FinamiLookCard {
            VStack(alignment: .leading, spacing: 6) {
                FinamiLookHeading(title: title, value: rows.isEmpty ? "немає" : "\(rows.count)")
                ForEach(rows) { event in
                    if event.id != rows.first?.id { Divider().overlay(look.line) }
                    HStack(spacing: 10) {
                        if chosen.isEmpty { Text(finamiLookDay(event.date)).font(.footnote).foregroundStyle(look.muted).frame(minWidth: 52, alignment: .leading) }
                        eventRow(event)
                    }.frame(minHeight: 48)
                }
            }
        }.accessibilityIdentifier("qa.look.calendar.month")
    }
    private var reminders: some View {
        let dates = s.reminderNextDates(now: today)
        let next = (s.db.reminders ?? []).compactMap { reminder in dates[reminder.id].map { (reminder, $0) } }.sorted { $0.1 < $1.1 }
        let payments = Dictionary(s.upcomingPayments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return FinamiLookCard(.reminders) {
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink { ReminderList() } label: { FinamiLookHeading(title: "Нагадування", value: next.isEmpty ? "немає · ›" : "\(next.count) · Усі ›").frame(minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                ForEach(Array(next.prefix(2)), id: \.0.id) { reminder, date in
                    let linked = reminder.linkedID.flatMap { payments[$0] }
                    NavigationLink { ReminderEditor(.saved(reminder)) } label: {
                        FinamiLookLine(reminder.hideDetails || s.privateAmounts ? "Нагадування" : reminder.title, detail: finamiDaysUntilText(date, now: today) + " · " + finamiLookDay(date),
                                       value: linked.map { s.privateAmounts || s.paymentMasked($0.id) ? "••••" : finamiShortMoney($0.amount, $0.currency) } ?? "") {
                            FinamiLookIcon(symbol: linked?.subscription == true ? "repeat" : linked == nil ? "bell" : "calendar", mark: linked?.subscription == true ? .violet : .blue)
                        }.frame(minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    var body: some View {
        let interval = cal.dateInterval(of: .month, for: month) ?? DateInterval(start: today, duration: 86_400 * 30)
        let found = s.calendarEvents(interval: interval), events = found.events.filter(keep)
        Group {
        if embedded {
            VStack(alignment: .leading, spacing: 12) {
                overdue
                monthCard(interval, events: events, complete: found.complete)
                monthRows(events)
            }
        } else if home {
            VStack(alignment: .leading, spacing: 8) {
                monthCard(interval, events: events, complete: found.complete)
                if !compact { day(events) }
            }
        } else {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let switcher { FinamiLookPaymentsSwitch(regular: switcher) }
                filters
                if account != "all" { Text("Рахунок майбутнього платежу стає відомим лише після оплати.").font(.footnote).foregroundStyle(look.muted) }
                overdue
                monthCard(interval, events: events, complete: found.complete)
                day(events)
                reminders
            }.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 24)
        }
        .accessibilityIdentifier("qa.calendar.grid")
        .finamiPage().navigationTitle("Календар платежів").navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                FinamiHideAmountsButton(compact: true)
                Button { adding = .paymentChoice } label: { Image(systemName: "plus") }.accessibilityLabel("Додати платіж").accessibilityIdentifier("qa.look.calendar.add")
            }
        }
        }
        }
        .finamiDay($today)
        .onChange(of: selected) { _ in dayOpen = false }
        .onChange(of: kind) { _ in dayOpen = false }
        .onChange(of: status) { _ in dayOpen = false }
        .onChange(of: account) { _ in dayOpen = false }
        .alert("Що означають суми", isPresented: $info) { Button("Зрозуміло", role: .cancel) {} } message: {
            Text("У клітинці — сума платежів цього дня в гривнях, без копійок. «✓» — уже сплачено. Червоне — прострочено. Майбутні повторення — прогноз, а не операції. Коли частину сум сховано, замість суми видно «•».")
        }
        .sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, blockMask || s.paymentMasked($0.id)).environmentObject(s) }
        .sheet(item: $operation) { OpEditor(.saved($0)).environment(\.finamiMask, blockMask).environmentObject(s) }
        .finamiLookAdd($adding)
    }
}
