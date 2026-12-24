import SwiftUI

struct Reports: View {
    @EnvironmentObject var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    // C1: the month is shared with Operations and category limits and remembered between launches.
    @AppStorage(FinamiFocusMonth.key) private var focusMonth = ""
    private var date: Date { FinamiFocusMonth.resolve(focusMonth) }
    @State private var settings = false
    @State private var groupedCategories = false
    @State private var explainRates = false
    /// 2026-12-10: the groups opened on a Studio page.
    @State private var openGroups: Set<String> = []
    @State private var comparisonDate: Date?
    @State private var chooseComparison = false
    @State private var accountSettings: FinamiAccountReportSelection?
    private var prefs: AppearancePreferences { s.db.preferences ?? .init() }
    // 2026-12-09 · Reports A: a week and a custom period beside the month and the year. The week and the custom dates
    // live only while the tab is open; the month stays shared with Operations and category limits.
    // 11 (2026-12-09, owner-approved): the chosen week and own period are kept like the month. 0 means «follow today»
    // (the current week; from the start of this month to today); a damaged or reversed value falls back to that.
    @AppStorage("finami.reports.week") private var storedWeek: Double = 0
    @AppStorage("finami.reports.from") private var storedFrom: Double = 0
    @AppStorage("finami.reports.to") private var storedTo: Double = 0
    private static func storedDate(_ value: Double) -> Date? {
        guard value != 0, value.isFinite, abs(value) < 1e10 else { return nil }
        return Date(timeIntervalSinceReferenceDate: value)
    }
    private var weekDate: Date {
        get { Self.storedDate(storedWeek) ?? Date() }
        nonmutating set { storedWeek = Calendar.current.isDate(newValue, equalTo: Date(), toGranularity: .weekOfYear) ? 0 : newValue.timeIntervalSinceReferenceDate }
    }
    private var customRange: (from: Date, to: Date) {
        let today = Date(), start = Calendar.current.dateInterval(of: .month, for: today)?.start ?? today
        let from = Self.storedDate(storedFrom) ?? start, to = Self.storedDate(storedTo) ?? today
        return from <= to ? (from, to) : (start, today)
    }
    private var customFrom: Date {
        get { customRange.from }
        nonmutating set { storedFrom = newValue.timeIntervalSinceReferenceDate; if let to = Self.storedDate(storedTo), to < newValue { storedTo = newValue.timeIntervalSinceReferenceDate } }
    }
    private var customTo: Date {
        get { customRange.to }
        nonmutating set { storedTo = Calendar.current.isDateInToday(newValue) ? 0 : newValue.timeIntervalSinceReferenceDate }
    }
    private var periodKind: FinamiReportPeriodKind { FinamiReportPeriodKind(stored: prefs.reportsPeriod) }
    private var annual: Bool { periodKind == .year }
    private var periodPair: (DateInterval, DateInterval)? {
        FinamiReportSnapshot.periods(periodKind, date: periodKind == .week ? weekDate : date, from: customFrom, to: customTo, calendar: .current)
    }
    /// The step of the bars: a month for a year or a custom period over 62 days, otherwise a day.
    private var barUnit: Calendar.Component {
        if annual { return .month }
        if periodKind == .custom, let pair = periodPair, (Calendar.current.dateComponents([.day], from: pair.0.start, to: pair.0.end).day ?? 0) > 62 { return .month }
        return .day
    }
    private func makeSnapshot() -> FinamiReportSnapshot {
        let account = selectedAccount == "all" ? nil : selectedAccount
        switch periodKind {
        case .month, .year: return s.reportSnapshot(date: date, annual: annual, account: account)
        case .week, .custom:
            guard let pair = periodPair else { return FinamiReportSnapshot(operations: [], date: Date(timeIntervalSinceReferenceDate: .nan), annual: false, account: nil) }
            return s.reportSnapshot(interval: pair.0, previous: pair.1, bucket: barUnit, account: account)
        }
    }
    /// «Грудень 2026 р.», «2026 р.», or «8 груд. – 14 груд. 2026» for a week or a custom period.
    private func intervalTitle(_ interval: DateInterval) -> String {
        switch periodKind {
        case .month, .year: return panelTitle(interval.start)
        case .week, .custom:
            let last = Calendar.current.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
            // check-build132 requires the Ukrainian locale written on each formatting line.
            let first = interval.start.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))
            return first + " – " + last.formatted(.finamiDate.day().month(.abbreviated).year().locale(Locale(identifier: "uk_UA")))
        }
    }
    private func resetPeriod() {
        focusMonth = ""; weekDate = Date()
        storedFrom = 0; storedTo = 0
    }
    // C1: the same account as Home and Operations.
    private var selectedAccount: String { s.focusAccount }
    private var showIncome: Bool { prefs.reportsShowIncome != false }
    private var studio: Bool { FinamiDesign(rawValue: prefs.design ?? "")?.isStudio == true }
    private var reportStyle: String { prefs.designReportStyle("flow") }
    private var chartsAllowed: Bool { !s.privacyPolicy.masksAggregates && prefs.noCharts == false }
    private func binding<T>(_ key: WritableKeyPath<AppearancePreferences, T?>, _ fallback: T) -> Binding<T> {
        Binding(get: { (s.db.preferences ?? .init())[keyPath: key] ?? fallback }, set: { value in s.changeAppearance { p in p[keyPath: key] = value } })
    }
    private func hidden(_ id: String) -> Binding<Bool> {
        Binding(get: { s.privateAmounts || (id != "review" && s.privacyPolicy.masksAggregates) || s.db.preferences?.reportsHiddenSections?.contains(id) == true }, set: { hide in
            guard !s.privateAmounts, id == "review" || !s.privacyPolicy.masksAggregates else { return }
            s.changeAppearance { p in var values = Set(p.reportsHiddenSections ?? []); if hide { values.insert(id) } else { values.remove(id) }; p.reportsHiddenSections = values.sorted() }
        })
    }
    private func panelTitle(_ date: Date) -> String {
        annual ? "\(Calendar.current.component(.year, from: date)) р." : finamiMonthName(date) + " \(Calendar.current.component(.year, from: date)) р."
    }
    private func shift(_ value: Int) {
        let calendar = Calendar.current
        switch periodKind {
        case .month, .year:
            if let next = calendar.date(byAdding: annual ? .year : .month, value: value, to: date) { focusMonth = FinamiFocusMonth.stored(next) }
        case .week:
            if let next = calendar.date(byAdding: .day, value: 7 * value, to: weekDate) { weekDate = next }
        case .custom:
            // The custom period moves by its own length.
            guard let pair = periodPair, let days = calendar.dateComponents([.day], from: pair.0.start, to: pair.0.end).day, days > 0,
                  let from = calendar.date(byAdding: .day, value: days * value, to: pair.0.start),
                  let to = calendar.date(byAdding: .day, value: days * value - 1, to: pair.0.end) else { return }
            customFrom = from; customTo = to
        }
    }
    var body: some View {
        // The new look has its own Reports page with the same stored period and account.
        // Hidden sums become «••••» on it; only the older layout still closes the page (owner, 2026-12-23).
        if FinamiDesign(rawValue: prefs.design ?? "")?.isLook == true { FinamiLookReports() }
        else if s.privateAmounts { FinamiPrivacyNotice() }
        else { classic }
    }
    @ViewBuilder private var classic: some View {
        let snapshot = makeSnapshot()
        ScrollView {
            LazyVStack(alignment: .leading, spacing: (s.db.preferences ?? .init()).finamiInterfaceSpacing) {
                if snapshot.hasValidPeriod {
                    // 2026-12-09: «Огляд фінансів» is now «Звіти», as the tab.
                    // 2026-12-10 (approved mock-up): a Studio page has no title card and its period is a row of capsules.
                    if !studio { FinamiScreenIntro(title: "Звіти", detail: "Обери період і рахунок, щоб зіставити доходи, витрати та категорії.", icon: "chart.bar.xaxis") }
                    if studio { studioControls(snapshot) } else { controls(snapshot) }
                    if prefs.reportsShowOverview != false { overview(snapshot) }
                    // Reports A: the comparison switch follows the summary in the Studio interfaces.
                    if studio { studioComparison(snapshot) }
                    ForEach(prefs.designOrderedReportBlocks, id: \.self) { key in
                        reportBlock(key, snapshot)
                    }
                    if prefs.reportsShowIncomeSources == true && showIncome { incomeSources(snapshot) }
                } else {
                    Text("Не вдалося визначити період звіту.").foregroundStyle(.secondary)
                    Button("Повернутися до поточного періоду") { resetPeriod() }
                }
            }.padding()
        }.background(finamiScreenBackground(s.db.preferences)).finamiPage().navigationTitle("Звіти")
        .toolbar {
            FinamiHideAmountsButton(compact: true)
            Button { settings = true } label: { Image(systemName: "slider.horizontal.3") }.accessibilityLabel("Налаштування звітів")
        }.sheet(isPresented: $settings) { NavigationStack { reportSettings } }
        .sheet(item: $accountSettings) { selection in
            NavigationStack { FinamiAccountReportSettings(account: selection.id) }
        }
    }
    @ViewBuilder private func reportBlock(_ key: String, _ snapshot: FinamiReportSnapshot) -> some View {
        switch key {
        case "flow": flow(snapshot)
        case "comparison": if !studio && prefs.reportsShowComparison != false { comparison(snapshot) }
        // 2026-12-09: «Динаміка місяця / року» was removed at the owner's request. The key stays in the stored order
        // for compatibility and is not shown.
        case "chart": EmptyView()
        case "categories": if prefs.reportsShowCategories != false { categories(snapshot) }
        case "accounts": if prefs.reportsShowAccounts != false { accounts(snapshot) }
        case "months", "review": EmptyView()
        default: EmptyView()
        }
    }
    private func controls(_ x: FinamiReportSnapshot) -> some View {
        VStack(alignment: .leading, spacing: studio ? 5 : 12) {
            Picker("Період", selection: Binding(get: { periodKind.rawValue }, set: { value in s.changeAppearance { $0.reportsPeriod = value } })) {
                Text("Тиждень").tag("week"); Text("Місяць").tag("month"); Text("Рік").tag("year"); Text("Свій").tag("custom")
            }.pickerStyle(.segmented).accessibilityIdentifier("qa.reports.period")
            if periodKind == .custom {
                DatePicker("Від", selection: Binding(get: { customFrom }, set: { customFrom = $0 }), displayedComponents: .date).environment(\.locale, Locale(identifier: "uk_UA"))
                DatePicker("До", selection: Binding(get: { customTo }, set: { customTo = $0 }), in: customFrom..., displayedComponents: .date).environment(\.locale, Locale(identifier: "uk_UA"))
            }
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Попередній період")
                Spacer(minLength: 2); Text(intervalTitle(x.interval)).font(studio ? .headline : .title2.bold()).multilineTextAlignment(.center); Spacer(minLength: 2)
                Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Наступний період")
            }.buttonStyle(.plain)
            if typeSize >= .xxLarge {
                VStack(alignment: .leading, spacing: 6) {
                    accountFilter
                    currentPeriodButton
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { accountFilter; Spacer(minLength: 4); currentPeriodButton.fixedSize(horizontal: true, vertical: false) }
                    VStack(alignment: .leading, spacing: 6) { accountFilter; currentPeriodButton }
                }
            }
            Text("Суми в гривні за курсом, збереженим в операції. Перекази й основна сума кредиту не є доходами чи витратами.").font(.caption).foregroundStyle(.secondary)
        }.padding(studio ? FinamiDesignPolicy.interfaceProfile(prefs.design).panelPadding : 14).modifier(FinamiCardStyle(tint: .teal))
    }
    /// 2026-12-10: account as a capsule menu, the period kind, the month with arrows, «Поточний період» only when another
    /// period is shown, and the note about rates behind «ⓘ».
    private func studioControls(_ x: FinamiReportSnapshot) -> some View {
        let accounts = finamiOrderedAccounts(s.db.accounts)
        let accountTitle = selectedAccount == "all" ? "Усі рахунки · \(accounts.count)" : accounts.first { $0.id == selectedAccount }?.name ?? "Рахунок"
        let current = Calendar.current.dateInterval(of: periodKind == .week ? .weekOfYear : annual ? .year : .month, for: Date())
        let away = periodKind == .custom || current.map { !$0.contains(x.interval.start) } ?? false
        return VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Picker("Рахунок", selection: Binding(get: { selectedAccount }, set: { s.setFocusAccount($0) })) {
                            Text("Усі рахунки").tag("all")
                            ForEach(accounts) { Text($0.name).tag($0.id) }
                        }
                    } label: { reportCapsule(accountTitle + " ⌄", selected: selectedAccount != "all") }.accessibilityIdentifier("qa.reports.account")
                    Menu {
                        Picker("Період", selection: Binding(get: { periodKind.rawValue }, set: { value in s.changeAppearance { $0.reportsPeriod = value } })) {
                            Text("Тиждень").tag("week"); Text("Місяць").tag("month"); Text("Рік").tag("year"); Text("Свій").tag("custom")
                        }
                    } label: { reportCapsule(["week": "Тиждень", "month": "Місяць", "year": "Рік", "custom": "Свій"][periodKind.rawValue] ?? "Місяць", selected: true) }
                        .accessibilityIdentifier("qa.reports.period")
                    if away { Button { resetPeriod() } label: { reportCapsule("Поточний", selected: false) }.buttonStyle(.plain) }
                    Button { explainRates = true } label: { Image(systemName: "info.circle").frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("Як рахуються суми")
                }
            }
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Попередній період")
                Spacer(minLength: 2); Text(intervalTitle(x.interval)).font(.headline).multilineTextAlignment(.center); Spacer(minLength: 2)
                Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Наступний період")
            }.buttonStyle(.plain)
            if periodKind == .custom {
                DatePicker("Від", selection: Binding(get: { customFrom }, set: { customFrom = $0 }), displayedComponents: .date).environment(\.locale, Locale(identifier: "uk_UA"))
                DatePicker("До", selection: Binding(get: { customTo }, set: { customTo = $0 }), in: customFrom..., displayedComponents: .date).environment(\.locale, Locale(identifier: "uk_UA"))
            }
        }.alert("Як рахуються суми", isPresented: $explainRates) { Button("Зрозуміло", role: .cancel) {} } message: {
            Text("Суми в гривні за курсом, збереженим в операції. Перекази й основна сума кредиту не є доходами чи витратами.")
        }
    }
    private func reportCapsule(_ title: String, selected: Bool) -> some View {
        Text(title).font(.subheadline.weight(.medium)).lineLimit(1).padding(.horizontal, 14).frame(minHeight: 36)
            .foregroundStyle(selected ? finamiResolvedAccent(prefs) : Color.primary)
            .background(selected ? finamiResolvedAccent(prefs).opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
            .frame(minHeight: 44).contentShape(Rectangle())
    }
    private var accountFilter: some View {
        Picker("Рахунок", selection: Binding(get: { selectedAccount }, set: { s.setFocusAccount($0) })) {
            Text("Усі рахунки").tag("all")
            ForEach(finamiOrderedAccounts(s.db.accounts)) { Text($0.name).tag($0.id) }
        }.pickerStyle(.menu).frame(minHeight: 44, alignment: .leading)
    }
    private var currentPeriodButton: some View {
        Button("Поточний період") { resetPeriod() }.font(.subheadline.weight(.medium)).frame(minHeight: 44, alignment: .leading)
    }
    // MARK: Overview (approved December 2026): expense and income with change, three figures, spending by day.
    private var reportAccount: String? { selectedAccount == "all" ? nil : selectedAccount }
    /// The report blocks the settings list offers; «chart» (Динаміка) is no longer shown.
    private var shownReportBlocks: [String] { prefs.designOrderedReportBlocks.filter { $0 != "chart" } }
    private var amountsMasked: Bool { s.privateAmounts || s.privacyPolicy.masksAggregates }
    private func insights(_ x: FinamiReportSnapshot) -> FinamiReportInsights {
        s.reportInsights(x, account: reportAccount, elapsed: prefs.reportsCompareElapsed != false)
    }
    private func overview(_ x: FinamiReportSnapshot) -> some View {
        let comparable = s.reportComparison(current: x.interval, previous: x.previousInterval, account: reportAccount, elapsed: prefs.reportsCompareElapsed != false)
        let extra = insights(x)
        return VStack(alignment: .leading, spacing: 10) {
            if studio { summaryCard(x, comparable) }
            else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 10) { overviewCards(x, comparable) }
                    VStack(spacing: 10) { overviewCards(x, comparable) }
                }
            }
            overviewFigures(x, extra)
            FinamiPlannedNote(planned: x.planned, masked: amountsMasked)
            if chartsAllowed && !amountsMasked { if studio { dayStrip(x) } else { spendingBars(x, extra) } }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.reports.overview") // keeps qa.reports.summary inside
    }
    @ViewBuilder private func overviewCards(_ x: FinamiReportSnapshot, _ comparable: (current: FinamiReportTotals, previous: FinamiReportTotals)) -> some View {
        totalCard("Витрати", icon: "arrow.up.right", amount: x.totals.expense, change: finamiChange(current: comparable.current.expense, previous: comparable.previous.expense), riseIsGood: false)
        if showIncome { totalCard("Доходи", icon: "arrow.down.left", amount: x.totals.income, change: finamiChange(current: comparable.current.income, previous: comparable.previous.income), riseIsGood: true) }
    }
    private func percentText(_ change: Double) -> String {
        (change > 0 ? "+" : "") + change.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "uk_UA")))
    }
    /// Reports A: the category ring with «Всього» in the middle, and expense, income and their difference beside it.
    /// The ring shows shares, so it is left out whenever amounts are hidden or charts are off.
    private func summaryCard(_ x: FinamiReportSnapshot, _ comparable: (current: FinamiReportTotals, previous: FinamiReportTotals)) -> some View {
        let ring = chartsAllowed && !amountsMasked && !typeSize.isAccessibilitySize && x.categories.values.contains { $0 > 0 }
        return HStack(alignment: .center, spacing: 12) {
            if ring { FinamiDesignCategoryChart(values: x.categories, style: "Donut", showsLegend: false, compact: true) }
            VStack(alignment: .leading, spacing: 8) {
                summaryLine("Витрати", x.totals.expense, change: finamiChange(current: comparable.current.expense, previous: comparable.previous.expense), riseIsGood: false)
                if showIncome {
                    summaryLine("Доходи", x.totals.income, change: finamiChange(current: comparable.current.income, previous: comparable.previous.income), riseIsGood: true)
                    summaryLine("Різниця", x.totals.net, change: nil, riseIsGood: true, tint: x.totals.net >= 0 ? .green : .orange)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(12).modifier(FinamiCardStyle(tint: .teal)).accessibilityIdentifier("qa.reports.summary")
    }
    private func summaryLine(_ title: String, _ amount: Int64, change: Double?, riseIsGood: Bool, tint: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                // A percentage reveals the size of a hidden total, so it is hidden with it.
                if !amountsMasked, let change {
                    let color: Color = change == 0 ? .secondary : (change > 0) == riseIsGood ? .green : .orange
                    Text(percentText(change)).font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(color)
                        .accessibilityLabel("Зміна до попереднього періоду " + percentText(change))
                }
            }
            Text(amountsMasked ? "••••" : s.visibleMoney(amount)).font(.headline).monospacedDigit().foregroundStyle(amountsMasked ? Color.primary : tint)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
        }.accessibilityElement(children: .combine)
    }
    private func totalCard(_ title: String, icon: String, amount: Int64, change: Double?, riseIsGood: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            Text(amountsMasked ? "••••" : s.visibleMoney(amount)).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
            // A percentage reveals the size of a hidden total, so it is hidden with it.
            if !amountsMasked, let change {
                let tint: Color = change == 0 ? .secondary : (change > 0) == riseIsGood ? .green : .orange
                Text((change > 0 ? "+" : "") + change.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "uk_UA"))))
                    .font(.caption.weight(.semibold)).monospacedDigit()
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .foregroundStyle(tint)
                    .background(tint.opacity(0.14), in: Capsule())
                    .accessibilityLabel("Зміна до попереднього періоду")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .modifier(FinamiCardStyle(tint: riseIsGood ? .green : .orange))
        .accessibilityElement(children: .combine)
    }
    private func overviewFigures(_ x: FinamiReportSnapshot, _ extra: FinamiReportInsights) -> some View {
        let perDay = extra.averagePerDay.map { amountsMasked ? "••••" : s.visibleMoney($0) } ?? "—"
        let net = amountsMasked ? "••••" : s.visibleMoney(x.totals.net)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                figure(annual ? "Середньо на день" : "На день", perDay)
                Divider()
                if showIncome && !studio { figure("Різниця", net, tint: amountsMasked ? .primary : x.totals.net >= 0 ? .green : .orange); Divider() }
                figure("Операцій", String(x.totals.count))
            }
            VStack(alignment: .leading, spacing: 8) {
                figure(annual ? "Середньо на день" : "На день", perDay)
                if showIncome && !studio { figure("Різниця", net, tint: amountsMasked ? .primary : x.totals.net >= 0 ? .green : .orange) }
                figure("Операцій", String(x.totals.count))
            }
        }.padding(10).modifier(FinamiCardStyle(tint: .teal))
    }
    private func figure(_ title: String, _ value: String, tint: Color = .primary) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(tint).lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
    /// One bar per day (per month for a year). Refunds can make a day negative; such a day is drawn empty.
    private func spendingBars(_ x: FinamiReportSnapshot, _ extra: FinamiReportInsights) -> some View {
        let byMonth = barUnit == .month
        let keys = x.chartKeys(barUnit)
        let values = keys.map { max(0, x.periods[$0]?.expense ?? 0) }
        let top = values.max() ?? 0
        let average = byMonth ? nil : extra.averagePerDay
        let peak = zip(keys, values).max { $0.1 < $1.1 }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(byMonth ? "Витрати по місяцях" : "Витрати по днях").font(.subheadline.weight(.semibold))
                Spacer(minLength: 6)
                if let peak, peak.1 > 0 {
                    Text("макс. " + finamiShortMoney(peak.1) + " · " + peak.0.formatted(byMonth ? .finamiDate.month(.abbreviated).locale(Locale(identifier: "uk_UA")) : .finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            GeometryReader { box in
                let gap: CGFloat = values.count > 62 ? 1 : 2
                let width = max(1, (box.size.width - gap * CGFloat(max(0, values.count - 1))) / CGFloat(max(1, values.count)))
                ZStack(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: gap) {
                        ForEach(values.indices, id: \.self) { i in
                            let height = top > 0 && values[i] > 0 ? max(3, box.size.height * CGFloat(Double(values[i]) / Double(top))) : 2
                            RoundedRectangle(cornerRadius: 1.5).fill(values[i] > 0 ? finamiResolvedAccent(prefs) : Color.primary.opacity(0.12)).frame(width: width, height: height)
                        }
                    }
                    if let average, top > 0, average > 0, average <= top {
                        Path { p in let y = box.size.height * (1 - CGFloat(Double(average) / Double(top))); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: box.size.width, y: y)) }
                            .stroke(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
            }.frame(height: 70).accessibilityHidden(true)
            if average != nil { Text("Пунктир — середня витрата на день.").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(12).modifier(FinamiCardStyle(tint: .blue))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(byMonth ? "Витрати по місяцях" : "Витрати по днях")
        .accessibilityValue(peak.map { $0.1 > 0 ? "Найбільше " + s.visibleMoney($0.1) : "Витрат немає" } ?? "Витрат немає")
    }
    /// 2026-12-10 (owner chose «Смужка днів»): one small cell per day (per month for a year), brighter for a larger
    /// expense; the largest is marked. Shown only with amounts and charts visible, as the bars before it.
    private func dayStrip(_ x: FinamiReportSnapshot) -> some View {
        let byMonth = barUnit == .month
        let keys = x.chartKeys(barUnit)
        let values = keys.map { max(0, x.periods[$0]?.expense ?? 0) }
        let top = values.max() ?? 0
        let peakIndex = top > 0 ? values.firstIndex(of: top) : nil
        let accent = finamiResolvedAccent(prefs)
        // A week is one row of seven wide cells instead of seven cells in a row of sixteen.
        let columns = byMonth ? 12 : keys.count <= 7 ? max(1, keys.count) : 16
        let format: Date.FormatStyle = byMonth ? .finamiDate.month(.wide).locale(Locale(identifier: "uk_UA")) : .finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))
        return VStack(alignment: .leading, spacing: 8) {
            Text(byMonth ? "Витрати по місяцях" : "Витрати по днях").font(.subheadline.weight(.semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: columns), spacing: 3) {
                ForEach(values.indices, id: \.self) { i in
                    let share = top > 0 ? Double(values[i]) / Double(top) : 0
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(i == peakIndex ? Color.orange : values[i] > 0 ? accent.opacity(0.22 + 0.78 * share) : Color.primary.opacity(0.08))
                        .frame(height: 14)
                }
            }.accessibilityHidden(true)
            if let peakIndex {
                Text("Найбільше: " + keys[peakIndex].formatted(format) + " · " + s.visibleMoney(top)).font(.caption).foregroundStyle(.secondary)
            } else { Text("Витрат немає").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(12).modifier(FinamiCardStyle(tint: .blue))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(byMonth ? "Витрати по місяцях" : "Витрати по днях")
        .accessibilityValue(peakIndex.map { "Найбільше " + keys[$0].formatted(format) + ", " + s.visibleMoney(top) } ?? "Витрат немає")
    }
    private func incomeSources(_ x: FinamiReportSnapshot) -> some View {
        let rows = insights(x).sortedIncomeSources
        return FinamiReportPanel(title: "Доходи за джерелами", icon: "arrow.down.left.circle", tint: .green, hidden: hidden("incomeSources")) {
            if rows.isEmpty { Text("Немає доходів за період").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(rows.prefix(10), id: \.key) { row in movementLine(row.key, row.value, tint: .green, masked: amountsMasked) }
            if rows.count > 10 { movementLine("Інші джерела", rows.dropFirst(10).reduce(0) { $0 + $1.value }, tint: .green, masked: amountsMasked) }
            Text("Джерело — категорія доходу. Перекази й повернення сюди не входять.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func flow(_ x: FinamiReportSnapshot) -> some View {
        FinamiReportPanel(title: "Доходи та витрати", icon: "wallet.pass.fill", tint: .teal, hidden: hidden("flow"), displayIcon: "arrow.up.arrow.down", displayTint: finamiResolvedAccent(prefs)) {
            if studio && showIncome { studioFlow(x) } else {
            if showIncome && chartsAllowed && prefs.designChart("flow") == "Cash Flow Waterfall" { FinamiDesignWaterfall(totals: x.totals) }
            if showIncome { FinamiMetric(title: "Різниця доходів і витрат", value: s.visibleMoney(x.totals.net), tint: x.totals.net >= 0 ? .green : .orange) }
            if showIncome {
                if studio && !typeSize.isAccessibilitySize {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 8) { metric("Доходи", x.totals.income, .green, "arrow.down.left"); metric("Чисті витрати", x.totals.expense, .orange, "arrow.up.right") }
                        VStack(spacing: 8) { metric("Доходи", x.totals.income, .green, "arrow.down.left"); metric("Чисті витрати", x.totals.expense, .orange, "arrow.up.right") }
                    }
                } else { metric("Доходи", x.totals.income, .green, "arrow.down.left") }
                Text("Різниця = доходи мінус чисті витрати. Це не залишок на рахунках.").font(.caption).foregroundStyle(.secondary)
            }
            if prefs.reportsShowIncoming == false { Button("Показати надходження") { s.changeAppearance { $0.reportsShowIncoming = true } }.font(.caption) }
            if !showIncome { Button("Показати доходи") { s.changeAppearance { $0.reportsShowIncome = true } }.font(.caption) }
            if prefs.reportsShowIncoming != false { metric("Усі надходження", x.totals.incoming, .blue, "arrow.down.circle"); Text("Включно з поповненнями, переказами, поверненнями та кредитними надходженнями. Не є чистим доходом.").font(.caption).foregroundStyle(.secondary) }
            if !studio || !showIncome || typeSize.isAccessibilitySize { metric("Чисті витрати", x.totals.expense, .orange, "arrow.up.right") }
            if x.totals.refunds != 0 { metric("Повернення покупок", x.totals.refunds, .blue, "arrow.uturn.backward") }
            movementLines(x.totals)
            Text("Операцій за період: \(x.totals.count)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    /// 2026-12-10 (approved mock-up): income and expense side by side, one bar of their proportion and the difference.
    /// The bar shows a ratio, so it hides with the amounts.
    @ViewBuilder private func studioFlow(_ x: FinamiReportSnapshot) -> some View {
        let income = max(0, x.totals.income), expense = max(0, x.totals.expense)
        let added = income.addingReportingOverflow(expense)
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) { Text("Доходи").font(.caption).foregroundStyle(.secondary); Text(amountsMasked ? "••••" : "+" + s.visibleMoney(x.totals.income)).font(.headline).monospacedDigit().foregroundStyle(Color.finamiPositive).lineLimit(1).minimumScaleFactor(0.7) }
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) { Text("Витрати").font(.caption).foregroundStyle(.secondary); Text(amountsMasked ? "••••" : "−" + s.visibleMoney(x.totals.expense)).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7) }
                .frame(maxWidth: .infinity, alignment: .leading)
        }.accessibilityElement(children: .combine)
        if !amountsMasked && chartsAllowed && !added.overflow && added.partialValue > 0 {
            GeometryReader { box in
                HStack(spacing: 2) {
                    Rectangle().fill(Color.green).frame(width: max(0, (box.size.width - 2) * CGFloat(Double(income) / Double(added.partialValue))))
                    Rectangle().fill(Color.orange)
                }
            }.frame(height: 8).clipShape(Capsule()).accessibilityHidden(true)
        }
        HStack { Text("Різниця").font(.subheadline).foregroundStyle(.secondary); Spacer(); Text(s.visibleMoney(x.totals.net)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(amountsMasked ? Color.primary : x.totals.net >= 0 ? Color.finamiPositive : Color.finamiWarning) }
        if x.totals.refunds != 0 { HStack { Text("Повернення покупок").font(.subheadline).foregroundStyle(.secondary); Spacer(); Text(s.visibleMoney(x.totals.refunds)).font(.subheadline).monospacedDigit() } }
        if prefs.reportsShowIncoming != false { HStack { Text("Усі надходження").font(.subheadline).foregroundStyle(.secondary); Spacer(); Text(s.visibleMoney(x.totals.incoming)).font(.subheadline).monospacedDigit() } }
        movementLines(x.totals)
    }
    private func metric(_ title: String, _ value: Int64, _ tint: Color, _ icon: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            if !studio && reportStyle != "minimalReports" { FinamiIconTile(icon: icon, tint: tint, side: reportStyle == "bankingPremium" ? 44 : 34) }
            FinamiMetric(title: title, value: s.visibleMoney(value), tint: tint)
        }.padding(studio || reportStyle == "minimalReports" ? 4 : 10).background(tint.opacity(reportStyle == "bankingPremium" ? 0.13 : reportStyle == "minimalReports" ? 0 : 0.07), in: RoundedRectangle(cornerRadius: 14))
    }
    /// Another month or year can be chosen for the comparison; a week and a custom period compare with the one just before.
    private var calendarPeriod: Bool { periodKind == .month || periodKind == .year }
    private func comparisonInterval(_ x: FinamiReportSnapshot) -> DateInterval {
        guard calendarPeriod else { return x.previousInterval }
        return comparisonDate.flatMap { Calendar.current.dateInterval(of: annual ? .year : .month, for: $0) } ?? x.previousInterval
    }
    private func comparisonPicker(_ chosenInterval: DateInterval) -> some View {
        NavigationStack {
            FinamiForm {
                DatePicker("Дата у періоді", selection: Binding(get: { comparisonDate ?? chosenInterval.start }, set: { comparisonDate = $0 }), displayedComponents: .date).datePickerStyle(.graphical).environment(\.locale, Locale(identifier: "uk_UA"))
                Text(annual ? "Буде порівняно весь обраний рік." : "Буде порівняно обраний календарний місяць.").font(.caption).foregroundStyle(.secondary)
                Button("Готово") { chooseComparison = false }
            }.finamiPage().navigationTitle("Період порівняння")
        }
    }
    /// Reports A: one switch «Порівняти з …» and the changes in one line each, hidden with the amounts.
    private func studioComparison(_ x: FinamiReportSnapshot) -> some View {
        let chosen = comparisonInterval(x)
        let on = prefs.reportsShowComparison != false
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: binding(\.reportsShowComparison, true)) {
                Text("Порівняти з: " + intervalTitle(chosen)).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }.frame(minHeight: 44).accessibilityIdentifier("qa.reports.compare")
            if on {
                let comparable = s.reportComparison(current: x.interval, previous: chosen, account: reportAccount, elapsed: prefs.reportsCompareElapsed != false)
                compareRow("Витрати", comparable.current.expense, comparable.previous.expense, riseIsGood: false)
                if showIncome {
                    compareRow("Доходи", comparable.current.income, comparable.previous.income, riseIsGood: true)
                    compareRow("Різниця", comparable.current.net, comparable.previous.net, riseIsGood: true)
                }
                Picker("Порівнювати", selection: binding(\.reportsCompareElapsed, true)) { Text("Однакові дні").tag(true); Text("Цілі періоди").tag(false) }.pickerStyle(.segmented)
                if calendarPeriod {
                    HStack {
                        Button { chooseComparison = true } label: { Label("Інший період", systemImage: "calendar") }.frame(minHeight: 44)
                        Spacer()
                        if comparisonDate != nil { Button("Попередній") { comparisonDate = nil }.font(.caption).frame(minHeight: 44) }
                    }.font(.subheadline)
                }
            }
        }.padding(12).modifier(FinamiCardStyle(tint: .indigo))
            .sheet(isPresented: $chooseComparison) { comparisonPicker(chosen) }
    }
    private func compareRow(_ title: String, _ current: Int64, _ previous: Int64, riseIsGood: Bool) -> some View {
        let (difference, overflow) = current.subtractingReportingOverflow(previous)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 6)
            if amountsMasked { Text("••••").font(.subheadline.weight(.semibold)) }
            else if overflow { Text("—").font(.subheadline.weight(.semibold)) }
            else {
                let color: Color = difference == 0 ? .secondary : (difference > 0) == riseIsGood ? .green : .orange
                let percent = previous > 0 ? finamiChange(current: current, previous: previous).map { percentText($0) + " · " } ?? "" : ""
                Text(percent + (difference > 0 ? "+" : "") + s.visibleMoney(difference)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(color)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
            }
        }.frame(minHeight: 28).accessibilityElement(children: .combine)
    }
    private func comparison(_ x: FinamiReportSnapshot) -> some View {
        let elapsed = prefs.reportsCompareElapsed != false
        let chosenInterval = comparisonInterval(x)
        let comparable = s.reportComparison(current: x.interval, previous: chosenInterval, account: selectedAccount == "all" ? nil : selectedAccount, elapsed: elapsed)
        return FinamiReportPanel(title: "Порівняння періодів", icon: "arrow.left.arrow.right", tint: .indigo, hidden: hidden("comparison")) {
            Picker("Порівнювати", selection: binding(\.reportsCompareElapsed, true)) { Text("Однакові дні").tag(true); Text("Цілі періоди").tag(false) }.pickerStyle(.segmented)
            HStack {
                if calendarPeriod { Button { chooseComparison = true } label: { Label(intervalTitle(chosenInterval), systemImage: "calendar") }.frame(minHeight: 44) }
                else { Label(intervalTitle(chosenInterval), systemImage: "calendar").frame(minHeight: 44) }
                Spacer()
                if calendarPeriod { Button("Попередній") { comparisonDate = nil }.font(.caption).frame(minHeight: 44) }
            }
            Text("Поточний: " + intervalTitle(x.interval)).font(.caption).foregroundStyle(.secondary)
            comparisonLine("Витрати", current: comparable.current.expense, previous: comparable.previous.expense)
            if showIncome { comparisonLine("Доходи", current: comparable.current.income, previous: comparable.previous.income); comparisonLine("Різниця доходів і витрат", current: comparable.current.net, previous: comparable.previous.net) }
            if prefs.reportsShowIncoming != false { comparisonLine("Усі надходження", current: comparable.current.incoming, previous: comparable.previous.incoming) }
            Text(elapsed ? "Для незавершеного періоду зіставляється однакова кількість календарних днів (не довше обраного періоду)." : "Порівнюються цілі календарні періоди.").font(.caption).foregroundStyle(.secondary)
        }.sheet(isPresented: $chooseComparison) { comparisonPicker(chosenInterval) }
    }
    private func comparisonLine(_ title: String, current: Int64, previous: Int64) -> some View {
        let difference = current - previous
        return VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(s.visibleMoney(current)).font(.title3.bold()).monospacedDigit()
            Text("Було: " + s.visibleMoney(previous)).font(.caption).foregroundStyle(.secondary)
            Text("Зміна: " + (difference > 0 ? "+" : "") + s.visibleMoney(difference)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            if previous > 0 && current >= 0 {
                let percent = Double(difference) / Double(previous)
                Text(percent.formatted(.percent.precision(.fractionLength(1))) + " відносно попереднього періоду").font(.caption).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(11).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }
    private func categories(_ x: FinamiReportSnapshot) -> some View {
        FinamiReportPanel(title: "Категорії витрат", icon: "tag.fill", tint: .orange, hidden: hidden("categories"), displayIcon: "chart.pie.fill", displayTint: finamiResolvedAccent(prefs)) {
            Picker("Рівень категорій", selection: $groupedCategories) {
                Text("Категорії").tag(false)
                Text("Групи").tag(true)
            }.pickerStyle(.segmented).accessibilityIdentifier("qa.reports.category.level")
            if groupedCategories { if studio { studioGroups(x) } else { groupCategories(x) } }
            else { leafCategories(x) }
        }
    }
    @ViewBuilder private func groupCategories(_ x: FinamiReportSnapshot) -> some View {
        if let groups = FinamiCategoryHierarchy.reportGroups(x.categories, parents: s.db.categoryParents ?? [:]) {
            if groups.isEmpty { Text("Немає витрат за період").foregroundStyle(.secondary) }
            ForEach(groups, id: \.name) { group in
                DisclosureGroup {
                    ForEach(group.categories, id: \.self) { name in
                        categoryLink(name, amount: x.categories[name] ?? 0, snapshot: x)
                    }
                } label: {
                    reportRow(group.name, amount: group.amount, icon: "folder", tint: .orange)
                }
            }
            if !studio { Text("Групи об’єднують наявні категорії. Повернення враховано; бюджети підкатегорій не змінюються.").font(.caption).foregroundStyle(.secondary) }
        } else { Text("Не вдалося безпечно підсумувати групи. Переглянь окремі категорії.").foregroundStyle(.secondary) }
    }
    @ViewBuilder private func leafCategories(_ x: FinamiReportSnapshot) -> some View {
            let rows = x.sortedCategories
            let limit = max(1, min(prefs.reportsCategoryLimit ?? 10, 100))
            if rows.isEmpty { Text("Немає витрат за період").font(.subheadline).foregroundStyle(.secondary) }
            // Reports A: the Studio interfaces show the ring in the summary and each category as a bar.
            if !studio && chartsAllowed && prefs.designChart("categories") != "None" { FinamiDesignCategoryChart(values: x.categories, style: prefs.designChart("categories"), showsLegend: false) }
            if !studio, prefs.designReportStyle("categories") == "financePro", chartsAllowed, prefs.designChart("categories") == "None" { FinamiDesignCategoryChart(values: x.categories, style: "Donut", showsLegend: false) }
            if prefs.designReportStyle("categories") == "smartInsights", chartsAllowed, let first = rows.first, first.value > 0 { Text("Найбільша категорія: " + first.key).font(.subheadline.weight(.medium)).foregroundStyle(.secondary) }
            if prefs.designReportStyle("categories") == "analyticsBento" {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))]) {
                    ForEach(Array(rows.prefix(limit).enumerated()), id: \.element.key) { _, row in
                        categoryLink(row.key, amount: row.value, snapshot: x).padding(8).background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            } else {
                ForEach(Array(rows.prefix(limit).enumerated()), id: \.element.key) { _, row in
                    categoryLink(row.key, amount: row.value, snapshot: x)
                }
            }
            if rows.count > limit { reportRow("Інші категорії", amount: rows.dropFirst(limit).reduce(0) { $0 + $1.value }, icon: "ellipsis", tint: .secondary) }
            // 2026-12-10 (owner): no note under the list on a Studio page.
            if !studio { Text("Повернення зменшують витрати відповідної категорії. Стрілка — зміна до попереднього періоду за ті самі дні.").font(.caption).foregroundStyle(.secondary) }
    }
    /// 2026-12-10 (approved mock-up): groups look like categories — colour, the first category's emoji, share, bar and amount
    /// in the text colour. A group of one category is an ordinary row. Shares and bars hide with the amounts.
    @ViewBuilder private func studioGroups(_ x: FinamiReportSnapshot) -> some View {
        if let groups = FinamiCategoryHierarchy.reportGroups(x.categories, parents: s.db.categoryParents ?? [:]) {
            let whole = groups.reduce(Int64(0)) { $0 &+ max(0, $1.amount) }
            let top = max(Int64(1), groups.map(\.amount).max() ?? 1)
            if groups.isEmpty { Text("Немає витрат за період").foregroundStyle(.secondary) }
            ForEach(Array(groups.enumerated()), id: \.element.name) { index, group in
                if group.categories.count == 1, let only = group.categories.first {
                    categoryLink(only, amount: x.categories[only] ?? group.amount, snapshot: x)
                } else {
                    let color = FinamiDesignCategoryChart.categoryColor(at: index)
                    let open = openGroups.contains(group.name)
                    VStack(alignment: .leading, spacing: 5) {
                        Button {
                            if open { openGroups.remove(group.name) } else { openGroups.insert(group.name) }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 9) {
                                Circle().fill(color).frame(width: 10, height: 10).accessibilityHidden(true)
                                Text((group.categories.first.flatMap(finamiLeadingEmoji).map { $0 + " " } ?? "") + group.name).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                                if !amountsMasked && whole > 0 && group.amount > 0 {
                                    Text((Double(group.amount) / Double(whole)).formatted(.percent.precision(.fractionLength(0)).locale(Locale(identifier: "uk_UA")))).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Text(s.visibleMoney(group.amount)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.primary).fixedSize(horizontal: true, vertical: false)
                                Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHint(open ? "Згорнути групу" : "Показати категорії групи")
                        if !amountsMasked && chartsAllowed && group.amount > 0 {
                            ProgressView(value: min(1, Double(group.amount) / Double(top))).tint(color).accessibilityHidden(true)
                        }
                        if open {
                            ForEach(group.categories, id: \.self) { name in
                                categoryLink(name, amount: x.categories[name] ?? 0, snapshot: x).padding(.leading, 18)
                            }
                        }
                    }
                }
            }
        } else { Text("Не вдалося безпечно підсумувати групи. Переглянь окремі категорії.").foregroundStyle(.secondary) }
    }
    private func categoryLink(_ category: String, amount: Int64, snapshot: FinamiReportSnapshot) -> some View {
        NavigationLink {
            FinamiReportCategoryOperations(category: category, interval: snapshot.interval, account: selectedAccount == "all" ? nil : selectedAccount)
        } label: {
            let chartStyle = prefs.designChart("categories")
            let sorted = snapshot.sortedCategories
            let chartVisible = !groupedCategories && chartsAllowed && (studio || chartStyle != "None" || prefs.designReportStyle("categories") == "financePro")
            let index = sorted.firstIndex(where: { $0.key == category })
            let tint = chartVisible ? index.map { FinamiDesignCategoryChart.categoryColor(at: $0) } ?? .orange : .orange
            // Reports A: a bar of the largest category's length and the share of all expenses; both reveal sizes, so they hide with amounts.
            let top = sorted.first?.value ?? 0
            let whole = sorted.reduce(Int64(0)) { $0 + max(0, $1.value) }
            let bar = studio && !groupedCategories && !amountsMasked && top > 0 && amount > 0
            VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Circle().fill(tint).frame(width: 10, height: 10).accessibilityHidden(true)
                Text(category).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if bar && whole > 0 {
                    Text((Double(amount) / Double(whole)).formatted(.percent.precision(.fractionLength(0)).locale(Locale(identifier: "uk_UA"))))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(s.visibleMoney(amount)).font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize(horizontal: true, vertical: false)
                // Change against the previous period, hidden with the amounts.
                if !amountsMasked, let change = insights(snapshot).change(category, current: amount), change.isFinite, abs(change) >= 0.005 {
                    Text((change > 0 ? "↑" : "↓") + abs(change).formatted(.percent.precision(.fractionLength(0)).locale(Locale(identifier: "uk_UA"))))
                        .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(change > 0 ? Color.finamiWarning : Color.finamiPositive)
                        .fixedSize().accessibilityLabel(change > 0 ? "Більше, ніж минулого періоду" : "Менше, ніж минулого періоду")
                }
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
            }
            if bar { ProgressView(value: min(1, Double(amount) / Double(top))).tint(tint).accessibilityHidden(true) }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func movementLine(_ title: String, _ amount: Int64, tint: Color = .secondary, masked: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(masked ? "••••" : s.visibleMoney(amount)).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(tint)
        }
    }
    @ViewBuilder private func movementLines(_ t: FinamiReportTotals, masked: Bool = false) -> some View {
        if t.transfersIn != 0 { movementLine("Вхідні перекази / поповнення", t.transfersIn, tint: .blue, masked: masked) }
        if t.transfersOut != 0 { movementLine("Вихідні перекази / зняття", t.transfersOut, masked: masked) }
        if t.creditDraw != 0 { movementLine("Отримано кредиту", t.creditDraw, masked: masked) }
        if t.creditTopUp != 0 { movementLine("Поповнення кредитки", t.creditTopUp, masked: masked) }
        if t.creditRepayment != 0 { movementLine("Погашення кредиту", t.creditRepayment, masked: masked) }
        if t.neutralReceipts != 0 { movementLine("Зарахування поза доходами", t.neutralReceipts, tint: .blue, masked: masked) }
        if t.unclassifiedIn != 0 { movementLine("Неуточнені надходження", t.unclassifiedIn, tint: .orange, masked: masked) }
        if t.unclassifiedOut != 0 { movementLine("Неуточнені списання", t.unclassifiedOut, tint: .orange, masked: masked) }
    }
    private func accounts(_ x: FinamiReportSnapshot) -> some View {
        let ids = x.accounts.keys.sorted { a,b in
            let l = x.accounts[a]?.expense ?? 0, r = x.accounts[b]?.expense ?? 0; return l == r ? a < b : l > r
        }
        return FinamiReportPanel(title: "За рахунками", icon: "creditcard.fill", tint: .blue, hidden: hidden("accounts")) {
            if ids.isEmpty { Text("Немає руху коштів за рахунками").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(ids, id: \.self) { id in
                if let t = x.accounts[id] {
                    if studio {
                        // Reports A: one line per account with its net expense; the chosen figures open under it.
                        DisclosureGroup {
                            accountDetail(id, t, x, showName: false)
                        } label: {
                            HStack(spacing: 8) {
                                Text(s.accountName(id)).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 6)
                                Text(s.accountMasked(id) || amountsMasked ? "••••" : s.visibleMoney(t.expense)).font(.subheadline.weight(.semibold)).monospacedDigit()
                            }.frame(minHeight: 44).accessibilityElement(children: .combine).accessibilityHint("Витрати за період. Розгорнути показники")
                        }.accessibilityIdentifier("qa.report.account.line.\(id)")
                    } else { accountDetail(id, t, x, showName: true) }
                }
            }
            Text("Повернення вже відняті від чистих витрат. Перекази, кредити й неуточнені рухи показано окремо; вони не є доходом.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func accountDetail(_ id: String, _ t: FinamiReportTotals, _ x: FinamiReportSnapshot, showName: Bool) -> some View {
                    let masked = s.accountMasked(id)
                    let fields = FinamiAccountReportField.selected(account: id, preferences: prefs.reportsAccountFields)
                        .filter { $0.isVisible(in: t, showIncome: showIncome) }
                    return VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 8) {
                            if showName { Label(s.accountName(id), systemImage: "wallet.pass").font(.headline) }
                            else { Text("Показники").font(.caption).foregroundStyle(.secondary) }
                            Spacer(minLength: 4)
                            Button { accountSettings = FinamiAccountReportSelection(id: id) } label: {
                                Image(systemName: "slider.horizontal.3").foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityLabel("Показники звіту: \(s.accountName(id))")
                                .accessibilityIdentifier("qa.report.account.settings.\(id)")
                        }
                        if fields.isEmpty {
                            Text("Немає вибраних показників з даними").font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(fields) { field in
                            if field == .review {
                                NavigationLink {
                                    FinamiReportReviewList(ids: x.reviewIDs, account: id, maskAmounts: masked)
                                } label: {
                                    Label("Уточнити операції (\(t.review))", systemImage: "checklist").font(.subheadline.weight(.medium)).frame(minHeight: 44)
                                }.accessibilityIdentifier("qa.report.account.row.\(id).review")
                            } else if let amount = field.amount(t) {
                                movementLine(field.title, amount, tint: accountFieldTint(field, amount: amount), masked: masked)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityIdentifier("qa.report.account.row.\(id).\(field.rawValue)")
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
    }
    private func accountFieldTint(_ field: FinamiAccountReportField, amount: Int64) -> Color {
        switch field {
        case .income: return .green
        case .expense, .unclassifiedIn, .unclassifiedOut: return .orange
        case .refunds, .transfersIn: return .blue
        case .net: return amount >= 0 ? .green : .orange
        default: return .secondary
        }
    }
    private func timeline(_ x: FinamiReportSnapshot) -> some View {
        FinamiReportPanel(title: barUnit == .month ? "За місяцями" : "За днями", icon: "calendar", tint: .purple, hidden: hidden("months")) {
            if x.periods.isEmpty { Text("Немає записів за період").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(x.periods.keys.sorted(by: >), id: \.self) { day in
                if let t = x.periods[day] {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(barUnit == .month ? day.formatted(.finamiDate.month(.wide).locale(Locale(identifier: "uk_UA"))).capitalized : day.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA")))).font(.subheadline.weight(.semibold))
                        Text("Чисті витрати: " + s.visibleMoney(t.expense)).font(.subheadline)
                        if showIncome { Text("Доходи: " + s.visibleMoney(t.income)).font(.subheadline).foregroundStyle(Color.finamiPositive) }
                        movementLines(t)
                        if showIncome { movementLine("Різниця доходів і витрат", t.net, tint: t.net >= 0 ? .green : .orange) }
                        Text("\(t.count) операцій").font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
    private func review(_ x: FinamiReportSnapshot) -> some View {
        FinamiReportPanel(title: "Якість обліку", icon: "checkmark.shield", tint: .teal, hidden: hidden("review")) {
            Text(x.totals.review == 0 ? "Немає операцій, що потребують уточнення" : "Потребують уточнення: \(x.totals.review)").font(.subheadline)
            if x.totals.review > 0 {
                NavigationLink { FinamiReportReviewList(ids: x.reviewIDs, account: nil, maskAmounts: false) } label: {
                    Label("Переглянути та уточнити", systemImage: "checklist").frame(minHeight: 44)
                }
            }
            Text("Неуточнені рухи не враховуються в доходах і витратах, крім підтверджених окремих комісій.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func reportRow(_ title: String, amount: Int64, icon: String, tint: Color) -> some View {
        HStack(alignment: .center, spacing: 10) {
            FinamiIconTile(icon: icon, tint: tint, side: 36)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true); Text(s.visibleMoney(amount)).font(.headline).monospacedDigit().fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 4)
    }
    private var reportSettings: some View {
        FinamiForm {
            Section("Дизайн блоків") {
                FinamiComponentStylePicker(component: "reports", title: "Загальний стиль")
                ForEach(shownReportBlocks, id: \.self) { key in
                    VStack(alignment: .leading) {
                        Text(FinamiDesignPolicy.reportBlockTitle(key)).font(.headline)
                        Picker("Стиль", selection: Binding(get: { prefs.designReportBlockStyles?[key] ?? "" }, set: { v in s.changeAppearance { $0.setDesignReportStyle(v.isEmpty ? nil : v, block: key) } })) {
                            Text("Загальний").tag("")
                            ForEach(FinamiDesignPolicy.componentOptions["reports"] ?? [], id: \.self) { Text(FinamiDesignPolicy.styleTitle($0)).tag($0) }
                        }
                        Picker("Розмір", selection: Binding(get: { prefs.designSize(for: "report." + key) }, set: { v in s.changeAppearance { $0.setDesignSize(v, for: "report." + key) } })) { ForEach(FinamiDesignPolicy.componentSizes,id: \.self) { Text($0).tag($0) } }.pickerStyle(.segmented)
                    }
                }.onMove { from,to in var order = shownReportBlocks; order.move(fromOffsets: from,toOffset:to); s.changeAppearance { $0.designReportOrder = order + ["chart"] } }
                EditButton()
            }
            Section("Показники") {
                Toggle("Огляд: картки, показники, витрати по днях", isOn: binding(\.reportsShowOverview, true))
                Toggle("Доходи та різниця", isOn: binding(\.reportsShowIncome, true))
                Toggle("Доходи за джерелами", isOn: binding(\.reportsShowIncomeSources, false))
                Toggle("Усі надходження", isOn: binding(\.reportsShowIncoming, true))
                Toggle("Порівняння періодів", isOn: binding(\.reportsShowComparison, true))
                Toggle("Категорії витрат", isOn: binding(\.reportsShowCategories, true))
                Toggle("За рахунками", isOn: binding(\.reportsShowAccounts, true))
            }
            Section("Категорії") { Picker("Показати", selection: binding(\.reportsCategoryLimit, 10)) { Text("Топ 5").tag(5); Text("Топ 10").tag(10); Text("Топ 20").tag(20); Text("До 100").tag(100) } }
            Section("Приватність") {
                Toggle("Приховати всі суми", isOn: binding(\.hideAmounts, false))
                Button("Скинути приховування окремих блоків") { s.changeAppearance { p in p.reportsHiddenSections = [] } }
            }
        }.finamiPage().navigationTitle("Налаштування звітів").toolbar { Button("Готово") { settings = false } }
    }
}

private struct FinamiAccountReportSelection: Identifiable { let id: String }

private struct FinamiAccountReportSettings: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let account: String
    @State private var saveFailed = false
    private var chosen: [FinamiAccountReportField] {
        FinamiAccountReportField.selected(account: account, preferences: s.db.preferences?.reportsAccountFields)
    }
    private func save(_ fields: [FinamiAccountReportField]) {
        saveFailed = !s.changeAppearance { p in p.reportsAccountFields = FinamiAccountReportField.updating(p.reportsAccountFields, account: account, fields: fields) }
    }
    private func toggle(_ field: FinamiAccountReportField) {
        var values = chosen
        if values.contains(field) { values.removeAll { $0 == field } }
        else { values.append(field) }
        save(values)
    }
    var body: some View {
        FinamiForm {
            Section {
                Button("Компактний: витрати й доходи") { save(FinamiAccountReportField.compact) }
                    .accessibilityIdentifier("qa.report.fields.compact")
                Button("Показати всі показники") { save(FinamiAccountReportField.allCases) }
                    .accessibilityIdentifier("qa.report.fields.all")
            } header: { Text("Швидке налаштування") }
            Section {
                ForEach(FinamiAccountReportField.allCases) { field in
                    let enabled = chosen.contains(field)
                    Button { toggle(field) } label: {
                        HStack {
                            Text(field.title).foregroundStyle(Color.primary)
                            Spacer(minLength: 8)
                            Image(systemName: enabled ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(enabled ? Color.accentColor : Color.secondary)
                                .font(.title3)
                                .accessibilityHidden(true)
                        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(field.title)
                        .accessibilityValue(enabled ? "Увімкнено" : "Вимкнено")
                        .accessibilityIdentifier("qa.report.fields.toggle.\(field.rawValue)")
                }
                if saveFailed { Text("Не вдалося зберегти зміни. Попередній вибір залишено.").foregroundStyle(Color.finamiWarning) }
            } header: { Text("Показувати в картці") } footer: {
                Text("Зміни діють лише для цього рахунку й зберігаються автоматично. Нульові додаткові рухи не відображаються. Глобальне приховування доходів має пріоритет. Підсумки, баланс та операції не змінюються.")
            }
        }
        .finamiPage().navigationTitle(s.accountName(account))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
    }
}

// Live list of the selected report's unresolved entries, without changing balances.
struct FinamiReportReviewList: View {
    @EnvironmentObject private var s: Store
    let ids: [String]
    let account: String?
    let maskAmounts: Bool
    var includeInbox = false
    var inboxOnly = false
    /// Without the saved operations, which have their own rows in «Черга справ».
    var eventsOnly = false
    /// The chosen records include captured purchases that only lack a category.
    var uncategorized = false
    private enum ReviewSheet: Identifiable {
        case operation(Operation), incoming(CapturedPayment)
        var id: String {
            switch self {
            case .operation(let value): return "operation-" + value.id
            case .incoming(let value): return "incoming-" + value.id
            }
        }
    }
    @State private var reviewSheet: ReviewSheet?
    @State private var states: [String: FinamiCaptureState] = [:]
    @Environment(\.dynamicTypeSize) private var typeSize
    private enum InboxFilter: String, CaseIterable {
        case all = "Усі", wallet = "Apple Pay", bank = "Банківські повідомлення"
        case duplicate = "Можливі дублікати", missing = "Без суми", account = "Уточнити рахунок"
        case saved = "Уточнити збережені"
    }
    @State private var scope = InboxFilter.all
    @State private var queueAnswer = ""
    @State private var confirmingAll = false
    @Environment(\.finamiLook) private var look
    // 2026-12-23 (owner, idea 3, variant 3б): in the new look a tick confirms one event and the button under the list all of them.
    private var newLook: Bool { FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.isLook == true }
    private func suggestion(_ e: CapturedPayment) -> FinamiCaptureState.Ready? {
        guard let ready = states[e.id]?.ready, states[e.id]?.duplicate != true, !inboxMasked(ready.event) else { return nil }
        return ready
    }
    private func confirmAll(_ shown: [FinamiCaptureState.Ready]) {
        guard !confirmingAll else { return }
        confirmingAll = true; queueAnswer = ""
        s.confirmSuggestions(shown) { saved in
            confirmingAll = false; refreshStates()
            if saved < shown.count { queueAnswer = "Підтверджено \(saved) з \(shown.count). Решту перевір окремо." }
        }
    }
    // ВО1: several rows are chosen and answered together.
    @State private var choosing = false
    @State private var chosen: Set<String> = []
    @State private var checked = Date()
    private var showsEvents: Bool { showsInbox && scope != .saved }
    private var showsSaved: Bool { !eventsOnly && (scope == .all || scope == .saved) }
    private var chosenEvents: [CapturedPayment] { showsEvents ? filteredEvents.filter { chosen.contains($0.id) } : [] }
    private var chosenSaved: [Operation] { showsSaved ? entries.filter { chosen.contains($0.id) } : [] }
    private var shownIDs: Set<String> { Set((showsEvents ? filteredEvents.map(\.id) : []) + (showsSaved ? entries.map(\.id) : [])) }
    private func stopChoosing() { choosing = false; chosen = [] }
    private func reread() async {
        await s.refreshCapturesInBackground(force: true)
        refreshStates(); checked = Date(); queueAnswer = s.queueAnswer()
    }
    @ViewBuilder private var choiceBar: some View {
        if choosing {
            FinamiInboxChoiceBar(events: chosenEvents, saved: chosenSaved) { text in stopChoosing(); queueAnswer = text; refreshStates() }
        }
    }
    @ToolbarContentBuilder private var choiceButtons: some ToolbarContent {
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            if newLook {
                if choosing { Button(chosen == shownIDs ? "Зняти" : "Усі") { chosen = chosen == shownIDs ? [] : shownIDs }.accessibilityIdentifier("qa.inbox.choose.all") }
                if choosing || !shownIDs.isEmpty {
                    Button(choosing ? "Готово" : "Вибрати") { if choosing { stopChoosing() } else { queueAnswer = ""; choosing = true } }.accessibilityIdentifier("qa.inbox.choose")
                }
            }
        }
    }
    /// The queue is read again by itself while the app is open; the button does it at once.
    private var refreshRow: some View {
        HStack(spacing: 8) {
            Text("Оновлюється саме · перевірено о " + checked.formatted(.finamiDate.hour().minute().locale(Locale(identifier: "uk_UA")))).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button { Task { await reread() } } label: { FinamiLookRound(symbol: "arrow.clockwise", side: 34, mark: .blue).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(.borderless).disabled(s.captureRefreshInProgress).accessibilityLabel("Перечитати вхідні операції").accessibilityIdentifier("qa.inbox.retry")
        }
    }
    @ViewBuilder private var confirmBar: some View {
        let shown = newLook && !choosing && showsInbox && scope != .saved ? filteredEvents.compactMap(suggestion) : []
        if !shown.isEmpty {
            Button(confirmingAll ? "Підтверджую…" : "Підтвердити \(shown.count)") { confirmAll(shown) }
                .buttonStyle(FinamiLookButtonStyle(role: .main(.green))).disabled(confirmingAll || !s.captureAnswering.isEmpty)
                .padding(10).background(look.sheet, in: RoundedRectangle(cornerRadius: look.corner, style: .continuous))
                .padding(.horizontal, 12).padding(.vertical, 6).accessibilityIdentifier("qa.inbox.confirm.all")
        }
    }
    /// The event with its suggestion and a tick. An event without a tick still needs a choice.
    private func tickRow(_ e: CapturedPayment, _ ready: FinamiCaptureState.Ready) -> some View {
        HStack(spacing: 8) {
            Button { reviewSheet = .incoming(e) } label: {
                HStack(spacing: 12) {
                    FinamiIconTile(icon: e.source == "Apple Pay" ? "wallet.pass.fill" : "message.fill", tint: .orange, side: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.merchant.isEmpty ? (e.source == "Bank message" ? "Повідомлення банку" : e.source) : e.merchant).font(.subheadline.weight(.semibold))
                        Text(ready.operation.category + " · " + s.accountName(ready.operation.account)).font(.caption).foregroundStyle(.secondary)
                        Text(e.date.formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(.secondary)
                    }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Text(inboxAmount(ready.event)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("qa.inbox.event." + e.id)
            Button { if !s.confirmSuggestion(ready, completion: { saved in if !saved { refreshStates() } }) { refreshStates() } } label: {
                FinamiLookRound(symbol: "checkmark", side: 34, mark: .green).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.borderless).disabled(confirmingAll || s.captureAnswering.contains(e.id))
                .accessibilityLabel("Підтвердити: " + ready.operation.category).accessibilityIdentifier("qa.inbox.confirm." + e.id)
        }
    }
    private var filteredEvents: [CapturedPayment] {
        finamiInboxNewestFirst(s.capturePending.filter { event in
            switch scope {
            case .all: return true
            case .wallet: return event.source == "Apple Pay"
            case .bank: return event.source == "Bank message"
            case .duplicate: return states[event.id]?.duplicate == true
            case .missing: return event.amountMissing == true
            case .account: return event.account.isEmpty || event.ambiguousCard == true
            case .saved: return false
            }
        })
    }
    private var showsInbox: Bool { includeInbox || inboxOnly }
    private func refreshStates() { if showsInbox { states = s.captureStates() } }
    private func inboxMasked(_ e: CapturedPayment) -> Bool {
        maskAmounts || e.account.isEmpty || s.accountMasked(e.account)
    }
    private func inboxAmount(_ e: CapturedPayment) -> String {
        if e.amountMissing == true { return "—" }
        if inboxMasked(e) { return "••••" }
        return (e.directionUnknown == true ? "" : e.incoming ? "+" : "−") + s.visibleMoney(e.minor, e.currency)
    }
    // Inbox and saved operations that still need an answer form one list, as the counter on the home screen promises.
    private var entries: [Operation] {
        finamiReviewEntries(s.db.operations, ids: Set(ids), inbox: showsInbox, uncategorized: uncategorized, account: account)
    }
    private func reason(_ o: Operation) -> String {
        if o.kind.needsReview { return "Вибери тип операції" }
        if o.kind == .receipt && o.requiresReview { return o.category == "Без категорії" ? "Вибери категорію зарахування" : "Вибери, чи це дохід" }
        return "Вибери категорію"
    }
    private func reasonLabel(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle").font(.caption.weight(.medium)).foregroundStyle(Color.finamiWarning)
    }
    private func inboxRow(_ e: CapturedPayment) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            FinamiIconTile(icon: e.source == "Apple Pay" ? "wallet.pass.fill" : "message.fill", tint: .orange, side: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(e.merchant.isEmpty ? (e.source == "Bank message" ? "Повідомлення банку" : e.source) : e.merchant).font(.subheadline.weight(.semibold))
                Text((e.source == "Bank message" ? "Банк" : e.source) + " · " + (e.account.isEmpty ? "Рахунок не визначено" : s.accountName(e.account)) + " · " + e.date.formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(.secondary)
                ForEach(finamiCaptureReasons(e, state: states[e.id] ?? .init(), autoEnabled: e.source == "Apple Pay" ? (s.db.capturePreferences?.walletAuto ?? false) : (s.db.capturePreferences?.messageAuto ?? false)), id: \.self) { reasonLabel($0) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(inboxAmount(e)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    // One tap repeats an earlier answer. It is offered only when the amount is visible and nothing is left to choose.
    @ViewBuilder private func quickConfirm(_ e: CapturedPayment) -> some View {
        if let ready = suggestion(e) {
            Button {
                if !s.confirmSuggestion(ready, completion: { saved in if !saved { refreshStates() } }) { refreshStates() }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Підтвердити як минулого разу", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold))
                    Text([s.visibleMoney(ready.event.minor, ready.event.currency), ready.operation.kind.title, ready.operation.category, s.accountName(ready.operation.account)].joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }.buttonStyle(.borderless).disabled(s.captureAnswering.contains(e.id)).accessibilityIdentifier("qa.inbox.confirm." + e.id)
        }
    }
    @ViewBuilder private var inboxSection: some View {
        let events = filteredEvents
        Section("Нові події (\(events.count))") {
            if events.isEmpty { Text(scope == .all ? "Немає нових повідомлень" : "За цим фільтром немає подій").foregroundStyle(.secondary) }
            ForEach(events) { e in
                if choosing { FinamiInboxChoiceRow(id: e.id, chosen: $chosen) { inboxRow(e) } }
                else if newLook, let ready = suggestion(e) { tickRow(e, ready) } else {
                VStack(alignment: .leading, spacing: 8) {
                    Button { reviewSheet = .incoming(e) } label: { inboxRow(e) }
                        .buttonStyle(.plain).accessibilityIdentifier("qa.inbox.event." + e.id)
                    quickConfirm(e)
                }
                }
            }
            if let warning = s.captureWarning { Text(warning).font(.caption).foregroundStyle(Color.finamiWarning) }
            if !(newLook && inboxOnly) {
            Button("Оновити чергу") { s.refreshCaptures(auto: false); queueAnswer = s.queueAnswer() }.disabled(s.captureRefreshInProgress).accessibilityIdentifier("qa.inbox.refresh")
            Button("Повторити автоматичну обробку") { Task { await s.refreshCapturesInBackground(force: true); queueAnswer = s.queueAnswer() } }
                .disabled(s.captureRefreshInProgress).accessibilityIdentifier("qa.inbox.retry")
            }
            if !queueAnswer.isEmpty { Text(queueAnswer).font(.caption).foregroundStyle(.secondary) }
        }
    }
    @ViewBuilder private var savedSection: some View {
        let entries = self.entries
        Section(showsInbox ? "Збережені, потребують уточнення (\(entries.count))" : "") {
            if entries.isEmpty { Text("Усі операції уточнено").foregroundStyle(.secondary) }
            ForEach(entries) { o in
                let row = VStack(alignment: .leading, spacing: 4) {
                    OperationRow(o: o).environment(\.finamiMask, maskAmounts || s.accountMasked(o.account))
                    reasonLabel(reason(o))
                }
                if choosing { FinamiInboxChoiceRow(id: o.id, chosen: $chosen) { row } }
                else { Button { reviewSheet = .operation(o) } label: { row }.buttonStyle(.plain).accessibilityIdentifier("qa.review.operation." + o.id) }
            }
        }
    }
    var body: some View {
        FinamiList {
            if inboxOnly {
                Section {
                    Picker("Показати", selection: $scope) {
                        ForEach(InboxFilter.allCases.filter { !eventsOnly || $0 != .saved }, id: \.self) { filter in Text(filter.rawValue).tag(filter) }
                    }.pickerStyle(.menu).accessibilityIdentifier("qa.inbox.filter")
                    if newLook { refreshRow }
                }
                if scope != .saved { inboxSection }
                if showsSaved { savedSection }
            }
            else { Section { Text("Оберіть операцію та уточніть її тип або категорію. Дохід — лише справжнє надходження, а не переказ власних коштів або кредит.").font(.caption) }; savedSection; if includeInbox { inboxSection } }
        }.accessibilityIdentifier(inboxOnly ? "qa.inbox.scroll" : "qa.review.scroll").finamiPage().navigationTitle(choosing ? "Вибрано \(chosenEvents.count + chosenSaved.count)" : inboxOnly ? "Вхідні операції" : "Уточнення операцій")
            .toolbar { choiceButtons }
            .safeAreaInset(edge: .bottom, spacing: 0) { if choosing { choiceBar } else { confirmBar } }
            .onAppear { if showsInbox { s.refreshCaptures(auto: false) }; refreshStates() }
            .onChange(of: scope) { _ in chosen = [] }
            .onChange(of: s.capturePending) { _ in refreshStates(); checked = Date() }
            .onChange(of: s.databaseVersion) { _ in refreshStates() }
            .sheet(item: $reviewSheet) { item in
                switch item {
                case .operation(let operation): OpEditor(.saved(operation), categoryNavigation: true)
                case .incoming(let event): CaptureReview(event: event)
                }
            }
    }
}

struct FinamiReportCategoryOperations: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiMask) private var mask
    let category: String
    let interval: DateInterval
    let account: String?
    @State private var selected: Operation?
    private var operations: [Operation] {
        s.db.operations.filter { o in
            o.date >= interval.start && o.date < interval.end && o.share(of: category) != 0 && (account == nil || o.account == account || (o.kind == .transfer && o.destination == account))
        }.sorted { $0.date > $1.date }
    }
    /// Only a part of a split purchase belongs to this category.
    private func part(_ o: Operation) -> String? {
        o.splitParts.isEmpty ? nil : "У цій категорії: " + (mask || s.operationAmountsMasked(o) ? "••••" : s.visibleMoney(o.share(of: category)))
    }
    var body: some View {
        FinamiList {
            ForEach(operations) { o in
                Button { selected = o } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        OperationRow(o: o)
                        if let part = part(o) { Text(part).font(.caption).foregroundStyle(.secondary) }
                    }
                }.buttonStyle(.plain)
            }
        }.finamiPage().navigationTitle(category).sheet(item: $selected) { OpEditor(.saved($0)) }
    }
}

/// Operations with a later date. They are named under the figures of a report and are in none of them.
struct FinamiPlannedNote: View {
    let planned: FinamiReportTotals
    let masked: Bool
    var color = Color.secondary
    private var text: String {
        if masked { return "Є заплановані операції з пізнішою датою. У підсумках їх ще немає." }
        let parts = [planned.expense != 0 ? "витрати " + currencyMoney(planned.expense, "UAH") : nil, planned.incoming != 0 ? "надходження " + currencyMoney(planned.incoming, "UAH") : nil].compactMap { $0 }
        return "Ще заплановано" + (parts.isEmpty ? " операцій: \(planned.count)" : ": " + parts.joined(separator: ", ")) + ". У підсумках цього ще немає."
    }
    var body: some View {
        if planned.count > 0 {
            Text(text).font(.footnote).foregroundStyle(color).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("qa.reports.planned")
        }
    }
}
