import SwiftUI

// Shared parts of the «Потік» and «Модулі» home screens: colours, data, rows and small controls.

// MARK: - Colours

/// Flat colours. Every text colour has a contrast of at least 4.5:1 on its background in both modes.
struct FinamiHomePalette {
    struct Fill {
        let color: Color
        let ink: Color
    }
    let background: Color
    let surface: Color
    let ink: Color
    let muted: Color
    let line: Color
    let track: Color
    let fills: [Fill]

    // background, surface, ink, muted, line, track. Then pairs of a fill and its text.
    private init(_ base: [UInt32], _ pairs: [(UInt32, UInt32)]) {
        background = finamiPaletteColor(base[0])
        surface = finamiPaletteColor(base[1])
        ink = finamiPaletteColor(base[2])
        muted = finamiPaletteColor(base[3])
        line = finamiPaletteColor(base[4])
        track = finamiPaletteColor(base[5])
        fills = pairs.map { Fill(color: finamiPaletteColor($0.0), ink: finamiPaletteColor($0.1)) }
    }
    func fill(_ index: Int) -> Fill { fills[index % fills.count] }

    /// nil: the design has no home screen of this kind.
    static func of(_ design: FinamiDesign, _ scheme: ColorScheme) -> Self? {
        let dark = scheme == .dark
        if let tokens = FinamiStudioTokens.resolve(design.rawValue, dark: dark) {
            return Self([tokens.background, tokens.surface, tokens.ink, tokens.muted, tokens.line, tokens.track],
                        [(tokens.accent, tokens.onAccent), (tokens.soft, tokens.onSoft)])
        }
        switch design {
        case .gridPrecision:
            if dark { return Self([0x0B1220, 0x141C2E, 0xF1F5F9, 0xA3B1C6, 0x26324A, 0x26324A], [(0x60A5FA, 0x0B1220), (0x1E3A5F, 0xBFDBFE)]) }
            return Self([0xF3F6FB, 0xFFFFFF, 0x0F172A, 0x5B6577, 0xE2E8F0, 0xE2E8F0], [(0x2563EB, 0xFFFFFF), (0xDBEAFE, 0x1E40AF)])
        case .ledgerCompact:
            if dark { return Self([0x0A1412, 0x13201D, 0xECFDF5, 0xA7C4BC, 0x24362F, 0x24362F], [(0x2DD4BF, 0x042F2E), (0x134E4A, 0x99F6E4)]) }
            return Self([0xFFFFFF, 0xF8FAFC, 0x0F172A, 0x5B6577, 0xE5E7EB, 0xE5E7EB], [(0x0F766E, 0xFFFFFF), (0xCCFBEF, 0x115E59)])
        case .titaniumMono:
            if dark { return Self([0x0B0B0C, 0x17181A, 0xF4F4F5, 0xA1A1AA, 0x2A2B2E, 0x2A2B2E], [(0xE4E4E7, 0x18181B), (0x27272A, 0xE4E4E7)]) }
            return Self([0xF4F4F5, 0xFFFFFF, 0x18181B, 0x5F6672, 0xE4E4E7, 0xE4E4E7], [(0x27272A, 0xFFFFFF), (0xE4E4E7, 0x27272A)])
        case .studioCrisp:
            if dark { return Self([0x0E0E10, 0x1A1A1D, 0xF4F4F5, 0xA1A1AA, 0x2C2C30, 0x2C2C30], [(0xF4F4F5, 0x18181B), (0x2C2C30, 0xE4E4E7)]) }
            return Self([0xF4F4F5, 0xFFFFFF, 0x111111, 0x5F6672, 0xE5E7EB, 0xE5E7EB], [(0x18181B, 0xFFFFFF), (0xE4E4E7, 0x27272A)])
        case .crimsonPulse:
            if dark { return Self([0x1A0B10, 0x2A1219, 0xFDF2F4, 0xD9AEB9, 0x4A1E2A, 0x4A1E2A], [(0xE11D48, 0xFFFFFF), (0x5A1424, 0xFDA4AF)]) }
            return Self([0xFFF1F3, 0xFFFFFF, 0x2A0A13, 0x7A4B57, 0xF5D0D8, 0xF5D0D8], [(0xE11D48, 0xFFFFFF), (0xFFE4E9, 0x9F1239)])
        case .auroraSurface:
            if dark { return Self([0x0B1730, 0x13233F, 0xEAF2FF, 0xA5B6D3, 0x23385C, 0x23385C], [(0x38BDF8, 0x06263B), (0x0E3A55, 0x7DD3FC)]) }
            return Self([0xEEF6FD, 0xFFFFFF, 0x0B1730, 0x4E5E78, 0xD6E6F5, 0xD6E6F5], [(0x0284C7, 0xFFFFFF), (0xE0F2FE, 0x075985)])
        case .bentoAnalytics:
            if dark { return Self([0x0B1210, 0x15201C, 0xECFDF5, 0xA7C4BC, 0x24362F, 0x1F3B31], [(0x34D399, 0x04130D), (0x134E3A, 0xA7F3D0)]) }
            return Self([0xF6F8F7, 0xFFFFFF, 0x0F172A, 0x5B6577, 0xE5E7EB, 0xD1FAE5], [(0x10B981, 0x04130D), (0xD1FAE5, 0x065F46)])
        case .bankClassic:
            if dark { return Self([0x0B1020, 0x151C30, 0xEEF2FF, 0xA9B4CC, 0x27314B, 0x27314B], [(0x3B5BDB, 0xFFFFFF), (0x1E2A4F, 0xC7D2FE)]) }
            return Self([0xF1F3F8, 0xFFFFFF, 0x0F172A, 0x5B6577, 0xE2E8F0, 0xE2E8F0], [(0x1E3A8A, 0xFFFFFF), (0xDBEAFE, 0x1E3A8A)])
        case .testMain:
            if dark { return Self([0x0B1220, 0x141C2E, 0xF1F5F9, 0xA3B1C6, 0x26324A, 0x26324A], [(0x60A5FA, 0x0B1220)]) }
            return Self([0xF5F7FB, 0xFFFFFF, 0x0F172A, 0x556274, 0xE2E8F0, 0xDCE4EF], [(0x2563EB, 0xFFFFFF)])
        case .horizon:
            if dark { return Self([0x0B1424, 0x14213A, 0xEDF3FF, 0xAABBD6, 0x2A3B5A, 0x1D3357], [(0x8DB8FF, 0x0B1424)]) }
            return Self([0xF2F6FC, 0xFFFFFF, 0x10213D, 0x4A5B78, 0xDFE7F3, 0xD3E2FA], [(0x1B56C0, 0xFFFFFF)])
        case .monthRoute:
            if dark { return Self([0x120E20, 0x1E1833, 0xF3EFFF, 0xB9B0D4, 0x3A3158, 0x8F7BD6], [(0xC0AEFF, 0x1B1238)]) }
            return Self([0xFFFFFF, 0xF6F3FD, 0x211A38, 0x5D5672, 0xE5E0F3, 0x8A75D1], [(0x4B31A6, 0xFFFFFF)])
        case .monthStack:
            if dark { return Self([0x0A1C1B, 0x142B29, 0xE9F7F5, 0xA3C4C0, 0x2B4744, 0x2B4744], [(0xF4B942, 0x0D2E2C), (0x7FD6CC, 0x0A1C1B), (0x3F9F96, 0x0A1C1B), (0xB9DDD8, 0x0A1C1B)]) }
            return Self([0xE9F3F2, 0xFFFFFF, 0x0D2E2C, 0x3F5F5C, 0xBAD5D2, 0xD5E6E4], [(0xF4B942, 0x0D2E2C), (0x0D5F5A, 0xFFFFFF), (0x35978F, 0x0A1C1B), (0x93CBC5, 0x0D2E2C)])
        case .accountBars:
            if dark { return Self([0x14171C, 0x1F242C, 0xF3F5F8, 0xB4BDCA, 0x3A424F, 0x3A424F], [(0xFF9D6B, 0x24120A), (0xD9794A, 0x24120A), (0xF6C9AC, 0x24120A)]) }
            return Self([0xF1F3F6, 0xFFFFFF, 0x1C2026, 0x505864, 0xCBD1DA, 0xCBD1DA], [(0xB33A0E, 0xFFFFFF), (0xEE8348, 0x1C2026), (0xF6BF98, 0x1C2026)])
        case .mosaic:
            if dark { return Self([0x0C1222, 0x1A2440, 0xF2F6FF, 0xB8C4E0, 0x34415F, 0x7688B8], [(0x8CD4FF, 0x071A2B), (0xFFC79D, 0x32170A)]) }
            return Self([0xE6EDF5, 0xFFFFFF, 0x0C1B2E, 0x4A5B73, 0xC9D6E4, 0x748AAB], [(0x9ADBFF, 0x071A2B), (0xFFC79D, 0x32170A)])
        case .heatMap:
            if dark { return Self([0x160E16, 0x241722, 0xFFF1F5, 0xD3B9CB, 0x553A4C, 0x553A4C], [(0x3A2233, 0xFFF1F5), (0x6B2F4D, 0xFFF1F5), (0xA9446A, 0xFFFFFF), (0xE0668A, 0x160E16), (0xFFB3C4, 0x160E16)]) }
            return Self([0xFBF1F4, 0xFFFFFF, 0x2A1420, 0x6B4B5C, 0xE3C9D4, 0xE3C9D4], [(0xFBDDE6, 0x2A1420), (0xF3A9BF, 0x2A1420), (0xDB6F91, 0x2A1420), (0xA9446A, 0xFFFFFF), (0x6B1F45, 0xFFFFFF)])
        case .levels:
            if dark { return Self([0x0B1F24, 0x183A41, 0xEFFBFA, 0xA9C8CC, 0x2F535A, 0x183A41], [(0x5EEAD4, 0x06221F), (0xFBBF24, 0x2A1B00), (0x93C5FD, 0x0A2038)]) }
            return Self([0xE6F3F2, 0xFFFFFF, 0x0A2E2B, 0x44605E, 0xC4DAD8, 0xD0E3E1], [(0x5EEAD4, 0x06221F), (0xFBBF24, 0x2A1B00), (0x93C5FD, 0x0A2038)])
        case .nowAndLater:
            if dark { return Self([0x0F1320, 0x1A2030, 0xFFFFFF, 0xB9C1D6, 0x3B445C, 0x9E8AD9], [(0xCDBDFF, 0x1B1238)]) }
            return Self([0xE9EBF4, 0xFFFFFF, 0x151A2B, 0x4F5872, 0xD3D7E5, 0x9E8AD9], [(0xCDBDFF, 0x1B1238)])
        default: return nil
        }
    }
}

