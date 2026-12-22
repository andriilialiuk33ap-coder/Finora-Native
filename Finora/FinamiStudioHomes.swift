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
    /// The block whose settings were opened from its long-press menu.
    @State private var blockSettings: DashboardKind?
    /// 2026-12-10 (approved mock-up): «Змінити головну» — a minus on every block hides it, a plus brings it back.
    /// Transient: it ends with «Готово» or when the page goes away.
    @State private var editing = false
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    private var privateTotals: Bool { s.privacyPolicy.masksAggregates }
    private var charts: Bool { s.db.preferences?.noCharts == false }
    private var compact: Bool { s.db.preferences?.designDashboard == "compact" || s.db.preferences?.modernCompactSpacing != false }
    private var showIncome: Bool { s.db.preferences?.showIncome == true }
    private var showExpenses: Bool { s.db.preferences?.showExpenses != false }
    private var collapsed: Set<String> { Set(s.db.preferences?.collapsedDashboard ?? []) }
    private func active(_ kind: DashboardKind) -> Bool { items.contains { $0.kind == kind && $0.enabled && !collapsed.contains($0.id) } }
    private func hidden(_ kind: DashboardKind) -> Bool { privateTotals || items.contains { $0.kind == kind && $0.hideAmounts == true } }
    // MARK: 2026-12-09 · 1D: three sizes and the long-press menu of a block (approved mock-up).
    // Each block's default size is the look it had before, so nothing moves until the owner picks another size.
    /// The sizes this home draws for a block; a block with one look offers none.
    private func sizes(_ kind: DashboardKind) -> [DashboardSize] {
        switch kind {
        // 2026-12-10 (owner's request): «Власні кошти» has no one-line «Компактний» look, which repeated the sum of «Рахунки»;
        // a stored «Компактний» shows «Середній». The block is switched off in «Блоки головної» or with «Прибрати з головної».
        case .ownFunds: return [.medium, .large]
        case .cashflow, .accounts, .obligations, .recent, .reminders: return DashboardSize.allCases
        case .budget: return neobank ? [] : DashboardSize.allCases // B shows the budget as a column of the facts card.
        case .attention: return [.small, .medium]
        case .subscriptions, .categories: return [.medium, .large] // 2026-12-10: three rows, or more
        default: return []
        }
    }
    /// The stored size, or «Середній» when the block has no such size here.
    private func size(_ kind: DashboardKind) -> DashboardSize {
        let stored = items.first { $0.kind == kind }?.size ?? .medium
        let choices = sizes(kind)
        return choices.isEmpty || choices.contains(stored) ? stored : .medium
    }
    /// «Прибрати з головної» only switches the block off; «Блоки головної» switches it on again with its settings.
    @ViewBuilder private func blockMenu(_ kind: DashboardKind) -> some View {
        let choices = sizes(kind)
        if !choices.isEmpty {
            Picker("Розмір", selection: Binding(get: { size(kind) }, set: { value in s.updateDashboardBlock(kind) { $0.size = value } })) {
                ForEach(choices, id: \.self) { Text($0.rawValue).tag($0) }
            }
        }
        if kind == .ownFunds {
            Picker("Головне число", selection: Binding(get: { storedHeroFigure }, set: { s.setHomeHeroFigure($0) })) {
                ForEach(FinamiHeroFigure.allCases) { Text($0.title).tag($0) }
            }
        }
        Button { blockSettings = kind } label: { Label("Налаштувати блок", systemImage: "slider.horizontal.3") }
        Button(role: .destructive) { s.updateDashboardBlock(kind) { $0.enabled = false } } label: { Label("Прибрати з головної", systemImage: "eye.slash") }
    }
    /// One block of the page: shown while it is switched on and not collapsed, with its long-press menu.
    @ViewBuilder private func block<Content: View>(_ kind: DashboardKind, when shown: Bool = true, @ViewBuilder _ content: () -> Content) -> some View {
        if shown && active(kind) {
            if editing {
                // In «Змінити головну» the block is a preview: its links do nothing and the minus hides it.
                VStack(alignment: .leading, spacing: compact ? 8 : 16, content: content)
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .overlay(alignment: .topLeading) { hideButton(kind) }
            } else {
                VStack(alignment: .leading, spacing: compact ? 8 : 16, content: content)
                    .contextMenu { blockMenu(kind) }
            }
        }
    }
    private func hideButton(_ kind: DashboardKind) -> some View {
        Button { hide(kind) } label: {
            Image(systemName: "minus.circle.fill").font(.title2).symbolRenderingMode(.palette).foregroundStyle(Color.white, Color.red)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).offset(x: -14, y: -14)
            .accessibilityLabel("Сховати: " + title(kind)).accessibilityIdentifier("qa.studio.edit.hide." + kind.rawValue)
    }
    private func title(_ kind: DashboardKind) -> String { kind == .ownFunds ? "Власні кошти сьогодні" : kind.title }
    private func hide(_ kind: DashboardKind) {
        guard let item = items.first(where: { $0.kind == kind }) else { return }
        s.setDashboardBlock(item.id, shown: false, clearCollapsed: false)
    }
    /// The blocks this page can show but does not: switched off, collapsed, or «Без головного числа». Retired ones never.
    private var hiddenBlocks: [DashboardItem] {
        DashboardItem.merged(s.db.dashboard).filter { item in
            !DashboardItem.retiredOnStudio.contains(item.kind)
                && (!item.enabled || collapsed.contains(item.id) || (item.kind == .ownFunds && focusAccount == nil && storedHeroFigure == .hidden))
        }
    }
    private func show(_ item: DashboardItem) {
        if item.kind == .ownFunds && storedHeroFigure == .hidden { s.setHomeHeroFigure(.ownFunds) }
        if !item.enabled || collapsed.contains(item.id) { s.setDashboardBlock(item.id, shown: true, clearCollapsed: true) }
    }
    /// The bottom of «Змінити головну»: the hidden blocks with a plus, the other blocks with a minus, then order and settings.
    private func editPanel(_ p: FinamiHomePalette) -> some View {
        // ChatGPT's stage 4 (taken 2026-12-21): blocks drawn inside the facts card or the hero have no minus of their own.
        let shared = Set(otherItems.map(\.id))
        let others = DashboardItem.studioOrder(items, collapsed: collapsed).filter {
            shared.contains($0.id) || $0.kind == .review || $0.kind == .forecast || (neobank && $0.kind == .budget)
        }
        let hiddenList = hiddenBlocks
        return VStack(alignment: .leading, spacing: compact ? 8 : 16) {
            if !others.isEmpty {
                FinamiStudioCard(palette: p) {
                    heading("Інші блоки", p)
                    ForEach(others) { item in
                        HStack(spacing: 10) {
                            Button { s.setDashboardBlock(item.id, shown: false, clearCollapsed: false) } label: {
                                Image(systemName: "minus.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(Color.white, Color.red).frame(width: 44, height: 44)
                            }.buttonStyle(.plain).accessibilityLabel("Сховати: " + title(item.kind)).accessibilityIdentifier("qa.studio.edit.hide." + item.id)
                            Label(title(item.kind), systemImage: item.kind.icon).font(.subheadline)
                            Spacer(minLength: 0)
                        }.frame(minHeight: 44)
                    }
                }
            }
            FinamiStudioCard(palette: p) {
                heading("Приховані", p)
                if hiddenList.isEmpty { Text("Усі блоки на головній").font(.subheadline).foregroundStyle(p.muted) }
                ForEach(hiddenList) { item in
                    Button { show(item) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(Color.white, Color.finamiPositive).frame(width: 44, height: 44)
                            Label(title(item.kind), systemImage: item.kind.icon).font(.subheadline)
                            Spacer(minLength: 0)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Показати: " + title(item.kind)).accessibilityIdentifier("qa.studio.edit.show." + item.id)
                }
            }
            FinamiStudioCard(palette: p) {
                NavigationLink { FinamiOrderEditor(target: .dashboard, closeButton: false) } label: { Label("Порядок блоків", systemImage: "arrow.up.arrow.down").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
                    .accessibilityIdentifier("qa.studio.edit.order")
                Divider()
                NavigationLink { DashboardSettings() } label: { Label("Розміри й налаштування блоків", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
                    .accessibilityIdentifier("qa.studio.edit.settings")
            }.buttonStyle(.plain)
        }
    }
    /// «Компактний»: one line with the name and the main figure.
    private func compactRow(_ title: String, _ value: String, icon: String, _ p: FinamiHomePalette, note: String? = nil, chevron: Bool = false) -> some View {
        FinamiStudioCard(palette: p) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.subheadline).foregroundStyle(accent).frame(width: 22).accessibilityHidden(true)
                Text(title).font(.subheadline).foregroundStyle(p.muted).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                Spacer(minLength: 6)
                if let note { Text(note).font(.caption).foregroundStyle(p.muted).lineLimit(1) }
                moneyText(value, font: .subheadline.weight(.semibold))
                if chevron { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(p.muted).accessibilityHidden(true) }
            }.frame(minHeight: 32).contentShape(Rectangle())
        }
    }
    private func percentText(_ change: Double) -> String {
        (change > 0 ? "+" : "") + change.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "uk_UA")))
    }
    private var month: FinamiHomeMonth? { FinamiHomeMonth(today) }
    private var actual: [Operation] { guard let month else { return [] }; return s.month(today).filter { $0.date < month.tomorrow } }
    // C1 · H1: Home always shows the current month. Only the account is shared with Operations and Reports.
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
    private var customKinds: Set<DashboardKind> { [.ownFunds, .cashflow, .forecast, .budget, .accounts, .recent, .obligations, .review, .reminders, .attention, .subscriptions, .categories] }
    private func customizesPayment(_ item: DashboardItem) -> Bool {
        item.kind == .obligations && (item.showPaymentNames != nil || item.showPaymentDate != nil || item.showPaymentTotal != nil || item.showPaymentImage != nil || item.showPaymentRemaining != nil || s.db.preferences?.designUpcomingFields != nil || s.db.preferences?.designUpcomingCount != nil)
    }
    private var otherItems: [DashboardItem] {
        // The other enabled blocks and user-specified payment options.
        // 2026-12-10 (owner's request): a collapsed block is hidden here instead of drawn as a row,
        // and the blocks retired from the Studio homes are left out.
        DashboardItem.studioOthers(items, collapsed: collapsed, drawnByStudio: customKinds, customized: customizesPayment)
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
        today.formatted(.finamiDate.weekday(.wide).day().month(.wide).locale(Locale(identifier: "uk_UA")))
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
                    Text("Головна").font(.system(.largeTitle, design: design.font).weight(.bold))
                        .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                }
            }
            // The style name is no longer printed on the page; the identifier stays for the UI tests.
            .accessibilityElement(children: .contain).accessibilityIdentifier("qa.studio.blueprint." + design.rawValue)
            Spacer(minLength: 4)
            if editing {
                Button("Готово") { editing = false }.font(.headline).frame(minWidth: 44, minHeight: 44).accessibilityIdentifier("qa.studio.edit.done")
            } else {
                // Both interfaces add from the round button in the middle of the bottom menu, so «Рахунки» takes this place.
                Button { shell.selectTab(2) } label: { headerButton("wallet.pass", p) }
                    .buttonStyle(.plain).accessibilityLabel("Рахунки").accessibilityIdentifier("qa.studio.accounts.open")
                FinamiHideAmountsButton()
                FinamiSignatureMenu(editHome: { editing = true })
            }
        }.padding(.horizontal, 16).padding(.top, neobank ? 4 : 2).frame(minHeight: neobank ? 52 : 64).foregroundStyle(p.ink)
    }
    /// 9: «Власні кошти» sums account balances, so a hidden subscription no longer hides it (masksBalanceTotals).
    private var ownTotalHidden: Bool { s.privacyPolicy.masksBalanceTotals || items.contains { $0.kind == .ownFunds && $0.hideAmounts == true } }
    private var capitalValue: String {
        if ownTotalHidden { return "••••" }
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
    /// 4: operations dated after today, which the figure above leaves out. Their sum follows the figure's own privacy.
    private var plannedLine: String? {
        if let item = focusAccount { return s.plannedText(s.plannedAfterToday(item, now: today), masked: hidden(.ownFunds) || s.accountMasked(item.id) || item.hideAmounts == true, code: item.code) }
        return s.plannedText(s.plannedOwnTotal(now: today), masked: ownTotalHidden)
    }
    /// 2026-12-10 (owner's request): the main figure can show something else or nothing. A chosen account keeps its own figure.
    private var storedHeroFigure: FinamiHeroFigure { FinamiHeroFigure.stored(s.db.preferences?.homeHeroFigure) }
    private var heroFigure: FinamiHeroFigure { focusAccount == nil ? storedHeroFigure : .ownFunds }
    private var heroTitle: String {
        if let item = focusAccount { return accountHero(item).title }
        switch heroFigure {
        case .ownFunds: return neobank ? "Власні кошти" : "Власні кошти сьогодні"
        case .monthExpense: return "Витрати · " + finamiMonthName(today)
        default: return heroFigure.title
        }
    }
    private var heroValue: String {
        if let item = focusAccount { return accountHero(item).value }
        switch heroFigure {
        case .monthExpense:
            let flow = homeFlow()
            return flow.masked ? "••••" : finamiExactMoney(flow.expense)
        case .budgetToday:
            if hidden(.budget) { return "••••" }
            return s.dailyLimit(today).map { finamiExactMoney($0.left) } ?? "Бюджет не задано"
        case .ownFunds, .forecast, .hidden: return capitalValue
        }
    }
    /// The forecast is worked out in the background, so it has its own loader; it follows the forecast block's privacy.
    @ViewBuilder private func forecastHeroValue() -> some View {
        if hidden(.forecast) { moneyText("••••", font: heroFont).accessibilityIdentifier("qa.home.total") }
        else if let month {
            FinamiTimelineLoader(month: month) { timeline in
                let plan = timeline.updating ? nil : timeline.plan
                let text = plan.flatMap { $0.isComplete ? finamiShortMoney($0.closing) : nil } ?? "—"
                moneyText(text, font: heroFont).accessibilityIdentifier("qa.home.total")
            }
        } else { moneyText("—", font: heroFont) }
    }
    /// «Великий» adds the month line (days, forecast, bar) under the figure; «Середній» shows the figure alone.
    private func heroContents(_ p: FinamiHomePalette, quiet: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(heroTitle).font(.subheadline.weight(neobank ? .regular : .medium)).foregroundStyle(quiet)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            if heroFigure == .forecast { forecastHeroValue() }
            else { moneyText(heroValue, font: heroFont).accessibilityIdentifier("qa.home.total") }
            if heroFigure == .ownFunds, let planned = plannedLine {
                Text(planned).font(.footnote).monospacedDigit().foregroundStyle(quiet).accessibilityIdentifier("qa.home.planned")
            }
            if heroFigure == .ownFunds, focusAccount == nil, let minus = s.otherMinusText(masked: ownTotalHidden) {
                Text(minus).font(.footnote).monospacedDigit().foregroundStyle(quiet).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("qa.home.minus")
            }
            if size(.ownFunds) == .large { monthLine(p, quiet: quiet).padding(.top, 4) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func capital(_ p: FinamiHomePalette) -> some View {
        block(.ownFunds, when: heroFigure != .hidden) {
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
    /// 2026-12-10 (owner's request): a block removed on purpose is not nagged about; the offer shows only when the page
    /// has none of its main blocks left.
    @ViewBuilder private func introduction(_ p: FinamiHomePalette) -> some View {
        if ![DashboardKind.ownFunds, .cashflow, .accounts, .obligations, .recent].contains(where: active) {
            VStack(alignment: .leading, spacing: 4) {
                NavigationLink { DashboardSettings() } label: {
                    Label("Налаштувати показники", systemImage: "slider.horizontal.3").font(.subheadline).foregroundStyle(accent).frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.configure")
                Button("Увімкнути основні показники") { s.enableStudioIndicators() }.font(.subheadline.weight(.medium)).frame(minHeight: 44).accessibilityIdentifier("qa.studio.enableIndicators")
                Text("Вмикає блоки без зміни прихованих сум або фінансових даних.").font(.caption).foregroundStyle(p.muted)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
        }
    }
    /// Step 5 · F: shortcuts under the title. It shows no amount.
    /// C1 · H1: the accounts capsule chooses the account shared by Home, Operations and Reports.
    /// 2026-12-09: the month capsule that opened Reports was removed at the owner's request.
    private func filterChips(_ p: FinamiHomePalette) -> some View {
        let chosen = focusAccount
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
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
    // 2026-12-10 (owner): the «Рахунки · Операції · Майбутні платежі» card of «Класичний» was removed; the same
    // places are in the bottom menu, the «Рахунки» button at the top and «Майбутні платежі».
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
                Text(percentText(change))
                    .font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
                    .padding(.horizontal, 7).padding(.vertical, 2).background(tint.opacity(0.14), in: Capsule())
                    .accessibilityLabel("Зміна до минулого місяця")
            }
        }.accessibilityElement(children: .combine)
    }
    /// Step 3 · D: «Витрати» and «Доходи» as two tiles under the main figure, each with its change.
    /// 1D: «Компактний» is one line (expenses, or income when expenses are off), «Великий» adds the average per day.
    @ViewBuilder private func monthFlow(_ p: FinamiHomePalette) -> some View {
        block(.cashflow, when: showIncome || showExpenses) {
            // C1: all accounts, or the shared account counted as in Reports.
            let flow = homeFlow()
            if size(.cashflow) == .small {
                let change = showExpenses ? flow.expenseChange : flow.incomeChange
                NavigationLink { FinamiPlanningView() } label: {
                    compactRow(showExpenses ? "Витрати" : "Доходи", flow.masked ? "••••" : finamiShortMoney(showExpenses ? flow.expense : flow.income),
                               icon: showExpenses ? "arrow.up.right" : "arrow.down.left", p,
                               note: flow.masked ? nil : change.map { percentText($0) }, chevron: true)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.cashflow")
            } else {
                let tiles = Group {
                    if showExpenses { flowTile("Витрати", icon: "arrow.up.right", amount: flow.expense, change: flow.expenseChange, riseIsGood: false, masked: flow.masked, p) }
                    if showIncome { flowTile("Доходи", icon: "arrow.down.left", amount: flow.income, change: flow.incomeChange, riseIsGood: true, masked: flow.masked, p) }
                }
                NavigationLink { FinamiPlanningView() } label: {
                    if typeSize.isAccessibilitySize { VStack(spacing: 8) { tiles } }
                    else { HStack(alignment: .top, spacing: 8) { tiles }.fixedSize(horizontal: false, vertical: true) }
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.cashflow")
                if size(.cashflow) == .large, showExpenses {
                    compactRow("У середньому за день", flow.masked ? "••••" : dailyAverage(flow.expense).map { finamiShortMoney($0) } ?? "—", icon: "calendar", p)
                }
            }
        }
    }
    /// 1D: «Компактний» is the amount left today, «Великий» adds today's expense and the month budget.
    @ViewBuilder private func budget(_ p: FinamiHomePalette) -> some View {
        block(.budget) {
            if size(.budget) == .small {
                NavigationLink { Budgets() } label: {
                    compactRow("Доступно сьогодні", hidden(.budget) ? "••••" : s.dailyLimit(today).map { finamiExactMoney($0.left) } ?? "задати бюджет", icon: "target", p, chevron: true)
                }.buttonStyle(.plain)
            } else if !hidden(.budget) && s.dailyLimit(today) == nil {
                // 2026-12-10 (approved mock-up): no budget yet is an invitation, not an empty card.
                NavigationLink { Budgets() } label: {
                    FinamiStudioCard(palette: p) {
                        HStack(spacing: 10) {
                            Image(systemName: "target").font(.body.weight(.medium)).foregroundStyle(accent).frame(width: 28).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Задати бюджет").font(.subheadline.weight(.semibold))
                                Text("і бачити, скільки можна витратити сьогодні").font(.caption).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(p.muted).accessibilityHidden(true)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.budget.set")
            } else {
            FinamiStudioCard(palette: p, filled: design == .studioPulse) {
                NavigationLink { Budgets() } label: { HStack { Text("Доступно сьогодні за бюджетом").font(.subheadline.weight(.semibold)); Spacer(minLength: 4); Image(systemName: "chevron.right").font(.caption) }.frame(minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                if hidden(.budget) { moneyText("••••", font: .title2.bold()) }
                else if let limit = s.dailyLimit(today) {
                    moneyText(finamiExactMoney(limit.left), font: design == .studioPulse ? .system(.largeTitle, design: .rounded).weight(.bold) : .title2.bold())
                    if charts { ProgressView(value: limit.spentFraction).tint(accent).scaleEffect(x: 1, y: design == .studioPulse ? 2 : 1).padding(.vertical, design == .studioPulse ? 6 : 0) }
                    Text("Ліміт дня: " + finamiShortMoney(limit.limit)).font(.caption)
                    if size(.budget) == .large {
                        Divider()
                        HStack { Text(limit.returnedToday > 0 ? "Повернено сьогодні" : "Витрачено сьогодні").font(.caption); Spacer(minLength: 6); Text(finamiShortMoney(abs(limit.spentToday))).font(.caption.weight(.semibold)).monospacedDigit() }
                        HStack { Text("Бюджет місяця").font(.caption); Spacer(minLength: 6); Text(finamiShortMoney(limit.budget)).font(.caption.weight(.semibold)).monospacedDigit() }
                    }
                } else { Text("Бюджет не задано").font(.caption) }
            }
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
    /// The sum shown by the compact accounts row: the own funds, hidden with this block, the own funds block or any private account.
    private var accountsTotal: String {
        if hidden(.accounts) || hidden(.ownFunds) || s.homeAccounts.contains(where: accountPrivate) { return "••••" }
        return capitalValue
    }
    /// 1D: «Компактний» is one line, «Середній» the stack of up to four cards as before, «Великий» up to eight.
    @ViewBuilder private func accounts(_ p: FinamiHomePalette) -> some View {
        block(.accounts) {
            let rows = Array(s.homeAccounts.prefix(size(.accounts) == .large ? 8 : 4))
            if size(.accounts) == .small {
                Button { shell.selectTab(2) } label: {
                    compactRow("Рахунки · \(s.homeAccounts.count)", accountsTotal, icon: "wallet.pass", p, chevron: true)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.accounts.compact")
            } else {
            HStack { heading("Рахунки", p); Spacer(); Button("Усі") { shell.selectTab(2) }.font(.subheadline).frame(minHeight: 44) }
            if rows.isEmpty { Text("Немає рахунків").foregroundStyle(p.muted) }
            else if accountsAsList {
                FinamiStudioCard(palette: p) { ForEach(rows) { item in accountLine(item,p); if item.id != rows.last?.id { Divider() } } }
            } else {
                FinamiWalletStack(accounts: rows, figure: { item in s.accountFigure(item, masked: hidden(.accounts)) }, masked: hidden(.accounts), open: { account = $0 })
            }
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
        let activeReminders = s.reminderNextDates(now: now).values.filter { $0 >= now }.count
        return SyncTelemetrySummary(
            pendingCaptureCount: s.attentionCount,
            upcomingPaymentsCount: s.upcomingPayments.count,
            activeRemindersCount: activeReminders
        )
    }
    /// «Компактний» for the operations: today's count and today's sum, masked like any sum of records.
    private func recentCompact(_ p: FinamiHomePalette) -> some View {
        let rows = actual.filter { Calendar.current.isDate($0.date, inSameDayAs: today) }
        return Button { shell.selectTab(1) } label: {
            compactRow("Операції сьогодні · \(rows.count)", rows.isEmpty ? "—" : daySum(rows), icon: "list.bullet.rectangle", p, chevron: true)
        }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.recent.compact")
    }
    /// 1D: «Середній» shows two operations, «Великий» the list as before.
    @ViewBuilder private func recent(_ p: FinamiHomePalette) -> some View {
        block(.recent) {
            if size(.recent) == .small { recentCompact(p) } else {
            let all = FinamiDashboardMetrics(operations: actual).recent
            let rows = size(.recent) == .medium ? Array(all.prefix(2)) : all
            let telemetryRows = s.db.preferences?.designDashboard == "analytics"
            FinamiStudioCard(palette: p) {
                HStack { heading("Останні операції", p); Spacer(); Button("Усі") { shell.selectTab(1) }.font(.subheadline).frame(minHeight: 44) }
                if rows.isEmpty { Text("Операцій ще немає").foregroundStyle(p.muted) }
                ForEach(rows) { row in
                    Button { edit = .saved(row) } label: {
                        VStack(alignment: .leading, spacing: telemetryRows ? 2 : 0) {
                            FinamiConceptJournalRow(operation: row, design: design, pro: false, studio: true).environment(\.finamiMask, hidden(.recent)).frame(minHeight: 48).contentShape(Rectangle())
                            if telemetryRows && !hidden(.recent) && !s.operationAmountsMasked(row) {
                                Text("\(s.accountName(row.account)) · \(row.date.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))))")
                                    .font(.caption2).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }.buttonStyle(.plain)
                    if row.id != rows.last?.id { Divider() }
                }
            }
            }
        }
    }
    /// 1D: «Компактний» is the count and the nearest date, «Середній» two payments, «Великий» the list as before.
    @ViewBuilder private func payments(_ p: FinamiHomePalette) -> some View {
        block(.obligations, when: !items.contains(where: customizesPayment)) {
            let upcoming = s.upcomingPayments
            if size(.obligations) == .small {
                NavigationLink { FinamiCommitmentsView() } label: {
                    compactRow("Платежі · \(upcoming.count)", upcoming.min(by: { $0.date < $1.date }).map { "найближчий " + $0.date.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))) } ?? "немає",
                               icon: "calendar.badge.clock", p, chevron: true)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.payments.compact")
            } else {
            let rows = Array(upcoming.prefix(size(.obligations) == .medium ? 2 : s.db.preferences?.designDashboard == "analytics" ? 5 : 3))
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
    }
    // MARK: 2026-12-10 · approved mock-up: subscriptions and categories drawn by the Studio home itself.
    /// Subscriptions with their logo (or a letter tile), «через N днів» and the monthly sum when it can be shown honestly.
    @ViewBuilder private func subscriptionsBlock(_ p: FinamiHomePalette) -> some View {
        block(.subscriptions) {
            let all = s.upcomingPayments.filter(\.subscription)
            let item = items.first { $0.kind == .subscriptions }
            let rows = Array(all.prefix(max(1, min(20, item?.categoryCount ?? (size(.subscriptions) == .large ? 6 : 3)))))
            let blockHidden = hidden(.subscriptions)
            // A hidden subscription or another currency leaves the sum out, so no price follows from it.
            let monthly = blockHidden ? nil : SubscriptionRecord.monthlyUAH(s.db.subscriptions ?? [], hidden: Set(s.db.preferences?.designHiddenSubscriptions ?? []))
            FinamiStudioCard(palette: p) {
                HStack(spacing: 6) {
                    heading("Підписки", p)
                    if let monthly, monthly > 0 { Text(finamiShortMoney(monthly) + " на місяць").font(.caption).foregroundStyle(p.muted).lineLimit(1).minimumScaleFactor(0.8) }
                    Spacer(minLength: 4)
                    NavigationLink("Усі") { SubscriptionsView() }.font(.subheadline).frame(minHeight: 44).accessibilityIdentifier("qa.studio.subscriptions.all")
                }
                if all.isEmpty { Text("Немає активних підписок").foregroundStyle(p.muted) }
                ForEach(rows) { row in
                    let hide = blockHidden || s.paymentMasked(row.id)
                    Button { payment = row } label: {
                        HStack(spacing: 10) {
                            FinamiSubscriptionTile(id: row.id, name: row.name, tint: accent, side: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name).font(.subheadline.weight(.medium)).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                                // As on the approved mock-up: «через 6 днів · 16 груд.».
                                Text(finamiDaysUntilText(row.date, now: today) + " · " + row.date.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))).font(.caption).foregroundStyle(row.overdue ? Color.finamiWarning : p.muted)
                            }
                            Spacer(minLength: 6)
                            moneyText(hide ? "••••" : s.visibleMoney(row.amount, row.currency), font: .subheadline.weight(.semibold))
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.subscription." + row.id)
                    if row.id != rows.last?.id { Divider() }
                }
            }
        }
    }
    /// The largest expense categories of the month, with the share and a bar against the largest one.
    @ViewBuilder private func categoriesBlock(_ p: FinamiHomePalette) -> some View {
        block(.categories) {
            let item = items.first { $0.kind == .categories }
            let blockHidden = hidden(.categories)
            // Even the order of the categories would reveal something about hidden amounts.
            let groups = blockHidden ? [] : FinamiDashboardMetrics(operations: actual).categories.filter { item?.categorySelection?.contains($0.key) ?? true }
            let visible = Array(groups.prefix(max(1, min(30, item?.categoryCount ?? (size(.categories) == .large ? 6 : 3)))))
            let total = groups.reduce(Int64(0)) { $0 &+ max(0, $1.value) }
            let largest = max(Int64(1), visible.first?.value ?? 1)
            FinamiStudioCard(palette: p) {
                HStack {
                    heading("Категорії витрат", p); Spacer()
                    NavigationLink("Звіт") { if s.privateAmounts { FinamiPrivacyNotice() } else { Reports() } }.font(.subheadline).frame(minHeight: 44)
                }
                if blockHidden { Text(finamiHiddenCategoriesText).font(.caption).foregroundStyle(p.muted) }
                else if visible.isEmpty { Text("Немає витрат цього місяця").foregroundStyle(p.muted) }
                ForEach(visible.indices, id: \.self) { index in
                    let entry = visible[index]
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(entry.key).font(.subheadline).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                            Spacer(minLength: 6)
                            moneyText(finamiShortMoney(entry.value), font: .subheadline.weight(.semibold))
                            if total > 0 {
                                Text((Double(max(0, entry.value)) / Double(total)).formatted(.percent.precision(.fractionLength(0)))).font(.caption).monospacedDigit().foregroundStyle(p.muted)
                            }
                        }
                        if charts {
                            ProgressView(value: min(1, max(0, Double(entry.value) / Double(largest)))).tint(FinamiDesignCategoryChart.categoryColor(at: index)).accessibilityHidden(true)
                        }
                    }.padding(.vertical, 2).accessibilityElement(children: .combine)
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
    /// 1D: «Компактний» is the inbox count in one line; «Середній» the card as before.
    @ViewBuilder private func attention(_ p: FinamiHomePalette) -> some View {
        block(.attention) {
            if size(.attention) == .small {
                NavigationLink { FinamiReportReviewList(ids: [], account: nil, maskAmounts: hidden(.attention) || hidden(.review), inboxOnly: true) } label: {
                    compactRow("Потребує уваги", hidden(.attention) || hidden(.review) ? "••••" : String(s.attentionCount), icon: "exclamationmark.circle", p, chevron: true)
                }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.queue.compact")
            } else { actionQueue(p) }
        }
    }
    private func actionQueue(_ p: FinamiHomePalette) -> some View {
        let summary = syncTelemetry
        return FinamiStudioCard(palette: p) {
            heading(activeParadigm == .studioProTelemetry ? "Фінансовий центр" : "Потребує уваги", p)
            NavigationLink {
                FinamiReportReviewList(ids: [], account: nil, maskAmounts: hidden(.attention) || hidden(.review), inboxOnly: true)
            } label: { queueLabel("Вхідні операції", icon: "tray.and.arrow.down", count: summary.pendingCaptureCount, masked: hidden(.attention) || hidden(.review), p) }
                .accessibilityIdentifier("qa.studio.queue.inbox")
            Divider()
            NavigationLink { FinamiCommitmentsView() } label: {
                queueLabel("Майбутні платежі", icon: "calendar.badge.clock", count: summary.upcomingPaymentsCount, masked: hidden(.attention) || hidden(.obligations), p)
            }.accessibilityIdentifier("qa.studio.queue.payments")
            Divider()
            NavigationLink { ReminderList() } label: {
                queueLabel("Нагадування", icon: "bell", count: summary.activeRemindersCount, masked: hidden(.attention) || hidden(.reminders), p)
            }.accessibilityIdentifier("qa.studio.queue.reminders")
        }.buttonStyle(.plain)
    }
    /// 2026-12-09: the row «Додати · Переказ · Звірка · Ще» was removed at the owner's request
    /// (adding stays on the round button of the bottom menu). The layouts keep their order without it.
    @ViewBuilder private func quick(_ p: FinamiHomePalette) -> some View { EmptyView() }
    // MARK: B «Необанк»: balance, actions, short facts, the feed by day.
    @ViewBuilder private func neoHome(_ p: FinamiHomePalette) -> some View {
        capital(p); quick(p); accounts(p); monthFlow(p); neoFacts(p); payments(p); subscriptionsBlock(p); neoFeed(p); categoriesBlock(p)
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
        }.buttonStyle(.plain).allowsHitTesting(!editing).accessibilityHidden(editing)
    }
    /// The latest operations of the month up to today, newest first, grouped by calendar day.
    private func neoDays(_ limit: Int) -> [FinamiFeedDay] {
        let calendar = Calendar.current
        var groups: [FinamiFeedDay] = []
        for operation in actual.sorted(by: { $0.date > $1.date }).prefix(max(0, limit)) {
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
        return day.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA")))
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
    /// 1D: «Середній» shows the three latest operations, «Великий» eight as before.
    @ViewBuilder private func neoFeed(_ p: FinamiHomePalette) -> some View {
        block(.recent) {
            if size(.recent) == .small { recentCompact(p) } else {
            let days = neoDays(size(.recent) == .medium ? 3 : 8)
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
                            FinamiConceptJournalRow(operation: row, design: design, pro: false, studio: true).environment(\.finamiMask, hidden(.recent)).frame(minHeight: 48).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if row.id != group.rows.last?.id { Divider() }
                    }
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
            capital(p); monthFlow(p); quick(p); payments(p); subscriptionsBlock(p); accounts(p); recent(p); budget(p); categoriesBlock(p)
        case .nordicSlate: // A · Синій: the card stack right after the shortcuts
            capital(p); monthFlow(p); quick(p); accounts(p); payments(p); subscriptionsBlock(p); recent(p); budget(p); categoriesBlock(p)
        case .metroGlass: // A · Скло: the card stack above the figure
            accounts(p); capital(p); monthFlow(p); quick(p); payments(p); subscriptionsBlock(p); recent(p); budget(p); categoriesBlock(p)
        case .inkBalance: // A · Монохром: the journal comes first
            capital(p); monthFlow(p); recent(p); payments(p); subscriptionsBlock(p); accounts(p); quick(p); budget(p); categoriesBlock(p)
        // B «Необанк»: one structure in four colours, so a change of style never moves the blocks.
        case .studioOrbit: neoHome(p) // B · Нічний
        case .studioPulse: neoHome(p) // B · Корал
        case .studioAtlas: neoHome(p) // B · Ліс
        case .studioPrism: neoHome(p) // B · Бурштин
        default: capital(p); quick(p); recent(p)
        }
    }
    @ViewBuilder private func reviewLink() -> some View {
        if !editing && active(.review) && !active(.attention) { FinamiAttentionLink(color: accent) }
    }

    /// From ChatGPT's stage 2: keep the original first-launch composition. After customization, the editor
    /// and the home use the same stable IDs, including shared and customized tiles.
    @ViewBuilder private func orderedLayout(_ p: FinamiHomePalette) -> some View {
        let visible = DashboardItem.studioOrder(items, collapsed: collapsed)
        let shared = otherItems
        let sharedIDs = Set(shared.map(\.id))
        let facts = DashboardItem.studioFactsAnchor(visible, focused: focusAccount != nil)
        ForEach(visible) { item in
            if sharedIDs.contains(item.id) {
                if !editing {
                    FinamiConceptDashboard(design: design, pro: false, date: today,
                                           items: [item], paymentMaskScope: shared)
                }
            } else {
                orderedBlock(item.kind, p)
            }
            if neobank && item.kind == facts { neoFacts(p) }
        }
        if neobank && facts == nil { neoFacts(p) }
    }

    @ViewBuilder private func orderedBlock(_ kind: DashboardKind, _ p: FinamiHomePalette) -> some View {
        switch kind {
        case .ownFunds: capital(p)
        case .cashflow: monthFlow(p)
        case .accounts: accounts(p)
        case .recent:
            if neobank { neoFeed(p) } else { recent(p) }
        case .budget:
            if !neobank { budget(p) }
        case .obligations: payments(p)
        case .subscriptions: subscriptionsBlock(p)
        case .categories: categoriesBlock(p)
        case .attention: attention(p)
        case .review: reviewLink()
        case .reminders: reminders(p)
        default: EmptyView() // Forecast is embedded in the hero or the facts card.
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
    private var upcomingReminders: [(PersonalReminder, Date)] {
        let dates = s.reminderNextDates()
        return (s.db.reminders ?? []).compactMap { reminder -> (PersonalReminder, Date)? in
            guard let date = dates[reminder.id] else { return nil }
            return (reminder, date)
        }.sorted { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 < $1.1 }
    }
    /// 2026-12-10 (owner's request): a switched-off block is gone from the page, the reminders card included.
    /// Reminders stay reachable from «Потребує уваги» and «Ще».
    /// 1D: «Компактний» is the count and the next time, «Середній» three reminders as before, «Великий» five.
    /// R2 (2026-12-09): active reminders without a notification on this iPhone, as the last check found. Only a link; nothing is set here.
    @ViewBuilder private func missingNotifications(_ p: FinamiHomePalette) -> some View {
        let missing = s.remindersWithoutNotification
        if missing > 0 {
            NavigationLink { ReminderList() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.finamiWarning).accessibilityHidden(true)
                    Text("Сповіщення не встановлено: \(missing)").font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(p.muted).accessibilityHidden(true)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("qa.studio.reminders.missing")
        }
    }
    @ViewBuilder private func reminders(_ p: FinamiHomePalette) -> some View {
        if active(.reminders) {
            block(.reminders) {
                if size(.reminders) == .small {
                    missingNotifications(p)
                    let upcoming = upcomingReminders
                    NavigationLink { ReminderList() } label: {
                        compactRow("Нагадування · \(upcoming.count)", upcoming.first.map { $0.1.formatted(FinamiDateText.dayTime) } ?? "немає", icon: "bell", p, chevron: true)
                    }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.reminders.compact")
                } else { reminderAccess(p, limit: size(.reminders) == .large ? 5 : 3) }
            }
        }
    }
    /// What a reminder is for, by its link: a subscription, an installment or another payment; otherwise a bell.
    private func reminderIcon(_ reminder: PersonalReminder) -> String {
        guard let id = reminder.linkedID else { return "bell" }
        if (s.db.subscriptions ?? []).contains(where: { $0.id == id }) { return "repeat" }
        if let item = s.db.obligations.first(where: { $0.id == id }) { return item.kind == .installment ? "calendar.badge.clock" : "list.bullet.rectangle" }
        return "bell"
    }
    private func reminderAccess(_ p: FinamiHomePalette, limit: Int) -> some View {
        let upcoming = upcomingReminders
        // 2026-12-10 (approved mock-up): «+» and «Усі» in the title row, an icon by what the reminder is for,
        // «через N днів» on the right and the nearest one highlighted.
        let shown = Array(upcoming.prefix(max(0, limit)))
        return FinamiStudioCard(palette: p) {
            HStack(spacing: 6) {
                NavigationLink { ReminderList() } label: { heading("Нагадування", p) }.frame(minHeight: 44).accessibilityIdentifier("qa.studio.reminders.open")
                Spacer()
                NavigationLink { ReminderEditor(.new(PersonalReminder(date: Date().addingTimeInterval(3600)))) } label: { Image(systemName: "plus").font(.body.weight(.semibold)).frame(width: 44, height: 44) }.accessibilityLabel("Додати нагадування").accessibilityIdentifier("qa.studio.reminders.add")
                NavigationLink("Усі") { ReminderList() }.font(.subheadline).frame(minHeight: 44)
            }.buttonStyle(.plain)
            missingNotifications(p)
            if upcoming.isEmpty { Text("Немає майбутніх нагадувань").font(.caption).foregroundStyle(p.muted) }
            ForEach(shown.indices, id: \.self) { index in
                let entry = shown[index]
                let reminder = entry.0
                let first = reminder.id == shown.first?.0.id
                NavigationLink { ReminderEditor(.saved(reminder)) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: reminderIcon(reminder)).font(.subheadline.weight(.medium)).foregroundStyle(accent)
                            .frame(width: 34, height: 34).background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(reminder.hideDetails || s.privateAmounts ? "Нагадування" : reminder.title).font(.subheadline.weight(.medium)).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                            Text(entry.1.formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(p.muted)
                        }
                        Spacer(minLength: 6)
                        Text(finamiDaysUntilText(entry.1, now: today)).font(.caption.weight(first ? .semibold : .regular)).foregroundStyle(first ? accent : p.muted)
                    }.frame(minHeight: 44).padding(.horizontal, first ? 6 : 0).padding(.vertical, first ? 2 : 0)
                        .background(first ? accent.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
    var body: some View {
        Group {
            if let p = FinamiHomePalette.of(design, scheme) {
                VStack(spacing: 0) {
                    header(p)
                    ScrollView {
                        VStack(alignment: .leading, spacing: compact ? 8 : 16) {
                            if !editing { filterChips(p); introduction(p) }
                            // ChatGPT's stage 2 (Д1–Д2): once the person has arranged the blocks, every style follows that order.
                            if s.db.dashboard != nil {
                                orderedLayout(p)
                            } else {
                                layout(p)
                                // 2026-12-09: «Потребує уваги» is an ordinary block, switched on and off in «Блоки головної».
                                attention(p)
                                // 2026-12-10 (approved mock-up): the card already counts the inbox, so the separate
                                // «Потребують уточнення» line shows only when that card is off.
                                reviewLink()
                                if !editing && !otherItems.isEmpty { FinamiConceptDashboard(design: design, pro: false, date: today, items: otherItems.filter { $0.kind != .reminders }) }
                                reminders(p)
                            }
                            if editing { editPanel(p) }
                        }.padding(.horizontal, 14).padding(.vertical, 8).padding(.bottom, 8)
                    }.accessibilityIdentifier("qa.studio.scroll")
                }.foregroundStyle(p.ink).background(backdrop(p).ignoresSafeArea())
            }
        }.modifier(FinamiTodayModifier(today: $today))
            .onDisappear { editing = false }
            .sheet(item: $edit) { OpEditor($0) }
            .sheet(item: $blockSettings) { kind in FinamiBlockSettings(id: kind.rawValue).finamiInSheet { blockSettings = nil } }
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
    /// 2026-12-10: rows with coloured category and logo tiles, as on the redesigned home.
    private var lines: some View {
        VStack(spacing: 7) { ForEach(0..<3, id: \.self) { i in HStack(spacing: 5) { RoundedRectangle(cornerRadius: 4).fill([Color.orange, .green, .purple][i].opacity(0.85)).frame(width: 15, height: 15); Capsule().fill(palette.muted.opacity(0.50)).frame(width: CGFloat(32 + 4 * i), height: 4); Spacer(minLength: 0); Capsule().fill(palette.ink.opacity(0.7)).frame(width: 24, height: 4) } } }.padding(8).background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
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
