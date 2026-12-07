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
            // 2 × 4 redesign: flat surfaces without outlines, as in Apple's own apps (A) and in neobanks (B).
            // Monochrome keeps one hairline, because its surface is close to its background.
            inner.foregroundStyle(filled ? palette.fill(1).ink : palette.ink)
            .background {
                RoundedRectangle(cornerRadius: corner, style: .continuous).fill(filled ? palette.fill(1).color : palette.surface)
            }
            .overlay {
                if design == .inkBalance { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(palette.line, lineWidth: 1).allowsHitTesting(false) }
            }
        }
    }
}

/// One day of the neobank feed: the start of the day and its operations, newest first.
private struct FinamiFeedDay: Identifiable {
    let id: Date
    var rows: [Operation]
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
    /// Interface B «Необанк»: the four Studio keys. Interface A «Рідний iOS»: the four Clarity keys.
    private var neobank: Bool { design.isFinanceStudio }
    private func heading(_ text: String, _ p: FinamiHomePalette) -> some View {
        Text(text).font(neobank ? .subheadline.weight(.semibold) : .headline).foregroundStyle(neobank ? p.muted : p.ink).accessibilityAddTraits(.isHeader)
    }
    private var dayLine: String {
        today.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "uk_UA")))
    }
    private var greeting: String {
        switch Calendar.current.component(.hour, from: today) {
        case 5..<12: return "Доброго ранку"
        case 12..<18: return "Доброго дня"
        default: return "Доброго вечора"
        }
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
        HStack(alignment: .center, spacing: 4) {
            // A: the large title of an iOS tab. B: a greeting over the date, as in a banking app.
            VStack(alignment: .leading, spacing: 1) {
                Text(neobank ? greeting : dayLine).font(neobank ? .headline : .subheadline).foregroundStyle(neobank ? p.ink : p.muted)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if neobank { Text(dayLine).font(.caption).foregroundStyle(p.muted).lineLimit(1) }
                else {
                    Text(s.db.preferences?.homeTitle ?? "Головна").font(.system(.largeTitle, design: design.font).weight(.bold))
                        .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                }
            }
            Spacer(minLength: 4)
            // Both interfaces add from the round button in the middle of the bottom menu, so «Рахунки» takes this place.
            Button { shell.selectTab(2) } label: { headerButton("wallet.pass", p) }
                .buttonStyle(.plain).accessibilityLabel("Рахунки").accessibilityIdentifier("qa.studio.accounts.open")
            FinamiHideAmountsButton()
            FinamiSignatureMenu()
        }.padding(.horizontal, 16).padding(.top, neobank ? 4 : 2).frame(minHeight: neobank ? 52 : 64).foregroundStyle(p.ink)
    }
    private var capitalValue: String {
        if hidden(.ownFunds) { return "••••" }
        if s.currentRate == nil && s.includedAccounts.contains(where: { $0.code == "USD" }) { return "Потрібен курс USD" }
        return finamiExactMoney(s.ownFundsToday(today))
    }
    private var blueprintName: String { design.title }
    private var heroFont: Font {
        // B: a large rounded number in the manner of a banking app. A: the system face of the style.
        neobank ? .system(.largeTitle, design: .rounded).weight(.heavy) : .system(.largeTitle, design: design.font).weight(.bold)
    }
    /// The month's income minus expense, signed, for the filled card of Класичний; nil when the cash flow is private or off.
    private var heroNet: String? {
        guard active(.cashflow), !hidden(.cashflow), showIncome, showExpenses else { return nil }
        guard let net = monthNet(FinamiDashboardMetrics(operations: actual)) else { return nil }
        return (net > 0 ? "+" : "") + finamiShortMoney(net)
    }
    /// onFill: the ink of a filled card (Класичний). centred: the neobank balance in the middle of the page.
    private func heroContents(_ p: FinamiHomePalette, onFill: Color? = nil, centred: Bool = false) -> some View {
        let quiet = onFill ?? p.muted
        return VStack(alignment: centred ? .center : .leading, spacing: neobank ? 6 : 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(neobank ? "Власні кошти" : "Власні кошти сьогодні").font(.subheadline.weight(neobank ? .regular : .medium)).foregroundStyle(quiet)
                if onFill != nil {
                    Spacer(minLength: 6)
                    Text(finamiMonthName(today)).font(.footnote.weight(.semibold)).foregroundStyle(p.fill(1).ink)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(p.fill(1).color, in: Capsule())
                }
            }
            moneyText(capitalValue, font: heroFont).accessibilityIdentifier("qa.home.total")
            if onFill == nil { Text(finamiMonthName(today)).font(.footnote).foregroundStyle(quiet) }
            else if let net = heroNet { Text(net + " за місяць").font(.subheadline.weight(.medium)).foregroundStyle(quiet) }
        }.frame(maxWidth: .infinity, alignment: centred ? .center : .leading).multilineTextAlignment(centred ? .center : .leading)
    }
    @ViewBuilder private func capital(_ p: FinamiHomePalette, filled: Bool = false, centred: Bool = false) -> some View {
        if active(.ownFunds) {
            if neobank {
                // B: the balance in the middle of the page, as in banking apps.
                heroContents(p, centred: true).padding(.top, 14).padding(.bottom, 4)
            } else if design == .ivoryLedger {
                // A · Класичний: the main figure on a card of the accent colour.
                let fill = p.fill(0)
                heroContents(p, onFill: fill.ink).padding(18).foregroundStyle(fill.ink)
                    .background(fill.color, in: RoundedRectangle(cornerRadius: design.corner, style: .continuous))
            } else if design == .inkBalance {
                // A · Монохром: an editorial figure over a single rule.
                VStack(alignment: .leading, spacing: 10) {
                    heroContents(p)
                    Rectangle().fill(p.ink).frame(height: 1).accessibilityHidden(true)
                }.padding(.vertical, 8).padding(.horizontal, 4)
            } else {
                // A: one white card, the way Wallet and Health show their main figure.
                heroContents(p).padding(18)
                    .background(p.surface, in: RoundedRectangle(cornerRadius: design.corner, style: .continuous))
            }
        }
    }
    // A missing/disabled block is not permission to expose its balance. Offer the existing editor instead.
    @ViewBuilder private func introduction(_ p: FinamiHomePalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // The interface and style in one quiet line; the title is already in the header.
            Text(activeParadigm.title + " · " + blueprintName).font(.caption.weight(.medium)).foregroundStyle(p.muted)
                .accessibilityIdentifier("qa.studio.blueprint." + design.rawValue)
            if !active(.ownFunds) || !active(.cashflow) || (design == .studioPulse && !active(.budget)) || (design == .studioOrbit && !active(.forecast)) {
                NavigationLink { DashboardSettings() } label: {
                    Label("Налаштувати показники", systemImage: "slider.horizontal.3").font(.subheadline).foregroundStyle(accent).frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.configure")
                Button("Увімкнути основні показники") { s.enableStudioIndicators() }.font(.subheadline.weight(.medium)).frame(minHeight: 44).accessibilityIdentifier("qa.studio.enableIndicators")
                Text("Вмикає блоки без зміни прихованих сум або фінансових даних.").font(.caption).foregroundStyle(p.muted)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
    }
    @ViewBuilder private func quickTile(_ title: String, icon: String, _ p: FinamiHomePalette) -> some View {
        if neobank {
            // B: a round button with its name under it.
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3.weight(.semibold)).foregroundStyle(p.fill(1).ink)
                    .frame(width: 52, height: 52).background(p.fill(1).color, in: Circle()).accessibilityHidden(true)
                Text(title).font(.caption.weight(.medium)).foregroundStyle(p.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 76).contentShape(Rectangle())
        } else {
            // A: a tinted tile, like the shortcuts in Apple's own apps.
            VStack(spacing: 6) {
                if design == .ivoryLedger {
                    // A · Класичний: the icon on a soft round chip.
                    Image(systemName: icon).font(.title3.weight(.medium)).foregroundStyle(p.fill(1).ink)
                        .frame(width: 38, height: 38).background(p.fill(1).color, in: Circle()).accessibilityHidden(true)
                } else {
                    Image(systemName: icon).font(.title3.weight(.medium)).foregroundStyle(design == .inkBalance ? p.ink : accent).accessibilityHidden(true)
                }
                Text(title).font(.caption.weight(.medium)).foregroundStyle(p.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: compact ? 56 : 66).padding(5)
                .background(p.surface, in: RoundedRectangle(cornerRadius: min(design.corner, 14), style: .continuous))
                .contentShape(Rectangle())
        }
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
                    // No charts on the home: the month is told in numbers. The difference only when both sides are shown.
                    if showIncome && showExpenses, let net = monthNet(metrics) {
                        Divider()
                        HStack { Text("Залишок").font(.subheadline.weight(.semibold)); Spacer(minLength: 8); moneyText(finamiShortMoney(net), font: .subheadline.weight(.bold)) }
                    }
                }
            }
        }
    }
    /// Income minus expense of the month in minor units; nil on overflow rather than a wrong figure.
    private func monthNet(_ metrics: FinamiDashboardMetrics) -> Int64? {
        let (net, overflow) = metrics.income.subtractingReportingOverflow(metrics.expense)
        return overflow ? nil : net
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
    // MARK: B «Необанк»: balance, actions, short facts, the feed by day.
    @ViewBuilder private func neoHome(_ p: FinamiHomePalette) -> some View {
        capital(p); accountsPill(p); quick(p); neoFacts(p); neoFeed(p)
    }
    /// The account switcher under the balance opens the accounts tab; it shows no amount of its own.
    private func accountsPill(_ p: FinamiHomePalette) -> some View {
        Button { shell.selectTab(2) } label: {
            HStack(spacing: 6) {
                Text("Усі рахунки · \(s.homeAccounts.count)").font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).accessibilityHidden(true)
            }.padding(.horizontal, 14).frame(minHeight: 44).background(p.surface, in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).frame(maxWidth: .infinity)
    }
    private func factCard(_ title: String, _ value: String, _ note: String?, _ p: FinamiHomePalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(p.muted).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            moneyText(value)
            if let note { Text(note).font(.caption).foregroundStyle(p.muted).lineLimit(typeSize.isAccessibilitySize ? nil : 1) }
        }.padding(12)
            .frame(width: typeSize.isAccessibilitySize ? nil : 156, alignment: .leading)
            .frame(maxWidth: typeSize.isAccessibilitySize ? CGFloat.infinity : nil, alignment: .leading)
            .background(p.surface, in: RoundedRectangle(cornerRadius: design.corner, style: .continuous))
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    private var nextPayment: FinamiPayment? { active(.obligations) ? s.upcomingPayments.first : nil }
    @ViewBuilder private func neoFactCards(_ p: FinamiHomePalette) -> some View {
        if active(.budget) {
            NavigationLink { Budgets() } label: {
                if hidden(.budget) { factCard("Доступно сьогодні", "••••", nil, p) }
                else if let limit = s.dailyLimit(today) { factCard("Доступно сьогодні", finamiExactMoney(limit.left), "з " + finamiShortMoney(limit.limit), p) }
                else { factCard("Доступно сьогодні", "—", "бюджет не задано", p) }
            }
        }
        if let next = nextPayment {
            Button { payment = next } label: {
                factCard("Платіж " + next.date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "uk_UA"))),
                         hidden(.obligations) || s.paymentMasked(next.id) ? "••••" : finamiShortMoney(next.amount, next.currency), next.name, p)
            }
        }
        if active(.forecast), let month {
            NavigationLink { FinamiPlanningView() } label: {
                if hidden(.forecast) { factCard("До кінця місяця", "••••", "прогноз", p) }
                else {
                    FinamiTimelineLoader(month: month) { timeline in
                        if !timeline.updating, let plan = timeline.plan, plan.isComplete { factCard("До кінця місяця", finamiShortMoney(plan.closing), "прогноз", p) }
                        else { factCard("До кінця місяця", "…", timeline.updating ? "розрахунок" : "прогноз недоступний", p) }
                    }
                }
            }
        }
    }
    @ViewBuilder private func neoFacts(_ p: FinamiHomePalette) -> some View {
        if active(.budget) || nextPayment != nil || active(.forecast) {
            if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 8) { neoFactCards(p) }.buttonStyle(.plain) }
            else { ScrollView(.horizontal, showsIndicators: false) { HStack(alignment: .top, spacing: 8) { neoFactCards(p) } }.buttonStyle(.plain) }
        }
    }
    /// The latest operations of the month up to today, newest first, grouped by calendar day.
    private var neoDays: [FinamiFeedDay] {
        let calendar = Calendar.current
        var groups: [FinamiFeedDay] = []
        for operation in actual.sorted(by: { $0.date > $1.date }).prefix(8) {
            let day = calendar.startOfDay(for: operation.date)
            if let last = groups.indices.last, groups[last].id == day { groups[last].rows.append(operation) }
            else { groups.append(FinamiFeedDay(id: day, rows: [operation])) }
        }
        return groups
    }
    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(day, inSameDayAs: today) { return "Сьогодні" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), calendar.isDate(day, inSameDayAs: yesterday) { return "Вчора" }
        return day.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "uk_UA")))
    }
    /// The day's income minus expense. A sum of several records is masked like any aggregate, and if one record is private.
    private func daySum(_ rows: [Operation]) -> String {
        if hidden(.recent) || rows.contains(where: s.operationAmountsMasked) { return "••••" }
        var net: Int64 = 0
        for row in rows {
            let (step, overflow) = row.incomeValue.subtractingReportingOverflow(row.expenseValue)
            guard !overflow else { return "" }
            let (sum, more) = net.addingReportingOverflow(step)
            guard !more else { return "" }
            net = sum
        }
        return (net > 0 ? "+" : "") + finamiShortMoney(net)
    }
    @ViewBuilder private func neoFeed(_ p: FinamiHomePalette) -> some View {
        if active(.recent) {
            let days = neoDays
            HStack {
                Text("Операції").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Усі") { shell.selectTab(1) }.font(.subheadline).frame(minHeight: 44)
            }
            if days.isEmpty { Text("Операцій цього місяця ще немає").foregroundStyle(p.muted) }
            ForEach(days) { group in
                HStack {
                    Text(dayTitle(group.id)).font(.footnote.weight(.semibold))
                    Spacer(minLength: 8)
                    Text(daySum(group.rows)).font(.footnote).monospacedDigit()
                }.foregroundStyle(p.muted).padding(.horizontal, 4).padding(.top, 4)
                FinamiStudioCard(palette: p) {
                    ForEach(group.rows) { row in
                        Button { edit = .saved(row) } label: {
                            FinamiConceptJournalRow(operation: row, design: design, pro: false).environment(\.finamiMask, hidden(.recent)).frame(minHeight: 48).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if row.id != group.rows.last?.id { Divider() }
                    }
                }
            }
        }
    }
    // The same real blocks in two interfaces of four styles each; no hard-coded sample values in production.
    // A «Рідний iOS»: main figure, shortcuts, then grouped lists. B «Необанк»: number, bank cards, daily limit, feed.
    @ViewBuilder private func layout(_ p: FinamiHomePalette) -> some View {
        switch design {
        case .ivoryLedger: // A · Класичний
            capital(p); quick(p); accounts(p); payments(p); recent(p); monthFlow(p); budget(p); forecast(p); ivoryLinks(p)
        case .nordicSlate: // A · Синій: accounts as a grid of tiles
            capital(p); quick(p); accounts(p, grid: true); monthFlow(p); payments(p); recent(p); budget(p); forecast(p)
        case .metroGlass: // A · Скло: accounts as a row of cards above the figure
            accounts(p, carousel: true); capital(p); quick(p); payments(p); monthFlow(p); recent(p); forecast(p); budget(p)
        case .inkBalance: // A · Монохром: the journal comes first
            capital(p); recent(p); payments(p); accounts(p); quick(p); monthFlow(p); forecast(p); budget(p)
        // B «Необанк»: one structure in four colours, so a change of style never moves the blocks.
        case .studioOrbit: neoHome(p) // B · Нічний
        case .studioPulse: neoHome(p) // B · Корал
        case .studioAtlas: neoHome(p) // B · Ліс
        case .studioPrism: neoHome(p) // B · Бурштин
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
        HStack(spacing: 4) { ForEach(0..<4, id: \.self) { i in
            let icon = Image(systemName: ["plus","arrow.left.arrow.right","viewfinder","ellipsis"][i]).font(.system(size: 11, weight: .semibold))
            if design.isFinanceStudio { Circle().fill(palette.fill(1).color).frame(width: 26, height: 26).overlay { icon.foregroundStyle(palette.fill(1).ink) }.frame(maxWidth: .infinity) }
            else { RoundedRectangle(cornerRadius: 6).fill(palette.surface).frame(height: 33).overlay { icon.foregroundStyle(palette.fill(0).color) } }
        } }
    }
    /// B shows its number on the page itself.
    private var plainCapital: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Власні кошти").font(.system(size: 9)).foregroundStyle(palette.muted)
            Text("48 520 ₴").font(.system(size: 24, weight: .heavy, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5)
        }.padding(.vertical, 4).frame(maxWidth: .infinity)
    }
    private var cards: some View {
        HStack(spacing: 6) { ForEach(0..<2, id: \.self) { i in let fill = palette.fill(design.isFinanceStudio ? i : 1); VStack(alignment: .leading, spacing: 6) { Image(systemName: "creditcard").font(.caption); Capsule().fill(fill.ink.opacity(0.65)).frame(width: 35,height: 4) }.padding(8).frame(maxWidth: .infinity, minHeight: design.isFinanceStudio ? 44 : nil, alignment: .leading).foregroundStyle(fill.ink).background(fill.color, in: RoundedRectangle(cornerRadius: 9)) } }
    }
    /// A · Класичний: the main figure on the accent card.
    private var filledCapital: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Власні кошти").font(.system(size: 9))
            Text("48 520 ₴").font(.system(size: 22, weight: .bold)).monospacedDigit().minimumScaleFactor(0.5)
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(palette.fill(0).ink).background(palette.fill(0).color, in: RoundedRectangle(cornerRadius: 10))
    }
    /// B: short facts in a row.
    private var facts: some View {
        HStack(spacing: 5) { ForEach(0..<2, id: \.self) { i in VStack(alignment: .leading, spacing: 4) { Capsule().fill(palette.muted.opacity(0.6)).frame(width: 28, height: 3); Text(["1 240 ₴", "250 ₴"][i]).font(.system(size: 11, weight: .bold)) }.padding(7).frame(maxWidth: .infinity, alignment: .leading).background(palette.surface, in: RoundedRectangle(cornerRadius: 7)) } }
    }
    @ViewBuilder private var sections: some View {
        switch design {
        case .ivoryLedger: filledCapital; tiles; lines
        case .nordicSlate: capital; tiles; cards; lines
        case .metroGlass: cards; capital; tiles; lines
        case .inkBalance: capital; lines; lines; tiles
        case .studioOrbit: plainCapital; tiles; facts; lines
        case .studioPulse: plainCapital; tiles; facts; lines
        case .studioAtlas: plainCapital; tiles; facts; lines
        case .studioPrism: plainCapital; tiles; facts; lines
        default: capital
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Image(systemName: "wallet.pass.fill").foregroundStyle(palette.fill(0).color); Text("Finami").font(.system(size: 13, weight: .bold)); Spacer(); Image(systemName: "eye").font(.caption) }
            sections
            Spacer(minLength: 0)
            // Both interfaces: the round add button in the middle of the bottom menu.
            HStack(spacing: 0) { ForEach(0..<5, id: \.self) { i in Image(systemName: ["house", "list.bullet", "plus.circle.fill", "chart.bar.xaxis", "ellipsis"][i]).font(.system(size: i == 2 ? 18 : 12)).foregroundStyle(i == 0 || i == 2 ? palette.fill(0).color : palette.muted).frame(maxWidth: .infinity) } }.frame(height: 26)
        }.padding(8).foregroundStyle(palette.ink).background(palette.background)
    }
}
