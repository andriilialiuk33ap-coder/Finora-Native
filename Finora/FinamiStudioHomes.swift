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
    @Environment(\.accessibilityReduceTransparency) private var solid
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
                // Скло: a see-through surface over its gradient, solid when the system asks for less transparency.
                RoundedRectangle(cornerRadius: corner, style: .continuous).fill(filled ? palette.fill(1).color : design == .metroGlass && !solid ? palette.surface.opacity(0.78) : palette.surface)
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
    // C1 · H1: Home always shows the current month. Only the account is shared with Operations and Reports.
    @AppStorage(FinamiFocusMonth.key) private var focusMonth = ""
    /// The shared account, nil for «Усі рахунки» or when the chosen account no longer exists.
    private var focusAccount: Account? { let id = s.focusAccount; return id == "all" ? nil : s.db.accounts.first { $0.id == id } }
    /// An account's own privacy hides its month figures as well as its balance.
    private func accountPrivate(_ item: Account) -> Bool { s.accountMasked(item.id) || item.hideAmounts == true }
    /// Expense and income of the month so far, the change to the same days of last month, and whether they are hidden.
    private struct HomeFlow { var expense: Int64 = 0; var income: Int64 = 0; var expenseChange: Double?; var incomeChange: Double?; var masked: Bool }
    /// One source for the tiles and the facts: all accounts as before, or the shared account counted as in Reports.
    private func homeFlow() -> HomeFlow {
        if let item = focusAccount {
            let masked = hidden(.cashflow) || accountPrivate(item)
            guard let totals = monthTotals(account: item.id) else { return HomeFlow(masked: masked) }
            return HomeFlow(expense: totals.current.expense, income: totals.current.income,
                            expenseChange: masked ? nil : finamiChange(current: totals.current.expense, previous: totals.previous.expense),
                            incomeChange: masked ? nil : finamiChange(current: totals.current.income, previous: totals.previous.income), masked: masked)
        }
        let metrics = FinamiDashboardMetrics(operations: actual)
        let change: (expense: Double?, income: Double?) = hidden(.cashflow) ? (nil, nil) : monthChange(metrics)
        return HomeFlow(expense: metrics.expense, income: metrics.income, expenseChange: change.expense, incomeChange: change.income, masked: hidden(.cashflow))
    }
    /// Operations of this month up to today: all of them, or those of the shared account, as the Operations tab lists them.
    private var scopedCount: Int {
        guard let item = focusAccount else { return actual.count }
        guard let month, let interval = Calendar.current.dateInterval(of: .month, for: today) else { return 0 }
        return s.historyForAccount(item.id).filter { $0.date >= interval.start && $0.date < month.tomorrow }.count
    }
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
        // A: a rounded square, as in Apple's apps. B: a circle, as in banking apps.
        ZStack {
            if neobank { Circle().fill(p.surface) } else { RoundedRectangle(cornerRadius: 12).fill(p.surface) }
            Image(systemName: icon).font(.system(size: 20, weight: .medium))
        }
        .frame(width: 46, height: 46)
        .contentShape(Rectangle())
    }
    private func header(_ p: FinamiHomePalette) -> some View {
        HStack(alignment: .center, spacing: 4) {
            // A: the large title of an iOS tab. B: a greeting over the date, as in a banking app.
            VStack(alignment: .leading, spacing: 1) {
                // Класичний: a short accent rule over the title.
                if design == .ivoryLedger { Capsule().fill(p.fill(0).color).frame(width: 34, height: 3).padding(.bottom, 3).accessibilityHidden(true) }
                Text(neobank ? greeting : dayLine).font(neobank ? .headline : .subheadline).foregroundStyle(neobank ? p.ink : p.muted)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if neobank { Text(dayLine).font(.caption).foregroundStyle(p.muted).lineLimit(1) }
                else {
                    Text(s.db.preferences?.homeTitle ?? "Головна").font(.system(.largeTitle, design: design.font).weight(.bold))
                        .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                }
            }
            // The style name is no longer printed on the page; the identifier stays for the UI tests.
            .accessibilityElement(children: .contain).accessibilityIdentifier("qa.studio.blueprint." + design.rawValue)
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
    private var heroFont: Font {
        // B: a large number as in a banking app; Бурштин sets it with serifs. A: the system face of the style.
        if design == .studioPrism { return .system(.largeTitle, design: .serif).weight(.semibold) }
        return neobank ? .system(.largeTitle, design: .rounded).weight(.heavy) : .system(.largeTitle, design: design.font).weight(.bold)
    }
    /// Step 3 · D: «Грудень: 8 з 31 днів», the forecast on the right and the bar of the elapsed month.
    /// The forecast is a total, so it follows its own block and its own privacy; the bar shows days only.
    @ViewBuilder private func monthLine(_ p: FinamiHomePalette, quiet: Color) -> some View {
        if let progress = FinamiMonthProgress(today) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(finamiMonthName(today)): \(progress.day) з \(progress.days) днів").font(.footnote).foregroundStyle(quiet)
                    Spacer(minLength: 6)
                    // The forecast is for all accounts, so it is not printed under one account's balance.
                    if focusAccount == nil, active(.forecast), !hidden(.forecast), let month {
                        FinamiTimelineLoader(month: month) { timeline in
                            if !timeline.updating, let plan = timeline.plan, plan.isComplete {
                                Text("→ " + finamiShortMoney(plan.closing)).font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(quiet)
                                    .accessibilityLabel("Прогноз на кінець місяця " + finamiShortMoney(plan.closing))
                            }
                        }
                    }
                }
                FinamiMonthBar(fraction: progress.fraction, fill: p.fill(0).color, track: neobank && design == .studioAtlas ? p.fill(1).ink.opacity(0.25) : p.track)
            }
        }
    }
    /// C1: the shared account's own figure (balance or own funds), with the account's own privacy.
    private func accountHero(_ item: Account) -> (title: String, value: String) {
        guard let figure = s.accountFigure(item, masked: hidden(.ownFunds) || s.accountMasked(item.id)) else { return (item.name, "—") }
        return (figure.title + " · " + item.name, figure.hidden ? "••••" : s.visibleMoney(figure.amount, item.code))
    }
    private func heroContents(_ p: FinamiHomePalette, quiet: Color) -> some View {
        let chosen = focusAccount.map { accountHero($0) }
        return VStack(alignment: .leading, spacing: 6) {
            Text(chosen?.title ?? (neobank ? "Власні кошти" : "Власні кошти сьогодні")).font(.subheadline.weight(neobank ? .regular : .medium)).foregroundStyle(quiet)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            moneyText(chosen?.value ?? capitalValue, font: heroFont).accessibilityIdentifier("qa.home.total")
            monthLine(p, quiet: quiet).padding(.top, 4)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func capital(_ p: FinamiHomePalette) -> some View {
        if active(.ownFunds) {
            switch design {
            case .studioOrbit:
                // Нічний: the number on the page itself.
                heroContents(p, quiet: p.muted).padding(.horizontal, 4).padding(.vertical, 8)
            case .studioPrism:
                // Бурштин: the number over a thin accent rule.
                VStack(alignment: .leading, spacing: 12) {
                    heroContents(p, quiet: p.muted)
                    Rectangle().fill(p.fill(0).color).frame(height: 1).accessibilityHidden(true)
                }.padding(.horizontal, 4).padding(.vertical, 8)
            case .studioPulse:
                // Корал: the number in a soft card.
                heroContents(p, quiet: p.fill(1).ink).padding(18).foregroundStyle(p.fill(1).ink)
                    .background(p.fill(1).color, in: RoundedRectangle(cornerRadius: design.corner, style: .continuous))
            case .studioAtlas:
                // Ліс: the soft colour fading into the page.
                heroContents(p, quiet: p.fill(1).ink).padding(18).foregroundStyle(p.fill(1).ink)
                    .background(LinearGradient(colors: [p.fill(1).color, p.fill(1).color.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: design.corner, style: .continuous))
            default:
                // A: one card, the way Wallet and Health show their main figure.
                FinamiStudioCard(palette: p) { heroContents(p, quiet: p.muted).padding(4) }
            }
        }
    }
    // A missing/disabled block is not permission to expose its balance. Offer the existing editor instead.
    // The page no longer prints the interface and style name (it is on the «Дизайн» page). Only missing blocks are offered here.
    @ViewBuilder private func introduction(_ p: FinamiHomePalette) -> some View {
        if !active(.ownFunds) || !active(.cashflow) || (design == .studioPulse && !active(.budget)) || (design == .studioOrbit && !active(.forecast)) {
            VStack(alignment: .leading, spacing: 4) {
                NavigationLink { DashboardSettings() } label: {
                    Label("Налаштувати показники", systemImage: "slider.horizontal.3").font(.subheadline).foregroundStyle(accent).frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.configure")
                Button("Увімкнути основні показники") { s.enableStudioIndicators() }.font(.subheadline.weight(.medium)).frame(minHeight: 44).accessibilityIdentifier("qa.studio.enableIndicators")
                Text("Вмикає блоки без зміни прихованих сум або фінансових даних.").font(.caption).foregroundStyle(p.muted)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
        }
    }
    /// Step 5 · F: shortcuts under the title. Neither shows an amount.
    /// C1 · H1: the month opens Reports on the current month (Home itself is always the current month);
    /// the accounts capsule chooses the account shared by Home, Operations and Reports.
    private func filterChips(_ p: FinamiHomePalette) -> some View {
        let chosen = focusAccount
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { focusMonth = ""; shell.selectTab(3) } label: { FinamiFilterChip(title: finamiMonthName(today), selected: true, palette: p) }
                    .accessibilityLabel("Звіт за " + finamiMonthName(today)).accessibilityIdentifier("qa.studio.chip.month")
                Menu {
                    Picker("Рахунок", selection: Binding(get: { s.focusAccount }, set: { s.setFocusAccount($0) })) {
                        Text("Усі рахунки").tag("all")
                        ForEach(finamiOrderedAccounts(s.db.accounts)) { Text($0.name).tag($0.id) }
                    }
                    Divider()
                    Button { shell.selectTab(2) } label: { Label("Відкрити рахунки", systemImage: "wallet.pass") }
                } label: {
                    FinamiFilterChip(title: chosen?.name ?? "Усі рахунки · \(s.homeAccounts.count)", icon: "chevron.down", selected: chosen != nil, palette: p)
                }
                .accessibilityLabel(chosen.map { "Рахунок: " + $0.name } ?? "Усі рахунки")
                .accessibilityHint("Обрати рахунок для Головної, Операцій і Звітів")
                .accessibilityIdentifier("qa.studio.chip.accounts")
            }.buttonStyle(.plain)
        }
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
    /// The change of this month against the same days of the previous one. nil when either side is unknown,
    /// and also when the comparison does not count the same operations as the tiles, so a tile never shows a percentage of another sum.
    private func monthTotals(account: String?) -> (current: FinamiReportTotals, previous: FinamiReportTotals)? {
        let calendar = Calendar.current
        guard let current = calendar.dateInterval(of: .month, for: today),
              let earlier = calendar.date(byAdding: .month, value: -1, to: today),
              let previous = calendar.dateInterval(of: .month, for: earlier) else { return nil }
        return s.reportComparison(current: current, previous: previous, account: account, elapsed: true)
    }
    private func monthChange(_ metrics: FinamiDashboardMetrics) -> (expense: Double?, income: Double?) {
        guard let totals = monthTotals(account: nil) else { return (nil, nil) }
        guard totals.current.expense == metrics.expense, totals.current.income == metrics.income else { return (nil, nil) }
        return (finamiChange(current: totals.current.expense, previous: totals.previous.expense),
                finamiChange(current: totals.current.income, previous: totals.previous.income))
    }
    private func flowTile(_ title: String, icon: String, amount: Int64, change: Double?, riseIsGood: Bool, masked: Bool, _ p: FinamiHomePalette) -> some View {
        let colors = FinamiStatusColors(scheme)
        return FinamiStudioCard(palette: p, equalHeight: true) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(p.fill(1).ink)
                    .frame(width: 26, height: 26).background(p.fill(1).color, in: RoundedRectangle(cornerRadius: min(design.corner / 2, 9), style: .continuous)).accessibilityHidden(true)
                Text(title).font(.caption).foregroundStyle(p.muted)
            }
            moneyText(masked ? "••••" : finamiShortMoney(amount), font: .headline)
            // A percentage reveals the size of a hidden total, so it is hidden with it.
            if !masked, let change {
                let good: Bool? = change == 0 ? nil : (change > 0) == riseIsGood
                let tint: Color = good == nil ? p.muted : good == true ? positive : colors.overdue
                Text((change > 0 ? "+" : "") + change.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "uk_UA"))))
                    .font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
                    .padding(.horizontal, 7).padding(.vertical, 2).background(tint.opacity(0.14), in: Capsule())
                    .accessibilityLabel("Зміна до минулого місяця")
            }
        }.accessibilityElement(children: .combine)
    }
    /// Step 3 · D: «Витрати» and «Доходи» as two tiles under the main figure, each with its change.
    @ViewBuilder private func monthFlow(_ p: FinamiHomePalette) -> some View {
        if active(.cashflow), showIncome || showExpenses {
            // C1: all accounts, or the shared account counted as in Reports.
            let flow = homeFlow()
            let tiles = Group {
                if showExpenses { flowTile("Витрати", icon: "arrow.up.right", amount: flow.expense, change: flow.expenseChange, riseIsGood: false, masked: flow.masked, p) }
                if showIncome { flowTile("Доходи", icon: "arrow.down.left", amount: flow.income, change: flow.incomeChange, riseIsGood: true, masked: flow.masked, p) }
            }
            NavigationLink { FinamiPlanningView() } label: {
                if typeSize.isAccessibilitySize { VStack(spacing: 8) { tiles } }
                else { HStack(alignment: .top, spacing: 8) { tiles }.fixedSize(horizontal: false, vertical: true) }
            }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.cashflow")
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
    /// The compact row as the general card face keeps the plain list; so do accessibility text sizes, where strips would clip.
    private var accountsAsList: Bool {
        typeSize.isAccessibilitySize || s.db.preferences?.accountCardFace == FinamiCardFace.row.rawValue
    }
    // Redesign 2026-12 · W2: every style shows the accounts as a stack of strips with amounts and one card in front.
    // The cards are the same faces as on the accounts tab, so a choice made there shows here at once.
    @ViewBuilder private func accounts(_ p: FinamiHomePalette) -> some View {
        if active(.accounts) {
            let rows = Array(s.homeAccounts.prefix(4))
            HStack { heading("Рахунки", p); Spacer(); Button("Усі") { shell.selectTab(2) }.font(.subheadline).frame(minHeight: 44) }
            if rows.isEmpty { Text("Немає рахунків").foregroundStyle(p.muted) }
            else if accountsAsList {
                FinamiStudioCard(palette: p) { ForEach(rows) { item in accountLine(item,p); if item.id != rows.last?.id { Divider() } } }
            } else {
                FinamiWalletStack(accounts: rows, figure: { item in s.accountFigure(item, masked: hidden(.accounts)) }, masked: hidden(.accounts), open: { account = $0 })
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
            FinamiStudioCard(palette: p) {
                NavigationLink { FinamiCommitmentsView() } label: { HStack { heading("Майбутні платежі", p); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                if rows.isEmpty { Text("Немає платежів").foregroundStyle(p.muted) }
                ForEach(rows) { row in
                    // Step 2 · 3c: date, count with segments, amount with a status dot.
                    Button { payment = row } label: {
                        FinamiPaymentStatusRow(payment: row, count: s.paymentCount(row), masked: hidden(.obligations) || s.paymentMasked(row.id), palette: p, accent: p.fill(0).color, now: today)
                    }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.payment." + row.id)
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
        capital(p); quick(p); accounts(p); monthFlow(p); neoFacts(p); payments(p); neoFeed(p)
    }
    /// One column of the facts card: a caption, a value and an optional note.
    private func factColumn(_ title: String, _ value: String, _ note: String?, _ p: FinamiHomePalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(p.muted).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            moneyText(value, font: .subheadline.weight(.semibold))
            if let note { Text(note).font(.caption2).foregroundStyle(p.muted).lineLimit(typeSize.isAccessibilitySize ? nil : 1) }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    /// The average expense per elapsed day of this month; nil when there is nothing to average.
    private func dailyAverage(_ expense: Int64) -> Int64? {
        guard expense > 0, let progress = FinamiMonthProgress(today), progress.day > 0 else { return nil }
        return expense / Int64(progress.day)
    }
    @ViewBuilder private func neoFactColumns(_ p: FinamiHomePalette) -> some View {
        if active(.budget) {
            NavigationLink { Budgets() } label: {
                if hidden(.budget) { factColumn("Доступно сьогодні", "••••", nil, p) }
                else if let limit = s.dailyLimit(today) { factColumn("Доступно сьогодні", finamiExactMoney(limit.left), "з " + finamiShortMoney(limit.limit), p) }
                else { factColumn("Доступно сьогодні", "—", "бюджет не задано", p) }
            }.accessibilityIdentifier("qa.studio.fact.budget")
        } else {
            let flow = homeFlow()
            let average = dailyAverage(flow.expense)
            factColumn("На день", flow.masked ? "••••" : average.map { finamiShortMoney($0) } ?? "—", "у середньому", p)
                .accessibilityIdentifier("qa.studio.fact.average")
        }
        // C1: the Operations tab opens filtered by the same account, so the count matches its list.
        Button { shell.selectTab(1) } label: { factColumn("Операцій", "\(scopedCount)", "цього місяця", p) }
            .accessibilityIdentifier("qa.studio.fact.count")
        // The forecast is for all accounts, so it is left out while one account is chosen.
        if focusAccount == nil, active(.forecast), let month {
            NavigationLink { FinamiPlanningView() } label: {
                if hidden(.forecast) { factColumn("Прогноз", "••••", "на кінець місяця", p) }
                else {
                    FinamiTimelineLoader(month: month) { timeline in
                        if !timeline.updating, let plan = timeline.plan, plan.isComplete { factColumn("Прогноз", finamiShortMoney(plan.closing), "на кінець місяця", p) }
                        else { factColumn("Прогноз", "…", timeline.updating ? "розрахунок" : "недоступний", p) }
                    }
                }
            }.accessibilityIdentifier("qa.studio.fact.forecast")
        }
    }
    /// B · facts in one card of up to three columns; a column per row at accessibility sizes.
    @ViewBuilder private func neoFacts(_ p: FinamiHomePalette) -> some View {
        FinamiStudioCard(palette: p) {
            if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 10) { neoFactColumns(p) } }
            else { HStack(alignment: .top, spacing: 10) { neoFactColumns(p) } }
        }.buttonStyle(.plain)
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
            // The forecast now lives in the hero line under the total, and the month tiles follow the hero.
            capital(p); monthFlow(p); quick(p); payments(p); accounts(p); recent(p); budget(p); ivoryLinks(p)
        case .nordicSlate: // A · Синій: the card stack right after the shortcuts
            capital(p); monthFlow(p); quick(p); accounts(p); payments(p); recent(p); budget(p)
        case .metroGlass: // A · Скло: the card stack above the figure
            accounts(p); capital(p); monthFlow(p); quick(p); payments(p); recent(p); budget(p)
        case .inkBalance: // A · Монохром: the journal comes first
            capital(p); monthFlow(p); recent(p); payments(p); accounts(p); quick(p); budget(p)
        // B «Необанк»: one structure in four colours, so a change of style never moves the blocks.
        case .studioOrbit: neoHome(p) // B · Нічний
        case .studioPulse: neoHome(p) // B · Корал
        case .studioAtlas: neoHome(p) // B · Ліс
        case .studioPrism: neoHome(p) // B · Бурштин
        default: capital(p); quick(p); recent(p)
        }
    }
    /// Скло: a soft wash from the tinted fill into the page colour; every other style keeps its flat background.
    @ViewBuilder private func backdrop(_ p: FinamiHomePalette) -> some View {
        if design == .metroGlass {
            LinearGradient(colors: [p.fill(1).color, p.background], startPoint: .top, endPoint: .center)
        } else {
            p.background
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
                        Text((ReminderScheduler.nextDate(reminder) ?? reminder.date).formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(p.muted)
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
                            filterChips(p)
                            introduction(p)
                            layout(p)
                            if s.db.preferences?.qualityQuickActions != false { actionQueue(p) }
                            if active(.review) { FinamiAttentionLink(color: accent) }
                            if !otherItems.isEmpty { FinamiConceptDashboard(design: design, pro: false, date: today, items: otherItems.filter { $0.kind != .reminders }) }
                            reminderAccess(p)
                        }.padding(.horizontal, 14).padding(.vertical, 8).padding(.bottom, 8)
                    }.accessibilityIdentifier("qa.studio.scroll")
                }.foregroundStyle(p.ink).background(backdrop(p).ignoresSafeArea())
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
