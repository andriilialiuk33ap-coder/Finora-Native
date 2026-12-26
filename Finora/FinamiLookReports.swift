import SwiftUI

// «Звіти» of the new look. The period, the account and the comparison setting are the same stored values as the old Reports
// tab, so switching the look keeps what was chosen. Sums come from Store.reportSnapshot, reportComparison and reportInsights.

struct FinamiLookReports: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(FinamiFocusMonth.key) private var focusMonth = ""
    @AppStorage("finami.reports.week") private var storedWeek: Double = 0
    @AppStorage("finami.reports.from") private var storedFrom: Double = 0
    @AppStorage("finami.reports.to") private var storedTo: Double = 0
    @State private var incomeFirst = false
    @State private var openGroups: Set<String> = []
    @State private var accountsInfo = false

    private var prefs: AppearancePreferences { s.db.preferences ?? .init() }
    private var kind: FinamiReportPeriodKind { FinamiReportPeriodKind(stored: prefs.reportsPeriod) }
    private var account: String? { s.focusAccount == "all" ? nil : s.focusAccount }
    private var masked: Bool { s.privateAmounts || s.privacyPolicy.masksAggregates }
    private var showIncome: Bool { prefs.reportsShowIncome != false }
    private var elapsed: Bool { prefs.reportsCompareElapsed != false }
    private var charts: Bool { !masked && prefs.noCharts != true }
    private var uk: Locale { Locale(identifier: "uk_UA") }

    // MARK: Period (the same rules as the old Reports tab)

    private static func stored(_ value: Double) -> Date? { value != 0 && value.isFinite && abs(value) < 1e10 ? Date(timeIntervalSinceReferenceDate: value) : nil }
    private var monthDate: Date { FinamiFocusMonth.resolve(focusMonth) }
    private var weekDate: Date { Self.stored(storedWeek) ?? Date() }
    private var custom: (from: Date, to: Date) { finamiCustomRange(from: Self.stored(storedFrom), to: Self.stored(storedTo), today: Date()) }
    private var pair: (DateInterval, DateInterval)? {
        FinamiReportSnapshot.periods(kind, date: kind == .week ? weekDate : monthDate, from: custom.from, to: custom.to, calendar: .current)
    }
    private var bucket: Calendar.Component {
        if kind == .year { return .month }
        if kind == .custom, let pair, (Calendar.current.dateComponents([.day], from: pair.0.start, to: pair.0.end).day ?? 0) > 62 { return .month }
        return .day
    }
    private func snapshot() -> FinamiReportSnapshot {
        switch kind {
        case .month, .year: return s.reportSnapshot(date: monthDate, annual: kind == .year, account: account)
        case .week, .custom:
            guard let pair else { return FinamiReportSnapshot(operations: [], date: Date(timeIntervalSinceReferenceDate: .nan), annual: false, account: nil) }
            return s.reportSnapshot(interval: pair.0, previous: pair.1, bucket: bucket, account: account)
        }
    }
    private func shift(_ value: Int) {
        let calendar = Calendar.current
        switch kind {
        case .month, .year:
            if let next = calendar.date(byAdding: kind == .year ? .year : .month, value: value, to: monthDate) { focusMonth = FinamiFocusMonth.stored(next) }
        case .week:
            if let next = calendar.date(byAdding: .day, value: 7 * value, to: weekDate) {
                storedWeek = calendar.isDate(next, equalTo: Date(), toGranularity: .weekOfYear) ? 0 : next.timeIntervalSinceReferenceDate
            }
        case .custom:
            guard let pair, let days = calendar.dateComponents([.day], from: pair.0.start, to: pair.0.end).day, days > 0,
                  let from = calendar.date(byAdding: .day, value: days * value, to: pair.0.start),
                  let to = calendar.date(byAdding: .day, value: days * value - 1, to: pair.0.end) else { return }
            storedFrom = from.timeIntervalSinceReferenceDate
            storedTo = calendar.isDateInToday(to) ? 0 : to.timeIntervalSinceReferenceDate
        }
    }
    private func reset() { focusMonth = ""; storedWeek = 0; storedFrom = 0; storedTo = 0 }
    private func title(_ interval: DateInterval) -> String {
        let calendar = Calendar.current
        switch kind {
        case .month: return finamiMonthName(interval.start).capitalized + " \(calendar.component(.year, from: interval.start))"
        case .year: return "\(calendar.component(.year, from: interval.start)) рік"
        case .week, .custom:
            let last = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
            return interval.start.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))) + " – " + last.formatted(.finamiDate.day().month(.abbreviated).year().locale(Locale(identifier: "uk_UA")))
        }
    }
    private func money(_ value: Int64) -> String { masked ? "••••" : finamiShortMoney(value) }
    private func signed(_ value: Int64) -> String { masked ? "••••" : (value > 0 ? "+" : value < 0 ? "−" : "") + finamiShortMoney(value == .min ? .max : abs(value)) }

    // MARK: Header and period

    private var header: some View {
        let accounts = finamiOrderedAccounts(s.db.accounts)
        let name = account == nil ? "\(accounts.count) " + finamiUkrainianCount(accounts.count, "рахунок", "рахунки", "рахунків") : s.accountName(s.focusAccount)
        return HStack(spacing: 8) {
            Text("Звіти").font(.largeTitle.weight(.bold)).foregroundStyle(look.ink).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            Menu {
                Picker("Рахунок", selection: Binding(get: { s.focusAccount }, set: { s.setFocusAccount($0) })) {
                    Text("Усі рахунки").tag("all")
                    ForEach(accounts) { Text($0.name).tag($0.id) }
                }
            } label: {
                HStack(spacing: 4) { Text(name).lineLimit(1); Image(systemName: "chevron.down").font(.caption2.weight(.semibold)) }
                    .font(.subheadline).foregroundStyle(look.ink).padding(.horizontal, 12).frame(minHeight: 36).background(look.control, in: Capsule()).frame(minHeight: 44)
            }.accessibilityLabel("Рахунок: " + name).accessibilityIdentifier("qa.reports.account")
            FinamiHideAmountsButton(compact: true)
        }
    }
    private var period: some View {
        let options: [(String, String)] = [("week", "Тиждень"), ("month", "Місяць"), ("year", "Рік"), ("custom", "Свій")]
        return VStack(alignment: .leading, spacing: 8) {
            FinamiLookSegments(options: options.map { (value: $0.0, title: $0.1) }, selection: Binding(get: { kind.rawValue }, set: { value in s.changeAppearance { $0.reportsPeriod = value } }))
                .accessibilityIdentifier("qa.reports.period")
            if kind == .custom {
                DatePicker("Від", selection: Binding(get: { custom.from }, set: { value in
                    // The end is read before the start changes: a pair that is briefly the wrong way round falls back to this month.
                    let end = finamiCustomEnd(afterFrom: value, to: custom.to)
                    storedFrom = value.timeIntervalSinceReferenceDate
                    if let end { storedTo = Calendar.current.isDateInToday(end) ? 0 : end.timeIntervalSinceReferenceDate }
                }), displayedComponents: .date)
                    .environment(\.locale, uk).foregroundStyle(look.ink)
                DatePicker("До", selection: Binding(get: { custom.to }, set: { storedTo = Calendar.current.isDateInToday($0) ? 0 : $0.timeIntervalSinceReferenceDate }), in: custom.from..., displayedComponents: .date)
                    .environment(\.locale, uk).foregroundStyle(look.ink)
            }
        }
    }
    private func stepper(_ interval: DateInterval) -> some View {
        let unit: Calendar.Component = kind == .week ? .weekOfYear : kind == .year ? .year : .month
        let away = kind == .custom || !finamiIsCurrentPeriod(start: interval.start, unit: unit, now: Date())
        return VStack(spacing: 2) {
            HStack {
                Button { shift(-1) } label: { FinamiLookRound(symbol: "chevron.left", side: 40) }.accessibilityLabel("Попередній період")
                Spacer(minLength: 4)
                Text(title(interval)).font(.headline).foregroundStyle(look.ink).multilineTextAlignment(.center)
                Spacer(minLength: 4)
                Button { shift(1) } label: { FinamiLookRound(symbol: "chevron.right", side: 40) }.accessibilityLabel("Наступний період")
            }.buttonStyle(.plain)
            if away && kind != .custom { Button("До поточного періоду") { reset() }.font(.footnote).foregroundStyle(look.accent).frame(minHeight: 44) }
        }
    }

    // MARK: Summary

    private func summary(_ x: FinamiReportSnapshot) -> some View {
        let t = x.totals, income = incomeFirst && showIncome
        return FinamiLookCard(.balance) {
            VStack(alignment: .leading, spacing: 10) {
                if showIncome {
                    FinamiLookChips(options: [(false, "Витрати"), (true, "Доходи")], selection: $incomeFirst, identifier: "qa.look.reports.kind")
                }
                Text(money(income ? t.income : t.expense)).font(.system(size: 32, weight: .bold)).monospacedDigit().foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityLabel((income ? "Доходи " : "Витрати ") + money(income ? t.income : t.expense)).accessibilityIdentifier("qa.reports.summary")
                VStack(spacing: 0) {
                    if showIncome { FinamiLookField(label: income ? "Витрати" : "Доходи", value: money(income ? t.expense : t.income), chevron: false) }
                    if showIncome { FinamiLookField(label: "Різниця", value: signed(t.net), last: t.refunds == 0, chevron: false) }
                    if t.refunds != 0 { FinamiLookField(label: "Повернення", value: money(t.refunds), last: true, chevron: false) }
                }
            }
        }
    }

    /// ПМ2: the end of the running month. A schedule belongs to no account, so there is no forecast for one account.
    @ViewBuilder private func outlook(_ x: FinamiReportSnapshot) -> some View {
        if kind == .month && account == nil && x.interval.contains(Date()) {
            FinamiLookCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("До кінця " + finamiLookMonthGenitive(x.interval.start)).font(.headline).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                    if masked { FinamiLookEmpty(text: "Прогноз сховано разом із сумами.", icon: "eye.slash") }
                    else if let plan = s.monthOutlook() { outlookRows(plan, x) }
                    else { Text("Не вдалося порахувати всі платежі. Перевір суми й дати графіків.").font(.subheadline).foregroundStyle(look.warning).fixedSize(horizontal: false, vertical: true) }
                }
            }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.look.reports.outlook")
        }
    }
    @ViewBuilder private func outlookRows(_ plan: Store.MonthOutlook, _ x: FinamiReportSnapshot) -> some View {
        let value = plan.value, muted = look.muted.opacity(0.5)
        Text("≈ " + finamiShortMoney(value.total)).font(.title2.weight(.bold)).monospacedDigit().foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityLabel("Приблизно " + finamiShortMoney(value.total))
        if charts { FinamiLookStrip(values: [value.spent, value.known, value.ordinary], colors: [look.dayBar, look.expenseBar, muted]) }
        VStack(spacing: 6) {
            outlookRow("Вже витрачено", value.spent, look.dayBar)
            outlookRow("Відомі платежі", value.known, look.expenseBar)
            outlookRow("Звичайні витрати, приблизно", value.ordinary, muted)
        }
        VStack(alignment: .leading, spacing: 4) {
            if x.previous.expense != 0 { Text(finamiMonthName(x.previousInterval.start).capitalized + ": " + finamiShortMoney(x.previous.expense)) }
            ForEach(outlookNotes(plan), id: \.self) { Text($0) }
        }.font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
    }
    private func outlookRow(_ name: String, _ value: Int64, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(name).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Text(finamiShortMoney(value)).monospacedDigit().foregroundStyle(look.ink)
        }.font(.subheadline).accessibilityElement(children: .combine)
    }
    /// What the sum does not contain, only when there is such a thing.
    private func outlookNotes(_ plan: Store.MonthOutlook) -> [String] {
        [plan.value.basis == .short ? "Для звичайних витрат ще замало записів: потрібен хоча б тиждень." : nil,
         plan.repayments ? "Погашення кредитів і розстрочок сюди не входить." : nil,
         plan.hidden ? "Приховані підписки сюди не входять." : nil,
         plan.withoutRate ? "Платежі в доларах сюди не входять: немає курсу." : nil].compactMap { $0 }
    }

    /// Without this line a month with undecided movements simply looked wrong (owner's note, 2026-12-23).
    @ViewBuilder private func uncounted(_ x: FinamiReportSnapshot) -> some View {
        let t = x.totals
        if let percent = finamiCountedPercent(count: t.count, uncounted: t.uncounted) {
            NavigationLink { FinamiReportReviewList(ids: x.reviewIDs, account: account, maskAmounts: masked) } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Враховано \(percent)% операцій").font(.subheadline.weight(.semibold)).foregroundStyle(look.warning)
                        Text("Ще не враховано: " + uncountedDetail(t)).font(.footnote).foregroundStyle(look.muted)
                    }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Text("Уточнити \(t.uncounted)").font(.subheadline)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
                }.foregroundStyle(look.ink).padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 44)
                    .background(look.row, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("qa.look.reports.uncounted")
        }
    }
    private func uncountedDetail(_ t: FinamiReportTotals) -> String {
        [t.uncountedOut != 0 ? "списання " + money(t.uncountedOut) : nil, t.uncountedIn != 0 ? "зарахування " + money(t.uncountedIn) : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Comparison

    /// «1–17 листопада», «листопад», «2025 рік», «попередній тиждень».
    private func previousName(_ x: FinamiReportSnapshot) -> String {
        let calendar = Calendar.current, interval = x.previousInterval
        switch kind {
        case .month:
            let running = x.interval.contains(Date()) && elapsed
            if running {
                let days = max(1, (calendar.dateComponents([.day], from: x.interval.start, to: Date()).day ?? 0) + 1)
                let maxDays = calendar.range(of: .day, in: .month, for: interval.start)?.count ?? days
                return "1–\(min(days, maxDays)) " + finamiLookMonthGenitive(interval.start)
            }
            return finamiMonthName(interval.start).lowercased()
        case .year: return "\(calendar.component(.year, from: interval.start)) рік"
        case .week: return "попередній тиждень"
        case .custom:
            let days = calendar.dateComponents([.day], from: interval.start, to: interval.end).day ?? 0
            return "попередні \(days) " + finamiUkrainianCount(days, "день", "дні", "днів")
        }
    }
    private func comparedWith(_ x: FinamiReportSnapshot) -> String {
        switch kind {
        case .month: return "З " + finamiLookMonthInstrumental(x.previousInterval.start)
        case .year: return "З \(Calendar.current.component(.year, from: x.previousInterval.start)) роком"
        case .week: return "З попереднім тижнем"
        case .custom: return "З попереднім періодом"
        }
    }
    /// «1–23 груд.» while the month runs: a bar with a part of November may not be called «Листопад».
    private func barName(_ x: FinamiReportSnapshot, previous: Bool) -> String {
        guard kind == .month else { return previous ? "Раніше" : "Зараз" }
        let interval = previous ? x.previousInterval : x.interval, calendar = Calendar.current
        guard let days = finamiComparedDays(current: x.interval, now: Date(), elapsed: elapsed) else { return finamiMonthName(interval.start).capitalized }
        let length = calendar.range(of: .day, in: .month, for: interval.start)?.count ?? days
        return "1–\(min(days, length)) " + finamiLookMonthShort(interval.start)
    }
    private func pairBars(_ a: (String, Int64), _ b: (String, Int64)) -> some View {
        let top = max(1, a.1, b.1)
        return VStack(spacing: 6) {
            ForEach([a, b], id: \.0) { row in
                HStack(spacing: 8) {
                    Text(row.0).font(.footnote).foregroundStyle(look.muted).frame(width: 84, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                    FinamiLookBar(share: finamiShare(max(0, row.1), of: top), color: row.0 == a.0 ? look.expenseBar : look.muted.opacity(0.5), height: 8)
                    Text(finamiShortMoney(row.1)).font(.footnote).monospacedDigit().foregroundStyle(look.ink).frame(minWidth: 64, alignment: .trailing)
                }.accessibilityElement(children: .combine)
            }
        }
    }
    private func shiftRow(_ name: String, from: Int64, to: Int64, percent: Int?, rising good: Bool) -> some View {
        let color: Color = percent == nil || percent == 0 ? look.muted : ((percent ?? 0) > 0) == good ? look.positive : look.warning
        return HStack(spacing: 8) {
            Text(name).font(.subheadline).foregroundStyle(look.ink).frame(maxWidth: .infinity, alignment: .leading).lineLimit(2)
            (Text(finamiShortMoney(from) + " → ").foregroundColor(look.muted) + Text(finamiShortMoney(to)).foregroundColor(look.ink)).font(.footnote).monospacedDigit()
            Text(percent.map { ($0 > 0 ? "+" : $0 < 0 ? "−" : "") + "\(abs($0))%" } ?? "нове").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(color).frame(minWidth: 48, alignment: .trailing)
        }.frame(minHeight: 32).accessibilityElement(children: .combine)
    }
    /// ЧМ2: every reason opens the operations behind it.
    private func reasonRow(_ reason: FinamiSpendingReason, _ extra: FinamiReportInsights) -> some View {
        // A category without spending now shows what was spent before.
        let range = reason.cause == .gone ? extra.previousRange : extra.currentRange
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return NavigationLink {
            if let range { FinamiReportCategoryOperations(category: reason.category, interval: range, account: account).environment(\.finamiMask, masked) }
        } label: {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reason.category).font(.subheadline.weight(.semibold)).foregroundStyle(look.ink)
                    Text(finamiReasonText(reason.cause, day: finamiLookDay)).font(.footnote).foregroundStyle(look.muted)
                }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Text(signed(reason.change)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(reason.change > 0 ? look.warning : look.positive)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            }.multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func comparison(_ x: FinamiReportSnapshot, _ extra: FinamiReportInsights) -> some View {
        let comparable = s.reportComparison(current: x.interval, previous: x.previousInterval, account: account, elapsed: elapsed)
        let now = comparable.current, before = comparable.previous
        FinamiLookCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Порівняння").font(.headline).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Menu {
                        Picker("Порівнювати", selection: Binding(get: { elapsed }, set: { value in s.changeAppearance { $0.reportsCompareElapsed = value } })) {
                            Text("Ті самі дні").tag(true); Text("Цілі періоди").tag(false)
                        }
                    } label: { (Text(comparedWith(x) + " · ") + Text(elapsed ? "ті самі дні" : "цілі періоди") + Text(" ⌄")).font(.footnote).foregroundStyle(look.muted).frame(minHeight: 44) }
                }
                if masked {
                    FinamiLookEmpty(text: "Порівняння сховано разом із сумами.", icon: "eye.slash")
                } else {
                    if let sentence = finamiSpendingSentence(current: now.expense, previous: before.expense, period: previousName(x)) {
                        Text(sentence).font(.subheadline).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true)
                    } else { Text("За попередній період витрат немає — порівнювати нема з чим.").font(.subheadline).foregroundStyle(look.muted) }
                    pairBars((barName(x, previous: false), now.expense), (barName(x, previous: true), before.expense))
                    if now.uncounted + before.uncounted > 0 {
                        Text("Порівняння неповне: є операції без уточнення (зараз \(now.uncounted), раніше \(before.uncounted)).").font(.footnote).foregroundStyle(look.warning).fixedSize(horizontal: false, vertical: true)
                    }
                    // The same days on both sides as the totals above: a later date of this month does not count yet.
                    // The explanation names the same categories, so they are not listed twice.
                    let explain = prefs.reportsExplain != false && before.expense > 0
                    let shifts = explain ? [] : finamiCategoryShifts(current: extra.currentCategories, previous: extra.previousCategories, limit: 3)
                    if before.expense > 0 {
                        Toggle("Пояснити різницю", isOn: Binding(get: { prefs.reportsExplain != false }, set: { value in s.changeAppearance { $0.reportsExplain = value } }))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(look.ink).tint(look.accent).frame(minHeight: 44).accessibilityIdentifier("qa.look.reports.explain")
                    }
                    if explain {
                        if extra.reasons.isEmpty { Text("Помітної різниці немає.").font(.footnote).foregroundStyle(look.muted) }
                        ForEach(extra.reasons) { reasonRow($0, extra) }
                        if extra.otherChange != 0 { FinamiLookField(label: "Інші категорії разом", value: signed(extra.otherChange), last: true, chevron: false) }
                    }
                    if !shifts.isEmpty || showIncome {
                        if !shifts.isEmpty { Text("Найбільше змінилось").font(.subheadline.weight(.semibold)).foregroundStyle(look.ink).padding(.top, 4) }
                        ForEach(shifts) { shiftRow($0.category, from: $0.previous, to: $0.current, percent: $0.percent, rising: false) }
                        if showIncome {
                            if now.income == 0 && before.income > 0 {
                                Text("Доходів за \(kind == .month ? finamiMonthName(x.interval.start).lowercased() : "цей період") ще немає").font(.footnote).foregroundStyle(look.muted)
                            } else if now.income > 0 || before.income > 0 {
                                shiftRow("Доходи", from: before.income, to: now.income, percent: FinamiCategoryShift(category: "", previous: before.income, current: now.income).percent, rising: true)
                            }
                        }
                    }
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.look.reports.comparison")
    }

    // MARK: Spending by day

    @ViewBuilder private func days(_ x: FinamiReportSnapshot, _ extra: FinamiReportInsights) -> some View {
        if charts {
            // Net values, as the ledger counts them: a day with more refunds than spending goes below the zero line.
            let keys = x.chartKeys(bucket), values = keys.map { x.periods[$0]?.expense ?? 0 }
            let top = values.max() ?? 0, topIndex = top > 0 ? values.firstIndex(of: top) : nil
            FinamiLookCard {
                VStack(alignment: .leading, spacing: 10) {
                    FinamiLookHeading(title: bucket == .month ? "Витрати по місяцях" : "Витрати по днях", value: extra.averagePerDay.map { "≈ " + finamiShortMoney($0) + " / день" })
                    if let bars = finamiSignedBars(values) {
                        if let topIndex {
                            let label = bucket == .month ? finamiMonthName(keys[topIndex]) : finamiLookDay(keys[topIndex])
                            Text(label + " · " + finamiShortMoney(top)).font(.footnote.weight(.semibold)).foregroundStyle(look.warning)
                        } else { Text("За цей період повернення перевищили витрати.").font(.footnote.weight(.semibold)).foregroundStyle(look.positive) }
                        signedBars(bars, peak: topIndex, spacing: keys.count > 40 ? 1 : 3)
                        if bars.hasNegative {
                            Text("Нижче лінії — дні, коли повернень було більше, ніж витрат.").font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        HStack {
                            Text(keys.first.map { bucket == .month ? finamiMonthName($0) : "\(Calendar.current.component(.day, from: $0))" } ?? "")
                            Spacer()
                            Text(keys.last.map { bucket == .month ? finamiMonthName($0) : "\(Calendar.current.component(.day, from: $0))" } ?? "")
                        }.font(.footnote).foregroundStyle(look.muted).accessibilityHidden(true)
                    } else { FinamiLookEmpty(text: "Витрат за цей період немає.", icon: "chart.bar") }
                }
            }.accessibilityElement(children: .combine)
        }
    }
    /// Bars up from the zero line for spending, down for refunds. 80 points in all, whatever the mix.
    private func signedBars(_ bars: FinamiSignedBars, peak: Int?, spacing: CGFloat) -> some View {
        let height: CGFloat = 80, up = height * CGFloat(bars.above), down = height - up
        return VStack(spacing: 0) {
            if up > 0 {
                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(bars.heights.indices, id: \.self) { index in
                        let value = max(0, bars.heights[index])
                        RoundedRectangle(cornerRadius: 2, style: .continuous).fill(index == peak ? look.expenseBar : look.dayBar)
                            .frame(maxWidth: .infinity).frame(height: value > 0 ? max(2, height * CGFloat(value)) : 0)
                    }
                }.frame(height: up, alignment: .bottom)
            }
            if bars.hasNegative {
                Rectangle().fill(look.muted.opacity(0.4)).frame(height: 1)
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(bars.heights.indices, id: \.self) { index in
                        let value = max(0, -bars.heights[index])
                        RoundedRectangle(cornerRadius: 2, style: .continuous).fill(look.incomeBar)
                            .frame(maxWidth: .infinity).frame(height: value > 0 ? max(2, height * CGFloat(value)) : 0)
                    }
                }.frame(height: max(2, down), alignment: .top)
            }
        }.accessibilityHidden(true)
    }

    // MARK: Categories

    private func categoryRow(_ name: String, amount: Int64, whole: Int64, color: Color, open: Bool?, indent: Bool = false) -> some View {
        HStack(spacing: 9) {
            Circle().fill(color).frame(width: indent ? 6 : 10, height: indent ? 6 : 10).accessibilityHidden(true)
            Text(name).font(indent ? .footnote : .subheadline).foregroundStyle(indent ? look.muted : look.ink).frame(maxWidth: .infinity, alignment: .leading).lineLimit(2)
            Text(money(amount)).font(indent ? .footnote : .subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(look.ink)
            if !masked && !indent && amount > 0 { Text("\(finamiPercent(amount, of: whole) ?? 0)%").font(.footnote).monospacedDigit().foregroundStyle(look.muted).frame(minWidth: 36, alignment: .trailing) }
            if let open { Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true) }
        }.padding(.leading, indent ? 20 : 0).frame(minHeight: indent ? 32 : 44).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    static let refundedNote = "Повернень більше, ніж витрат · не входять у відсотки"
    @ViewBuilder private func categoryGroup(_ group: FinamiCategoryHierarchy.ReportGroup, color: Color, whole: Int64, _ x: FinamiReportSnapshot) -> some View {
        let many = group.categories.count > 1, open = openGroups.contains(group.name)
        if many {
            Button { if open { openGroups.remove(group.name) } else { openGroups.insert(group.name) } } label: { categoryRow(group.name, amount: group.amount, whole: whole, color: color, open: open) }
                .buttonStyle(.plain).accessibilityValue(open ? "Розгорнуто" : "Згорнуто")
            if open {
                // With hidden sums the inner order is by name too.
                let names = masked ? group.categories.sorted { $0.localizedStandardCompare($1) == .orderedAscending } : group.categories.sorted { (x.categories[$0] ?? 0) > (x.categories[$1] ?? 0) }
                ForEach(names, id: \.self) { name in
                    categoryRow(name, amount: x.categories[name] ?? 0, whole: whole, color: color.opacity(0.6), open: nil, indent: true)
                }
            }
        } else { categoryRow(group.name, amount: group.amount, whole: whole, color: color, open: nil) }
    }
    @ViewBuilder private func categories(_ x: FinamiReportSnapshot) -> some View {
        let limit = [5, 10, 20].contains(prefs.reportsCategoryLimit ?? 5) ? (prefs.reportsCategoryLimit ?? 5) : 5
        // The order says nothing about hidden sums, and categories where refunds were larger stay in the list as negative rows.
        let groups = FinamiCategoryHierarchy.reportGroups(x.categories, parents: s.db.categoryParents ?? [:]).map { finamiBreakdown($0, amount: \.amount, name: \.name, masked: masked) }
        let whole = finamiSafeSum((groups?.spent ?? []).map(\.amount)) ?? 0
        FinamiLookCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Категорії").font(.headline).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    FinamiLookChips(options: [(5, "Топ 5"), (10, "10"), (20, "20")], selection: Binding(get: { limit }, set: { value in s.changeAppearance { $0.reportsCategoryLimit = value } }), identifier: "qa.look.reports.top")
                        .fixedSize()
                }
                if let groups {
                    if groups.spent.isEmpty && groups.refunded.isEmpty { FinamiLookEmpty(text: "Витрат за цей період немає.", icon: "tag") }
                    else {
                        let shown = Array(groups.spent.prefix(limit)), rest = groups.spent.dropFirst(limit)
                        if charts && !shown.isEmpty { FinamiLookStrip(values: shown.map(\.amount) + (rest.isEmpty ? [] : [finamiSafeSum(rest.map(\.amount)) ?? 0]), colors: shown.indices.map(FinamiDesignCategoryChart.categoryColor) + [look.muted]) }
                        ForEach(Array(shown.enumerated()), id: \.element.name) { index, group in
                            categoryGroup(group, color: FinamiDesignCategoryChart.categoryColor(at: index), whole: whole, x)
                        }
                        if !rest.isEmpty { categoryRow("Інше · \(rest.count)", amount: finamiSafeSum(rest.map(\.amount)) ?? 0, whole: whole, color: look.muted, open: nil) }
                        if !groups.refunded.isEmpty {
                            Text(Self.refundedNote).font(.footnote).foregroundStyle(look.muted).padding(.top, 4)
                            ForEach(groups.refunded, id: \.name) { categoryGroup($0, color: look.muted, whole: whole, x) }
                        }
                    }
                } else { FinamiLookEmpty(text: "Не вдалося безпечно підсумувати групи категорій.", icon: "exclamationmark.triangle") }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.look.reports.categories")
    }

    // MARK: Accounts

    /// A negative sum (more refunds than spending) has no share and no bar.
    private func accountLine(_ id: String, _ expense: Int64, whole: Int64, top: Int64, _ extra: FinamiReportInsights) -> some View {
        let hidden = masked || s.accountMasked(id)
        // Decision 10: the arrow compares the same days as the rest of the report.
        let change = hidden || expense <= 0 ? nil : finamiChangeMark(from: extra.previousAccounts[id] ?? 0, to: extra.currentAccounts[id] ?? 0)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                FinamiLookAccountIcon(account: s.db.accounts.first { $0.id == id }, width: 30)
                Text(s.accountName(id)).font(.subheadline).foregroundStyle(look.ink).frame(maxWidth: .infinity, alignment: .leading).lineLimit(2)
                (Text(hidden ? "••••" : finamiShortMoney(expense)).foregroundColor(look.ink) + Text(hidden || expense <= 0 ? "" : " · \(finamiPercent(expense, of: whole) ?? 0)%").foregroundColor(look.muted))
                    .font(.subheadline).monospacedDigit()
                if let change {
                    Text(change.text).font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(change.more ? look.warning : look.positive).accessibilityLabel(change.spoken)
                }
            }
            if !hidden && charts && expense > 0 { FinamiLookBar(share: finamiShare(expense, of: top), color: look.dayBar, height: 6).padding(.leading, 40) }
        }.frame(minHeight: 44).accessibilityElement(children: .combine).accessibilityIdentifier("qa.report.account.line.\(id)")
    }
    @ViewBuilder private func accounts(_ x: FinamiReportSnapshot, _ extra: FinamiReportInsights) -> some View {
        // With hidden sums the accounts keep their own order, so the order says nothing about them.
        let rows = finamiBreakdown(Array(x.accounts), amount: { $0.value.expense }, name: { $0.key }, masked: masked, fixed: s.db.accounts.map(\.id))
        let whole = finamiSafeSum(rows.spent.map(\.value.expense)) ?? 0, top = rows.spent.first?.value.expense ?? 1
        FinamiLookCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Витрати за рахунками").font(.headline).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button { accountsInfo = true } label: { Image(systemName: "info.circle").foregroundStyle(look.muted).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel("Як рахуються витрати за рахунками")
                }
                if rows.spent.isEmpty && rows.refunded.isEmpty { FinamiLookEmpty(text: "Витрат за рахунками немає.", icon: "creditcard") }
                ForEach(rows.spent, id: \.key) { id, totals in accountLine(id, totals.expense, whole: whole, top: top, extra) }
                if !rows.refunded.isEmpty {
                    Text(Self.refundedNote).font(.footnote).foregroundStyle(look.muted).padding(.top, 4)
                    ForEach(rows.refunded, id: \.key) { id, totals in accountLine(id, totals.expense, whole: whole, top: top, extra) }
                }
            }
        }
        .alert("Витрати за рахунками", isPresented: $accountsInfo) { Button("Зрозуміло", role: .cancel) {} } message: {
            Text("Чисті витрати кожного рахунку: повернення вже відняті. Перекази між рахунками й погашення кредиту витратами не є.")
        }
    }

    // MARK: Body

    var body: some View {
        let x = snapshot()
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                period
                if x.hasValidPeriod {
                    let extra = s.reportInsights(x, account: account, elapsed: elapsed)
                    stepper(x.interval)
                    summary(x)
                    outlook(x)
                    uncounted(x)
                    FinamiPlannedNote(planned: x.planned, masked: masked, color: look.muted)
                    comparison(x, extra)
                    days(x, extra)
                    categories(x)
                    accounts(x, extra)
                    FinamiLookButtons {
                        NavigationLink { FinamiNextInsightsView() } label: { Label("Фінансові підсумки", systemImage: "chart.bar.xaxis") }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.next.insights")
                        NavigationLink { Insights() } label: { Label("Помічник", systemImage: "sparkles") }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.assistant.open")
                    }
                } else {
                    FinamiLookEmpty(text: "Не вдалося визначити період звіту.", icon: "calendar.badge.exclamationmark")
                    Button("Повернутися до поточного періоду") { reset() }.buttonStyle(FinamiLookButtonStyle(role: .main(.blue)))
                }
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .accessibilityIdentifier("qa.reports.overview")
        .finamiUnderClock().toolbar(.hidden, for: .navigationBar)
        .finamiPage().navigationTitle("Звіти")
        .onChange(of: kind) { _ in openGroups = [] }
        .onChange(of: s.focusAccount) { _ in openGroups = [] }
    }
}
