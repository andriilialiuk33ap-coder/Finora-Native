import Combine
import SwiftUI

// MARK: - Shared parts

/// Root owns the tabs and the quick action sheet. Home screens only ask for them.
struct FinamiShellActions {
    var add: () -> Void = {}
    var selectTab: (Int) -> Void = { _ in }
}
private struct FinamiShellKey: EnvironmentKey { static let defaultValue = FinamiShellActions() }
extension EnvironmentValues {
    var finamiShell: FinamiShellActions {
        get { self[FinamiShellKey.self] }
        set { self[FinamiShellKey.self] = newValue }
    }
}

/// Flat colours of the approved mockups. Text keeps a contrast of at least 4.5:1 in both modes.
struct FinamiSignaturePalette {
    let background: Color
    let ink: Color
    let muted: Color
    let line: Color
    let track: Color
    // The dock and, in Wallet, the pocket it belongs to.
    let dock: Color
    let dockInk: Color
    let active: Color
    let activeInk: Color

    static func dailyLimit(_ scheme: ColorScheme) -> Self {
        let dark = scheme == .dark
        return Self(background: finamiPaletteColor(dark ? 0x0E1712 : 0xE8EFE9), ink: finamiPaletteColor(dark ? 0xE8EFE9 : 0x13211A),
                    muted: finamiPaletteColor(dark ? 0xA9BBB0 : 0x46584E), line: finamiPaletteColor(dark ? 0x2A3B31 : 0xC6D3CA),
                    track: finamiPaletteColor(dark ? 0x2A3B31 : 0xC6DACC), dock: finamiPaletteColor(dark ? 0x22332A : 0x13211A),
                    dockInk: finamiPaletteColor(0xE8EFE9), active: finamiPaletteColor(0xE8EFE9), activeInk: finamiPaletteColor(0x13211A))
    }
    static func wallet(_ scheme: ColorScheme) -> Self {
        let dark = scheme == .dark
        return Self(background: finamiPaletteColor(dark ? 0x121117 : 0xEFEDF1), ink: finamiPaletteColor(dark ? 0xF3F1F6 : 0x1C1A22),
                    muted: finamiPaletteColor(dark ? 0xBDB8C6 : 0x5A5662), line: finamiPaletteColor(0x5D5867),
                    track: finamiPaletteColor(dark ? 0x24212B : 0xFFFFFF), dock: finamiPaletteColor(dark ? 0x24212B : 0x1C1A22),
                    dockInk: finamiPaletteColor(0xBDB8C6), active: finamiPaletteColor(0xE8B445), activeInk: finamiPaletteColor(0x1C1A22))
    }
}
/// Every custom accent is light enough for black text. The preset accents are dark in light mode and light in dark mode.
func finamiOnAccent(_ preferences: AppearancePreferences?, scheme: ColorScheme) -> Color {
    if finamiDesignAccent(preferences?.designAccent) != nil { return .black }
    return scheme == .dark ? .black : .white
}

/// "842 ₴", and kopiykas only when there are some.
func finamiShortMoney(_ minor: Int64, _ code: String = "UAH") -> String {
    (Decimal(minor) / 100).formatted(.currency(code: code).precision(.fractionLength(minor % 100 == 0 ? 0 : 2)).locale(Locale(identifier: "uk_UA")))
}
/// Rounded towards zero, so the allowance is never shown larger than it is.
func finamiWholeMoney(_ minor: Int64) -> String { finamiShortMoney(minor / 100 * 100) }
func finamiDayTitle(_ date: Date) -> String {
    let text = date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "uk_UA")))
    return text.prefix(1).uppercased() + text.dropFirst()
}

@MainActor extension Store {
    func operations(on day: Date) -> [Operation] {
        month(day).filter { Calendar.current.isDate($0.date, inSameDayAs: day) }.sorted { $0.date > $1.date }
    }
    /// Operations with a later date are planned. They are never shown as money already spent.
    func monthSpending(_ now: Date = Date()) -> (actual: Int64, planned: Int64) {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        var actual: Int64 = 0, planned: Int64 = 0
        for operation in month(now) {
            if operation.date < tomorrow { actual += operation.expenseValue } else { planned += operation.expenseValue }
        }
        return (actual, max(0, planned))
    }
    func dailyLimit(_ now: Date = Date()) -> FinamiDailyLimit? {
        let spending = monthSpending(now)
        return FinamiDailyLimit(budget: db.budget, spent: spending.actual, spentToday: totals(operations(on: now), .expense), planned: spending.planned, now: now)
    }
    var attentionCount: Int { savedAttentionCount + capturePending.count }
}