// MARK: - Data

/// Own money on the days before and after today. Nothing in it is calculated for hidden amounts.
struct FinamiTimeline {
    var plan: FinamiHomePlan? = nil
    // The end of every day until today.
    var history: FinamiOwnHistory? = nil
    var masked = false
    var updating = false
    // At least one payment date cannot be calculated.
    var failed: Bool { plan == nil && !masked && !updating }
}

@MainActor extension Store {
    func homeMoney(_ minor: Int64) -> String { aggregatesMasked ? "••••" : finamiShortMoney(minor) }
    /// Every length, height and shade here shows an amount.
    var homeGraphics: Bool { !aggregatesMasked && db.preferences?.noCharts == false }
    var homeAccounts: [Account] { finamiOrderedAccounts(db.accounts).filter { $0.hiddenInOverview != true } }
    func homeAccountValue(_ account: Account) -> String {
        guard let figure = accountFigure(account, masked: privateAmounts) else { return "" }
        return figure.hidden ? "••••" : finamiShortMoney(figure.amount, account.code)
    }
    /// The used part of a limit follows the fields that the user has chosen for the card.
    func homeShowsCreditUse(_ account: Account) -> Bool {
        let fields = account.cardOptions?.fields ?? db.preferences?.homeAccountFields ?? ["used", "limit"]
        return db.preferences?.accountsHideCredit != true && fields.contains("used") && fields.contains("limit")
    }
    /// The journal is read outside the main thread. nil: cancelled, hidden or already old.
    func ownHistory(_ month: FinamiHomeMonth) async -> FinamiOwnHistory? {
        guard !Task.isCancelled, !aggregatesMasked else { return nil }
        let revision = financialRevision, ledger = ledgerCopy, accounts = includedAccounts, rate = currentRate, moments = month.ends()
        let task = Task.detached(priority: .userInitiated) {
            finamiOwnHistory(ledger: ledger, accounts: accounts, moments: moments, rate: rate, isCancelled: { Task.isCancelled })
        }
        let value = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        guard !Task.isCancelled, revision == financialRevision, !aggregatesMasked else { return nil }
        return value
    }
}

