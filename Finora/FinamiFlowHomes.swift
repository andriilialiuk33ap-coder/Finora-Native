import SwiftUI

// «Потік»: light screens that are read from top to bottom. FinamiNewHome adds the header, other blocks and sheets.

// MARK: - Горизонт

/// Own money on every day until today, and then its known changes until the end of the month.
struct FinamiHorizonChart: View {
    let history: [Int64]
    // The ends of today and of all later days, after payments. Empty: the forecast is not complete, so it has no line.
    let later: [Int64]
    let month: FinamiHomeMonth
    let palette: FinamiHomePalette
    let accent: Color

    private struct Scale {
        let size: CGSize
        let low: Double
        let high: Double
        let days: Int
        func x(_ day: Int) -> CGFloat {
            days < 2 ? size.width / 2 : size.width * CGFloat(day - 1) / CGFloat(days - 1)
        }
        func y(_ value: Int64) -> CGFloat {
            guard high > low else { return size.height / 2 }
            let part = (high - Double(value)) / (high - low)
            return 12 + (size.height - 36) * CGFloat(part)
        }
    }
    private func scale(_ size: CGSize) -> Scale {
        let all = history + later
        return Scale(size: size, low: Double(all.min() ?? 0), high: Double(all.max() ?? 0), days: month.days)
    }
    private func past(_ scale: Scale) -> Path {
        Path { path in
            for (index, value) in history.enumerated() {
                let point = CGPoint(x: scale.x(index + 1), y: scale.y(value))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
    private func area(_ scale: Scale) -> Path {
        var path = past(scale)
        path.addLine(to: CGPoint(x: scale.x(history.count), y: scale.size.height))
        path.addLine(to: CGPoint(x: scale.x(1), y: scale.size.height))
        path.closeSubpath()
        return path
    }
    // A known change happens on its day, so this line has steps.
    private func future(_ scale: Scale) -> Path {
        Path { path in
            var previous = history.last ?? 0
            path.move(to: CGPoint(x: scale.x(month.day), y: scale.y(previous)))
            for (index, value) in later.enumerated() {
                let x = scale.x(month.day + index)
                path.addLine(to: CGPoint(x: x, y: scale.y(previous)))
                path.addLine(to: CGPoint(x: x, y: scale.y(value)))
                previous = value
            }
        }
    }
    private var summary: String {
        let first = finamiShortMoney(history.first ?? 0)
        let now = finamiShortMoney(history.last ?? 0)
        let last = later.last.map { ", наприкінці місяця \(finamiShortMoney($0))" } ?? ""
        return "Власні кошти. 1 числа \(first), сьогодні \(now)\(last)"
    }
    private var drawing: some View {
        GeometryReader { geometry in
            let scale = self.scale(geometry.size)
            ZStack(alignment: .topLeading) {
                area(scale).fill(palette.track)
                past(scale).stroke(accent, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                future(scale).stroke(accent, style: StrokeStyle(lineWidth: 2.5, dash: [5, 6]))
                Circle().fill(accent).frame(width: 14, height: 14)
                    .overlay { Circle().strokeBorder(palette.background, lineWidth: 2) }
                    .position(x: min(max(scale.x(month.day), 8), geometry.size.width - 8), y: scale.y(history.last ?? 0))
            }
        }.frame(height: 184)
    }
    private var labels: some View {
        GeometryReader { geometry in
            let x = scale(geometry.size).x(month.day)
            ZStack {
                HStack { Text("1"); Spacer(); Text("\(month.days)") }
                Text("Сьогодні").fontWeight(.semibold).foregroundStyle(palette.ink)
                    .position(x: min(max(x, 70), max(70, geometry.size.width - 70)), y: geometry.size.height / 2)
            }
        }.frame(height: 20).font(.caption).foregroundStyle(palette.muted).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    var body: some View {
        VStack(spacing: 2) { drawing; labels }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(summary)
            .accessibilityIdentifier("qa.horizon.chart")
    }
}

struct FinamiHorizonHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    let month: FinamiHomeMonth
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 3)
    }
    private func cell(_ account: Account) -> some View {
        Button { open.account(account) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name).font(.footnote).foregroundStyle(palette.muted).lineLimit(1)
                Text(s.homeAccountValue(account)).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                // A credit limit is not own money, so it is always named.
                if account.isCredit, let figure = s.accountFigure(account, masked: s.privateAmounts) {
                    Text(figure.title).font(.caption).foregroundStyle(palette.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
            }.frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    @ViewBuilder private func chart(_ timeline: FinamiTimeline) -> some View {
        if s.homeGraphics {
            if let plan = timeline.plan, let history = timeline.history {
                // The past and the forecast can be incomplete separately.
                if history.isComplete && history.values.count == month.day && history.values.last == plan.opening {
                    FinamiHorizonChart(history: history.values, later: plan.isComplete ? plan.days : [], month: month, palette: palette,
                                       accent: finamiResolvedAccent(s.db.preferences ?? .init()))
                }
                if let note = history.note {
                    Text(note).font(.footnote).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("qa.home.history.note")
                }
            } else if !timeline.failed {
                // The same height, so the screen does not jump after a change.
                Color.clear.frame(height: 206).accessibilityHidden(true)
            }
        }
    }
    private func upcoming(_ timeline: FinamiTimeline) -> some View {
        FinamiHomeEvents(title: "Попереду", schedule: s.homeSchedule(timeline, month: month), palette: palette, open: open)
            .padding(16).background(palette.surface, in: RoundedRectangle(cornerRadius: 24))
    }
    var body: some View {
        FinamiTimelineLoader(month: month, needsHistory: s.homeGraphics) { timeline in
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    FinamiTodayFunds(today: today, muted: palette.muted, size: 50)
                    Text(finamiForecastText(timeline, month: month)).font(.subheadline).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("qa.home.forecast")
                }
                chart(timeline)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 12) { ForEach(s.homeAccounts) { cell($0) } }
                upcoming(timeline)
            }
        }
    }
}

// MARK: - Маршрут

private enum FinamiRoutePlace { case past, today, later, last }
/// One stop. The line continues through the whole row, also with large text.
private struct FinamiRouteStop<Content: View>: View {
    let day: String
    let place: FinamiRoutePlace
    let palette: FinamiHomePalette
    let accent: Color
    @ViewBuilder let content: () -> Content
    @ScaledMetric(relativeTo: .title3) private var number: CGFloat = 34

