import SwiftUI

// «Модулі»: blocks that are visible together. FinamiNewHome adds the header, other blocks and sheets.

private struct FinamiHomeProgress: View {
    let fraction: Double
    let fill: Color
    let track: Color
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: geometry.size.width * CGFloat(min(1, max(0, fraction))))
            }
        }.frame(height: 10).accessibilityHidden(true)
    }
}
/// What is left of the budget, or a link to set one.
private struct FinamiBudgetTile: View {
    @EnvironmentObject private var s: Store
    let today: Date
    let color: Color
    let ink: Color
    let muted: Color
    var size: CGFloat = 23
    var minHeight: CGFloat = 60
    @ViewBuilder private var label: some View {
        if let figure = s.homeBudget(today) {
            VStack(alignment: .leading, spacing: 8) {
                FinamiHomeFigure(title: figure.title, value: s.homeMoney(figure.amount), size: size, muted: muted)
                if s.homeGraphics { FinamiHomeProgress(fraction: figure.fraction, fill: ink, track: ink.opacity(0.22)) }
                Text("із " + s.homeMoney(figure.budget)).font(.footnote).foregroundStyle(muted)
            }
        } else {
            FinamiHomeFigure(title: "Місячний бюджет", value: "Задати", size: size, muted: muted)
        }
    }
    var body: some View {
        NavigationLink { Budgets() } label: {
            label.frame(minHeight: minHeight).finamiHomeTile(color, ink: ink)
        }.buttonStyle(.plain).accessibilityIdentifier("qa.home.budget")
    }
}

// MARK: - Мозаїка

struct FinamiMosaicHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiShell) private var shell
    let month: FinamiHomeMonth
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen

    private func small(_ account: Account) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(account.name).font(.footnote).lineLimit(1)
            Text(s.homeAccountValue(account)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            if account.isCredit, let figure = s.accountFigure(account, masked: s.privateAmounts) {
                Text(figure.title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var hero: some View {
        let fill = palette.fill(0)
        return Button { shell.selectTab(2) } label: {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Власні кошти").font(.subheadline)
                    FinamiHomeAmount(text: s.homeMoney(s.totalOwnFunds), size: 44)
                }
                FinamiHomeColumns(spacing: 12) { ForEach(Array(s.homeAccounts.prefix(3))) { small($0) } }
            }.finamiHomeTile(fill.color, ink: fill.ink)
        }.buttonStyle(.plain).accessibilityHint("Відкрити рахунки").accessibilityIdentifier("qa.home.total")
    }
    private var todayTile: some View {
        Button { shell.selectTab(1) } label: {
            FinamiHomeFigure(title: "Сьогодні", value: s.homeMoney(s.totals(s.operations(on: today), .expense)), muted: palette.muted)
                .frame(minHeight: 60).finamiHomeTile(palette.surface, ink: palette.ink)
        }.buttonStyle(.plain)
    }
    @ViewBuilder private var creditTile: some View {
        if s.includedAccounts.contains(where: { $0.isCredit }) {
            Button { shell.selectTab(2) } label: {
                FinamiHomeFigure(title: "Вільний кредит", value: s.db.preferences?.accountsHideCredit == true ? "••••" : s.homeMoney(s.totalAvailableCredit), muted: palette.muted)
                    .frame(minHeight: 60).finamiHomeTile(palette.surface, ink: palette.ink)
            }.buttonStyle(.plain)
        } else {
            FinamiHomeFigure(title: "Операцій сьогодні", value: "\(s.operations(on: today).count)", muted: palette.muted)
                .frame(minHeight: 60).finamiHomeTile(palette.surface, ink: palette.ink)
        }
    }
    private func barHeight(_ value: Int64, _ largest: Int64) -> CGFloat {
        let part = Double(max(0, value)) / Double(largest)
        return max(3, CGFloat(part) * 84)
    }
    private func bars(_ days: [Int64]) -> some View {
        let largest = max(1, days.max() ?? 1)
        let accent = finamiResolvedAccent(s.db.preferences ?? .init())
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(days.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3).fill(index == days.count - 1 ? accent : palette.track)
                    .frame(height: barHeight(days[index], largest))
                    .frame(maxWidth: .infinity)
            }
        }.frame(height: 84, alignment: .bottom).accessibilityHidden(true)
    }
    private var chart: some View {
        Button { shell.selectTab(3) } label: {
            VStack(alignment: .leading, spacing: 12) {
                FinamiHomePair(title: "Витрати за день", detail: "Від 1 числа до сьогодні", value: s.homeMoney(s.monthSpending(today).actual), muted: palette.muted)
                if s.homeGraphics { bars(finamiDaySpending(s.month(today), month: month)) }
            }.finamiHomeTile(palette.surface, ink: palette.ink)
        }.buttonStyle(.plain).accessibilityHint("Відкрити звіти")
    }
    @ViewBuilder private func nextPayment(_ schedule: FinamiHomeSchedule) -> some View {
        if let row = schedule.payments.first {
            Button { row.open(open) } label: {
                FinamiHomeFigure(title: "\(row.late ? "Прострочено" : finamiMonthDay(row.date)), \(row.title)", value: row.amount, size: 20, muted: palette.muted)
                    .frame(minHeight: 60).finamiHomeTile(palette.surface, ink: palette.ink)
            }.buttonStyle(.plain)
        } else {
            FinamiHomeFigure(title: "До кінця місяця", value: schedule.isComplete ? "Без платежів" : "Перевір дати", size: 20, muted: palette.muted)
                .frame(minHeight: 60).finamiHomeTile(palette.surface, ink: palette.ink)
        }
    }
    private func allPayments(_ schedule: FinamiHomeSchedule) -> some View {
        let last = finamiMonthDay(month.lastDay)
        // An incomplete number of payments would look like the real one.
        let title = schedule.isComplete ? "Платежів до \(last): \(schedule.payments.count)" : "Платежі до \(last)"
        return NavigationLink { FinamiAllUpcomingPayments(maskAmounts: s.privateAmounts) } label: {
            FinamiHomeFigure(title: title, value: schedule.total, size: 20, detail: schedule.isComplete ? schedule.note : FinamiHomeSchedule.failure, muted: palette.muted)
                .frame(minHeight: 60).finamiHomeTile(palette.surface, ink: palette.ink)
        }.buttonStyle(.plain)
    }
    private var payments: some View {
        FinamiTimelineLoader(month: month) { timeline in
            let schedule = s.homeSchedule(timeline, month: month)
            FinamiHomeColumns {
                nextPayment(schedule)
                allPayments(schedule)
            }
        }
    }
    var body: some View {
        let peach = palette.fill(1)
        VStack(alignment: .leading, spacing: 8) {
            hero
            FinamiHomeColumns {
                FinamiBudgetTile(today: today, color: peach.color, ink: peach.ink, muted: peach.ink, size: 29, minHeight: 150)
                VStack(spacing: 8) { todayTile; creditTile }
            }
            chart
            payments
        }
    }
}

