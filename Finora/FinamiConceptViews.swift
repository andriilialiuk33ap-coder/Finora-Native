import SwiftUI

private struct FinamiPanelFillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    // Panels side by side share the height of the taller one.
    var finamiPanelFill: Bool {
        get { self[FinamiPanelFillKey.self] }
        set { self[FinamiPanelFillKey.self] = newValue }
    }
}

// Presentation only. The existing Store remains the sole financial authority.
struct FinamiConceptPanel: ViewModifier {
    let design: FinamiDesign
    var hero = false
    var previewAccent: Color? = nil
    @EnvironmentObject private var s: Store
    @Environment(\.finamiPanelFill) private var fillsRow
    private var accent: Color { previewAccent ?? finamiResolvedAccent(s.db.preferences ?? .init()) }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var radius: CGFloat { s.db.preferences?.designRadius.map { CGFloat(FinamiDesignPolicy.radius($0)) } ?? (design.isStudio ? design.corner : design == .bentoFocus ? 18 : design.isOriginalNext ? design.corner : 23) }
    func body(content: Content) -> some View {
        content.padding(hero ? 20 : design.isStudio ? FinamiDesignPolicy.interfaceProfile(design.rawValue).panelPadding : design == .bentoFocus || design == .obsidianBlack ? 11 : 14)
            .frame(maxWidth: .infinity, maxHeight: fillsRow ? .infinity : nil, alignment: fillsRow ? .topLeading : .leading)
            .background {
                let shape = RoundedRectangle(cornerRadius: radius)
                if design.isStudio, let palette = FinamiHomePalette.of(design, scheme) {
                    shape.fill(palette.surface).overlay(alignment: .leading) {
                        if FinamiDesignPolicy.interfaceProfile(design.rawValue).rail {
                            Capsule().fill(accent).frame(width: 3).padding(.vertical, 12).accessibilityHidden(true).allowsHitTesting(false)
                        } else if !reduceTransparency && s.db.preferences?.designLowEffects != true && (design == .metroGlass || design == .studioOrbit || design == .studioPulse) {
                            shape.fill(LinearGradient(colors: [accent.opacity(0.10), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false)
                        }
                    }
                } else if design.isOriginalNext {
                    shape.fill(finamiDesignSurface(design, scheme: scheme))
                        .overlay {
                            if s.db.preferences?.designLowEffects != true && !reduceTransparency {
                                shape.fill(LinearGradient(colors: [accent.opacity(hero ? 0.22 : 0.055), accent.opacity(0.015)], startPoint: .topTrailing, endPoint: .bottomLeading))
                            }
                        }
                } else if hero && design == .finamiCrimson {
                    shape.fill(LinearGradient(colors: [Color.black.opacity(0.78), Color.black.opacity(0.48)], startPoint:.topLeading,endPoint:.bottomTrailing)).background { shape.fill(accent) }
                } else if design == .auroraGlass && !reduceTransparency {
                    shape.fill(.regularMaterial).overlay { shape.fill(LinearGradient(colors:[Color.cyan.opacity(0.10),Color.purple.opacity(0.13)],startPoint:.topLeading,endPoint:.bottomTrailing)) }
                } else { shape.fill(finamiDesignSurface(design,scheme:scheme)) }
            }
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(design.isStudio ? (FinamiHomePalette.of(design, scheme)?.line ?? accent.opacity(0.16)) : accent.opacity(hero ? 0.40 : 0.16),lineWidth:1).allowsHitTesting(false) }
    }
}

// The header and every row use the same widths. A width that depended on the amount moved the columns from row to row.
private enum FinamiJournalColumns {
    static let account: CGFloat = 80
    static let amount: CGFloat = 88
}

struct FinamiConceptJournalRow: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiMask) private var masked
    @Environment(\.dynamicTypeSize) private var typeSize
    let operation: Operation
    let design: FinamiDesign
    let pro: Bool
    /// 2026-12-10 (approved mock-up): the Studio homes show the category's emoji or symbol and one line «категорія · коли».
    var studio = false
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    private var amount: String {
        if masked || s.operationAmountsMasked(operation) { return "••••" }
        return (operation.kind == .transfer ? "" : operation.kind.incoming ? "+" : "−") + money(operation.amount)
    }
    private var categoryEmoji: String? { operation.kind == .expense ? finamiLeadingEmoji(operation.category) : nil }
    private var categoryName: String {
        guard let emoji = finamiLeadingEmoji(operation.category) else { return operation.category }
        let rest = operation.category.trimmingCharacters(in: .whitespaces).dropFirst(emoji.count).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? operation.category : rest
    }
    private var when: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(operation.date) { return operation.date.formatted(.finamiDate.hour().minute().locale(Locale(identifier: "uk_UA"))) }
        if calendar.isDateInYesterday(operation.date) { return "вчора" }
        return operation.date.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))
    }
    @ViewBuilder private var merchant: some View {
        if studio {
            HStack(spacing: 10) {
                FinamiBrandTile(name: operation.note, icon: finamiOperationIcon(operation), tint: operation.kind == .expense ? finamiCategoryTint(categoryName) : accent, side: 34, merchantsOnly: true, emoji: categoryEmoji)
                VStack(alignment: .leading, spacing: 2) {
                    Text(operation.note.isEmpty ? categoryName : finamiMerchantDisplay(operation.note)).font(.subheadline.weight(.medium)).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    Text(categoryName + " · " + when).font(.caption).foregroundStyle(.secondary).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        } else { legacyMerchant }
    }
    private var legacyMerchant: some View {
        HStack(spacing: 7) {
            FinamiBrandTile(name:operation.note,icon:finamiOperationIcon(operation),tint:accent,side:32,merchantsOnly:true)
            VStack(alignment:.leading,spacing:3) {
                Text(operation.note.isEmpty ? operation.category : finamiMerchantDisplay(operation.note)).font(.subheadline.weight(.semibold))
                Text(operation.date.formatted(.finamiDate.day().month(.abbreviated).hour().minute().locale(Locale(identifier:"uk_UA")))).font(.caption2).foregroundStyle(.secondary)
                if !pro || typeSize.isAccessibilitySize { Text(operation.category + " · " + s.accountName(operation.account)).font(.caption2).foregroundStyle(.secondary) }
                else { Text(operation.category).font(.caption2).foregroundStyle(.secondary) }
                if !pro { Text(operation.sourceLabel).font(.caption2).foregroundStyle(.secondary) }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private var amountLabel: some View {
        VStack(alignment:.trailing,spacing:3) {
            Text(amount).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(operation.kind.incoming && !masked && !s.operationAmountsMasked(operation) ? Color.finamiPositive : Color.primary).lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.65)
            if let n = operation.originalAmount, let code = operation.originalCurrency, code != "UAH" {
                Text(masked || s.operationAmountsMasked(operation) ? "••••" : s.visibleMoney(n,code)).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
    var body: some View {
        if pro && !typeSize.isAccessibilitySize && !design.isStudio {
            HStack(alignment:.center,spacing:6) {
                merchant
                VStack(alignment:.leading,spacing:4) {
                    Text(operation.displayKindTitle).font(.caption2.weight(.medium)).padding(4).background(accent.opacity(0.10),in:Capsule())
                    Text(s.accountName(operation.account)).font(.caption2).foregroundStyle(.secondary)
                }.frame(width:FinamiJournalColumns.account,alignment:.leading)
                amountLabel.frame(width:FinamiJournalColumns.amount,alignment:.trailing)
            }.frame(minHeight:52)
        } else if typeSize.isAccessibilitySize {
            VStack(alignment:.leading,spacing:6) { merchant; amountLabel }
        } else { HStack { merchant; amountLabel }.frame(minHeight:48) }
    }
}

// A separate dashboard composition, preserving the user's enabled blocks and their order.
struct FinamiConceptDashboard: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    let design: FinamiDesign
    let pro: Bool
    let date: Date
    let items: [DashboardItem]
    // A reordered home can embed a single tile. Retain the original sheet privacy scope.
    var paymentMaskScope: [DashboardItem]? = nil
    /// false: the new look embeds a block. It is drawn open and its title folds nothing, so the earlier homes' folded
    /// blocks stay their own (2026-12-21, found by ChatGPT). Hidden amounts stay shared.
    var collapsible = true
    @State private var edit: Operation?
    @State private var selectedAccount: Account?
    @State private var selectedPayment: FinamiPayment?
    @State private var accountVisibility = false
    @State private var privacy = false
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    private var metrics: FinamiDashboardMetrics { s.dashboardMetrics(date) }
    private var aggregateMasked: Bool { s.privacyPolicy.masksAggregates }
    private func masked(_ item: DashboardItem) -> Bool { aggregateMasked || item.hideAmounts == true }
    private func value(_ n: Int64, _ item: DashboardItem) -> String { masked(item) ? "••••" : s.displayed(n) }
    /// 6: «Власні кошти» without the USD rate says so instead of counting dollars as 0.
    private func ownValue(_ item: DashboardItem) -> String { !masked(item) && s.allTotalsNeedRate ? Store.needsRateText : value(s.totalOwnFunds, item) }
    private var collapsedIDs: Set<String> { collapsible ? Set(s.db.preferences?.collapsedDashboard ?? []) : [] }
    private func toggle(_ item: DashboardItem) {
        s.changeAppearance { p in var ids = Set(p.collapsedDashboard ?? []); if !ids.insert(item.id).inserted { ids.remove(item.id) }; p.collapsedDashboard = ids.sorted() }
    }
    private func headerTitle(_ item: DashboardItem, _ title: String, compact: Bool) -> some View {
        Group { if compact { Text(title).font(.subheadline.weight(.semibold)) } else { Label(title,systemImage:item.kind.icon).font(.headline) } }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func header(_ item: DashboardItem, _ title: String, compact: Bool = false) -> some View {
        HStack {
            if collapsible { Button { toggle(item) } label: { headerTitle(item, title, compact: compact) }.buttonStyle(.plain).accessibilityLabel("Згорнути " + item.kind.title) }
            else { headerTitle(item, title, compact: compact).accessibilityAddTraits(.isHeader) }
            Button {
                // Hidden by something else: this block alone cannot show its amounts again.
                if aggregateMasked && item.hideAmounts != true { privacy = true }
                else { s.change { d in var all = DashboardItem.merged(d.dashboard); if let i = all.firstIndex(where:{$0.id == item.id}) { all[i].hideAmounts = !(all[i].hideAmounts ?? false) }; d.dashboard = all } }
            } label: { Image(systemName:masked(item) ? "eye.slash" : "eye").frame(width:44,height:44) }.buttonStyle(.plain).accessibilityIdentifier("qa.dashboard.hide." + item.id).accessibilityLabel("Показати або приховати суми блоку")
        }
    }
    private func metric(_ title: String, _ number: Int64, _ item: DashboardItem, _ tint: Color) -> some View {
        VStack(alignment:.leading,spacing:7) { Text(title).font(.caption); Text(value(number,item)).font(.title3.bold()).monospacedDigit().minimumScaleFactor(0.65) }.frame(maxWidth:.infinity,alignment:.leading).padding(11).background(tint.opacity(0.12),in:RoundedRectangle(cornerRadius:13))
    }
    @ViewBuilder private func flows(_ item: DashboardItem) -> some View {
        if s.db.preferences?.showIncome == true { metric("Доходи місяця",metrics.income,item,.green) }
        if s.db.preferences?.showExpenses != false { metric("Витрати місяця",metrics.expense,item,.pink) }
    }
    @ViewBuilder private func capital(_ item: DashboardItem) -> some View {
        if design.isOriginalNext {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    header(item, "Власні кошти")
                    HStack(alignment: .center) {
                        Text(ownValue(item)).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit().minimumScaleFactor(0.55)
                        Spacer(minLength: 4)
                        if !typeSize.isAccessibilitySize && design != .obsidianBlack { FinamiArt(icon: "wallet.pass", tint: accent, size: 48) }
                    }
                    Text("Без кредитних коштів").font(.caption).foregroundStyle(.secondary)
                    if let minus = s.otherMinusText(masked: masked(item)) { Text(minus).font(.caption).fixedSize(horizontal: false, vertical: true) }
                }.modifier(FinamiConceptPanel(design: design, hero: true))
                if typeSize.isAccessibilitySize || (design == .obsidianBlack && !pro) {
                    VStack(alignment: .leading, spacing: 8) { flows(item) }
                } else { HStack(alignment: .top, spacing: 8) { flows(item) } }
            }
        } else if (design == .bentoFocus || (pro && design == .auroraGlass)) && !typeSize.isAccessibilitySize {
            VStack(alignment:.leading,spacing:10) {
                header(item,"Фінансовий огляд")
                HStack(alignment:.top,spacing:9) {
                    VStack(alignment:.leading,spacing:8) {
                        Text("Власні кошти").font(.caption.weight(.medium))
                        Text(ownValue(item)).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6)
                        Text("Без кредитних коштів").font(.caption2).foregroundStyle(.secondary)
                        if let minus = s.otherMinusText(masked: masked(item)) { Text(minus).font(.caption).fixedSize(horizontal: false, vertical: true) }
                    }.modifier(FinamiConceptPanel(design:design))
                    if s.db.preferences?.showExpenses != false {
                        VStack(alignment:.leading,spacing:8) {
                            Text("Витрати місяця").font(.caption.weight(.medium))
                            Text(value(metrics.expense,item)).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6)
                            Image(systemName:"chart.bar.xaxis").foregroundStyle(accent).accessibilityHidden(true)
                        }.modifier(FinamiConceptPanel(design:design))
                    }
                }.environment(\.finamiPanelFill, true).fixedSize(horizontal: false, vertical: true)
                if s.db.preferences?.showIncome == true { metric("Доходи місяця",metrics.income,item,.green) }
            }
        } else {
        VStack(alignment:.leading,spacing:12) {
            header(item,"Власні кошти")
            Text(ownValue(item)).font(.system(.largeTitle,design:.rounded).weight(.bold)).monospacedDigit().minimumScaleFactor(0.6)
            Text("Без кредитних коштів").font(.caption)
            if let minus = s.otherMinusText(masked: masked(item)) { Text(minus).font(.caption).fixedSize(horizontal: false, vertical: true) }
            if !typeSize.isAccessibilitySize { HStack(alignment:.top,spacing:9) { flows(item) } }
            else { VStack(alignment:.leading,spacing:8) { flows(item) } }
        }.foregroundStyle(design == .finamiCrimson ? Color.white : Color.primary).modifier(FinamiConceptPanel(design:design,hero:true))
        }
    }
    private func categories(_ item: DashboardItem) -> some View {
        // Even the order of the categories would reveal something about hidden amounts.
        let hidden = masked(item)
        let groups = hidden ? [] : metrics.categories.filter { item.categorySelection?.contains($0.key) ?? true }
        let count = max(1,min(30,item.categoryCount ?? (item.size == .large ? 10 : 4)))
        let visible = Array(groups.prefix(count))
        let total = groups.reduce(Int64(0)) { $0 + $1.value }
        return VStack(alignment:.leading,spacing:11) {
            header(item,pro ? "Категорії та ліміти" : "Категорії витрат")
            if pro && !hidden { HStack { Text("КАТЕГОРІЯ / ЛІМІТ"); Spacer(); Text("СУМА / СТАТУС") }.font(.caption2.weight(.semibold)).foregroundStyle(.secondary) }
            if hidden { Text(finamiHiddenCategoriesText).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("qa.categories.hidden") }
            else if groups.isEmpty { Text("Немає витрат за період").font(.caption).foregroundStyle(.secondary) }
            else {
                Text(value(item.categorySelection == nil ? metrics.expense : total,item)).font(.title2.bold()).monospacedDigit()
                if design == .bentoFocus && !masked(item) && s.db.preferences?.noCharts == false && total > 0 {
                    FinamiConceptDonut(values: visible.map { $0.value }, total: total, label: value(total,item))
                        .frame(height: 135).accessibilityHidden(true)
                }
            }
            ForEach(visible,id:\.key) { entry in
                VStack(alignment:.leading,spacing:6) {
                    let parts = finamiCategoryParts(entry.key)
                    HStack(alignment:.top,spacing:8) {
                        // One icon for one category (owner, 2026-12-23), and sums of one size.
                        Group {
                            if let emoji = parts.emoji { Text(emoji) }
                            else { Image(systemName:finamiCategoryDisplayIcon(entry.key,kind:.expense)).foregroundStyle(accent) }
                        }.frame(width:24).accessibilityHidden(true)
                        Text(parts.name).font(.subheadline.weight(.medium)); Spacer(minLength:4)
                        Text(value(entry.value,item)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).fixedSize()
                    }
                    if pro && !masked(item), let limit = s.db.limits[entry.key], limit > 0 {
                        HStack { Text("Ліміт " + s.visibleMoney(limit)); Spacer(); Text((Double(entry.value)/Double(limit)).formatted(.percent.precision(.fractionLength(0)))) }.font(.caption2).foregroundStyle(.secondary)
                        if s.db.preferences?.noCharts == false { ProgressView(value:min(1,max(0,Double(entry.value)/Double(limit)))).tint(entry.value > limit ? .red : accent) }
                    }
                }.padding(.vertical,3)
                if entry.key != visible.last?.key { Divider() }
            }
            if groups.count > visible.count { Text("Показано найбільші категорії").font(.caption).foregroundStyle(.secondary) }
        }.modifier(FinamiConceptPanel(design:design))
    }
    private func journal(_ item: DashboardItem) -> some View {
        let rows = Array(metrics.recent.prefix(item.size == .small ? 1 : item.size == .large ? 5 : 3))
        return VStack(alignment:.leading,spacing:8) {
            header(item,"Журнал операцій")
            if pro && !typeSize.isAccessibilitySize { HStack(spacing:6) { Text("ОПЕРАЦІЯ").frame(maxWidth:.infinity,alignment:.leading); Text("ТИП / РАХУНОК").frame(width:FinamiJournalColumns.account,alignment:.leading); Text("СУМА").frame(width:FinamiJournalColumns.amount,alignment:.trailing) }.font(.caption2).foregroundStyle(.secondary) }
            if rows.isEmpty { Text("Немає операцій").font(.caption).foregroundStyle(.secondary) }
            ForEach(rows) { operation in
                Button { edit = operation } label: { FinamiConceptJournalRow(operation:operation,design:design,pro:pro).environment(\.finamiMask,masked(item)) }.buttonStyle(.plain)
                if operation.id != rows.last?.id { Divider() }
            }
        }.modifier(FinamiConceptPanel(design:design))
    }
    private func accounts(_ item: DashboardItem, compact: Bool) -> some View {
        let shown = finamiOrderedAccounts(s.db.accounts).filter { $0.hiddenInOverview != true }
        let count = compact ? 2 : design == .bentoFocus ? (item.size == .small ? 2 : item.size == .large ? 5 : 3) : shown.count
        let visible = Array(shown.prefix(count))
        return VStack(alignment: .leading, spacing: 5) {
            header(item, "Мої рахунки", compact: compact)
            if shown.isEmpty { Text("Немає рахунків").font(.caption).foregroundStyle(.secondary) }
            ForEach(visible) { account in
                Button { selectedAccount = account } label: {
                    FinamiConceptAccountRow(account: account, design: design, masked: masked(item), compact: compact)
                }.buttonStyle(.plain)
                if account.id != visible.last?.id { Divider() }
            }
            HStack(spacing: 4) {
                NavigationLink { Accounts() } label: { Label("Усі рахунки (\(s.db.accounts.count))", systemImage: "arrow.right").font(.caption.weight(.medium)).frame(minHeight: 44) }
                Spacer(minLength: 0)
                Button { accountVisibility = true } label: { Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Які рахунки показувати").accessibilityIdentifier("qa.concept.accounts.visibility")
            }
        }.modifier(FinamiConceptPanel(design: design))
    }
    private func payments(_ item: DashboardItem, compact: Bool) -> some View {
        let all = s.upcomingPayments.filter { payment in
            switch item.kind {
            case .subscriptions: return payment.subscription
            case .installments: return payment.kind == ObligationKind.installment.title
            case .recurring: return payment.subscription || payment.kind == ObligationKind.recurring.title || payment.kind == ObligationKind.installment.title
            default: return true
            }
        }
        let prefs = s.db.preferences ?? .init()
        let loans = Dictionary(s.db.obligations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let rows = Array(all.prefix(compact ? 2 : max(1, min(20, item.categoryCount ?? (item.size == .small ? 1 : item.size == .large ? 5 : 3)))))
        let filter = item.kind == .subscriptions ? "subscriptions" : item.kind == .installments ? "installments" : item.kind == .recurring ? "recurring" : "all"
        return VStack(alignment: .leading, spacing: 8) {
            header(item, item.kind.title, compact: compact)
            if all.isEmpty { Text("Немає активних платежів").font(.caption).foregroundStyle(.secondary) }
            ForEach(rows) { payment in
                let hide = masked(item) || s.paymentMasked(payment.id)
                let loan = loans[payment.id]
                Button { selectedPayment = payment } label: {
                    HStack(alignment: .center, spacing: 9) {
                        if item.showPaymentImage != false && (item.kind != .obligations || prefs.designShowsUpcoming("image")) {
                            FinamiBrandTile(name: payment.name, icon: payment.subscription ? "repeat" : "creditcard", tint: accent, side: compact ? 24 : 32, merchantsOnly: true)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            if item.showPaymentNames != false && (item.kind != .obligations || prefs.designShowsUpcoming("name")) { Text(payment.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
                            if item.kind != .obligations || prefs.designShowsUpcoming("kind") { Text(payment.kind).font(.caption2).foregroundStyle(.secondary) }
                            if item.showPaymentDate != false && (item.kind != .obligations || prefs.designShowsUpcoming("date")) { Text(payment.date.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))).font(.caption).foregroundStyle(payment.overdue ? Color.finamiWarning : Color.secondary) }
                            if item.showPaymentTotal != false && (item.kind != .obligations || prefs.designShowsUpcoming("amount")) { Text(hide ? "••••" : s.visibleMoney(payment.amount, payment.currency)).font(.headline).monospacedDigit() }
                            if item.kind == .installments, item.showPaymentRemaining != false, let remaining = payment.remaining { Text("Залишок: " + (hide ? "••••" : s.visibleMoney(remaining, payment.currency))).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        }
                        Spacer(minLength: 0)
                        if !hide, item.showPaymentRemaining != false, prefs.noCharts == false, let loan, loan.target > 0, loan.kind == .installment, item.kind != .obligations || prefs.designShowsUpcoming("amount") {
                            let fraction = finamiSafeProgressFraction(paid: loan.paid, target: loan.target, masked: false)
                            ZStack {
                                Circle().stroke(accent.opacity(0.15), lineWidth: 4)
                                Circle().trim(from: 0, to: CGFloat(fraction)).stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                                Text(fraction.formatted(.percent.precision(.fractionLength(0)))).font(.caption2.weight(.semibold))
                            }.frame(width: 42, height: 42).accessibilityLabel("Погашено " + fraction.formatted(.percent.precision(.fractionLength(0))))
                        }
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if payment.id != rows.last?.id { Divider() }
            }
            if compact {
                NavigationLink { FinamiAllUpcomingPayments(filter: filter, maskAmounts: masked(item)) } label: { Text("Усі (\(all.count)) ›").font(.caption.weight(.medium)).frame(minHeight: 44) }
            } else { FinamiAllPaymentsLink(count: all.count, filter: filter, masked: masked(item)) }
        }.modifier(FinamiConceptPanel(design: design))
    }
    // These are real derived ledger values, not separate financial calculations.
    private func analytics(_ item: DashboardItem, compact: Bool) -> some View {
        let current = metrics
        let budget = s.db.budget
        return VStack(alignment: .leading, spacing: 10) {
            header(item, item.kind.title, compact: compact)
            switch item.kind {
            case .cashflow:
                if s.db.preferences?.showIncome == true { metric("Доходи", current.income, item, .green) }
                if s.db.preferences?.showExpenses != false { metric("Витрати", current.expense, item, .pink) }
                if s.db.preferences?.showIncome != true && s.db.preferences?.showExpenses == false { Text("Показники приховано").font(.caption).foregroundStyle(.secondary) }
            case .budget:
                if budget > 0 {
                    Text(value(max(0, budget - current.expense), item)).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.65)
                    Text("Залишок · з " + value(budget, item)).font(.caption).foregroundStyle(.secondary)
                    if !masked(item) && s.db.preferences?.noCharts == false {
                        let today = sameMonth(date, Date()) ? s.dailyLimit() : nil
                        if let today {
                            FinamiBudgetBar(spent: today.spentFraction, elapsed: today.elapsedFraction, fill: current.expense > budget ? .red : accent, track: accent.opacity(0.18), mark: .primary)
                            Text(today.left >= 0 ? "Сьогодні можна: " + finamiWholeMoney(today.left) : "Ліміт дня перевищено на " + finamiWholeMoney(-today.left))
                                .font(.subheadline.weight(.semibold)).foregroundStyle(today.left >= 0 ? Color.primary : Color.finamiWarning).fixedSize(horizontal: false, vertical: true)
                        } else {
                            ProgressView(value: min(1, max(0, Double(current.expense) / Double(budget)))).tint(current.expense > budget ? .red : accent)
                        }
                    }
                } else { Text("Бюджет не задано").font(.caption).foregroundStyle(.secondary) }
            case .statistics:
                Text(String(s.month(date).count)).font(.title2.bold()).monospacedDigit()
                Text("Операцій за місяць").font(.caption).foregroundStyle(.secondary)
                Text("Чистий потік: " + value(current.income - current.expense, item)).font(.subheadline).monospacedDigit()
            case .fees:
                Text(value(s.doneMonth(date).reduce(Int64(0)) { $0 + $1.share(of: "🏦 Комісії") }, item)).font(.title2.bold()).monospacedDigit()
                Text("Комісії за місяць").font(.caption).foregroundStyle(.secondary)
            case .savings:
                Text(masked(item) ? "••••" : current.income > 0 ? (Double(current.income - current.expense) / Double(current.income)).formatted(.percent.precision(.fractionLength(1))) : "—").font(.title2.bold()).monospacedDigit()
                Text("Частка доходу після витрат").font(.caption).foregroundStyle(.secondary)
            default: EmptyView()
            }
        }.modifier(FinamiConceptPanel(design: design))
    }
    @ViewBuilder private func block(_ item: DashboardItem, compact: Bool = false) -> some View {
        Group {
            if collapsedIDs.contains(item.id) {
                Button { toggle(item) } label: { Label(item.kind.title, systemImage: item.kind.icon).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).modifier(FinamiConceptPanel(design: design)) }.buttonStyle(.plain)
            }
            else if item.kind == .ownFunds { capital(item) }
            else if item.kind == .categories { categories(item) }
            else if item.kind == .recent { journal(item) }
            else if item.kind == .accounts { accounts(item, compact: compact) }
            else if [.obligations, .subscriptions, .installments, .recurring].contains(item.kind) { payments(item, compact: compact) }
            else if [.cashflow, .budget, .statistics, .fees, .savings].contains(item.kind) { analytics(item, compact: compact) }
            else { DashboardTile(item:item,date:date,collapsible:collapsible) }
        }.environment(\.finamiMask,masked(item)).accessibilityElement(children: .contain).accessibilityIdentifier("qa.dashboard.tile." + item.id)
    }
    private var groups: [[DashboardItem]] {
        var result: [[DashboardItem]] = []
        for item in items {
            let modular = (design == .bentoFocus || (design.isOriginalNext && pro)) && !typeSize.isAccessibilitySize && [.cashflow,.statistics,.budget,.savings,.fees,.accounts,.subscriptions].contains(item.kind)
            if modular, let last = result.last, last.count == 1, !collapsedIDs.contains(item.id), !collapsedIDs.contains(last[0].id), ([.cashflow,.statistics,.budget,.savings,.fees].contains(last[0].kind) && [.cashflow,.statistics,.budget,.savings,.fees].contains(item.kind) || Set([last[0].kind,item.kind]) == Set([DashboardKind.accounts,.subscriptions])) { result[result.count-1].append(item) }
            else { result.append([item]) }
        }
        return result
    }
    private var compactShortcuts: Bool { !typeSize.isAccessibilitySize && (design == .graphitePro || design == .softGlass) }
    private var shortcutColumns: [GridItem] {
        if typeSize.isAccessibilitySize || design == .obsidianBlack { return [GridItem(.flexible())] }
        if compactShortcuts { return Array(repeating: GridItem(.flexible(), spacing: 8), count: 3) }
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: 2)
    }
    private func shortcut<Destination: View>(_ title: String, _ icon: String, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            Group {
                if compactShortcuts {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: icon).foregroundStyle(accent).font(.title2)
                        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: icon).foregroundStyle(accent).font(.title3)
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                    }.frame(minHeight: 44)
                }
            }.modifier(FinamiConceptPanel(design: design))
        }.buttonStyle(.plain)
    }
    private var shortcuts: some View {
        LazyVGrid(columns: shortcutColumns, spacing: 8) {
            if design == .graphitePro {
                shortcut("Звіти", "chart.bar.xaxis") { if s.privateAmounts { FinamiPrivacyNotice() } else { Reports() } }
                shortcut("Бюджети", "chart.pie") { Budgets() }
            }
            shortcut("Мої рахунки", "wallet.pass") { Accounts() }
            shortcut("Підписки", "repeat") { SubscriptionsView() }
            shortcut("Розстрочки", "calendar") { Obligations(kind: .installment) }
            shortcut("Категорії", "tag") { Categories() }
            if design != .graphitePro && (pro || design == .sapphireBlue) {
                shortcut("Звіти", "chart.bar.xaxis") { if s.privateAmounts { FinamiPrivacyNotice() } else { Reports() } }
                shortcut("Бюджети", "chart.pie") { Budgets() }
            }
        }.accessibilityIdentifier("qa.original.shortcuts")
    }
    var body: some View {
        let groups = self.groups
        LazyVStack(spacing:12) {
            ForEach(groups.indices,id:\.self) { index in
                let paired = groups[index].count == 2
                HStack(alignment:.top,spacing:10) { ForEach(groups[index]) { item in block(item, compact: paired) } }
                    .environment(\.finamiPanelFill, paired).fixedSize(horizontal: false, vertical: paired)
                if design.isOriginalNext && groups[index].contains(where: { $0.kind == .ownFunds }) { shortcuts }
            }
            if design.isOriginalNext && !items.contains(where: { $0.kind == .ownFunds }) { shortcuts }
        }.sheet(item:$edit) { OpEditor(.saved($0)) }
        .sheet(isPresented: $accountVisibility) {
            FinamiAccountVisibilityView().finamiInSheet { accountVisibility = false }
        }
        .finamiHiddenAmounts($privacy)
        .sheet(item: $selectedAccount) { account in
            FinamiConceptAccountDetails(account: account, date: date, masked: items.first(where: { $0.kind == .accounts })?.hideAmounts == true)
        }
        .sheet(item: $selectedPayment) { payment in
            FinamiPaymentDetails(payment: payment).environment(\.finamiMask, aggregateMasked || (paymentMaskScope ?? items).contains { [.obligations,.subscriptions,.installments,.recurring].contains($0.kind) && $0.hideAmounts == true })
        }
    }
}