/// Uses Cash Flow until the end of the month, so dates, missed payments and payments that are already in the journal
/// follow the same rules. An old result is never shown as a new one.
struct FinamiTimelineLoader<Content: View>: View {
    @EnvironmentObject private var s: Store
    private let month: FinamiHomeMonth
    private let needsHistory: Bool
    private let content: (FinamiTimeline) -> Content
    @State private var shown: Shown?

    private struct Request: Equatable {
        let revision: UInt64
        let month: FinamiHomeMonth
        let active: Bool
    }
    private struct Shown {
        let request: Request
        let history: FinamiOwnHistory
    }
    init(month: FinamiHomeMonth, needsHistory: Bool = false, @ViewBuilder content: @escaping (FinamiTimeline) -> Content) {
        self.month = month
        self.needsHistory = needsHistory
        self.content = content
    }
    private var request: Request { Request(revision: s.financialRevision, month: month, active: needsHistory && !s.aggregatesMasked) }
    private func update(_ request: Request) async {
        guard request.active else { shown = nil; return }
        if shown?.request == request { return }
        guard let value = await s.ownHistory(request.month), !Task.isCancelled else { return }
        shown = Shown(request: request, history: value)
    }
    private func timeline(_ plan: FinamiCashPlan?, _ old: Bool, _ history: FinamiOwnHistory?) -> FinamiTimeline {
        if s.aggregatesMasked { return FinamiTimeline(masked: true) }
        // Around midnight, the plan can belong to another day for a moment.
        guard let plan, !old, plan.today == month.today || plan.snapshot.flow == nil else { return FinamiTimeline(updating: true) }
        return FinamiTimeline(plan: FinamiHomePlan(plan, month: month), history: history)
    }
    var body: some View {
        let current = request
        // Read here and not in the closure below. The closure runs inside FinamiCashLoader and needs the history only
        // after the forecast. If the history was ready first, nothing had read it yet, so this view was not updated and
        // the closure kept an empty one.
        let history = current.active && shown?.request == current ? shown?.history : nil
        FinamiCashLoader(settings: finamiMonthScenario(month), masked: false) { plan, old in
            content(timeline(plan, old, history))
        }
        .task(id: current) { await update(current) }
    }
}