    @ViewBuilder private func line(_ future: Bool, visible: Bool = true) -> some View {
        if future {
            FinamiRouteDots().stroke(palette.track, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 7])).frame(width: 3)
        } else {
            Rectangle().fill(visible ? accent : Color.clear).frame(width: 3)
        }
    }
    @ViewBuilder private var marker: some View {
        switch place {
        case .past: Circle().fill(accent).frame(width: 14, height: 14)
        case .today: Circle().strokeBorder(accent, lineWidth: 5).frame(width: 18, height: 18)
        case .later: Circle().strokeBorder(accent, lineWidth: 3).frame(width: 14, height: 14)
        case .last: RoundedRectangle(cornerRadius: 4).fill(palette.ink).frame(width: 14, height: 14)
        }
    }
    private var track: some View {
        VStack(spacing: 2) {
            line(place == .later || place == .last)
            marker
            line(place != .past && place != .last, visible: place == .past)
        }.frame(width: 18).accessibilityHidden(true)
    }
    var body: some View {
        HStack(spacing: 40) {
            Text(day).font(.title3.weight(place == .today ? .bold : .semibold)).monospacedDigit()
                .foregroundStyle(place == .today ? palette.ink : palette.muted)
                .lineLimit(1).minimumScaleFactor(0.6).frame(width: number, alignment: .trailing)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 70)
        .overlay(alignment: .leading) { track.padding(.leading, number + 11).allowsHitTesting(false) }
    }
}
private struct FinamiRouteDots: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