struct FinamiAdaptiveConceptPanel: ViewModifier {
    @EnvironmentObject private var s: Store
    let tint: Color
    let padding: CGFloat
    var template: String? = nil
    @ViewBuilder func body(content: Content) -> some View {
        if let design = FinamiDesign(rawValue:s.db.preferences?.design ?? ""), design.usesConceptLayout, template == nil {
            content.modifier(FinamiConceptPanel(design:design))
        } else {
            content.padding(padding).frame(maxWidth:.infinity,alignment:.leading).modifier(FinamiCardStyle(tint:tint,template:template))
        }
    }
}

// SwiftUI-only ring works on iOS 16, without requiring Charts SectorMark.
struct FinamiConceptDonut: View {
    let values: [Int64]
    let total: Int64
    let label: String
    private let colors: [Color] = [.teal, .green, .mint, .cyan, .indigo]
    private var fractions: [CGFloat] {
        guard total > 0 else { return Array(repeating: 0, count: values.count + 1) }
        var result: [CGFloat] = [0]
        var sum = 0.0
        for value in values {
            sum += Double(value)
            result.append(min(1, max(0, CGFloat(sum / Double(total)))))
        }
        return result
    }
    var body: some View {
        let edges = fractions
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.18), lineWidth: 15)
            ForEach(values.indices, id: \.self) { index in
                Circle().trim(from: edges[index], to: edges[index + 1])
                    .stroke(colors[index % colors.count], lineWidth: 15).rotationEffect(.degrees(-90))
            }
            VStack(spacing: 3) {
                Text(label).font(.caption.weight(.bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(2)
                Text("Витрати").font(.caption2).foregroundStyle(.secondary)
            }.padding(18)
        }.padding(8).frame(maxWidth: 150).frame(maxWidth: .infinity)
    }
}
