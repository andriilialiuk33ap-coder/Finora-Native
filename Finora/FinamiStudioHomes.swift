import SwiftUI

// B131: independent compositions over the same ledger, payment planner and privacy rules.
// All financial values are read from Store. No home layout mutates a financial record.
struct FinamiStudioAccountRow: View {
    let account: Account
    let figure: FinamiAccountFigure?
    let subtitle: String
    let accent: Color
    @EnvironmentObject private var s: Store
    private var variant: String { s.db.preferences?.designAccountStyle(for: account.id) ?? "bankingSplit" }
    @Environment(\.dynamicTypeSize) private var typeSize
    private var identity: some View {
        HStack(spacing: 10) {
            FinamiBrandTile(name: [account.bankName, account.name].compactMap { $0 }.joined(separator: " "), icon: account.accountType == "cash" ? "banknote" : "creditcard.fill", tint: accent, side: s.db.preferences?.largeIcons == true ? 42 : 30, banksOnly: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(account.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var amount: some View {
        VStack(alignment: .trailing, spacing: 3) {
            if let figure {
                Text(figure.hidden ? "••••" : finamiShortMoney(figure.amount, account.code)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.85)
                Text(figure.title).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if typeSize.isAccessibilitySize || variant == "auroraCard" { VStack(alignment: .leading, spacing: 6) { identity; amount } }
            else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { identity; amount.layoutPriority(2); Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary) }
                    VStack(alignment: .leading, spacing: 6) { identity; amount.frame(maxWidth: .infinity, alignment: .leading) }
                }
            }
            if variant == "creditRing", s.db.preferences?.noCharts == false, let figure, !figure.hidden, account.isCredit,
               s.db.preferences?.accountsHideCredit != true, !s.aggregatesMasked,
               let fraction = FinamiDesignPolicy.creditFraction(used: s.debt(account), limit: account.limit, masked: false) {
                ProgressView(value: fraction).tint(accent).accessibilityLabel("Використана частка кредиту")
            }
        }.frame(maxWidth: .infinity, minHeight: variant == "original" ? 44 : 52, alignment: .leading).contentShape(Rectangle())
    }
}

private struct FinamiStudioCard<Content: View>: View {
    @EnvironmentObject private var s: Store
    let palette: FinamiHomePalette
    var filled = false
    var equalHeight = false
    @ViewBuilder var content: () -> Content
    private var preferences: AppearancePreferences { s.db.preferences ?? .init() }
    private var design: FinamiDesign { FinamiDesign(rawValue: preferences.design ?? "Ivory Ledger") ?? .ivoryLedger }
    private var corner: CGFloat { preferences.designRadius.map { CGFloat(FinamiDesignPolicy.radius($0)) } ?? design.corner }
    @ViewBuilder var body: some View {
        let compact = preferences.modernCompactSpacing != false
        let custom = (preferences.cardTemplate ?? "За дизайном") != "За дизайном"
        let inner = VStack(alignment: .leading, spacing: compact ? 6 : 10, content: content)
            .padding(compact ? 10 : 14).frame(maxWidth: .infinity, maxHeight: equalHeight ? .infinity : nil, alignment: .topLeading)
        if custom {
            inner.foregroundStyle(palette.ink).modifier(FinamiCardStyle(tint: palette.fill(0).color))
        } else {
            inner.foregroundStyle(filled ? palette.fill(1).ink : palette.ink)
            .background {
                let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
                if filled { shape.fill(palette.fill(1).color) }
                else if design == .metroGlass || design == .studioOrbit || design == .studioPulse {
                    shape.fill(LinearGradient(colors: [palette.surface, palette.fill(1).color.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                } else { shape.fill(palette.surface) }
            }
            .overlay { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(palette.line, lineWidth: 1).allowsHitTesting(false) }
        }
    }
}

/// Charts accept only finite, known, non-private values. The points remain in minor units until display geometry.
private struct FinamiStudioSparkline: View {
    let values: [Int64]
    let color: Color
    let track: Color
    var body: some View {
        GeometryReader { proxy in
            let samples = values.map { Double($0) }
            let low = samples.min() ?? 0, high = samples.max() ?? 0
            let span = max(1, high - low)
            Path { path in
                for (index, value) in samples.enumerated() {
                    let x = proxy.size.width * CGFloat(index) / CGFloat(max(1, samples.count - 1))
                    let y = 3 + (proxy.size.height - 6) * CGFloat(1 - (value - low) / span)
                    if index == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }.stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }.frame(height: 50).background(alignment: .bottom) { Rectangle().fill(track).frame(height: 1) }.accessibilityHidden(true)
    }
}

struct FinamiStudioHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.finamiShell) private var shell
    let design: FinamiDesign
    let items: [DashboardItem]
    @State private var today = Date()
    @State private var edit: FinamiEdit<Operation>?
    @State private var account: Account?
    @State private var payment: FinamiPayment?
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    private var privateTotals: Bool { s.privacyPolicy.masksAggregates }
    private var charts: Bool { s.db.preferences?.noCharts == false }
    private var compact: Bool { s.db.preferences?.designDashboard == "compact" || s.db.preferences?.modernCompactSpacing != false }
    private var showIncome: Bool { s.db.preferences?.showIncome == true }
    private var showExpenses: Bool { s.db.preferences?.showExpenses != false }
    private var collapsed: Set<String> { Set(s.db.preferences?.collapsedDashboard ?? []) }
    private func active(_ kind: DashboardKind) -> Bool { items.contains { $0.kind == kind && $0.enabled && !collapsed.contains($0.id) } }
    private func hidden(_ kind: DashboardKind) -> Bool { privateTotals || items.contains { $0.kind == kind && $0.hideAmounts == true } }
    private var month: FinamiHomeMonth? { FinamiHomeMonth(today) }
    private var actual: [Operation] { guard let month else { return [] }; return s.month(today).filter { $0.date < month.tomorrow } }
    private var customKinds: Set<DashboardKind> { [.ownFunds, .cashflow, .forecast, .budget, .accounts, .recent, .obligations, .review, .reminders] }
    private func customizesPayment(_ item: DashboardItem) -> Bool {
        item.kind == .obligations && (item.showPaymentNames != nil || item.showPaymentDate != nil || item.showPaymentTotal != nil || item.showPaymentImage != nil || item.showPaymentRemaining != nil || s.db.preferences?.designUpcomingFields != nil || s.db.preferences?.designUpcomingCount != nil)
    }
    private var otherItems: [DashboardItem] {
        // Retain all other enabled blocks, including collapsed blocks and user-specified options.
        items.filter { !customKinds.contains($0.kind) || collapsed.contains($0.id) || customizesPayment($0) }
    }
    private var positive: Color { finamiPaletteColor(scheme == .dark ? 0x8DE6AC : 0x176B40) }
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2) }
    private func moneyText(_ value: String, font: Font = .headline) -> some View {
        Text(value).font(font).monospacedDigit().lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.60).layoutPriority(1)
    }
    private func heading(_ text: String, _ p: FinamiHomePalette) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(p.ink).accessibilityAddTraits(.isHeader)
    }
    private func headerButton(_ icon: String, _ p: FinamiHomePalette) -> some View {
        // Give the label a real rendered surface, not just an SF Symbol in an empty frame.
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(p.surface)
            Image(systemName: icon).font(.system(size: 20, weight: .medium))
        }
        .frame(width: 46, height: 46)
        .contentShape(Rectangle())
    }
    private func header(_ p: FinamiHomePalette) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "wallet.pass.fill").foregroundStyle(accent).accessibilityHidden(true)
            Text("Finami").font(design == .ivoryLedger ? .system(.title2, design: .serif).weight(.semibold) : .title2.bold()).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if design.isFinanceStudio {
                Button { shell.selectTab(2) } label: { headerButton("wallet.pass", p) }
                    .buttonStyle(.plain).accessibilityLabel("Рахунки").accessibilityIdentifier("qa.studio.accounts.open")
            } else {
                Button { shell.add() } label: { headerButton("plus", p) }
                    .buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            }
            FinamiHideAmountsButton()
            FinamiSignatureMenu()
        }.padding(.horizontal, 16).frame(minHeight: 48).foregroundStyle(p.ink)
    }
    private var capitalValue: String {
        if hidden(.ownFunds) { return "••••" }
        if s.currentRate == nil && s.includedAccounts.contains(where: { $0.code == "USD" }) { return "Потрібен курс USD" }
        return finamiExactMoney(s.ownFundsToday(today))
    }
    private var blueprintName: String { design.title }
    private var heroFont: Font {
        switch design {
        case .ivoryLedger: return .system(.largeTitle, design: .serif).weight(.regular)
        case .inkBalance: return .system(.largeTitle, design: .monospaced).weight(.bold)
        case .metroGlass, .studioPulse: return .system(.largeTitle, design: .rounded).weight(.bold)
        default: return .largeTitle.weight(.bold)
        }
    }
    private func heroContents(_ p: FinamiHomePalette) -> some View {
        VStack(alignment: design == .studioOrbit ? .center : .leading, spacing: 12) {
            Text("Власні кошти").font(.caption.weight(.semibold)).tracking(1.2).foregroundStyle(p.muted)
            moneyText(capitalValue, font: heroFont).accessibilityIdentifier("qa.home.total")
            Text(finamiMonthName(today)).font(.subheadline).foregroundStyle(p.muted)
            if design == .ivoryLedger || design == .inkBalance { Rectangle().fill(accent).frame(height: 1).accessibilityHidden(true) }
        }.frame(maxWidth: .infinity, alignment: design == .studioOrbit ? .center : .leading)
    }
    @ViewBuilder private func capital(_ p: FinamiHomePalette, filled: Bool = false, centred: Bool = false) -> some View {
        if active(.ownFunds) {
            switch design {
            case .ivoryLedger, .inkBalance:
                heroContents(p).padding(.vertical, 18).padding(.horizontal, 6)
            case .studioOrbit:
                heroContents(p).padding(24).frame(minHeight: 156)
                    .background {
                        ZStack {
                            RoundedRectangle(cornerRadius: 28).fill(p.surface)
                            ForEach(0..<3, id: \.self) { i in
                                Circle().strokeBorder(p.fill(0).color.opacity(0.13), lineWidth: 1)
                                    .padding(CGFloat(i * 16)).accessibilityHidden(true)
                            }
                        }.clipped()
                    }.clipShape(RoundedRectangle(cornerRadius: 28))
                    .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
            default:
                heroContents(p).padding(24)
                    .background {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(p.surface)
                            .shadow(color: Color.black.opacity(0.05), radius: 8, y: 2)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(p.line, lineWidth: 1)
                    }
            }
        }
    }
    // A missing/disabled block is not permission to expose its balance. Offer the existing editor instead.
    @ViewBuilder private func introduction(_ p: FinamiHomePalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(blueprintName.uppercased()).font(.caption2.weight(.semibold)).tracking(2).foregroundStyle(accent).accessibilityIdentifier("qa.studio.blueprint." + design.rawValue)
            Text(design == .studioPulse ? "Ритм витрат" : design == .studioPrism ? "Сьогодні та далі" : design == .studioOrbit ? "Фінансовий огляд" : design == .studioAtlas ? "Фінансові модулі" : "Мої фінанси")
                .font(design == .ivoryLedger ? .system(.title, design: .serif) : .title2.weight(.semibold)).foregroundStyle(p.ink)
            if !active(.ownFunds) || !active(.cashflow) || (design == .studioPulse && !active(.budget)) || (design == .studioOrbit && !active(.forecast)) {
                NavigationLink { DashboardSettings() } label: {
                    Label("Налаштувати показники", systemImage: "slider.horizontal.3").font(.subheadline).foregroundStyle(accent).frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.configure")
                Button("Увімкнути основні показники") { s.enableStudioIndicators() }.font(.subheadline.weight(.medium)).frame(minHeight: 44).accessibilityIdentifier("qa.studio.enableIndicators")
                Text("Вмикає блоки без зміни прихованих сум або фінансових даних.").font(.caption).foregroundStyle(p.muted)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
    }
    private func quickTile(_ title: String, icon: String, _ p: FinamiHomePalette) -> some View {
        let radius = design == .inkBalance ? CGFloat(6) : design == .studioPulse || design == .metroGlass ? CGFloat(22) : CGFloat(12)
        return VStack(spacing: 7) {
            Image(systemName: icon).font(.title3.weight(.medium)).foregroundStyle(accent).accessibilityHidden(true)
            Text(title).font(.caption.weight(.medium)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, minHeight: compact ? 52 : 64).padding(5).background(design == .ivoryLedger || design == .inkBalance ? p.background : p.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }.contentShape(Rectangle())
    }
    private var quickColumns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 7), count: typeSize.isAccessibilitySize ? 2 : 4) }
    private func quickActions(_ p: FinamiHomePalette) -> some View {
        LazyVGrid(columns: quickColumns, spacing: 7) {
            Button { shell.add() } label: { quickTile("Додати", icon: "plus", p) }.accessibilityIdentifier("qa.studio.quick.add")
            Button { edit = .new(Operation(kind: .transfer, category: "Без категорії", account: s.db.accounts.first?.id ?? cash)) } label: { quickTile("Переказ", icon: "arrow.left.arrow.right", p) }
            NavigationLink { FinamiScanView(initialMode: .balance) } label: { quickTile("Звірка", icon: "viewfinder", p) }
            Button { shell.selectTab(4) } label: { quickTile("Ще", icon: "ellipsis", p) }
        }.buttonStyle(.plain)
    }
    private func financeLinks(_ p: FinamiHomePalette) -> some View {
        LazyVGrid(columns: quickColumns, spacing: 7) {
            Button { shell.selectTab(2) } label: { quickTile("Рахунки", icon: "wallet.pass", p) }
            NavigationLink { FinamiCreditCenter() } label: { quickTile("Кредити", icon: "building.columns", p) }
            NavigationLink { SubscriptionsView() } label: { quickTile("Підписки", icon: "repeat", p) }
            NavigationLink { FinamiCommitmentsView() } label: { quickTile("Платежі", icon: "calendar", p) }
        }.buttonStyle(.plain)
    }
    private func ivoryLink(_ title: String, icon: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(accent).frame(width: 24)
            Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    private func ivoryLinks(_ p: FinamiHomePalette) -> some View {
        FinamiStudioCard(palette: p) {
            Button { shell.selectTab(2) } label: { ivoryLink("Рахунки", icon: "wallet.pass") }
            Divider()
            Button { shell.selectTab(1) } label: { ivoryLink("Операції", icon: "list.bullet.rectangle") }
            Divider()
            NavigationLink { FinamiCommitmentsView() } label: { ivoryLink("Майбутні платежі", icon: "calendar") }
        }.buttonStyle(.plain)
    }
    private func flowValue(_ title: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            moneyText(value).foregroundStyle(color)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func monthFlow(_ p: FinamiHomePalette) -> some View {
        if active(.cashflow), showIncome || showExpenses {
            FinamiStudioCard(palette: p) {
                NavigationLink { FinamiPlanningView() } label: { HStack { heading("Грошовий потік · " + finamiMonthName(today), p); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                if hidden(.cashflow) { moneyText("••••") }
                else {
                    let metrics = FinamiDashboardMetrics(operations: actual)
                    let flow = Group {
                        if showIncome { flowValue("Доходи", finamiShortMoney(metrics.income), color: positive) }
                        if showExpenses { flowValue("Витрати", finamiShortMoney(metrics.expense), color: p.ink) }
                    }
                    if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 10) { flow } }
                    else { HStack(alignment: .top, spacing: 12) { flow } }
                    if charts && showExpenses { dayBars(p) }
                }
            }
        }
    }
    private func dayBars(_ p: FinamiHomePalette) -> some View {
        let calendar = Calendar.current
        let days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: calendar.startOfDay(for: today)) }
        let sums = days.map { s.totals(s.operations(on: $0), .expense) }
        let largest = max(1, sums.max() ?? 0)
        return HStack(alignment: .bottom, spacing: 7) {
            ForEach(sums.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3).fill(accent.opacity(index == sums.count - 1 ? 1 : 0.60))
                    .frame(maxWidth: .infinity).frame(height: max(2, 42 * CGFloat(max(0, sums[index])) / CGFloat(largest)))
            }
        }.frame(height: 44, alignment: .bottom).accessibilityHidden(true)
    }
    @ViewBuilder private func forecast(_ p: FinamiHomePalette) -> some View {
        if active(.forecast) {
            FinamiStudioCard(palette: p) {
                NavigationLink { FinamiPlanningView() } label: { HStack { heading("Прогноз до кінця місяця", p); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                if hidden(.forecast) { moneyText("••••") }
                else if let month {
                    FinamiTimelineLoader(month: month) { timeline in
                        if timeline.updating { ProgressView("Розрахунок…").font(.caption) }
                        else if let plan = timeline.plan, plan.isComplete {
                            moneyText(finamiExactMoney(plan.closing), font: .title2.bold())
                            if charts { FinamiStudioSparkline(values: [plan.opening] + plan.days, color: accent, track: p.line) }
                            Text("Звичайний сценарій · до кінця місяця").font(.caption).foregroundStyle(p.muted)
                        } else {
                            Text(timeline.plan?.missing ?? "Прогноз недоступний").font(.subheadline).foregroundStyle(p.muted)
                        }
                    }
                }
            }
        }
    }
    @ViewBuilder private func budget(_ p: FinamiHomePalette) -> some View {
        if active(.budget) {
            FinamiStudioCard(palette: p, filled: design == .studioPulse) {
                NavigationLink { Budgets() } label: { HStack { Text("Доступно сьогодні за бюджетом").font(.subheadline.weight(.semibold)); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                if hidden(.budget) { moneyText("••••", font: .title2.bold()) }
                else if let limit = s.dailyLimit(today) {
                    moneyText(finamiExactMoney(limit.left), font: design == .studioPulse ? .system(.largeTitle, design: .rounded).weight(.bold) : .title2.bold())
                    if charts { ProgressView(value: limit.spentFraction).tint(accent).scaleEffect(x: 1, y: design == .studioPulse ? 2 : 1).padding(.vertical, design == .studioPulse ? 6 : 0) }
                    Text("Ліміт дня: " + finamiShortMoney(limit.limit)).font(.caption)
                } else { Text("Бюджет не задано").font(.caption) }
            }
        }
    }
    private func accountLine(_ item: Account, _ p: FinamiHomePalette) -> some View {
        Button { account = item } label: { FinamiConceptAccountRow(account: item, design: design, masked: hidden(.accounts), compact: false) }.buttonStyle(.plain)
    }
    private func cardTile(_ item: Account, _ p: FinamiHomePalette, equalHeight: Bool = false) -> some View {
        Button { account = item } label: {
            FinamiStudioCard(palette: p, filled: design == .metroGlass, equalHeight: equalHeight) {
                FinamiBrandTile(name: item.bankName ?? item.name, icon: "creditcard", tint: accent, side: 30, banksOnly: true)
                Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(2, reservesSpace: true)
                if let mask = item.lastFour { Text("•••• " + mask).font(.caption).monospacedDigit() }
                else { Text(" ").font(.caption).accessibilityHidden(true) }
                if let figure = s.accountFigure(item, masked: hidden(.accounts)) { moneyText(figure.hidden ? "••••" : finamiShortMoney(figure.amount, item.code)); Text(figure.title).font(.caption2).lineLimit(2, reservesSpace: true) }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    @ViewBuilder private func accounts(_ p: FinamiHomePalette, grid: Bool = false, carousel: Bool = false) -> some View {
        if active(.accounts) {
            let rows = Array(s.homeAccounts.prefix(4))
            HStack { heading("Рахунки", p); Spacer(); Button("Усі") { shell.selectTab(2) }.font(.subheadline).frame(minHeight: 44) }
            if rows.isEmpty { Text("Немає рахунків").foregroundStyle(p.muted) }
            else if carousel && !typeSize.isAccessibilitySize {
                ScrollView(.horizontal, showsIndicators: false) { HStack(alignment: .top, spacing: 8) { ForEach(rows) { item in cardTile(item,p).frame(width: 190) } } }
            } else if grid && !typeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    ForEach(Array(stride(from: 0, to: rows.count, by: 2)), id: \.self) { i in
                        HStack(alignment: .top, spacing: 8) {
                            cardTile(rows[i], p, equalHeight: true).frame(maxWidth: .infinity)
                            if i + 1 < rows.count { cardTile(rows[i + 1], p, equalHeight: true).frame(maxWidth: .infinity) }
                            else { Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true) }
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                FinamiStudioCard(palette: p) { ForEach(rows) { item in accountLine(item,p); if item.id != rows.last?.id { Divider() } } }
            }
        }
    }
    private var activeParadigm: FinamiDesignPolicy.DesignParadigm {
        FinamiDesignPolicy.paradigm(for: design.rawValue)
    }
    private struct SyncTelemetrySummary {
        let pendingCaptureCount: Int
        let upcomingPaymentsCount: Int
        let activeRemindersCount: Int
    }
    private var syncTelemetry: SyncTelemetrySummary {
        let now = Date()
        let activeReminders = (s.db.reminders ?? []).filter { reminder in
            guard let next = ReminderScheduler.nextDate(reminder, now: now) else { return false }
            return next >= now
        }.count
        return SyncTelemetrySummary(
            pendingCaptureCount: s.attentionCount,
            upcomingPaymentsCount: s.upcomingPayments.count,
            activeRemindersCount: activeReminders
        )
    }
    @ViewBuilder private func recent(_ p: FinamiHomePalette) -> some View {
        if active(.recent) {
            let rows = FinamiDashboardMetrics(operations: actual).recent
            let telemetryRows = s.db.preferences?.designDashboard == "analytics"
            FinamiStudioCard(palette: p) {
                HStack { heading("Останні операції", p); Spacer(); Button("Усі") { shell.selectTab(1) }.font(.subheadline).frame(minHeight: 44) }
                if rows.isEmpty { Text("Операцій ще немає").foregroundStyle(p.muted) }
                ForEach(rows) { row in
                    Button { edit = .saved(row) } label: {
                        VStack(alignment: .leading, spacing: telemetryRows ? 2 : 0) {
                            FinamiConceptJournalRow(operation: row, design: design, pro: false).environment(\.finamiMask, hidden(.recent)).frame(minHeight: 48).contentShape(Rectangle())
                            if telemetryRows && !hidden(.recent) && !s.operationAmountsMasked(row) {
                                Text("\(s.accountName(row.account)) · \(row.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))))")
                                    .font(.caption2).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }.buttonStyle(.plain)
                    if row.id != rows.last?.id { Divider() }
                }
            }
        }
    }
    @ViewBuilder private func payments(_ p: FinamiHomePalette) -> some View {
        if active(.obligations), !items.contains(where: customizesPayment) {
            let rows = Array(s.upcomingPayments.prefix(s.db.preferences?.designDashboard == "analytics" ? 5 : 3))
            let telemetryRows = s.db.preferences?.designDashboard == "analytics"
            FinamiStudioCard(palette: p) {
                NavigationLink { FinamiCommitmentsView() } label: { HStack { heading("Майбутні платежі", p); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                if rows.isEmpty { Text("Немає платежів").foregroundStyle(p.muted) }
                ForEach(rows) { row in
                    Button { payment = row } label: {
                        HStack(spacing: 10) {
                            FinamiBrandTile(name: row.name, icon: "calendar", tint: accent, side: 34, paymentStyle: true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.name).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                                Text(telemetryRows ? "\(row.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))) · \(row.kind)" : row.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))))
                                    .font(.caption).foregroundStyle(p.muted)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            moneyText(hidden(.obligations) || s.paymentMasked(row.id) ? "••••" : finamiShortMoney(row.amount, row.currency), font: .subheadline.weight(.semibold)).layoutPriority(2)
                        }.frame(minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if row.id != rows.last?.id { Divider() }
                }
            }
        }
    }
    private func queueLabel(_ title: String, icon: String, count: Int, masked: Bool, _ p: FinamiHomePalette) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.body.weight(.medium)).foregroundStyle(accent).frame(width: 28).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if !masked { Text(String(count)).font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(p.ink) }
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(p.muted)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    private func actionQueue(_ p: FinamiHomePalette) -> some View {
        let summary = syncTelemetry
        return FinamiStudioCard(palette: p) {
            heading(activeParadigm == .studioProTelemetry ? "Фінансовий центр" : "Потребує уваги", p)
            NavigationLink {
                FinamiReportReviewList(ids: [], account: nil, maskAmounts: hidden(.review), inboxOnly: true)
            } label: { queueLabel("Вхідні операції", icon: "tray.and.arrow.down", count: summary.pendingCaptureCount, masked: hidden(.review), p) }
                .accessibilityIdentifier("qa.studio.queue.inbox")
            Divider()
            NavigationLink { FinamiCommitmentsView() } label: {
                queueLabel("Майбутні платежі", icon: "calendar.badge.clock", count: summary.upcomingPaymentsCount, masked: hidden(.obligations), p)
            }.accessibilityIdentifier("qa.studio.queue.payments")
            Divider()
            NavigationLink { ReminderList() } label: {
                queueLabel("Нагадування", icon: "bell", count: summary.activeRemindersCount, masked: hidden(.reminders), p)
            }.accessibilityIdentifier("qa.studio.queue.reminders")
        }.buttonStyle(.plain)
    }
    @ViewBuilder private func quick(_ p: FinamiHomePalette) -> some View {
        if s.db.preferences?.qualityQuickActions != false { quickActions(p) }
    }
    // The same real blocks, eight genuinely different compositions; no hard-coded sample values in production.
    @ViewBuilder private func layout(_ p: FinamiHomePalette) -> some View {
        switch design {
        case .ivoryLedger:
            capital(p); monthFlow(p); quick(p); accounts(p); recent(p); payments(p); ivoryLinks(p); budget(p); forecast(p)
        case .nordicSlate:
            capital(p, filled: true); accounts(p, grid: true); monthFlow(p); quick(p); forecast(p); recent(p); payments(p); budget(p)
        case .metroGlass:
            accounts(p, carousel: true); capital(p, filled: true); quick(p); monthFlow(p); forecast(p); payments(p); budget(p); recent(p)
        case .inkBalance:
            capital(p); recent(p); accounts(p); quick(p); payments(p); monthFlow(p); forecast(p); budget(p)
        case .studioOrbit:
            capital(p); monthFlow(p); forecast(p); financeLinks(p); budget(p); payments(p); accounts(p); recent(p); quick(p)
        case .studioPulse:
            budget(p); recent(p); capital(p); payments(p); monthFlow(p); quick(p); accounts(p); forecast(p)
        case .studioAtlas:
            capital(p); financeLinks(p)
            if active(.budget) && active(.forecast) && !typeSize.isAccessibilitySize { HStack(alignment: .top, spacing: 8) { budget(p); forecast(p) } }
            else { budget(p); forecast(p) }
            accounts(p, grid: true); payments(p); monthFlow(p); recent(p); quick(p)
        case .studioPrism:
            Text("СЬОГОДНІ").font(.caption.weight(.bold)).tracking(2).foregroundStyle(accent)
            capital(p, filled: true); quick(p); monthFlow(p); recent(p)
            Text("ДАЛІ").font(.caption.weight(.bold)).tracking(2).foregroundStyle(accent)
            forecast(p); payments(p); accounts(p); budget(p)
        default: capital(p); quick(p); recent(p)
        }
    }
    private func reminderAccess(_ p: FinamiHomePalette) -> some View {
        let upcoming = (s.db.reminders ?? []).compactMap { reminder -> (PersonalReminder, Date)? in
            guard let date = ReminderScheduler.nextDate(reminder) else { return nil }
            return (reminder, date)
        }.sorted { $0.1 < $1.1 }
        return FinamiStudioCard(palette: p) {
            HStack {
                NavigationLink { ReminderList() } label: { Label("Нагадування", systemImage: "bell").font(.headline) }.frame(minHeight: 44).accessibilityIdentifier("qa.studio.reminders.open")
                Spacer()
                NavigationLink { ReminderEditor(.new(PersonalReminder(date: Date().addingTimeInterval(3600)))) } label: { Image(systemName: "plus.circle.fill").font(.title2).frame(width: 44, height: 44) }.accessibilityLabel("Додати нагадування").accessibilityIdentifier("qa.studio.reminders.add")
            }.buttonStyle(.plain)
            if active(.reminders) && upcoming.isEmpty { Text("Немає майбутніх нагадувань").font(.caption).foregroundStyle(p.muted) }
            ForEach(active(.reminders) ? Array(upcoming.prefix(3).map { $0.0 }) : []) { reminder in
                NavigationLink { ReminderEditor(.saved(reminder)) } label: {
                    HStack { VStack(alignment: .leading, spacing: 4) {
                        Text(reminder.hideDetails || s.privateAmounts ? "Нагадування" : reminder.title).font(.subheadline.weight(.medium))
                        Text((ReminderScheduler.nextDate(reminder) ?? reminder.date).formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "uk_UA")))).font(.caption).foregroundStyle(p.muted)
                    }; Spacer(); Image(systemName: "chevron.right").font(.caption) }.frame(minHeight: 44)
                }.buttonStyle(.plain)
            }
            NavigationLink("Усі нагадування") { ReminderList() }.frame(minHeight: 44)
        }
    }
    var body: some View {
        Group {
            if let p = FinamiHomePalette.of(design, scheme) {
                VStack(spacing: 0) {
                    header(p)
                    ScrollView {
                        VStack(alignment: .leading, spacing: compact ? 8 : 16) {
                            introduction(p)
                            layout(p)
                            if s.db.preferences?.qualityQuickActions != false { actionQueue(p) }
                            if active(.review) { FinamiAttentionLink(color: accent) }
                            if !otherItems.isEmpty { FinamiConceptDashboard(design: design, pro: false, date: today, items: otherItems.filter { $0.kind != .reminders }) }
                            reminderAccess(p)
                        }.padding(.horizontal, 14).padding(.vertical, 8).padding(.bottom, 8)
                    }.accessibilityIdentifier("qa.studio.scroll")
                }.foregroundStyle(p.ink).background(p.background.ignoresSafeArea())
            }
        }.modifier(FinamiTodayModifier(today: $today))
            .sheet(item: $edit) { OpEditor($0) }
            .sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, hidden(.obligations) || s.paymentMasked($0.id)) }
            .sheet(item: $account) { item in
                FinamiConceptAccountDetails(account: item, date: today, masked: items.contains { $0.kind == .accounts && $0.hideAmounts == true })
            }
    }
}

/// A non-financial gallery thumbnail. Distinct geometry follows the home layout above, not a screenshot.
struct FinamiStudioThumbnail: View {
    let design: FinamiDesign
    let palette: FinamiHomePalette
    private var capital: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Власні кошти").font(.system(size: 9))
            Text("48 520 ₴").font(.system(size: 22, weight: .bold)).monospacedDigit().minimumScaleFactor(0.5)
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
    }
    private var lines: some View {
        VStack(spacing: 7) { ForEach(0..<3, id: \.self) { i in HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(palette.fill(1).color).frame(width: 15, height: 15); Capsule().fill(palette.muted.opacity(0.50)).frame(width: CGFloat(32 + 4 * i), height: 4); Spacer(minLength: 0); Capsule().fill(palette.ink.opacity(0.7)).frame(width: 24, height: 4) } } }.padding(8).background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
    }
    private var tiles: some View {
        HStack(spacing: 4) { ForEach(0..<4, id: \.self) { i in RoundedRectangle(cornerRadius: 6).fill(palette.surface).frame(height: 33).overlay { Image(systemName: ["wallet.pass","creditcard","repeat","calendar"][i]).font(.system(size: 12)).foregroundStyle(palette.fill(0).color) } } }
    }
    private var cards: some View {
        HStack(spacing: 6) { ForEach(0..<2, id: \.self) { _ in VStack(alignment: .leading, spacing: 6) { Image(systemName: "creditcard").font(.caption); Capsule().fill(palette.fill(1).ink.opacity(0.65)).frame(width: 35,height: 4) }.padding(8).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(palette.fill(1).ink).background(palette.fill(1).color, in: RoundedRectangle(cornerRadius: 9)) } }
    }
    private var graph: some View {
        VStack(alignment: .leading, spacing: 5) { Text("Грошовий потік").font(.system(size: 9, weight: .semibold)); FinamiStudioSparkline(values: [3,5,4,7,6,8,10], color: palette.fill(0).color, track: palette.line).frame(height: 36) }.padding(8).background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
    }
    private var budget: some View {
        VStack(alignment: .leading, spacing: 5) { Text("Доступно сьогодні").font(.system(size: 9)); Text("1 240 ₴").font(.system(size: 17, weight: .bold)); ProgressView(value: 0.62).tint(palette.fill(0).color) }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
    }
    @ViewBuilder private var sections: some View {
        switch design {
        case .ivoryLedger: capital; graph; tiles; lines
        case .nordicSlate: capital; cards; graph; lines
        case .metroGlass: cards; capital; graph; tiles
        case .inkBalance: capital; lines; lines; tiles
        case .studioOrbit: capital; graph; graph; tiles
        case .studioPulse: budget; lines; capital; graph
        case .studioAtlas: capital; tiles; cards; graph
        case .studioPrism: capital; graph; lines; cards
        default: capital
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Image(systemName: "wallet.pass.fill").foregroundStyle(palette.fill(0).color); Text("Finami").font(.system(size: 13, weight: .bold)); Spacer(); Image(systemName: "eye").font(.caption) }
            sections
            Spacer(minLength: 0)
            HStack(spacing: 0) { ForEach(0..<5, id: \.self) { i in Image(systemName: (design.isFinanceStudio ? ["house", "list.bullet", "plus.circle.fill", "chart.bar.xaxis", "ellipsis"] : ["house", "wallet.pass", "list.bullet", "chart.bar.xaxis", "ellipsis"])[i]).font(.system(size: i == 2 && design.isFinanceStudio ? 18 : 12)).foregroundStyle(i == 0 || (i == 2 && design.isFinanceStudio) ? palette.fill(0).color : palette.muted).frame(maxWidth: .infinity) } }.frame(height: 26)
        }.padding(8).foregroundStyle(palette.ink).background(palette.background)
    }
}