struct FinamiRouteHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiShell) private var shell
    let month: FinamiHomeMonth
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    // The two latest incomes before today, the earlier one first.
    private var incomes: [Operation] {
        let past = s.month(today).filter { $0.countsAsIncome && $0.date < month.today }
        return Array(past.sorted { $0.date > $1.date }.prefix(2).reversed())
    }
    private func balance(_ operation: Operation, _ timeline: FinamiTimeline) -> String? {
        let index = Calendar.current.component(.day, from: operation.date) - 1
        guard let history = timeline.history, history.isComplete, history.values.indices.contains(index) else { return nil }
        return "Наприкінці дня " + finamiShortMoney(history.values[index])
    }
    private func income(_ operation: Operation, _ timeline: FinamiTimeline) -> some View {
        let title = operation.note.isEmpty ? operation.category : finamiMerchantDisplay(operation.note)
        let value = s.operationAmountsMasked(operation) ? "••••" : "+" + finamiShortMoney(operation.amount)
        return FinamiRouteStop(day: finamiDayNumber(operation.date), place: .past, palette: palette, accent: accent) {
            Button { open.operation(operation) } label: {
                FinamiHomePair(title: title, detail: balance(operation, timeline), value: value, muted: palette.muted)
                    .frame(minHeight: 50).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
    private var spentToday: some View {
        let rows = s.operations(on: today)
        return Button { shell.selectTab(1) } label: {
            FinamiHomePair(title: "Витрачено сьогодні", detail: rows.isEmpty ? "Операцій немає" : "Операцій: \(rows.count)",
                           value: s.homeMoney(s.totals(rows, .expense)), muted: palette.fill(0).ink)
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var todayStop: some View {
        FinamiRouteStop(day: "\(month.day)", place: .today, palette: palette, accent: accent) {
            VStack(alignment: .leading, spacing: 12) {
                FinamiTodayFunds(today: today, muted: palette.fill(0).ink, size: 38)
                spentToday
            }
            .foregroundStyle(palette.fill(0).ink).padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.fill(0).color, in: RoundedRectangle(cornerRadius: 24))
            .padding(.vertical, 8)
        }
    }
    private func event(_ row: FinamiHomeRow) -> some View {
        FinamiRouteStop(day: finamiDayNumber(row.date), place: .later, palette: palette, accent: accent) {
            Button { row.open(open) } label: {
                FinamiHomePair(title: row.title, detail: row.late ? "Прострочено" : row.balance.map { "Залишиться " + $0 }, value: row.amount, muted: palette.muted)
                    .frame(minHeight: 50).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
    private func end(_ timeline: FinamiTimeline, _ schedule: FinamiHomeSchedule, hidden: Int) -> some View {
        FinamiRouteStop(day: "\(month.days)", place: .last, palette: palette, accent: accent) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Кінець місяця").font(.body)
                Text(finamiForecastText(timeline, month: month)).font(.footnote).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                if hidden > 0 { Text("Ще подій: \(hidden)").font(.footnote).foregroundStyle(palette.muted) }
                if !schedule.isComplete { Text(FinamiHomeSchedule.failure).font(.footnote).fixedSize(horizontal: false, vertical: true) }
            }.padding(.vertical, 8)
        }
    }
    var body: some View {
        FinamiTimelineLoader(month: month, needsHistory: true) { timeline in
            let schedule = s.homeSchedule(timeline, month: month)
            let past = incomes
            VStack(alignment: .leading, spacing: 0) {
                if !past.isEmpty, let note = timeline.history?.note {
                    Text(note).font(.footnote).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("qa.home.history.note")
                }
                ForEach(past) { income($0, timeline) }
                todayStop
                ForEach(Array(schedule.rows.prefix(6))) { event($0) }
                end(timeline, schedule, hidden: max(0, schedule.rows.count - 6))
                FinamiHomeAllPayments(palette: palette)
            }
        }
    }
}

// MARK: - Склад місяця

/// Parts of one amount in proportion, from top to bottom.
private struct FinamiStackColumn: View {
    struct Piece: Identifiable {
        let id: String
        let amount: Int64
        let color: Color
    }
    let pieces: [Piece]
    var body: some View {
        GeometryReader { geometry in
            let total = max(1, pieces.reduce(0.0) { $0 + Double($1.amount) })
            let height = max(0, geometry.size.height - CGFloat(max(0, pieces.count - 1)) * 2)
            VStack(spacing: 2) {
                ForEach(pieces) { piece in
                    Rectangle().fill(piece.color).frame(height: height * CGFloat(Double(piece.amount) / total))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityHidden(true)
    }
}

struct FinamiStackHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.finamiShell) private var shell
    let month: FinamiHomeMonth
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    private var showsIncome: Bool { s.db.preferences?.showIncome == true }
    private func color(_ index: Int) -> Color { palette.fill(min(index + 1, palette.fills.count - 1)).color }

    private func pieces(_ parts: FinamiMonthParts) -> [FinamiStackColumn.Piece] {
        var result: [FinamiStackColumn.Piece] = []
        if showsIncome && parts.remainder > 0 { result.append(.init(id: FinamiMonthParts.remainderID, amount: parts.remainder, color: palette.fill(0).color)) }
        for (index, part) in parts.parts.enumerated() { result.append(.init(id: part.id, amount: part.amount, color: color(index))) }
        return result
    }
    // nil: the amounts are hidden.
    private func headerAmount(_ parts: FinamiMonthParts?) -> String {
        guard let parts else { return "••••" }
        return s.homeMoney(showsIncome ? parts.income : parts.spent)
    }
    @ViewBuilder private func header(_ parts: FinamiMonthParts?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(showsIncome ? "Отримано цього місяця" : "Витрачено цього місяця").font(.subheadline).foregroundStyle(palette.muted)
            FinamiHomeAmount(text: headerAmount(parts), size: 34).accessibilityIdentifier("qa.home.total")
            if !showsIncome {
                Button("Показати доходи й залишок") { s.changeAppearance { $0.showIncome = true } }
                    .font(.subheadline.weight(.semibold)).buttonStyle(.plain).frame(minHeight: 44)
            }
        }
    }
    private func remainder(_ parts: FinamiMonthParts) -> some View {
        let over = parts.remainder < 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if draws(parts) && !over { RoundedRectangle(cornerRadius: 4).fill(palette.fill(0).color).frame(width: 14, height: 14).accessibilityHidden(true) }
                Text(over ? "Витрачено більше, ніж отримано, на" : "Залишилося").font(.headline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            FinamiHomeAmount(text: s.homeMoney(over ? -parts.remainder : parts.remainder), size: 40)
            Text("Витрачено " + s.homeMoney(parts.spent)).font(.subheadline).foregroundStyle(palette.muted)
        }.frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
    }
    private func row(_ part: FinamiMonthParts.Part, _ index: Int, draws: Bool) -> some View {
        Button { shell.selectTab(1) } label: {
            HStack(spacing: 10) {
                if draws { RoundedRectangle(cornerRadius: 4).fill(color(index)).frame(width: 14, height: 14).accessibilityHidden(true) }
                FinamiHomePair(title: part.title, detail: part.categories > 1 ? "Категорій: \(part.categories)" : nil, value: s.homeMoney(part.amount), muted: palette.muted)
            }.frame(minHeight: 54).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func details(_ parts: FinamiMonthParts) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsIncome { remainder(parts) }
            if parts.parts.isEmpty { Text("Витрат ще немає").font(.subheadline).foregroundStyle(palette.muted).frame(minHeight: 44) }
            ForEach(Array(parts.parts.enumerated()), id: \.element.id) { index, part in
                FinamiHomeRule(color: palette.line)
                row(part, index, draws: draws(parts))
            }
        }
    }
    private func draws(_ parts: FinamiMonthParts) -> Bool { s.homeGraphics && parts.isExact && !typeSize.isAccessibilitySize }
    @ViewBuilder private func composition(_ parts: FinamiMonthParts) -> some View {
        if draws(parts) {
            // The column takes the height of the text beside it.
            HStack(alignment: .top, spacing: 16) {
                FinamiStackColumn(pieces: pieces(parts)).frame(width: 110)
                details(parts).frame(minHeight: 340, alignment: .top)
            }.fixedSize(horizontal: false, vertical: true)
        } else { details(parts) }
    }
    var body: some View {
        // Hidden: no remainder, no titles that depend on it and no order of categories.
        let parts: FinamiMonthParts? = s.aggregatesMasked ? nil : FinamiMonthParts(s.month(today).filter { $0.date < month.tomorrow })
        let schedule = s.homeSchedule(FinamiTimeline(), month: month)
        VStack(alignment: .leading, spacing: 16) {
            header(parts)
            if let parts { composition(parts) }
            else {
                Text(finamiHiddenCategoriesText).font(.subheadline).foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("qa.stack.hidden")
            }
            VStack(alignment: .leading, spacing: 0) {
                Button { shell.selectTab(2) } label: {
                    FinamiHomePair(title: "Власні кошти", value: s.homeMoney(s.totalOwnFunds), muted: palette.muted)
                        .frame(minHeight: 54).contentShape(Rectangle())
                }.buttonStyle(.plain)
                FinamiHomeRule(color: palette.line).padding(.bottom, 12)
                FinamiHomeEvents(title: "Найближчі платежі", schedule: schedule, paymentsOnly: true, showsTotal: false, limit: 2, palette: palette, open: open)
            }.padding(16).background(palette.surface, in: RoundedRectangle(cornerRadius: 24))
        }
    }
}

// MARK: - Смуги

struct FinamiBarsHome: View {
    @EnvironmentObject private var s: Store
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    private func title(_ account: Account) -> String { account.name + (account.lastFour.map { " ·· " + $0 } ?? "") }
    // In hryvnia, so accounts in different currencies can be compared.
    private func length(_ account: Account) -> Int64 { s.uah(s.ownFunds(account), account: account) }

    private func bar(_ part: Double, _ index: Int) -> some View {
        GeometryReader { geometry in
            RoundedRectangle(cornerRadius: 9).fill(palette.fill(index).color)
                .frame(width: max(part > 0 ? 6 : 0, geometry.size.width * CGFloat(min(1, max(0, part)))))
        }.frame(height: 30).accessibilityHidden(true)
    }
    private func own(_ account: Account, _ index: Int, largest: Int64) -> some View {
        let shown = s.homeGraphics && largest > 0 && s.db.preferences?.accountsHideOwn != true
        return Button { open.account(account) } label: {
            VStack(alignment: .leading, spacing: 6) {
                FinamiHomePair(title: title(account), value: s.homeAccountValue(account), muted: palette.muted)
                if shown { bar(Double(length(account)) / Double(largest), index) }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.bars.account." + account.id)
    }
    private func creditBar(_ fraction: Double) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.track)
                Capsule().fill(palette.muted).frame(width: geometry.size.width * CGFloat(fraction))
            }
        }.frame(height: 12).accessibilityHidden(true)
    }
    private func credit(_ account: Account) -> some View {
        let figure = s.accountFigure(account, masked: s.privateAmounts)
        let hidden = !s.homeGraphics || (figure?.hidden ?? true) || !s.homeShowsCreditUse(account)
        let used = FinamiDesignPolicy.creditFraction(used: s.debt(account), limit: account.limit, masked: hidden)
        return Button { open.account(account) } label: {
            VStack(alignment: .leading, spacing: 8) {
                FinamiHomePair(title: title(account), detail: figure?.title, value: s.homeAccountValue(account), muted: palette.muted)
                if let used {
                    creditBar(used)
                    Text("Використано " + used.formatted(.percent.precision(.fractionLength(0))) + " ліміту").font(.footnote).foregroundStyle(palette.muted)
                }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var todayCard: some View {
        let rows = s.operations(on: today)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Сьогодні").font(.headline).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                Text(s.homeMoney(s.totals(rows, .expense))).font(.subheadline).foregroundStyle(palette.muted).monospacedDigit()
            }
            FinamiHomeOperations(operations: rows, ink: palette.ink, open: open)
        }.padding(16).background(palette.surface, in: RoundedRectangle(cornerRadius: 24))
    }
    var body: some View {
        let accounts = s.homeAccounts
        let debit = accounts.filter { !$0.isCredit }
        let credits = accounts.filter { $0.isCredit }
        let largest: Int64 = s.homeGraphics ? debit.map { length($0) }.max() ?? 0 : 0
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Власні кошти").font(.subheadline).foregroundStyle(palette.muted)
                FinamiHomeAmount(text: s.homeMoney(s.totalOwnFunds)).accessibilityIdentifier("qa.home.total")
            }
            if accounts.isEmpty { Text("На головній немає рахунків. Вибери їх у меню вгорі.").font(.subheadline).foregroundStyle(palette.muted) }
            ForEach(Array(debit.enumerated()), id: \.element.id) { index, account in own(account, index, largest: largest) }
            if !credits.isEmpty {
                FinamiHomeRule(color: palette.line)
                Text("Кредит, не входить до власних коштів").font(.footnote).foregroundStyle(palette.muted)
                ForEach(credits) { credit($0) }
            }
            todayCard
        }
    }
}
