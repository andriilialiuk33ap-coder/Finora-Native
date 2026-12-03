import SwiftUI

// Build 126: the home screens of the owner's eight references, as close to them as Finami's data allows.
// Grid Precision and Titanium Mono: the balance, accounts in two columns and the last operations.
// Ledger Compact: a balance chip and one compact list of accounts and operations.
// Studio Crisp: the capital, category bars and the journal.
// Crimson Pulse and Aurora Surface: a coloured balance card, budget and subscriptions, operations with a dot.
// Bento Analytics: balance and flow tiles, spending by day, the top category and the next payment.
// Bank Classic: a bank card, quick buttons and operations with their day.
// Only presentation: every amount comes from the Store. Totals, bars and shares are hidden together with every other
// total, and nothing is calculated only to be hidden.

struct FinamiReferenceHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.finamiShell) private var shell
    let design: FinamiDesign
    let items: [DashboardItem]
    @State private var today = Date()
    @State private var edit: FinamiEdit<Operation>?
    @State private var payment: FinamiPayment?
    @State private var account: Account?

    private var masked: Bool { s.privacyPolicy.masksAggregates }
    private var showsIncome: Bool { s.db.preferences?.showIncome == true }
    private var showsExpenses: Bool { s.db.preferences?.showExpenses != false }
    private var showsCharts: Bool { s.db.preferences?.noCharts == false }
    // Shown above in these designs. The user's other blocks follow below.
    private var extra: [DashboardItem] {
        items.filter { ![.ownFunds, .balance, .accounts, .recent, .categories, .budget, .subscriptions, .obligations, .review].contains($0.kind) }
    }
    private var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: today)) ?? today }
    private var monthOperations: [Operation] { s.month(today).filter { $0.date < tomorrow } }
    private var positive: Color { scheme == .dark ? finamiPaletteColor(0x86EFAC) : finamiPaletteColor(0x15803D) }
    private var accounts: [Account] { Array(s.homeAccounts.prefix(4)) }

    // MARK: Amounts

    private var total: String { masked ? "••••" : finamiShortMoney(s.ownFundsToday(today)) }
    private func recent(_ count: Int) -> [Operation] { Array(monthOperations.sorted { $0.date > $1.date }.prefix(count)) }
    private func accountTitle(_ account: Account) -> String { account.name + (account.lastFour.map { " •••• " + $0 } ?? "") }
    private func accountValue(_ account: Account) -> String {
        guard let figure = s.accountFigure(account, masked: false) else { return "" }
        return figure.hidden ? "••••" : finamiShortMoney(figure.amount, account.code)
    }
    private func operationTitle(_ operation: Operation) -> String { operation.note.isEmpty ? operation.category : finamiMerchantDisplay(operation.note) }
    private func operationAmount(_ operation: Operation) -> String {
        if s.operationAmountsMasked(operation) { return "••••" }
        let sign = operation.kind == .transfer ? "" : operation.kind.incoming ? "+" : "−"
        return sign + finamiShortMoney(operation.amount)
    }
    private func operationColor(_ operation: Operation, _ p: FinamiHomePalette) -> Color {
        operation.kind.incoming && operation.kind != .transfer && !s.operationAmountsMasked(operation) ? positive : p.ink
    }
    private func relativeDay(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Сьогодні" }
        if calendar.isDateInYesterday(date) { return "Вчора" }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "uk_UA")))
    }
    private func daysUntil(_ date: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: today), to: calendar.startOfDay(for: date)).day ?? 0
        if days < 0 { return "прострочено" }
        if days == 0 { return "сьогодні" }
        if days == 1 { return "завтра" }
        return "\(days) дні"
    }
    private func paymentMasked(_ payment: FinamiPayment) -> Bool {
        s.privateAmounts || (s.db.preferences?.designHiddenSubscriptions ?? []).contains(payment.id)
    }
    /// "↓ +62 400 ₴   ↑ −28 450 ₴": income and spending of the month.
    private var monthFlow: String {
        guard showsIncome || showsExpenses else { return "Показники приховано" }
        if masked { return "••••" }
        let metrics = FinamiDashboardMetrics(operations: monthOperations)
        var parts: [String] = []
        if showsIncome { parts.append("↓ +" + finamiShortMoney(metrics.income)) }
        if showsExpenses { parts.append("↑ −" + finamiShortMoney(metrics.expense)) }
        return parts.joined(separator: "   ")
    }
    private var budgetText: String {
        if masked { return "••••" }
        guard let limit = s.dailyLimit(today) else { return "Не задано" }
        return finamiShare(max(0, limit.budget - limit.spent), of: limit.budget) + " вільно"
    }
    private var subscriptionsText: String {
        if masked { return "••••" }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: today)
        guard let limit = calendar.date(byAdding: .day, value: 30, to: start) else { return "Підсумок недоступний" }
        let payments = s.upcomingPayments.filter { $0.subscription }
        if payments.contains(where: { paymentMasked($0) }) { return "••••" }
        guard let totals = finamiReferenceSubscriptionTotals(payments, before: limit) else { return "Підсумок недоступний" }
        if totals.isEmpty { return "Немає" }
        return totals.keys.sorted().compactMap { code in totals[code].map { finamiShortMoney($0, code) } }.joined(separator: " + ")
    }

    // MARK: Parts

    private func box<Content: View>(_ p: FinamiHomePalette, padding: CGFloat = 14, radius: CGFloat = 14, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(p.surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
    }
    private func label(_ text: String, _ p: FinamiHomePalette) -> some View {
        Text(text).font(.footnote).foregroundStyle(p.muted)
    }
    private func sectionTitle(_ text: String, _ p: FinamiHomePalette) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(p.ink).padding(.top, 6).accessibilityAddTraits(.isHeader)
    }
    private func totalText(_ text: String, size: Font) -> some View {
        Text(text).font(size).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("qa.home.total")
    }
    private func operationRow(_ operation: Operation, _ p: FinamiHomePalette, dot: Bool = false, day: Bool = false) -> some View {
        Button { edit = .saved(operation) } label: {
            HStack(spacing: 10) {
                if dot { Circle().fill(p.fill(0).color).frame(width: 18, height: 18).accessibilityHidden(true) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(dot ? operationTitle(operation) + " • " + operation.category : operationTitle(operation)).lineLimit(1)
                    if day { Text(relativeDay(operation.date) + " • " + operation.category).font(.caption).foregroundStyle(p.muted).lineLimit(1) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(operationAmount(operation)).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(operationColor(operation, p))
            }
            .padding(.horizontal, 12).frame(minHeight: day ? 52 : 44)
            .background(p.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    @ViewBuilder private func operations(_ p: FinamiHomePalette, count: Int, dot: Bool = false, day: Bool = false) -> some View {
        let rows = recent(count)
        if rows.isEmpty {
            Text("Цього місяця операцій ще немає").font(.subheadline).foregroundStyle(p.muted).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        ForEach(rows) { operationRow($0, p, dot: dot, day: day) }
    }
    private var columns: [GridItem] {
        typeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
    }
    private func header(_ p: FinamiHomePalette) -> some View {
        HStack(spacing: 8) {
            Text("Finami").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Text(finamiMonthName(today)).font(.caption.weight(.medium)).foregroundStyle(p.fill(1).ink)
                .padding(.horizontal, 12).padding(.vertical, 4).background(p.fill(1).color, in: Capsule())
            FinamiHideAmountsButton()
        }.foregroundStyle(p.ink).padding(.leading, 20).padding(.trailing, 8).frame(minHeight: 48)
    }

    // MARK: 1. Structured Ledger

    @ViewBuilder private func gridLayout(_ p: FinamiHomePalette) -> some View {
        box(p) { label("Загальний баланс", p); totalText(total, size: .title2.weight(.semibold)) }
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(accounts) { item in
                Button { account = item } label: {
                    box(p, padding: 12) {
                        label(accountTitle(item), p).lineLimit(1)
                        Text(accountValue(item)).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.ref.accounts")
        sectionTitle("Останні операції", p)
        operations(p, count: 4)
    }
    @ViewBuilder private func compactRow(_ title: String, _ value: String, color: Color, _ p: FinamiHomePalette) -> some View {
        HStack(spacing: 8) {
            Text(title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(value).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(color)
        }
        .font(.subheadline).padding(.horizontal, 12).frame(minHeight: 40)
        .background(p.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
    }
    @ViewBuilder private func compactLayout(_ p: FinamiHomePalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            totalText("Баланс: " + total, size: .headline)
            if showsIncome || showsExpenses { Text(monthFlow).font(.caption) }
        }
        .foregroundStyle(p.fill(1).ink).padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(p.fill(1).color, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(p.fill(0).color, lineWidth: 1).allowsHitTesting(false) }
        VStack(spacing: 6) {
            ForEach(accounts) { item in
                Button { account = item } label: { compactRow(item.name, accountValue(item), color: p.fill(0).color, p).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
            ForEach(recent(6)) { operation in
                Button { edit = .saved(operation) } label: {
                    compactRow(operationTitle(operation) + " · " + operation.category, operationAmount(operation), color: operationColor(operation, p), p).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.ref.list")
    }
    @ViewBuilder private func studioLayout(_ p: FinamiHomePalette) -> some View {
        box(p) {
            label("КАПІТАЛ", p)
            totalText(masked ? "••••" : finamiExactMoney(s.ownFundsToday(today)), size: .title2.weight(.semibold))
        }
        sectionTitle("Категорії витрат", p)
        VStack(alignment: .leading, spacing: 10) {
            if masked {
                label("Суми приховано", p)
            } else {
                let parts = FinamiMonthParts(monthOperations, shown: 3).parts.filter { $0.categories == 1 }
                let largest = max(1, parts.map(\.amount).max() ?? 1)
                if parts.isEmpty { label("Цього місяця витрат ще немає", p) }
                ForEach(parts) { part in
                    HStack(spacing: 12) {
                        Text(part.title).font(.footnote).foregroundStyle(p.muted).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        if showsCharts {
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(p.track)
                                    Capsule().fill(p.fill(0).color).frame(width: max(6, geometry.size.width * CGFloat(part.amount) / CGFloat(largest)))
                                }
                            }.frame(width: 140, height: 8).accessibilityHidden(true)
                        } else {
                            Text(finamiShortMoney(part.amount)).font(.footnote).monospacedDigit()
                        }
                    }
                    .frame(minHeight: 24)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(part.title + ", " + finamiShortMoney(part.amount))
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.ref.categories")
        sectionTitle("Журнал", p)
        operations(p, count: 4)
    }

    // MARK: 2. Expressive Flow

    private func smallTile(_ title: String, _ value: String, _ p: FinamiHomePalette, outlined: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            label(title, p)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(2).minimumScaleFactor(0.6)
        }
        .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(p.surface, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(outlined ? p.fill(0).color : p.line, lineWidth: outlined ? 1.5 : 1).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
    }
    @ViewBuilder private func pulseLayout(_ p: FinamiHomePalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Загальний залишок").font(.subheadline)
            totalText(total, size: .largeTitle.weight(.bold))
            Text(monthFlow).font(.caption.weight(.medium)).monospacedDigit()
        }
        .foregroundStyle(p.fill(0).ink).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(p.fill(0).color, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .contain).accessibilityIdentifier("qa.ref.hero")
        LazyVGrid(columns: columns, spacing: 8) {
            smallTile("Бюджет", budgetText, p, outlined: true)
            smallTile("Підписки · 30 днів і борг", subscriptionsText, p, outlined: false)
        }
        operations(p, count: 4, dot: true)
    }
    @ViewBuilder private func dayBars(_ p: FinamiHomePalette) -> some View {
        if masked {
            label("Суми приховано", p)
        } else {
            let calendar = Calendar.current
            let start = calendar.startOfDay(for: today)
            let days: [Int64] = (0..<7).reversed().map { (offset: Int) -> Int64 in
                guard let day = calendar.date(byAdding: .day, value: -offset, to: start) else { return 0 }
                return s.totals(s.operations(on: day), .expense)
            }
            let largest = max(1, days.max() ?? 1)
            let peak = days.firstIndex(of: days.max() ?? 0) ?? 6
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(days.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(index == peak ? p.fill(0).color : p.fill(1).color)
                        .frame(maxWidth: .infinity)
                        .frame(height: max(6, 48 * CGFloat(days[index]) / CGFloat(largest)))
                }
            }.frame(height: 48, alignment: .bottom).accessibilityHidden(true)
        }
    }
    @ViewBuilder private func bentoLayout(_ p: FinamiHomePalette) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Баланс").font(.footnote).foregroundStyle(finamiPaletteColor(0xCBD5E1))
                totalText(masked ? "••••" : finamiThousands(s.ownFundsToday(today)), size: .title2.weight(.semibold))
            }
            .foregroundStyle(Color.white).padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(finamiPaletteColor(0x0F172A), in: RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
            VStack(alignment: .leading, spacing: 6) {
                Text(showsIncome && showsExpenses ? "Потік" : showsIncome ? "Доходи" : showsExpenses ? "Витрати" : "Показники").font(.footnote)
                if !showsIncome && !showsExpenses { Text("Приховано").font(.title3.weight(.semibold)) }
                else if masked { Text("••••").font(.title3.weight(.semibold)) }
                else {
                    let metrics = FinamiDashboardMetrics(operations: monthOperations)
                    let value = showsIncome && showsExpenses ? metrics.income - metrics.expense : showsIncome ? metrics.income : -metrics.expense
                    Text(finamiThousands(value, signed: true)).font(.title3.weight(.semibold)).monospacedDigit()
                }
            }
            .foregroundStyle(p.fill(1).ink).padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(p.fill(1).color, in: RoundedRectangle(cornerRadius: 18))
            .accessibilityElement(children: .combine)
        }.fixedSize(horizontal: false, vertical: true)
        if showsCharts && showsExpenses {
            box(p, radius: 18) {
                label("Динаміка витрат по днях", p)
                dayBars(p).padding(.top, 6)
            }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.ref.days")
        }
        HStack(alignment: .top, spacing: 8) {
            box(p, radius: 18) {
                label("Топ категорія", p)
                if masked { Text("••••").font(.subheadline.weight(.semibold)) }
                else {
                    let parts = FinamiMonthParts(monthOperations, shown: 1)
                    if let top = parts.parts.first(where: { $0.categories == 1 }) {
                        Text(top.title + " " + finamiShare(top.amount, of: parts.spent)).font(.subheadline.weight(.semibold)).lineLimit(2)
                    } else {
                        Text("Немає витрат").font(.subheadline.weight(.semibold))
                    }
                }
            }.frame(maxHeight: .infinity).accessibilityElement(children: .combine)
            Button { payment = s.upcomingPayments.first } label: {
                box(p, radius: 18) {
                    label("Найближче", p)
                    if let next = s.upcomingPayments.first {
                        Text(next.name + " • " + daysUntil(next.date)).font(.subheadline.weight(.semibold)).lineLimit(2)
                    } else {
                        Text("Немає платежів").font(.subheadline.weight(.semibold))
                    }
                }.frame(maxHeight: .infinity).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine)
        }.fixedSize(horizontal: false, vertical: true)
    }
    private func startNew(_ kind: Kind) {
        edit = .new(Operation(kind: kind, category: "Без категорії", account: s.db.accounts.first?.id ?? cash))
    }
    private func pill(_ title: String, _ key: String, _ p: FinamiHomePalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(p.fill(0).color).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(p.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(p.line, lineWidth: 1).allowsHitTesting(false) }
                .contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.ref.quick." + key)
    }
    @ViewBuilder private func bankLayout(_ p: FinamiHomePalette) -> some View {
        let card = s.homeAccounts.first(where: { $0.lastFour != nil })
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                RoundedRectangle(cornerRadius: 5).fill(finamiPaletteColor(0xFACC15)).frame(width: 32, height: 22).accessibilityHidden(true)
                Spacer(minLength: 8)
                Text(card?.name ?? "Finami").font(.headline).lineLimit(1)
            }
            totalText(masked ? "••••" : finamiExactMoney(s.ownFundsToday(today)), size: .title.weight(.semibold))
            if let lastFour = card?.lastFour { Text("•••• •••• •••• " + lastFour).font(.footnote).monospacedDigit().opacity(0.85) }
        }
        .foregroundStyle(p.fill(0).ink).padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(p.fill(0).color, in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .contain).accessibilityIdentifier("qa.ref.card")
        let buttons = Group {
            pill("+ Витрата", "expense", p) { startNew(.expense) }
            pill("+ Дохід", "income", p) { startNew(.income) }
            pill("Переказ", "transfer", p) { startNew(.transfer) }
        }
        if typeSize.isAccessibilitySize { VStack(spacing: 8) { buttons } } else { HStack(spacing: 8) { buttons } }
        operations(p, count: 4, day: true)
    }

    // MARK: The screen

    @ViewBuilder private func layout(_ p: FinamiHomePalette) -> some View {
        switch design {
        case .ledgerCompact: compactLayout(p)
        case .studioCrisp: studioLayout(p)
        case .crimsonPulse, .auroraSurface: pulseLayout(p)
        case .bentoAnalytics: bentoLayout(p)
        case .bankClassic: bankLayout(p)
        default: gridLayout(p)
        }
    }
    @ViewBuilder private func page(_ p: FinamiHomePalette) -> some View {
        VStack(spacing: 0) {
            header(p)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    layout(p)
                    FinamiAttentionLink(color: p.fill(0).color)
                    if !extra.isEmpty { FinamiConceptDashboard(design: design, pro: design.isExpressive, date: today, items: extra) }
                }.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 20)
            }
        }
        .foregroundStyle(p.ink)
        .background(p.background.ignoresSafeArea())
    }
    var body: some View {
        Group {
            if let palette = FinamiHomePalette.of(design, scheme) { page(palette) }
        }
        .modifier(FinamiTodayModifier(today: $today))
        .sheet(item: $edit) { OpEditor($0) }
        .sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, paymentMasked($0)) }
        .sheet(item: $account) { account in
            let hidden = s.accountMasked(account.id) || s.db.preferences?.accountsHideOwn == true || s.db.preferences?.accountsHideCredit == true
            FinamiConceptAccountDetails(account: account, date: today, masked: hidden)
        }
    }
}