// MARK: - Events until the end of the month

/// What the rows can open. The home screen owns the sheets.
struct FinamiHomeOpen {
    let operation: (Operation) -> Void
    let recorded: (String) -> Void
    let payment: (FinamiPayment) -> Void
    let account: (Account) -> Void
}
struct FinamiHomeRow: Identifiable {
    let id: String
    let date: Date
    let title: String
    let amount: String
    // Own money after it. nil: not known or hidden.
    let balance: String?
    let late: Bool
    let isPayment: Bool
    let payment: FinamiPayment?
    let operation: String?

    func open(_ actions: FinamiHomeOpen) {
        if let payment { actions.payment(payment) } else if let operation { actions.recorded(operation) }
    }
}
/// All rows until the end of the month and what is known about them.
struct FinamiHomeSchedule {
    let rows: [FinamiHomeRow]
    // false: the dates of at least one payment cannot be calculated. There can be more payments than in rows.
    let isComplete: Bool
    // Payments in every currency. Hidden or unknown totals are texts too.
    let total: String
    // Why there is no single total in hryvnia.
    let note: String?
    var payments: [FinamiHomeRow] { rows.filter { $0.isPayment } }
    static let failure = "Не всі дати платежів вдалося порахувати. Перевір їх."
}
@MainActor extension Store {
    private func homeRow(_ item: FinamiHomeItem, payment: FinamiPayment?) -> FinamiHomeRow {
        let hidden = payment.map { paymentMasked($0.id) } ?? false
        // A payment in another currency is converted at the current rate.
        let about = item.converted ? "≈ " : ""
        let sign = item.amount < 0 ? "−" : "+"
        let amount = hidden ? "••••" : "\(about)\(sign)\(finamiShortMoney(abs(item.amount), item.currency))"
        return FinamiHomeRow(id: item.id, date: item.date, title: item.title, amount: amount, balance: item.balance.map { finamiShortMoney($0) },
                             late: item.late, isPayment: item.isPayment, payment: payment, operation: item.operation)
    }
    private func homeTotal(_ timeline: FinamiTimeline, _ items: [FinamiHomeItem]) -> String {
        if timeline.masked || aggregatesMasked { return "••••" }
        if timeline.updating { return "…" }
        guard timeline.plan != nil, let totals = finamiPaymentTotals(items) else { return "Перевір дати" }
        return finamiTotalsText(totals) { finamiShortMoney($0, $1) }
    }
    /// Every unpaid date until the end of the month. Without a plan, for example with hidden amounts, the rows have no
    /// balances and every payment keeps its own privacy.
    func homeSchedule(_ timeline: FinamiTimeline, month: FinamiHomeMonth) -> FinamiHomeSchedule {
        guard let due = duePayments(before: month.end) else {
            // Only the nearest date of each payment is known.
            let nearest = upcomingPayments.filter { $0.date < month.end && $0.amount > 0 }
            let rows = nearest.enumerated().map { index, payment -> FinamiHomeRow in
                let item = FinamiHomeItem(id: "nearest-\(index)-\(payment.id)", title: payment.name.isEmpty ? payment.kind : payment.name,
                                          date: max(payment.date, month.today), amount: -payment.amount, currency: payment.currency, converted: false,
                                          balance: nil, late: payment.date < month.today, due: nil, operation: nil, isPayment: true)
                return homeRow(item, payment: payment)
            }
            return FinamiHomeSchedule(rows: rows, isComplete: false, total: aggregatesMasked ? "••••" : "Перевір дати", note: nil)
        }
        let payments = Dictionary(due.map { ($0.occurrence.id, $0.payment) }, uniquingKeysWith: { first, _ in first })
        let dates = due.map { entry -> FinamiHomeDue in
            let payment = entry.payment
            return FinamiHomeDue(id: entry.occurrence.id, title: payment.name.isEmpty ? payment.kind : payment.name, date: entry.occurrence.date,
                                 amount: entry.occurrence.amount, currency: payment.currency)
        }
        let items = finamiHomeItems(timeline.plan, due: dates, today: month.today)
        let rows = items.map { item -> FinamiHomeRow in
            let payment: FinamiPayment? = item.due.flatMap { payments[$0] }
            return homeRow(item, payment: payment)
        }
        let unpriced = timeline.plan?.unpriced.count ?? 0
        let note = unpriced > 0 ? "Платежі без курсу не переведено в гривні: \(unpriced)" : nil
        return FinamiHomeSchedule(rows: rows, isComplete: true, total: homeTotal(timeline, items), note: note)
    }
    /// nil: there is no budget. Nothing is calculated only to be hidden.
    func homeBudget(_ today: Date) -> FinamiBudgetFigure? {
        if aggregatesMasked { return db.budget > 0 ? FinamiBudgetFigure.hidden : nil }
        return FinamiBudgetFigure(dailyLimit(today))
    }
}