/// Spent part of the budget and a mark for today. Both numbers are also written beside it.
struct FinamiBudgetBar: View {
    let spent: Double
    let elapsed: Double
    let fill: Color
    let track: Color
    let mark: Color
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(track).frame(height: 12)
                Capsule().fill(fill).frame(width: max(0, geometry.size.width * CGFloat(spent)), height: 12)
                Rectangle().fill(mark).frame(width: 2, height: 22).offset(x: max(0, min(geometry.size.width - 2, geometry.size.width * CGFloat(elapsed))))
            }.frame(maxHeight: .infinity)
        }.frame(height: 22).accessibilityHidden(true)
    }
}
/// The eye of the whole app. If amounts are also hidden somewhere else, it says where instead of doing nothing.
struct FinamiHideAmountsButton: View {
    @EnvironmentObject private var s: Store
    /// For toolbars: the size and style of the other buttons there.
    var compact = false
    @State private var reasons = false
    private func tap() {
        if s.hiddenAmounts.onlyAll { s.changeAppearance { $0.hideAmounts = false } }
        else if s.privateAmounts || s.aggregatesMasked { reasons = true }
        else { s.changeAppearance { $0.hideAmounts = true } }
    }
    @ViewBuilder private var button: some View {
        let hidden = s.privateAmounts || s.aggregatesMasked
        if compact {
            Button(action: tap) { Image(systemName: hidden ? "eye.slash" : "eye") }
        } else {
            Button(action: tap) {
                Image(systemName: hidden ? "eye.slash" : "eye").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
    var body: some View {
        button
            .accessibilityLabel("Приховати або показати суми")
            .accessibilityValue(s.privateAmounts || s.aggregatesMasked ? "Приховано" : "Показано")
            .accessibilityIdentifier("qa.amounts.toggle")
            .finamiHiddenAmounts($reasons)
    }
}
/// Everything the navigation bar of the other designs offers.
struct FinamiSignatureMenu: View {
    private enum Page: String, Identifiable {
        case search, accounts, blocks, order
        var id: String { rawValue }
    }
    @EnvironmentObject private var s: Store
    @State private var page: Page?
    var body: some View {
        Menu {
            Button { page = .search } label: { Label("Пошук", systemImage: "magnifyingglass") }
            Button { page = .accounts } label: { Label("Видимість рахунків", systemImage: "eye") }
            Button { page = .blocks } label: { Label("Блоки головної", systemImage: "square.grid.2x2") }
            Button { page = .order } label: { Label("Порядок блоків", systemImage: "arrow.up.arrow.down") }
        } label: {
            Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel("Меню головної").accessibilityIdentifier("qa.signature.menu")
            .sheet(item: $page) { page in
                NavigationStack {
                    Group {
                        switch page {
                        case .search: FinamiGlobalSearch()
                        case .accounts: FinamiAccountVisibilityView()
                        case .blocks: DashboardSettings()
                        case .order: FinamiOrderEditor(target: .dashboard, closeButton: false)
                        }
                    }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { self.page = nil } } }
                }.environmentObject(s)
            }
    }
}
struct FinamiAttentionLink: View {
    @EnvironmentObject private var s: Store
    let color: Color
    var body: some View {
        let count = s.attentionCount
        if count > 0 {
            NavigationLink { FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                    Text("Потребують уточнення: \(count)").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }.foregroundStyle(color).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("qa.signature.attention")
        }
    }
}
/// Keeps "today" correct after midnight and after the app returns to the screen.
struct FinamiTodayModifier: ViewModifier {
    @Binding var today: Date
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in today = Date() }
            .onChange(of: phase) { value in if value == .active { today = Date() } }
    }
}