// MARK: - Теплова карта

struct FinamiHeatHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiShell) private var shell
    let month: FinamiHomeMonth
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    // nil follows today, also after midnight.
    @State private var selected: Int?
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
    private var day: Int { min(selected ?? month.day, month.days) }

    private func fill(_ day: Int, _ days: [Int64], _ limits: [Int64]) -> FinamiHomePalette.Fill? {
        guard s.homeGraphics, days.indices.contains(day - 1) else { return nil }
        let level = finamiHeatLevel(days[day - 1], limits: limits)
        return level == 0 ? nil : palette.fill(level - 1)
    }
    // days is empty for hidden amounts.
    private func spending(_ day: Int, _ days: [Int64]) -> String {
        days.indices.contains(day - 1) ? s.homeMoney(days[day - 1]) : "••••"
    }
    private func label(_ day: Int, _ days: [Int64], planned: Bool) -> String {
        let name = month.date(day).map { finamiMonthDay($0) } ?? "\(day)"
        let spent = day <= month.day ? ", витрати " + spending(day, days) : ""
        let first = day == month.day ? "Сьогодні, " : ""
        let last = planned ? ", є заплановане" : ""
        return first + name + spent + last
    }
    @ViewBuilder private func border(_ day: Int, planned: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        if day == self.day { shape.strokeBorder(palette.ink, lineWidth: 3) }
        else if planned { shape.strokeBorder(palette.ink, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
        else if day == month.day { shape.strokeBorder(palette.ink, lineWidth: 1.5) }
        else { shape.strokeBorder(palette.line, lineWidth: 1) }
    }
    private func cell(_ day: Int, _ days: [Int64], _ limits: [Int64], planned: Bool) -> some View {
        let fill = self.fill(day, days, limits)
        return Button { selected = day == month.day ? nil : day } label: {
            Text("\(day)").font(.subheadline.weight(day == month.day ? .bold : .medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(fill?.ink ?? palette.muted)
                .frame(maxWidth: .infinity, minHeight: 39)
                .background(fill?.color ?? Color.clear, in: RoundedRectangle(cornerRadius: 10))
                .overlay { border(day, planned: planned) }
                .padding(3).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(label(day, days, planned: planned))
            .accessibilityAddTraits(day == self.day ? .isSelected : [])
            .accessibilityIdentifier("qa.heat.day.\(day)")
    }
    private var weekdays: some View {
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"], id: \.self) { name in
                Text(name).font(.caption).foregroundStyle(palette.muted).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity)
            }
        }.padding(.bottom, 4).accessibilityHidden(true)
    }
    private func swatches(_ limits: [Int64]) -> some View {
        HStack(spacing: 7) {
            Text("до " + finamiShortMoney(limits.first ?? 0))
            HStack(spacing: 3) {
                ForEach(palette.fills.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 4).fill(palette.fill(index).color).frame(width: 14, height: 14)
                        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.line, lineWidth: 1) }
                }
            }.accessibilityHidden(true)
            Text("від " + finamiShortMoney(limits.last ?? 0))
        }
    }
    private var plannedMark: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4).strokeBorder(palette.ink, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: 14, height: 14).accessibilityHidden(true)
            Text("заплановано")
        }
    }
    private func legend(_ limits: [Int64]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                if s.homeGraphics && !limits.isEmpty { swatches(limits) }
                Spacer(minLength: 0)
                plannedMark
            }
            VStack(alignment: .leading, spacing: 6) {
                if s.homeGraphics && !limits.isEmpty { swatches(limits) }
                plannedMark
            }
        }.font(.caption).foregroundStyle(palette.muted).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 4).padding(.top, 10)
    }
    private func calendar(_ days: [Int64], _ limits: [Int64], planned: Set<Int>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            weekdays
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach((1 - month.leading)...month.days, id: \.self) { day in
                    if day < 1 { Color.clear.frame(height: 45).accessibilityHidden(true) }
                    else { cell(day, days, limits, planned: planned.contains(day)) }
                }
            }
            legend(limits)
        }.padding(.horizontal, 8).padding(.vertical, 12)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
    }
    private func plannedRow(_ row: FinamiHomeRow, ink: Color) -> some View {
        Button { row.open(open) } label: {
            FinamiHomePair(title: row.title, detail: row.late ? "Прострочено" : "Запланований платіж", value: row.amount, muted: ink)
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    // Operations come from the journal, so recorded later ones are here with hidden amounts too. Today can have both
    // operations and payments.
    @ViewBuilder private func content(_ schedule: FinamiHomeSchedule, ink: Color) -> some View {
        let operations = month.date(day).map { s.operations(on: $0) } ?? []
        let planned = day < month.day ? [] : schedule.payments.filter { finamiDayNumber($0.date) == "\(day)" }
        if day <= month.day || !operations.isEmpty {
            FinamiHomeOperations(operations: operations, limit: 4, ink: ink, open: open)
        }
        ForEach(planned) { plannedRow($0, ink: ink) }
        if day >= month.day && !schedule.isComplete {
            Text(FinamiHomeSchedule.failure).font(.footnote).fixedSize(horizontal: false, vertical: true)
        } else if day > month.day && operations.isEmpty && planned.isEmpty {
            Text("Нічого не заплановано").font(.subheadline).frame(minHeight: 44)
        }
    }
    private func panel(_ days: [Int64], _ limits: [Int64], _ schedule: FinamiHomeSchedule) -> some View {
        let fill = self.fill(day, days, limits)
        let ink = fill?.ink ?? palette.ink
        let name = month.date(day).map { finamiMonthDay($0) } ?? ""
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(day == month.day ? "Сьогодні, " + name : name).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("qa.heat.selected")
                if day <= month.day { Text(spending(day, days)).font(.title3.weight(.semibold)).monospacedDigit() }
            }
            content(schedule, ink: ink)
        }.finamiHomeTile(fill?.color ?? palette.surface, ink: ink)
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Витрачено цього місяця").font(.subheadline).foregroundStyle(palette.muted)
            FinamiHomeAmount(text: s.homeMoney(s.monthSpending(today).actual), size: 36)
        }
    }
    private var tiles: some View {
        FinamiHomeColumns {
            Button { shell.selectTab(2) } label: {
                FinamiHomeFigure(title: "Власні кошти", value: s.homeMoney(s.totalOwnFunds), muted: palette.muted)
                    .frame(minHeight: 60).finamiHomeTile(palette.surface, ink: palette.ink)
            }.buttonStyle(.plain).accessibilityIdentifier("qa.home.total")
            FinamiBudgetTile(today: today, color: palette.surface, ink: palette.ink, muted: palette.muted)
        }
    }
    private func plannedDays(_ schedule: FinamiHomeSchedule) -> Set<Int> {
        let payments = schedule.payments.map { $0.date }
        let recorded = s.month(today).map { $0.date }.filter { $0 >= month.tomorrow }
        return Set((payments + recorded).map { Calendar.current.component(.day, from: $0) })
    }
    var body: some View {
        // Nothing is calculated only to be hidden.
        let days: [Int64] = s.aggregatesMasked ? [] : finamiDaySpending(s.month(today), month: month)
        let limits: [Int64] = s.homeGraphics ? finamiHeatLimits(days) : []
        FinamiTimelineLoader(month: month) { timeline in
            let schedule = s.homeSchedule(timeline, month: month)
            VStack(alignment: .leading, spacing: 8) {
                header
                calendar(days, limits, planned: plannedDays(schedule))
                panel(days, limits, schedule)
                tiles
            }
        }
    }
}