func finamiMonthDay(_ date: Date) -> String {
    date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "uk_UA")))
}
func finamiDayNumber(_ date: Date) -> String { String(Calendar.current.component(.day, from: date)) }
/// The balance at the end of the month. It also names everything that is missing from it.
func finamiForecastText(_ timeline: FinamiTimeline, month: FinamiHomeMonth) -> String {
    if timeline.masked { return "Суми приховано" }
    guard let plan = timeline.plan else {
        return timeline.updating ? "Прогноз оновлюється…" : "Прогноз недоступний: перевір дати платежів"
    }
    let last = finamiMonthDay(month.lastDay)
    if plan.rows.isEmpty && plan.isComplete { return "До \(last) немає запланованих змін" }
    let reason = plan.reason.isEmpty ? "" : " \(plan.reason)"
    let missing = plan.missing.map { ". \($0)" } ?? ""
    return "\(finamiShortMoney(plan.closing)) на \(last)\(reason), без щоденних витрат\(missing)"
}

// MARK: - Small parts

/// A large amount that grows with the text size and never takes a second line.
struct FinamiHomeAmount: View {
    let text: String
    var size: CGFloat = 46
    @ScaledMetric(relativeTo: .largeTitle) private var unit: CGFloat = 100
    var body: some View {
        Text(text).font(.system(size: size * unit / 100, weight: .semibold)).tracking(-1).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.4)
    }
}
/// A title with an amount. With very large text, the amount moves below the title.
struct FinamiHomePair: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    var detail: String? = nil
    let value: String
    var muted: Color
    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body).lineLimit(2)
            if let detail { Text(detail).font(.footnote).foregroundStyle(muted) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var number: some View {
        Text(value).font(.body.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
    }
    var body: some View {
        Group {
            if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 4) { names; number } }
            else { HStack(spacing: 12) { names; number } }
        }.multilineTextAlignment(.leading)
    }
}
struct FinamiHomeRule: View {
    let color: Color
    var body: some View { Rectangle().fill(color).frame(height: 1).accessibilityHidden(true) }
}
/// Two or three views in a row. With very large text, they are below each other.
struct FinamiHomeColumns<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var spacing: CGFloat = 8
    @ViewBuilder let content: () -> Content
    var body: some View {
        if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: spacing) { content() } }
        else { HStack(alignment: .top, spacing: spacing) { content() }.fixedSize(horizontal: false, vertical: true) }
    }
}
struct FinamiHomeTile: ViewModifier {
    let color: Color
    let ink: Color
    func body(content: Content) -> some View {
        content.padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(ink)
            .background(color, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
    }
}
extension View {
    func finamiHomeTile(_ color: Color, ink: Color) -> some View { modifier(FinamiHomeTile(color: color, ink: ink)) }
}
/// A title above one amount, for tiles.
struct FinamiHomeFigure: View {
    let title: String
    let value: String
    var size: CGFloat = 23
    var detail: String? = nil
    let muted: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 2)
            FinamiHomeAmount(text: value, size: size)
            if let detail { Text(detail).font(.footnote).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true) }
        }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
    }
}
/// The day, Reports for designs without their tab, hiding of amounts and the menu. The navigation bar is hidden here.
struct FinamiHomeHeader: View {
    @EnvironmentObject private var s: Store
    let title: String
    let reports: Bool
    let palette: FinamiHomePalette
    var body: some View {
        HStack(spacing: 0) {
            Text(title).font(.subheadline).foregroundStyle(palette.muted).frame(maxWidth: .infinity, alignment: .leading)
            if reports {
                NavigationLink { if s.privateAmounts { FinamiPrivacyNotice() } else { Reports() } } label: {
                    Image(systemName: "chart.bar.xaxis").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Звіти").accessibilityIdentifier("qa.home.reports")
            }
            FinamiHideAmountsButton()
            FinamiSignatureMenu()
        }.foregroundStyle(palette.ink).padding(.leading, 20).padding(.trailing, 8).frame(minHeight: 48)
    }
}
/// Own money today. Operations with a later date are named separately: account cards include them, and a balance of one
/// day does not.
struct FinamiTodayFunds: View {
    @EnvironmentObject private var s: Store
    let today: Date
    let muted: Color
    var size: CGFloat = 46
    var title = "Власні кошти сьогодні"
    var body: some View {
        // Nothing is calculated only to be hidden.
        let value: Int64? = s.aggregatesMasked ? nil : s.ownFundsToday(today)
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(muted)
            FinamiHomeAmount(text: value.map { finamiShortMoney($0) } ?? "••••", size: size).accessibilityIdentifier("qa.home.total")
            if let value, value != s.totalOwnFunds {
                Text("Разом із пізнішими операціями " + finamiShortMoney(s.totalOwnFunds)).font(.footnote).foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
struct FinamiHomeEventButton: View {
    let row: FinamiHomeRow
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    var body: some View {
        Button { row.open(open) } label: {
            HStack(spacing: 12) {
                Text(finamiDayNumber(row.date)).font(.title3.weight(.semibold)).monospacedDigit().frame(minWidth: 30, alignment: .leading)
                FinamiHomePair(title: row.title, detail: row.late ? "Прострочено" : nil, value: row.amount, muted: palette.muted)
            }.frame(minHeight: 50).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
/// The nearest events of the month and a link to all payments.
struct FinamiHomeEvents: View {
    @EnvironmentObject private var s: Store
    let title: String
    let schedule: FinamiHomeSchedule
    var paymentsOnly = false
    var showsTotal = true
    var limit = 4
    let palette: FinamiHomePalette
    let open: FinamiHomeOpen
    var body: some View {
        let rows = paymentsOnly ? schedule.payments : schedule.rows
        let shown = Array(rows.prefix(limit))
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if showsTotal { Text(schedule.total).font(.subheadline).foregroundStyle(palette.muted).monospacedDigit() }
            }.padding(.bottom, 4)
            if showsTotal, let note = schedule.note {
                Text(note).font(.footnote).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
            }
            if !schedule.isComplete {
                Text(FinamiHomeSchedule.failure).font(.footnote).fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
            } else if shown.isEmpty {
                Text("Запланованих платежів немає").font(.subheadline).foregroundStyle(palette.muted).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            ForEach(shown) { row in
                FinamiHomeEventButton(row: row, palette: palette, open: open)
                if row.id != shown.last?.id { FinamiHomeRule(color: palette.line) }
            }
            FinamiHomeAllPayments(palette: palette)
        }
    }
}
struct FinamiHomeAllPayments: View {
    @EnvironmentObject private var s: Store
    let palette: FinamiHomePalette
    var body: some View {
        let count = s.upcomingPayments.count
        if count > 0 {
            NavigationLink { FinamiAllUpcomingPayments(maskAmounts: s.privateAmounts) } label: {
                HStack {
                    Text("Усі платежі: \(count)").font(.subheadline.weight(.medium))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(palette.muted)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
}
struct FinamiHomeOperations: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiShell) private var shell
    let operations: [Operation]
    var limit = 5
    let ink: Color
    let open: FinamiHomeOpen
    private func value(_ operation: Operation) -> String {
        if s.operationAmountsMasked(operation) { return "••••" }
        let sign = operation.kind == .transfer ? "" : operation.kind.incoming ? "+" : "−"
        return sign + finamiShortMoney(operation.amount)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if operations.isEmpty { Text("Операцій немає").font(.subheadline).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
            ForEach(Array(operations.prefix(limit))) { operation in
                Button { open.operation(operation) } label: {
                    FinamiHomePair(title: operation.note.isEmpty ? operation.category : finamiMerchantDisplay(operation.note), value: value(operation), muted: ink)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if operations.count > limit {
                Button { shell.selectTab(1) } label: {
                    Text("Ще операцій: \(operations.count - limit)").font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.foregroundStyle(ink)
    }
}

// MARK: - The screen

/// The header, the content of the chosen design, questions to answer, the other blocks and all sheets.
struct FinamiNewHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    let design: FinamiDesign
    let items: [DashboardItem]
    @State private var today = Date()
    @State private var edit: FinamiEdit<Operation>?
    @State private var payment: FinamiPayment?
    @State private var account: Account?

    // Already shown by the design. Everything else that the user has enabled follows below.
    private var shownKinds: Set<DashboardKind> {
        var kinds: Set<DashboardKind> = [.review, .ownFunds]
        switch design {
        case .horizon: kinds.formUnion([.accounts, .obligations])
        case .monthRoute: kinds.insert(.obligations)
        case .monthStack: kinds.formUnion([.categories, .obligations])
        case .accountBars: kinds.formUnion([.accounts, .recent])
        case .heatMap: kinds.insert(.budget)
        case .mosaic, .levels, .nowAndLater: kinds.formUnion([.budget, .obligations])
        default: break
        }
        // These three have room for three accounts only.
        if [.mosaic, .levels, .nowAndLater].contains(design) && s.homeAccounts.count <= 3 { kinds.insert(.accounts) }
        return kinds
    }
    private var open: FinamiHomeOpen {
        FinamiHomeOpen(operation: { edit = .saved($0) },
                       recorded: { id in if let operation = s.db.operations.first(where: { $0.id == id }) { edit = .saved(operation) } },
                       payment: { payment = $0 },
                       account: { account = $0 })
    }
    @ViewBuilder private func content(_ month: FinamiHomeMonth, _ palette: FinamiHomePalette) -> some View {
        switch design {
        case .horizon: FinamiHorizonHome(month: month, today: today, palette: palette, open: open)
        case .monthRoute: FinamiRouteHome(month: month, today: today, palette: palette, open: open)
        case .monthStack: FinamiStackHome(month: month, today: today, palette: palette, open: open)
        case .accountBars: FinamiBarsHome(today: today, palette: palette, open: open)
        case .mosaic: FinamiMosaicHome(month: month, today: today, palette: palette, open: open)
        case .heatMap: FinamiHeatHome(month: month, today: today, palette: palette, open: open)
        case .levels: FinamiLevelsHome(month: month, today: today, palette: palette, open: open)
        default: FinamiSplitHome(month: month, today: today, palette: palette, open: open)
        }
    }
    @ViewBuilder private func page(_ palette: FinamiHomePalette) -> some View {
        let kinds = shownKinds
        let extra = items.filter { !kinds.contains($0.kind) }
        VStack(spacing: 0) {
            FinamiHomeHeader(title: finamiDayTitle(today), reports: design.reportsInMenu, palette: palette)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let month = FinamiHomeMonth(today) { content(month, palette) }
                    FinamiAttentionLink(color: palette.ink)
                    if !extra.isEmpty { FinamiConceptDashboard(design: design, pro: false, date: today, items: extra) }
                }.padding(.horizontal, design.isModuleHome ? 16 : 20).padding(.top, 8).padding(.bottom, 20)
            }
        }
        .foregroundStyle(palette.ink)
        .background(palette.background.ignoresSafeArea())
    }
    var body: some View {
        Group {
            if let palette = FinamiHomePalette.of(design, scheme) { page(palette) }
        }
        .modifier(FinamiTodayModifier(today: $today))
        .sheet(item: $edit) { OpEditor($0) }
        .sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, s.paymentMasked($0.id)) }
        .sheet(item: $account) { account in
            let hidden = s.accountMasked(account.id) || s.db.preferences?.accountsHideOwn == true || s.db.preferences?.accountsHideCredit == true
            FinamiConceptAccountDetails(account: account, date: today, masked: hidden)
        }
    }
}