struct FinamiSignatureHome: View {
    @EnvironmentObject private var s: Store
    let design: FinamiDesign
    let items: [DashboardItem]
    var body: some View {
        Group {
            switch design {
            case .ivoryLedger, .nordicSlate, .metroGlass, .inkBalance, .studioOrbit, .studioPulse, .studioAtlas, .studioPrism:
                FinamiStudioHome(design: design, items: items)
            case .walletStack: FinamiWalletHome(items: items)
            case .dailyLimit: FinamiDailyLimitHome(items: items)
            case .testMain: FinamiClearHome(items: items)
            case .gridPrecision, .ledgerCompact, .titaniumMono, .studioCrisp, .crimsonPulse, .auroraSurface, .bentoAnalytics, .bankClassic: FinamiReferenceHome(design: design, items: items)
            default: FinamiNewHome(design: design, items: items)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        // Names the back button of the screens opened from here.
        .finamiPage().navigationTitle(s.db.preferences?.homeTitle ?? "Головна")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("qa.home.design." + design.rawValue)
    }
}

// MARK: - Ліміт дня

struct FinamiDailyLimitHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.finamiShell) private var shell
    let items: [DashboardItem]
    @State private var today = Date()
    @State private var edit: FinamiEdit<Operation>?
    @State private var payment: FinamiPayment?
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 76
    private var palette: FinamiSignaturePalette { .dailyLimit(scheme) }
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    private var masked: Bool { s.privacyPolicy.masksAggregates }
    // Shown above in this design. The user's other blocks follow below.
    private var extra: [DashboardItem] { items.filter { ![.budget, .obligations, .recent, .review].contains($0.kind) } }
    private func amount(_ minor: Int64) -> String { masked ? "••••" : finamiShortMoney(minor) }
    private func paymentMasked(_ payment: FinamiPayment) -> Bool {
        s.privateAmounts || (s.db.preferences?.designHiddenSubscriptions ?? []).contains(payment.id)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text(finamiDayTitle(today)).font(.subheadline).foregroundStyle(palette.muted).frame(maxWidth: .infinity, alignment: .leading)
            FinamiHideAmountsButton()
            FinamiSignatureMenu()
        }.padding(.leading, 20).padding(.trailing, 12).frame(minHeight: 48)
    }
    private func hero(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline.weight(.medium)).accessibilityAddTraits(.isHeader)
            Text(value).font(.system(size: heroSize, weight: .semibold)).tracking(-2).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(accent).accessibilityIdentifier("qa.daily.limit")
            Text(detail).font(.subheadline).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func daysText(_ count: Int) -> String {
        let last = count % 10, lastTwo = count % 100
        if last == 1 && lastTwo != 11 { return "\(count) день" }
        if (2...4).contains(last) && !(12...14).contains(lastTwo) { return "\(count) дні" }
        return "\(count) днів"
    }
    @ViewBuilder private func limitSection(_ limit: FinamiDailyLimit) -> some View {
        if masked {
            hero(title: "Сьогодні можна витратити", value: "••••", detail: "Суми приховано")
        } else if limit.overspent {
            hero(title: "Місячний бюджет перевищено на", value: finamiWholeMoney(limit.spent - limit.budget), detail: "До кінця місяця " + daysText(limit.daysLeft))
        } else if limit.remaining < 0 {
            hero(title: "Із запланованим бюджет буде перевищено на", value: finamiWholeMoney(-limit.remaining), detail: "Заплановано " + finamiWholeMoney(limit.planned) + " до кінця місяця")
        } else if limit.left < 0 {
            hero(title: "Ліміт дня перевищено на", value: finamiWholeMoney(-limit.left), detail: "Денний ліміт " + finamiWholeMoney(limit.limit) + ". " + finamiWholeMoney(limit.remaining) + " на " + daysText(limit.daysLeft) + " до кінця місяця")
        } else {
            hero(title: "Сьогодні можна витратити", value: finamiWholeMoney(limit.left), detail: "Денний ліміт " + finamiWholeMoney(limit.limit) + ". " + finamiWholeMoney(limit.remaining) + " на " + daysText(limit.daysLeft) + " до кінця місяця")
        }
        VStack(alignment: .leading, spacing: 8) {
            // A bar would reveal hidden amounts.
            if !masked { FinamiBudgetBar(spent: limit.spentFraction, elapsed: limit.elapsedFraction, fill: limit.remaining < 0 ? .orange : accent, track: palette.track, mark: palette.ink) }
            let labels = Group {
                Text("Витрачено " + amount(limit.spent))
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                Text("Бюджет " + amount(limit.budget))
            }
            Group {
                if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 4) { labels } } else { HStack { labels } }
            }.font(.footnote).foregroundStyle(palette.muted)
            if limit.planned > 0 { Text("Заплановано на майбутні дати " + amount(limit.planned)).font(.footnote).foregroundStyle(palette.muted) }
        }
    }
    private var noBudget: some View {
        VStack(alignment: .leading, spacing: 12) {
            hero(title: "Витрачено цього місяця", value: masked ? "••••" : finamiWholeMoney(s.monthSpending(today).actual), detail: "Задай місячний бюджет, і тут з’явиться ліміт на сьогодні.")
            NavigationLink { Budgets() } label: {
                Text("Задати бюджет").font(.headline).foregroundStyle(finamiOnAccent(s.db.preferences, scheme: scheme))
                    .frame(maxWidth: .infinity, minHeight: 52).background(accent, in: Capsule())
            }.buttonStyle(.plain)
        }
    }
    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.headline).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
    private func paymentRow(_ payment: FinamiPayment) -> some View {
        Button { self.payment = payment } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(payment.name).font(.body).lineLimit(2)
                    Text((payment.overdue ? "Прострочено · " : "") + finamiDayTitle(payment.date)).font(.footnote).foregroundStyle(payment.overdue ? Color.orange : palette.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(paymentMasked(payment) ? "••••" : finamiShortMoney(payment.amount, payment.currency)).font(.body.weight(.semibold)).monospacedDigit()
            }.frame(minHeight: 54).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    @ViewBuilder private var planned: some View {
        let payments = s.upcomingPayments
        let shown = Array(payments.prefix(2))
        VStack(spacing: 0) {
            sectionTitle("Далі за планом").padding(.bottom, 4)
            if shown.isEmpty { Text("Немає запланованих платежів").font(.subheadline).foregroundStyle(palette.muted).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
            ForEach(shown) { payment in
                paymentRow(payment)
                if payment.id != shown.last?.id { Rectangle().fill(palette.line).frame(height: 1) }
            }
            if payments.count > shown.count {
                NavigationLink { FinamiAllUpcomingPayments(maskAmounts: s.privateAmounts) } label: {
                    Text("Усі платежі: \(payments.count)").font(.subheadline.weight(.medium)).foregroundStyle(accent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain)
            }
        }
    }
    private func operationRow(_ operation: Operation) -> some View {
        let hidden = s.operationAmountsMasked(operation)
        let sign = operation.kind == .transfer ? "" : operation.kind.incoming ? "+" : "−"
        return Button { edit = .saved(operation) } label: {
            HStack(spacing: 12) {
                Text(operation.note.isEmpty ? operation.category : finamiMerchantDisplay(operation.note)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text(hidden ? "••••" : sign + finamiShortMoney(operation.amount)).monospacedDigit()
            }.font(.body).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    @ViewBuilder private var todaySection: some View {
        let rows = s.operations(on: today)
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                sectionTitle("Сьогодні")
                Text(amount(s.totals(rows, .expense))).font(.subheadline).foregroundStyle(palette.muted).monospacedDigit()
            }.padding(.bottom, 4)
            if rows.isEmpty { Text("Операцій ще немає").font(.subheadline).foregroundStyle(palette.muted).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
            ForEach(Array(rows.prefix(5))) { operationRow($0) }
            if rows.count > 5 {
                Button { shell.selectTab(1) } label: {
                    Text("Усі операції: \(rows.count)").font(.subheadline.weight(.medium)).foregroundStyle(accent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain)
            }
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let limit = s.dailyLimit(today) { limitSection(limit) } else { noBudget }
                    FinamiAttentionLink(color: accent)
                    planned
                    todaySection
                    if !extra.isEmpty { FinamiConceptDashboard(design: .dailyLimit, pro: false, date: today, items: extra) }
                }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
            }
        }
        .foregroundStyle(palette.ink)
        .background(palette.background.ignoresSafeArea())
        .modifier(FinamiTodayModifier(today: $today))
        .sheet(item: $edit) { OpEditor($0) }
        .sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, paymentMasked($0)) }
    }
}

// MARK: - Гаманець

struct FinamiWalletHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.finamiShell) private var shell
    let items: [DashboardItem]
    // Only the internal account identifier, never a card number.
    @AppStorage("finami.wallet.selected") private var selectedID = ""
    @State private var today = Date()
    @State private var edit: FinamiEdit<Operation>?
    @State private var details: Account?
    @State private var visibility = false
    private let overlap: CGFloat = 28
    private var palette: FinamiSignaturePalette { .wallet(scheme) }
    private var stacked: Bool { !typeSize.isAccessibilitySize }
    private var extra: [DashboardItem] { items.filter { ![.ownFunds, .balance, .accounts, .review].contains($0.kind) } }
    private var accounts: [Account] { finamiOrderedAccounts(s.db.accounts).filter { $0.hiddenInOverview != true } }

    // The colour belongs to the account, so hiding or reordering others never repaints it.
    private func color(_ account: Account) -> (card: Color, ink: Color, soft: Color) {
        let cards: [(UInt32, UInt32, UInt32)] = [
            (0x5B2E5E, 0xFFFFFF, 0x774A7A), (0xA8432A, 0xFFFFFF, 0x8C351F), (0x245C4E, 0xFFFFFF, 0x37705F),
            (0xE8B445, 0x1C1A22, 0xF3CB74), (0x1F4E79, 0xFFFFFF, 0x3A6790), (0x6B6A2B, 0xFFFFFF, 0x57561F)
        ]
        let index = s.db.accounts.firstIndex { $0.id == account.id } ?? 0
        let colors = cards[index % cards.count]
        return (finamiPaletteColor(colors.0), finamiPaletteColor(colors.1), finamiPaletteColor(colors.2))
    }
    private func title(_ account: Account) -> String { account.name + (account.lastFour.map { " ·· " + $0 } ?? "") }
    private func value(_ figure: FinamiAccountFigure, _ account: Account) -> String {
        figure.hidden ? "••••" : finamiShortMoney(figure.amount, account.code)
    }
    private func select(_ account: Account) {
        if reduceMotion { selectedID = account.id }
        else { withAnimation(.easeInOut(duration: 0.22)) { selectedID = account.id } }
    }

    private var header: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Власні кошти").font(.subheadline.weight(.medium)).foregroundStyle(palette.muted)
                Text(s.privacyPolicy.masksAggregates ? "••••" : finamiShortMoney(s.totalOwnFunds)).font(.largeTitle.weight(.bold)).tracking(-1).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("qa.wallet.total")
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .contain)
            FinamiHideAmountsButton().background(palette.track, in: Circle())
            Button { shell.add() } label: {
                Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 44, height: 44).background(palette.track, in: Circle()).contentShape(Circle())
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            FinamiSignatureMenu()
        }.padding(.leading, 20).padding(.trailing, 8).padding(.vertical, 10)
    }
    private func strip(_ account: Account) -> some View {
        let colors = color(account)
        let figure = s.accountFigure(account, masked: s.privateAmounts)
        return Button { select(account) } label: {
            Group {
                if stacked {
                    HStack(alignment: .top, spacing: 12) {
                        Text(title(account)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        if let figure { stripValue(figure, account, alignment: .trailing) }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title(account))
                        if let figure { stripValue(figure, account, alignment: .leading) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.headline).foregroundStyle(colors.ink)
            .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, stacked ? 0 : 18)
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .top)
            .background(colors.card, in: RoundedRectangle(cornerRadius: 24))
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }.buttonStyle(.plain).accessibilityHint("Відкрити цей рахунок").accessibilityIdentifier("qa.wallet.account." + account.id)
    }
    private func stripValue(_ figure: FinamiAccountFigure, _ account: Account, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(value(figure, account)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            // A credit limit is not the user's own money, so it is always named.
            if account.isCredit { Text(figure.title).font(.caption) }
        }
    }
    private func action(_ title: String, primary: Bool, colors: (card: Color, ink: Color, soft: Color), run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(primary ? colors.card : colors.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(primary ? colors.ink : colors.soft, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
    }
    private func card(_ account: Account) -> some View {
        let colors = color(account)
        let figure = s.accountFigure(account, masked: s.privateAmounts)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title(account)).font(.headline).lineLimit(2).accessibilityAddTraits(.isHeader)
            if let figure {
                Text(value(figure, account)).font(.system(size: 44, weight: .bold)).tracking(-1.5).monospacedDigit().lineLimit(1).minimumScaleFactor(0.45)
                    .accessibilityIdentifier("qa.wallet.selected." + account.id)
                if account.isCredit { Text(figure.title).font(.subheadline) }
            }
            let buttons = Group {
                action("Витрата", primary: true, colors: colors) { edit = .new(Operation(kind: .expense, category: "Без категорії", account: account.id)) }
                action("Переказ", primary: false, colors: colors) { edit = .new(Operation(kind: .transfer, category: "Без категорії", account: account.id)) }
                action("Історія", primary: false, colors: colors) { details = account }
            }
            Group {
                if stacked { HStack(spacing: 8) { buttons } } else { VStack(spacing: 8) { buttons } }
            }.padding(.top, 6)
        }
        .foregroundStyle(colors.ink)
        .padding(.horizontal, 22).padding(.top, 18)
        // The pocket covers the bottom edge of the card.
        .padding(.bottom, overlap + 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.card, in: RoundedRectangle(cornerRadius: 24))
    }
    private var emptyCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(s.db.accounts.isEmpty ? "Ще немає рахунків" : "Усі рахунки приховано на головній").font(.headline)
            Button("Вибрати рахунки") { visibility = true }.frame(minHeight: 44)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(22).padding(.bottom, overlap)
            .background(palette.track, in: RoundedRectangle(cornerRadius: 24))
    }
    private func signed(_ operation: Operation, _ account: Account) -> String {
        if s.operationAmountsMasked(operation) { return "••••" }
        let incoming = operation.kind == .transfer ? operation.destination == account.id : operation.kind.incoming
        let amount = operation.kind == .transfer && incoming ? operation.destinationMinor ?? operation.amount : operation.sourceMinor ?? operation.amount
        return (incoming ? "+" : "−") + finamiShortMoney(amount, account.code)
    }
    private func operationRow(_ operation: Operation, _ account: Account) -> some View {
        Button { edit = .saved(operation) } label: {
            HStack(spacing: 12) {
                Text(operation.note.isEmpty ? (operation.kind == .transfer ? "Переказ" : operation.category) : finamiMerchantDisplay(operation.note)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text(signed(operation, account)).monospacedDigit()
            }.font(.body).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    // One pass. Sorting a long account history only to show three rows slowed every redraw.
    private func latest(_ history: [Operation], _ count: Int) -> [Operation] {
        var result: [Operation] = []
        for operation in history {
            if result.count == count, let oldest = result.last, operation.date <= oldest.date { continue }
            result.insert(operation, at: result.firstIndex { $0.date < operation.date } ?? result.endIndex)
            if result.count > count { result.removeLast() }
        }
        return result
    }
    @ViewBuilder private func activity(_ account: Account) -> some View {
        let history = s.historyForAccount(account.id)
        let rows = history.filter { Calendar.current.isDate($0.date, inSameDayAs: today) }.sorted { $0.date > $1.date }
        let shown = rows.isEmpty ? latest(history, 3) : Array(rows.prefix(5))
        let isCash = account.id == cash || account.accountType == "cash"
        let spent = s.totals(rows.filter { $0.account == account.id }, .expense)
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text((rows.isEmpty ? "Останні операції" : "Сьогодні") + (isCash || !(account.isCredit || account.accountType == "debit") ? " з цього рахунку" : " з цієї картки"))
                    .font(.headline).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if !rows.isEmpty { Text(s.privateAmounts || s.privacyPolicy.masksAggregates ? "••••" : finamiShortMoney(spent)).font(.subheadline).foregroundStyle(palette.dockInk).monospacedDigit() }
            }.padding(.bottom, 4)
            if shown.isEmpty { Text("Операцій ще немає").font(.subheadline).foregroundStyle(palette.dockInk).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
            ForEach(shown) { operationRow($0, account) }
        }
    }
    private func pocket(_ account: Account?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            FinamiAttentionLink(color: palette.active)
            if let account { activity(account) }
            // Panels keep the colours of the current mode. Forcing dark mode here could reach the sheets they open.
            if !extra.isEmpty { FinamiConceptDashboard(design: .walletStack, pro: false, date: today, items: extra).foregroundStyle(palette.ink) }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(palette.dock, in: UnevenRoundedRectangle(topLeadingRadius: overlap, topTrailingRadius: overlap))
    }
    var body: some View {
        let accounts = self.accounts
        let selected = accounts.first { $0.id == selectedID } ?? accounts.first
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        header
                        VStack(spacing: stacked ? -overlap : 8) {
                            ForEach(accounts.filter { $0.id != selected?.id }) { strip($0) }
                            if let selected { card(selected) } else { emptyCards }
                        }.padding(.horizontal, 12)
                    }.background(palette.background)
                    pocket(selected).padding(.top, -overlap)
                }.frame(minHeight: geometry.size.height, alignment: .top)
            }
            // Pulling the list down shows the page colour, pulling it up shows the pocket.
            .background { VStack(spacing: 0) { palette.background; palette.dock } }
        }
        .foregroundStyle(palette.ink)
        .background(palette.background.ignoresSafeArea(edges: .top))
        .modifier(FinamiTodayModifier(today: $today))
        .sheet(item: $edit) { OpEditor($0) }
        .sheet(item: $details) { FinamiConceptAccountDetails(account: $0, date: today, masked: s.privateAmounts || $0.hideAmounts == true || s.db.preferences?.accountsHideOwn == true || s.db.preferences?.accountsHideCredit == true) }
        .sheet(isPresented: $visibility) {
            FinamiAccountVisibilityView().finamiInSheet { visibility = false }
        }
    }
}