// MARK: - Рівні

private struct FinamiHomeLevel: Identifiable {
    enum Kind: Int { case budget, credit, goal }
    let kind: Kind
    let title: String
    let value: Int64
    let total: Int64
    let fraction: Double
    var id: Int { kind.rawValue }
}

struct FinamiLevelsHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.finamiShell) private var shell
    let month: FinamiHomeMonth
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    private let height: CGFloat = 300

    private func part(_ value: Int64, _ total: Int64) -> Double {
        FinamiDesignPolicy.fraction(value, total, masked: s.aggregatesMasked) ?? 0
    }
    private var levels: [FinamiHomeLevel] {
        var result: [FinamiHomeLevel] = []
        if let budget = s.homeBudget(today) {
            result.append(FinamiHomeLevel(kind: .budget, title: budget.title, value: budget.amount, total: budget.budget, fraction: budget.fraction))
        }
        let limit = s.totalCreditLimit
        if limit > 0 && s.db.preferences?.accountsHideCredit != true {
            let free = s.totalAvailableCredit
            result.append(FinamiHomeLevel(kind: .credit, title: "Вільний кредит", value: free, total: limit, fraction: part(free, limit)))
        }
        let goals = s.db.obligations.filter { $0.kind == .goal && $0.remaining > 0 }
        if let goal = goals.min(by: { $0.due < $1.due }) {
            result.append(FinamiHomeLevel(kind: .goal, title: "Ціль: " + goal.name, value: goal.paid, total: goal.target, fraction: part(goal.paid, goal.target)))
        }
        return result
    }
    private func numbers(_ level: FinamiHomeLevel) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(finamiShortMoney(level.value)).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text("із " + finamiShortMoney(level.total)).font(.footnote).lineLimit(1).minimumScaleFactor(0.6)
        }
    }
    private func column(_ level: FinamiHomeLevel) -> some View {
        let fill = palette.fill(level.kind.rawValue)
        let filled = height * CGFloat(level.fraction)
        // A low level has no room for its numbers, so they are above it.
        let inside = filled >= 110
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            if !inside { numbers(level).foregroundStyle(palette.ink).padding(10) }
            VStack(alignment: .leading, spacing: 0) {
                if inside {
                    Text(level.fraction.formatted(.percent.precision(.fractionLength(0)))).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    numbers(level)
                }
            }
            .padding(inside ? 10 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: max(level.fraction > 0 ? 6 : 0, filled))
            .foregroundStyle(fill.ink).background(fill.color)
        }
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
        .background(palette.track).clipShape(RoundedRectangle(cornerRadius: 16))
    }
    @ViewBuilder private func label(_ level: FinamiHomeLevel, draws: Bool) -> some View {
        if draws {
            VStack(alignment: .leading, spacing: 6) {
                Text(level.title).font(.subheadline).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                column(level)
            }.contentShape(Rectangle())
        } else {
            FinamiHomePair(title: level.title, detail: "із " + s.homeMoney(level.total), value: s.homeMoney(level.value), muted: palette.muted)
                .frame(minHeight: 44).finamiHomeTile(palette.surface, ink: palette.ink)
        }
    }
    @ViewBuilder private func button(_ level: FinamiHomeLevel, draws: Bool) -> some View {
        switch level.kind {
        case .budget: NavigationLink { Budgets() } label: { label(level, draws: draws) }.buttonStyle(.plain)
        case .credit: Button { shell.selectTab(2) } label: { label(level, draws: draws) }.buttonStyle(.plain)
        case .goal: NavigationLink { Obligations(kind: .goal) } label: { label(level, draws: draws) }.buttonStyle(.plain)
        }
    }
    @ViewBuilder private func columns(_ levels: [FinamiHomeLevel]) -> some View {
        if s.homeGraphics && !typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 8) { ForEach(levels) { button($0, draws: true) } }
        } else {
            VStack(spacing: 8) { ForEach(levels) { button($0, draws: false) } }
        }
    }
    private var hero: some View {
        Button { shell.selectTab(2) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Власні кошти").font(.subheadline).foregroundStyle(palette.muted)
                FinamiHomeAmount(text: s.homeMoney(s.totalOwnFunds), size: 48)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityHint("Відкрити рахунки").accessibilityIdentifier("qa.home.total")
    }
    private func small(_ account: Account) -> some View {
        Button { open.account(account) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name).font(.footnote).foregroundStyle(palette.muted).lineLimit(1)
                Text(s.homeAccountValue(account)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                if account.isCredit, let figure = s.accountFigure(account, masked: s.privateAmounts) {
                    Text(figure.title).font(.caption).foregroundStyle(palette.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var payments: some View {
        FinamiTimelineLoader(month: month) { timeline in
            FinamiHomeEvents(title: "Платежі до " + finamiMonthDay(month.lastDay), schedule: s.homeSchedule(timeline, month: month),
                             paymentsOnly: true, limit: 3, palette: palette, open: open)
                .finamiHomeTile(palette.surface, ink: palette.ink)
        }
    }
    var body: some View {
        let levels = self.levels
        VStack(alignment: .leading, spacing: 12) {
            hero
            FinamiHomeColumns(spacing: 12) { ForEach(Array(s.homeAccounts.prefix(3))) { small($0) } }
            columns(levels)
            if !levels.contains(where: { $0.kind == .budget }) {
                FinamiBudgetTile(today: today, color: palette.surface, ink: palette.ink, muted: palette.muted)
            }
            payments
        }
    }
}

// MARK: - Зараз і потім

struct FinamiSplitHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.finamiShell) private var shell
    let month: FinamiHomeMonth
    let today: Date
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    private var later: FinamiHomePalette.Fill { palette.fill(0) }
    // A header, three rows, one more row and the budget.
    private let count = 6

    private func line(_ title: String, _ value: String, size: CGFloat = 21, detail: String? = nil, muted: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(muted).lineLimit(2)
            FinamiHomeAmount(text: value, size: size)
            if let detail { Text(detail).font(.footnote).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true) }
        }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading).contentShape(Rectangle())
    }
    private func dates(_ title: String, _ date: Date, muted: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Text(finamiMonthDay(date)).font(.subheadline).foregroundStyle(muted)
        }
    }

    // MARK: Now

    @ViewBuilder private func accountCell(_ index: Int) -> some View {
        let accounts = s.homeAccounts
        if accounts.indices.contains(index) {
            let account = accounts[index]
            let figure = account.isCredit ? s.accountFigure(account, masked: s.privateAmounts) : nil
            Button { open.account(account) } label: {
                line(account.name, s.homeAccountValue(account), detail: figure?.title, muted: palette.muted)
            }.buttonStyle(.plain)
        } else { Color.clear.frame(height: 1).accessibilityHidden(true) }
    }
    @ViewBuilder private func nowCell(_ index: Int) -> some View {
        switch index {
        case 0:
            VStack(alignment: .leading, spacing: 10) {
                dates("Сьогодні", today, muted: palette.muted)
                FinamiTodayFunds(today: today, muted: palette.muted, size: 32, title: "Власні кошти")
            }
        case 1, 2, 3: accountCell(index - 1)
        case 4:
            Button { shell.selectTab(1) } label: {
                line("Витрачено сьогодні", s.homeMoney(s.totals(s.operations(on: today), .expense)), muted: palette.muted)
            }.buttonStyle(.plain)
        default:
            Button { shell.selectTab(3) } label: {
                line("Витрачено за місяць", s.homeMoney(s.monthSpending(today).actual), size: 26, muted: palette.muted)
            }.buttonStyle(.plain)
        }
    }

    // MARK: Later

    private func closing(_ timeline: FinamiTimeline) -> String {
        if timeline.masked { return "••••" }
        if timeline.updating { return "…" }
        return timeline.plan.map { finamiShortMoney($0.closing) } ?? "—"
    }
    private func reason(_ timeline: FinamiTimeline) -> String {
        guard let plan = timeline.plan else { return finamiForecastText(timeline, month: month) }
        if plan.rows.isEmpty && plan.isComplete { return "Запланованих змін немає" }
        let parts: [String] = [plan.reason, plan.missing ?? ""]
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
    }
    @ViewBuilder private func eventCell(_ index: Int, _ rows: [FinamiHomeRow]) -> some View {
        if rows.indices.contains(index) {
            let row = rows[index]
            Button { row.open(open) } label: {
                line("\(row.late ? "Прострочено" : finamiMonthDay(row.date)), \(row.title)", row.amount, muted: later.ink)
            }.buttonStyle(.plain)
        } else { Color.clear.frame(height: 1).accessibilityHidden(true) }
    }
    @ViewBuilder private var budgetCell: some View {
        NavigationLink { Budgets() } label: {
            if let figure = s.homeBudget(today) {
                line(figure.title, s.homeMoney(figure.amount), size: 26, detail: "із " + s.homeMoney(figure.budget), muted: later.ink)
            } else {
                line("Місячний бюджет", "Задати", size: 26, muted: later.ink)
            }
        }.buttonStyle(.plain).accessibilityIdentifier("qa.home.budget")
    }
    @ViewBuilder private func laterCell(_ index: Int, _ timeline: FinamiTimeline, _ schedule: FinamiHomeSchedule) -> some View {
        let rows = schedule.rows
        switch index {
        case 0:
            VStack(alignment: .leading, spacing: 10) {
                dates("Кінець місяця", month.lastDay, muted: later.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Прогноз").font(.subheadline)
                    FinamiHomeAmount(text: closing(timeline), size: 32).accessibilityIdentifier("qa.split.closing")
                    Text(reason(timeline)).font(.footnote).fixedSize(horizontal: false, vertical: true)
                }
            }
        case 1, 2, 3: eventCell(index - 1, rows)
        case 4:
            VStack(alignment: .leading, spacing: 2) {
                if rows.count > 3 { Text("Ще подій: \(rows.count - 3)").font(.subheadline.weight(.semibold)) }
                Text("Щоденні витрати не враховано").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if !schedule.isComplete { Text(FinamiHomeSchedule.failure).font(.footnote).fixedSize(horizontal: false, vertical: true) }
            }
        default: budgetCell
        }
    }

    // MARK: Both

    private func half<Cell: View>(_ cell: Cell, _ color: Color, ink: Color, rule: Color, first: Bool) -> some View {
        cell.padding(14)
            .frame(maxWidth: .infinity, minHeight: 82, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(ink)
            .background(color)
            .overlay(alignment: .top) {
                if !first { FinamiHomeRule(color: rule).padding(.horizontal, 14).allowsHitTesting(false) }
            }
    }
    private func now(_ index: Int) -> some View {
        half(nowCell(index), palette.surface, ink: palette.ink, rule: palette.line, first: index == 0)
    }
    private func after(_ index: Int, _ timeline: FinamiTimeline, _ schedule: FinamiHomeSchedule) -> some View {
        half(laterCell(index, timeline, schedule), later.color, ink: later.ink, rule: palette.track, first: index == 0)
    }
    @ViewBuilder private func panels(_ timeline: FinamiTimeline, _ schedule: FinamiHomeSchedule) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { now($0) }
                ForEach(0..<count, id: \.self) { after($0, timeline, schedule) }
            }
        } else {
            // Both halves of a row have the same height, so the rows of the two panels stay on one line.
            VStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { index in
                    HStack(spacing: 0) {
                        now(index)
                        after(index, timeline, schedule)
                    }.fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    var body: some View {
        FinamiTimelineLoader(month: month) { timeline in
            panels(timeline, s.homeSchedule(timeline, month: month))
                .clipShape(RoundedRectangle(cornerRadius: 20))
            FinamiHomeAllPayments(palette: palette)
        }
    }
}
