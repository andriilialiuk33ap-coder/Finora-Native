import SwiftUI

// «Головна» of the new look. Every block has a view of its own; the blocks of the older homes are not shown here (owner,
// 2026-12-22). Order, hidden blocks and sizes come only from FinamiLookHomeLayout.

extension Store {
    var lookHome: FinamiLookHomeLayout { .init(stored: db.preferences?.lookHomeBlocks, compact: db.preferences?.lookHomeCompact) }
    /// Display settings only. The usual state is stored as nothing, so a later version can change what is usual.
    func changeLookHome(_ update: (inout FinamiLookHomeLayout) -> Void) {
        var next = lookHome
        update(&next)
        guard next != lookHome else { return }
        let usual = FinamiLookHomeLayout(stored: nil, compact: nil)
        changeAppearance {
            $0.lookHomeBlocks = next.storedBlocks == usual.storedBlocks ? nil : next.storedBlocks
            $0.lookHomeCompact = next.storedCompact == usual.storedCompact ? nil : next.storedCompact
        }
    }
    /// «Потребує уваги»: the same saved operations, captured payments and missed dates that the lists behind the rows show.
    func lookAttention(_ now: Date = Date()) -> FinamiLookAttention {
        .init(attention: attentionOperationIDs, review: reviewOperationIDs, pending: capturePending.count, overdue: lookOverdue(now).count, duplicates: similarCount)
    }
    /// Missed dates, the earliest first. Without a complete schedule every late payment still counts once.
    func lookOverdue(_ now: Date = Date()) -> [FinamiDuePayment] {
        let today = Calendar.current.startOfDay(for: now)
        if let due = duePayments(before: today) { return due.sorted { $0.occurrence.date < $1.occurrence.date } }
        return upcomingPayments.filter { $0.date < today && $0.amount > 0 }
            .map { .init(payment: $0, occurrence: .init(id: $0.id, paymentID: $0.id, date: $0.date, amount: $0.amount, projected: false)) }
    }
    /// Planned dates from today to the end of the month. nil: a schedule cannot be calculated completely.
    func lookPlanned(_ now: Date = Date()) -> [FinamiDuePayment]? {
        let calendar = Calendar.current, today = calendar.startOfDay(for: now)
        guard let end = calendar.dateInterval(of: .month, for: now)?.end else { return nil }
        return duePayments(before: end)?.filter { $0.occurrence.date >= today }.sorted { $0.occurrence.date < $1.occurrence.date }
    }
    /// «2 800 ₴» or «2 800 ₴ + 10 USD»: currencies are never added together. nil when a sum does not fit.
    func lookSum(_ rows: [FinamiDuePayment]) -> String? {
        var parts: [String] = []
        for code in ["UAH", "USD"] {
            guard let total = finamiSafeSum(rows.filter { $0.payment.currency == code }.map(\.occurrence.amount)) else { return nil }
            if total > 0 || (code == "UAH" && !rows.contains { $0.payment.currency == "USD" }) { parts.append(finamiShortMoney(total, code)) }
        }
        return parts.joined(separator: " + ")
    }
}

struct FinamiLookHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiShell) private var shell
    @AppStorage(FinamiFocusMonth.key) private var focusMonth = ""
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var today = Date()
    @State private var editing = false
    @State private var window: FinamiLookPlace?
    @State private var paying = false
    @State private var balanceReasons = false
    @State private var payment: FinamiPayment?
    /// The eye of «Що оплатити» at the moment a window opened from it; the window and its checkout hide the same sums.
    @State private var payMask = false

    private var charts: Bool { s.db.preferences?.noCharts != true }

    // MARK: Frame

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(finamiLookToday(today)).font(.footnote).foregroundStyle(look.muted)
                Text("Головна").font(.largeTitle.weight(.bold)).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
            }.frame(maxWidth: .infinity, alignment: .leading)
            FinamiHideAmountsButton().foregroundStyle(look.ink).background(look.control, in: Circle())
            Button { editing = true } label: { FinamiLookRound(symbol: "pencil") }.buttonStyle(.plain)
                .accessibilityLabel("Змінити блоки головної").accessibilityIdentifier("qa.look.home.edit")
        }
    }
    var body: some View {
        let layout = s.lookHome, stored = DashboardItem.merged(s.db.dashboard)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                FinamiLookPriceRises(now: today, hidden: isHidden([.subscriptions], stored))
                if layout.shown.isEmpty {
                    FinamiLookCard {
                        FinamiLookEmpty(text: "Усі блоки сховано. Натисни олівець угорі, щоб повернути їх.", icon: "square.grid.2x2")
                    }
                }
                ForEach(layout.shown) { block in
                    draw(block, compact: layout.compact.contains(block), stored: stored)
                        .accessibilityElement(children: .contain).accessibilityIdentifier("qa.look.block." + block.rawValue)
                }
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
        }
        .modifier(FinamiTodayModifier(today: $today))
        .finamiSimilarCount(s)
        .sheet(isPresented: $editing) { FinamiLookHomeEditor().environmentObject(s) }
        .sheet(isPresented: $paying) { FinamiLookPayList().environment(\.finamiMask, payMask).environmentObject(s) }
        .sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, payMask).environmentObject(s) }
        .finamiLookWindow($window)
    }
    @ViewBuilder private func draw(_ block: FinamiLookBlock, compact: Bool, stored: [DashboardItem]) -> some View {
        switch block {
        case .balance: balance(compact, stored: stored)
        case .attention: attention(compact)
        case .reminders: reminders(compact, hidden: isHidden([.reminders], stored))
        case .subscriptions: subscriptions(compact, hidden: isHidden([.subscriptions], stored))
        case .toPay: toPay(compact, hidden: isHidden([.monthlyPayments, .obligations], stored))
        case .installments: installments(compact, hidden: isHidden([.installments, .obligations], stored))
        case .withDebts: withDebts(compact, hidden: isHidden([.balance, .ownFunds, .debt], stored))
        case .cashflow: cashflow(compact, hidden: isHidden([.cashflow], stored))
        case .categories: categories(compact, hidden: isHidden([.categories], stored))
        case .accounts: accounts(compact, hidden: isHidden([.accounts], stored))
        case .paymentCalendar: calendar(compact, hidden: isHidden([.paymentCalendar], stored))
        case .limits: limits(compact)
        case .goals: goals(compact, hidden: isHidden([.goals], stored))
        }
    }
    /// The eye of an old block also covers the new block with the same sum.
    private func isHidden(_ kinds: [DashboardKind], _ stored: [DashboardItem]) -> Bool {
        stored.contains { kinds.contains($0.kind) && $0.hideAmounts == true }
    }

    // MARK: Balance

    private var balanceFigures: FinamiLookBalanceFigures {
        let noCredit = s.creditTotalsNeedRate
        return .init(own: s.allTotalsNeedRate ? nil : s.ownFundsToday(today), limit: noCredit ? nil : s.totalCreditLimit,
                     free: noCredit ? nil : s.totalAvailableCredit, used: noCredit ? nil : s.totalCreditUsed)
    }
    private func paint(_ part: FinamiLookBalance.Part) -> Color { part == .own ? look.bar : part == .free ? look.creditBar : look.expenseBar }
    private func title(_ part: FinamiLookBalance.Part) -> String { part == .own ? "Власні" : part == .free ? "Вільний кредит" : "Використано" }
    private func balanceText(_ value: Int64?, needsRate: Bool, masked: Bool) -> String {
        masked ? "••••" : value.map { finamiShortMoney($0) } ?? (needsRate ? Store.needsRateText : "Недоступно")
    }
    private func tapBalanceEye(card: Bool, shown: Bool) {
        switch FinamiLookBalanceEye.tap(policy: s.privacyPolicy.masksBalanceTotals, card: card, shown: shown) {
        case .reasons: balanceReasons = true
        case .hide, .show:
            s.change { d in
                var blocks = DashboardItem.merged(d.dashboard)
                for index in blocks.indices where blocks[index].kind == .balance { blocks[index].hideAmounts = card ? nil : true }
                d.dashboard = blocks
            }
        }
    }
    /// Mock-up Д3: the round button beside the eye goes through own funds, the credit limit and both; the bar shows which
    /// parts are in the chosen sum. The eye of an old block with the same sum hides that sum here too.
    private func balance(_ compact: Bool, stored: [DashboardItem]) -> some View {
        let figures = balanceFigures, choice = FinamiLookBalance.stored(s.db.preferences?.lookBalance, hasCredit: figures.hasCredit)
        let card = isHidden([.balance], stored), everything = card || s.privacyPolicy.masksBalanceTotals
        let ownHidden = everything || isHidden([.ownFunds, .allAvailable], stored)
        let creditHidden = everything || isHidden([.creditPortfolio, .creditDebt, .availableCredit, .creditLimit, .allAvailable], stored)
        let masked = choice == .own ? ownHidden : choice == .credit ? creditHidden : ownHidden || creditHidden
        let night = look.skin == .night
        let sum: String = balanceText(figures.value(choice), needsRate: choice == .credit ? s.creditTotalsNeedRate : s.allTotalsNeedRate, masked: masked)
        let spoken: String = choice.title + ": " + (masked ? "приховано" : sum)
        let size: CGFloat = compact ? 24 : night ? 44 : 34
        return FinamiLookCard(.balance, padding: night ? 2 : compact ? 14 : 18) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 0) {
                    Text(choice.title).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
                    if figures.hasCredit {
                        Button { s.changeAppearance { $0.lookBalance = choice.next == .own ? nil : choice.next.rawValue } } label: {
                            FinamiLookRound(symbol: "arrow.triangle.2.circlepath", side: 34)
                        }.buttonStyle(.plain).accessibilityLabel("Показати інший баланс").accessibilityValue(choice.title)
                            .accessibilityHint("Далі: " + choice.next.title).accessibilityIdentifier("qa.look.balance.next")
                    }
                    Button { tapBalanceEye(card: card, shown: masked) } label: { FinamiLookRound(symbol: masked ? "eye.slash" : "eye", side: 34) }.buttonStyle(.plain)
                        .accessibilityLabel("Приховати або показати суми картки балансу").accessibilityValue(masked ? "Приховано" : "Показано").accessibilityIdentifier("qa.look.balance.eye")
                }
                Button { window = .accounts } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sum)
                            .font(.system(size: size, weight: night ? .heavy : .bold, design: night ? .rounded : .default))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                            .accessibilityLabel(spoken)
                            .accessibilityIdentifier("qa.look.balance")
                        if figures.hasCredit && !compact {
                            if charts && !ownHidden && !creditHidden { balanceBar(figures.shares, choice) }
                            ForEach(FinamiLookBalance.Part.allCases, id: \.self) { part in
                                let own = part == .own
                                FinamiLookPair(balanceText(figures.amount(part), needsRate: own ? s.allTotalsNeedRate : s.creditTotalsNeedRate, masked: own ? ownHidden : creditHidden)) {
                                    HStack(spacing: 8) {
                                        Circle().fill(paint(part)).frame(width: 8, height: 8).accessibilityHidden(true)
                                        Text(title(part)).foregroundStyle(look.muted)
                                    }
                                }.font(.footnote)
                            }
                        }
                        if let minus = s.otherMinusText(masked: ownHidden) {
                            Text(minus).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("qa.look.minus")
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("Відкрити рахунки")
            }
        }.finamiHiddenAmounts($balanceReasons)
    }
    /// Hidden together with the sums: the lengths would show the shares.
    private func balanceBar(_ shares: [FinamiLookBalanceFigures.Share], _ choice: FinamiLookBalance) -> some View {
        GeometryReader { box in
            let space = max(0, box.size.width - 3 * CGFloat(max(0, shares.count - 1)))
            HStack(spacing: 3) {
                ForEach(shares, id: \.part) { item in
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(choice.includes(item.part) ? paint(item.part) : look.track)
                        .frame(width: space * CGFloat(item.share))
                }
            }
        }.frame(height: shares.isEmpty ? 0 : 12).padding(.vertical, shares.isEmpty ? 0 : 6).accessibilityHidden(true)
    }

    // MARK: Accounts and the calendar

    /// Every sum is hidden by its own account; there is no total here that could give it away.
    private func accounts(_ compact: Bool, hidden: Bool) -> some View {
        let all = s.homeAccounts, shown = Array(all.prefix(compact ? 3 : 6))
        return Button { window = .accounts } label: {
            FinamiLookCard {
                VStack(alignment: .leading, spacing: 8) {
                    FinamiLookHeading(title: "Рахунки", value: all.isEmpty ? "›" : "\(all.count) · Усі ›")
                    if all.isEmpty { FinamiLookEmpty(text: s.db.accounts.isEmpty ? "Рахунків ще немає." : "Усі рахунки сховано з головної.", icon: "wallet.pass") }
                    ForEach(shown) { account in
                        s.lookAccountLine(account, masked: hidden || s.accountMasked(account.id)).frame(minHeight: 40)
                    }
                    if all.count > shown.count { Text("Ще \(all.count - shown.count)").font(.footnote).foregroundStyle(look.muted) }
                }
            }
        }.buttonStyle(.plain).accessibilityHint("Відкрити рахунки")
    }
    private func calendar(_ compact: Bool, hidden: Bool) -> some View {
        FinamiLookCalendar(home: true, compact: compact).environment(\.finamiMask, hidden)
    }

    // MARK: Limits of categories

    /// Л3: three rings. The small size leaves out what is left; every limit is in the window behind the card.
    private func limits(_ compact: Bool) -> some View {
        let masked = s.aggregatesMasked, month = s.month(today)
        let all = finamiLookLimits(s.monthLimits(today).mapValues(\.total), masked: masked) { FinamiBudgetUsage.calculate(month, now: today, category: $0).actual }
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return Button { window = .budgets } label: {
            FinamiLookCard {
                VStack(alignment: .leading, spacing: 12) {
                    FinamiLookHeading(title: "Ліміти категорій", value: all.isEmpty ? "›" : "\(all.count) · усі ›")
                    if all.isEmpty { FinamiLookEmpty(text: "Лімітів ще немає. Натисни, щоб задати.", icon: "speedometer") }
                    else { layout { ForEach(all.prefix(3)) { limitRing($0, masked: masked, compact: compact) } } }
                }
            }
        }.buttonStyle(.plain).accessibilityHint("Відкрити бюджети й ліміти").accessibilityIdentifier("qa.look.limits.open")
    }
    private func limitRing(_ row: FinamiLookLimit, masked: Bool, compact: Bool) -> some View {
        let over = row.level == .over && !masked
        let color = row.level == .over ? look.dangerBar : row.level == .near ? look.expenseBar : look.incomeBar
        let left = masked ? "••••" : over ? "+" + finamiShortMoney(row.left == .min ? .max : -row.left) : "ще " + finamiShortMoney(row.left)
        let spoken = masked ? "Суми приховано" : "\(row.percent)%, " + (over ? "перевищено на " + String(left.dropFirst()) : "лишилось " + String(left.dropFirst(3)))
        return VStack(spacing: 4) {
            FinamiLookShareRing(share: masked ? 0 : row.share, text: masked ? "••" : "\(row.percent)%", color: color)
            Text(row.category).font(.subheadline).lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
            if !compact { Text(left).font(.footnote).monospacedDigit().foregroundStyle(over ? look.danger : look.muted).lineLimit(1).minimumScaleFactor(0.7) }
        }.frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(row.category).accessibilityValue(spoken)
    }

    // MARK: Goals

    /// Ц1б: what is set aside, what is left and how much a month reaches the goal in time. The small size shows the nearest goal.
    private func goals(_ compact: Bool, hidden: Bool) -> some View {
        let all = s.db.obligations.filter { $0.kind == .goal }.sorted(by: finamiLookOpenFirst)
        let shown = Array(all.prefix(compact ? 1 : 3))
        return Button { window = .goals } label: {
            FinamiLookCard {
                VStack(alignment: .leading, spacing: 12) {
                    FinamiLookHeading(title: "Цілі", value: all.isEmpty ? "›" : "\(all.count) · усі ›")
                    if all.isEmpty { FinamiLookEmpty(text: "Цілей ще немає. Натисни, щоб додати першу.", icon: "target") }
                    ForEach(shown) { o in
                        if o.id != shown.first?.id { Divider().overlay(look.line) }
                        goalRow(o, masked: hidden || s.paymentMasked(o.id))
                    }
                }.multilineTextAlignment(.leading)
            }
        }.buttonStyle(.plain).accessibilityHint("Відкрити цілі").accessibilityIdentifier("qa.look.goals.open")
    }
    private func goalRow(_ o: Obligation, masked: Bool) -> some View {
        // The last day is not late yet: all that is left is needed today.
        let monthly = Calendar.current.isDate(o.due, inSameDayAs: today) ? o.remaining : finamiGoalMonthly(remaining: o.remaining, until: o.due, now: today)
        let plan = finamiGoalPlan(remaining: o.remaining, monthly: monthly, day: finamiLookDay(o.due))
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            // The share of a hidden goal would give its sums away.
            FinamiLookShareRing(share: masked ? 0 : finamiShare(o.paid, of: o.target), text: masked ? "••" : "\(finamiPercent(o.paid, of: o.target) ?? 0)%", color: look.incomeBar)
            VStack(alignment: .leading, spacing: 3) {
                FinamiLookPair(masked ? "••••" : finamiShortMoney(o.paid), weight: .semibold) { Text(o.name) }.font(.subheadline)
                Group {
                    if plan != .done { FinamiLookPair(masked ? "••••" : finamiShortMoney(o.remaining), color: look.muted) { Text("Залишилося") } }
                    switch plan {
                    case .done: Text("Готово").foregroundColor(look.positive)
                    case .late(let day): Text("Термін минув " + day).foregroundColor(look.danger)
                    case .monthly(let day, let sum): FinamiLookPair(masked ? "••••" : "≈ " + finamiShortMoney(sum), color: look.positive) { Text("До \(day), щомісяця") }
                    }
                }.font(.footnote).foregroundStyle(look.muted)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.accessibilityElement(children: .combine)
    }

    // MARK: Attention

    @ViewBuilder private func attention(_ compact: Bool) -> some View {
        let state = s.lookAttention(today)
        FinamiLookCard(.attention) {
            VStack(alignment: .leading, spacing: 10) {
                FinamiLookHeading(title: "Потребує уваги", value: state.caption)
                if state.isEmpty { if !compact { FinamiLookEmpty(text: "Нових операцій і прострочених платежів немає.") } }
                else if compact { FinamiLookTaskLink(title: "Переглянути все", count: state.total, symbol: "checklist", mark: .blue, id: "all") { FinamiLookQueue() } }
                else { VStack(spacing: 6) { ForEach(state.rows, id: \.self) { row in FinamiLookTaskLink(row, state) } } }
            }
        }
    }

    // MARK: One payment, one block

    private var nextSubscriptions: [FinamiPayment] { Array(s.upcomingPayments.filter(\.subscription).prefix(2)) }
    private func openInstallments(_ compact: Bool) -> [Obligation] {
        Array(s.db.obligations.filter { $0.kind == .installment && $0.remaining > 0 }.sorted(by: finamiLookOpenFirst).prefix(compact ? 1 : 3))
    }
    private var places: FinamiLookPaymentPlaces {
        let layout = s.lookHome, compact = Set(layout.compact)
        return .init(shown: layout.shown, compact: compact, subscriptions: nextSubscriptions.map { .init(id: $0.id, date: $0.date) },
                     installments: openInstallments(compact.contains(.installments)).map { .init(id: $0.id, date: $0.due) },
                     planned: (s.lookPlanned(today) ?? []).map { .init(id: $0.payment.id, date: $0.occurrence.date) })
    }

    // MARK: Reminders

    private struct Notice: Identifiable {
        enum Target { case reminder(PersonalReminder), debt(String), budgets }
        let id: String, title: String, detail: String, value: String, symbol: String
        let mark: FinamiLook.Mark
        let target: Target
        /// The day on the leaf; a warning without a date keeps its icon.
        var date: Date? = nil
        var soon = false, late = false, positive = false, alarming = false
    }
    /// Reminders, debts that are due within a month and exceeded limits: everything with a date or a threshold, in one list.
    private func notices(hidden: Bool) -> [Notice] {
        let calendar = Calendar.current, day = calendar.startOfDay(for: today)
        let week = calendar.date(byAdding: .day, value: 8, to: day) ?? day, month = calendar.date(byAdding: .day, value: 32, to: day) ?? day
        let dates = s.reminderNextDates(now: today), payments = Dictionary(s.upcomingPayments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var dated: [(Date, Notice)] = []
        var linked = Set<String>()
        for reminder in s.db.reminders ?? [] {
            guard let date = dates[reminder.id] else { continue }
            let payment = reminder.linkedID.flatMap { payments[$0] }, subscription = payment?.subscription == true
            if let id = reminder.linkedID { linked.insert(id) }
            var value = ""
            if let payment { value = hidden || s.paymentMasked(payment.id) ? "••••" : finamiShortMoney(payment.amount, payment.currency) }
            dated.append((date, .init(id: "reminder-" + reminder.id, title: reminder.hideDetails || s.privateAmounts ? "Нагадування" : reminder.title,
                                      detail: finamiDaysUntilText(date, now: today), value: value,
                                      symbol: subscription ? "repeat" : payment == nil ? "bell" : "calendar", mark: subscription ? .violet : .blue,
                                      target: .reminder(reminder), date: date, soon: date < week)))
        }
        for debt in s.db.obligations where debt.kind == .owed && debt.remaining > 0 && debt.due < month && !linked.contains(debt.id) {
            let late = debt.due < day
            dated.append((debt.due, .init(id: "debt-" + debt.id, title: debt.name + ": має повернути", detail: late ? "прострочено" : finamiDaysUntilText(debt.due, now: today),
                                          value: hidden || s.paymentMasked(debt.id) ? "••••" : "+" + finamiShortMoney(debt.remaining), symbol: "arrow.down.left", mark: late ? .red : .green,
                                          target: .debt(debt.id), date: debt.due, soon: debt.due < week, late: late, positive: true)))
        }
        var rows = dated.sorted { $0.0 < $1.0 }.map(\.1)
        // A warning about a limit reveals the sum behind it, so hidden totals leave no warning.
        if !hidden && !s.aggregatesMasked {
            let month = s.month(today)
            for (category, limit) in s.monthLimits(today).mapValues(\.total).sorted(by: { $0.key < $1.key }) {
                let spent = FinamiBudgetUsage.calculate(month, now: today, category: category).actual
                guard spent > limit, let percent = finamiPercent(spent, of: limit) else { continue }
                rows.append(.init(id: "limit-" + category, title: category + ": ліміт перевищено", detail: "\(finamiShortMoney(spent)) з \(finamiShortMoney(limit))",
                                  value: "\(percent)%", symbol: "chart.pie", mark: .red, target: .budgets, alarming: true))
            }
        }
        return rows
    }
    private func noticeRow(_ row: Notice) -> some View {
        HStack(spacing: 12) {
            if let date = row.date { FinamiLookDateLeaf(date: date, soon: row.soon, late: row.late) }
            else { FinamiLookIcon(symbol: row.symbol, mark: row.mark).frame(width: 46, height: 48) }
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                Text(row.detail).font(.footnote).foregroundStyle(row.late ? look.danger : look.muted).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !row.value.isEmpty {
                Text(row.value).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).layoutPriority(1)
                    .foregroundStyle(row.alarming ? look.danger : row.positive ? look.positive : look.ink)
            }
        }.frame(minHeight: 44).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func reminders(_ compact: Bool, hidden: Bool) -> some View {
        let all = notices(hidden: hidden), named = places.ids
        // The payment itself is already on Home, so its reminder only comes as a notification.
        let rows = all.filter { row in
            if case .reminder(let reminder) = row.target, let id = reminder.linkedID { return !named.contains(id) }
            return true
        }
        let shown = Array(rows.prefix(compact ? 1 : 3))
        // The page behind it lists reminders only, so debts and limits are shown here but not counted.
        let count = all.filter { $0.id.hasPrefix("reminder-") }.count
        FinamiLookCard(.reminders) {
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink { ReminderList() } label: { FinamiLookHeading(title: "Нагадування", value: count > 0 ? "\(count) · усі ›" : all.isEmpty ? "немає" : "усі ›").frame(minHeight: 44).contentShape(Rectangle()) }
                    .accessibilityIdentifier("qa.look.reminders.all")
                if rows.isEmpty && !all.isEmpty {
                    Text("Нагадування про платежі прийдуть вчасно. Самі платежі показано в інших блоках.").font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
                } else if rows.isEmpty && !compact {
                    NavigationLink { ReminderEditor(.new(.init(date: Date().addingTimeInterval(3600)))) } label: { FinamiLookEmpty(text: "Додати нагадування", icon: "plus.circle").contentShape(Rectangle()) }
                }
                ForEach(shown) { row in
                    if row.id != shown.first?.id { Divider().overlay(look.line) }
                    switch row.target {
                    case .reminder(let reminder): NavigationLink { ReminderEditor(.saved(reminder)) } label: { noticeRow(row) }
                    case .debt: Button { window = .debts } label: { noticeRow(row) }
                    case .budgets: Button { window = .budgets } label: { noticeRow(row) }
                    }
                }
            }.buttonStyle(.plain)
        }
    }

    // MARK: Subscriptions

    private struct Charge: Identifiable {
        let id: String, record: SubscriptionRecord, day: Int, paid: Bool
    }
    /// The charges of this month: paid ones and those that are still to come.
    private func charges(_ records: [SubscriptionRecord]) -> [Charge] {
        let calendar = Calendar.current
        guard let month = calendar.dateInterval(of: .month, for: today) else { return [] }
        var result: [Charge] = []
        let coming = Dictionary(s.upcomingPayments.filter(\.subscription).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for record in records {
            for paid in record.payments where month.contains(paid.date) && paid.date < month.end {
                result.append(.init(id: "paid-" + paid.id, record: record, day: calendar.component(.day, from: paid.date), paid: true))
            }
            for row in (coming[record.id]?.occurrences(in: .init(start: month.start, end: month.end)) ?? []).prefix(6) {
                result.append(.init(id: row.id, record: record, day: calendar.component(.day, from: row.date), paid: false))
            }
        }
        return result
    }
    private func scale(_ charges: [Charge]) -> some View {
        let calendar = Calendar.current
        let days = calendar.range(of: .day, in: .month, for: today)?.count ?? 31, now = calendar.component(.day, from: today)
        let marks = finamiScaleMarks(days: charges.map(\.day)), place = finamiScaleFraction(day: now, days: days)
        return GeometryReader { box in
            let side: CGFloat = 30, width = max(1, box.size.width - side)
            let x: (Double) -> CGFloat = { side / 2 + width * CGFloat($0) }
            ZStack(alignment: .topLeading) {
                Capsule().fill(look.track).frame(height: 3).offset(y: 38)
                Capsule().fill(look.skin.flat ? look.bar : look.dayBar.opacity(0.7)).frame(width: x(place), height: 3).offset(y: 38)
                Capsule().fill(look.today).frame(width: 3, height: 23).position(x: x(place), y: 39.5)
                Text("сьогодні").font(.system(size: 11)).foregroundStyle(look.today).fixedSize()
                    .position(x: min(max(x(place), 26), box.size.width - 26), y: 8)
                ForEach(marks) { mark in
                    let charge = charges[mark.items[0]]
                    FinamiSubscriptionTile(id: charge.record.id, name: charge.record.name, tint: look.accent, side: side)
                        .opacity(charge.paid ? 0.5 : 1)
                        .overlay(alignment: .topTrailing) {
                            if mark.items.count > 1 {
                                Text(String(mark.items.count)).font(.system(size: 10, weight: .bold)).foregroundStyle(look.counter(.violet).ink)
                                    .frame(width: 16, height: 16).background(look.counter(.violet).fill, in: Circle()).offset(x: 5, y: -5)
                            }
                        }
                        .position(x: x(finamiScaleFraction(day: mark.day, days: days)), y: 39.5)
                }
                Text("1").position(x: side / 2, y: 66)
                Text(String(days)).position(x: box.size.width - side / 2, y: 66)
            }.font(.system(size: 11)).foregroundStyle(look.muted)
        }.frame(height: 74).accessibilityHidden(true)
    }
    @ViewBuilder private func subscriptions(_ compact: Bool, hidden: Bool) -> some View {
        let records = (s.db.subscriptions ?? []).filter(\.active), hiddenIDs = Set(s.db.preferences?.designHiddenSubscriptions ?? [])
        let masked = hidden || s.privateAmounts || records.contains { hiddenIDs.contains($0.id) }
        let monthly = masked ? nil : SubscriptionRecord.monthlyUAH(records, hidden: hiddenIDs)
        let next = nextSubscriptions
        Button { window = .subscriptions } label: {
            FinamiLookCard(.subscriptions) {
                VStack(alignment: .leading, spacing: 10) {
                    FinamiLookHeading(title: "Підписки", value: records.isEmpty ? nil : masked ? "•••• / міс" : monthly.map { finamiShortMoney($0) + " / міс" } ?? "\(records.count) активних", strong: true)
                    if records.isEmpty { FinamiLookEmpty(text: "Активних підписок немає. Натисни, щоб додати.", icon: "repeat") }
                    else if !compact {
                        // The scale shows days, not money, so it stays when amounts are hidden.
                        if !typeSize.isAccessibilitySize { scale(charges(records)) }
                        ForEach(next) { payment in
                            FinamiLookPair(hidden || s.paymentMasked(payment.id) ? "••••" : finamiShortMoney(payment.amount, payment.currency)) {
                                HStack(spacing: 9) {
                                    FinamiSubscriptionTile(id: payment.id, name: payment.name, tint: look.accent, side: 26)
                                    Text(payment.name) + Text(" · " + finamiLookDay(payment.date)).foregroundColor(look.muted)
                                }
                            }.font(.subheadline)
                        }
                    }
                }
            }
        }.buttonStyle(.plain)
    }

    // MARK: What to pay

    private func openPayList(_ hidden: Bool) { payMask = hidden; paying = true }
    private func openPayment(_ payment: FinamiPayment, _ hidden: Bool) { payMask = hidden; self.payment = payment }
    @ViewBuilder private func toPay(_ compact: Bool, hidden: Bool) -> some View {
        let planned = s.lookPlanned(today), late = s.lookOverdue(today)
        let masked = hidden || s.aggregatesMasked
        FinamiLookCard(.toPay) {
            VStack(alignment: .leading, spacing: 10) {
                Button { openPayList(hidden) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        FinamiLookHeading(title: "Що оплатити", value: masked ? "••••" : planned.flatMap(s.lookSum) ?? "Недоступно", strong: true)
                        if let planned {
                            Text("до кінця \(finamiLookMonthGenitive(today)) · " + (planned.isEmpty ? "платежів немає" : "\(planned.count) " + finamiUkrainianCount(planned.count, "платіж", "платежі", "платежів")))
                                .font(.footnote).foregroundStyle(look.muted)
                        } else {
                            Text("Перевір дати й суми в графіках платежів").font(.footnote).foregroundStyle(look.warning)
                        }
                    }.contentShape(Rectangle())
                }.accessibilityElement(children: .combine)
                if let first = late.first {
                    let sum = late.count == 1 ? (hidden || s.paymentMasked(first.payment.id) ? "••••" : finamiShortMoney(first.occurrence.amount, first.payment.currency))
                        : masked ? "••••" : s.lookSum(late) ?? "Недоступно"
                    Button { openPayList(hidden) } label: {
                        FinamiLookPair(sum) {
                            Text(late.count == 1 ? "Прострочено: \(first.payment.name) · \(finamiLookDay(first.occurrence.date))"
                                 : "Прострочено: \(late.count) " + finamiUkrainianCount(late.count, "платіж", "платежі", "платежів")).foregroundStyle(look.warning)
                        }.font(.subheadline).padding(.horizontal, 10).padding(.vertical, 8).frame(minHeight: 44)
                            .background(look.overdueStrip, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.look.toPay.overdue")
                }
                if !compact, let planned, !planned.isEmpty {
                    let split = places, names = Set(split.toPay)
                    let rows = Array(planned.filter { names.contains(.init(id: $0.payment.id, date: $0.occurrence.date)) }.prefix(3))
                    VStack(spacing: 0) {
                        ForEach(rows, id: \.occurrence.id) { row in
                            let face = FinamiLookPair(hidden || s.paymentMasked(row.payment.id) ? "••••" : finamiShortMoney(row.occurrence.amount, row.payment.currency)) {
                                Text(row.payment.name) + Text(" · " + finamiLookDay(row.occurrence.date)).foregroundColor(look.muted)
                            }.font(.subheadline).padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                            // A later date of the same payment opens nothing: the details are about the earliest unpaid one.
                            if row.isFirstUnpaid { Button { openPayment(row.payment, hidden) } label: { face } } else { face }
                        }
                        let more = [split.more > 0 ? "Ще \(split.more)" : nil, split.elsewhere > 0 ? "У своїх блоках: \(split.elsewhere)" : nil].compactMap { $0 }
                        if !more.isEmpty {
                            Button { openPayList(hidden) } label: { Text(more.joined(separator: " · ") + " ›").font(.footnote).foregroundStyle(look.muted).padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }
                        }
                    }
                }
            }.buttonStyle(.plain)
            if !compact, !late.isEmpty || planned?.isEmpty == false {
                Button("Позначити оплачене") { openPayList(hidden) }.buttonStyle(FinamiLookButtonStyle(role: .main(.violet)))
                    .padding(.top, 10).accessibilityIdentifier("qa.look.toPay.mark")
            }
        }
    }

    // MARK: Installments

    /// Every row has its own sum, hidden by its own contract, so there is no total that could give one away.
    private func installments(_ compact: Bool, hidden: Bool) -> some View {
        let open = s.db.obligations.filter { $0.kind == .installment && $0.remaining > 0 }
        let shown = openInstallments(compact), day = Calendar.current.startOfDay(for: today)
        return Button { window = .installments } label: {
            FinamiLookCard(.toPay) {
                VStack(alignment: .leading, spacing: 14) {
                    FinamiLookHeading(title: "Розстрочки", value: open.isEmpty ? "немає ›" : "\(open.count) · усі ›")
                    ForEach(shown) { o in
                        let late = o.due < day, count = o.lookCount
                        VStack(alignment: .leading, spacing: 6) {
                            FinamiLookPair(hidden || s.paymentMasked(o.id) ? "••••" : finamiShortMoney(o.remaining), weight: .semibold) { Text(o.name) }.font(.subheadline)
                            if let count { FinamiLookSteps(paid: count.paid, total: count.total) }
                            (Text((late ? "прострочено · " : "наступний ") + finamiLookDay(o.due) + " · " + (hidden || s.paymentMasked(o.id) ? "••••" : finamiShortMoney(o.nextCharge))).foregroundColor(late ? look.danger : look.muted)
                                + Text(count.map { " · сплачено \($0.paid) з \($0.total)" } ?? "").foregroundColor(look.muted)).font(.footnote).fixedSize(horizontal: false, vertical: true)
                        }.accessibilityElement(children: .combine)
                    }
                }.multilineTextAlignment(.leading)
            }
        }.buttonStyle(.plain).accessibilityHint("Відкрити розстрочки").accessibilityIdentifier("qa.look.installments.open")
    }

    // MARK: Together with debts

    private func withDebts(_ compact: Bool, hidden: Bool) -> some View {
        let debts = s.db.obligations.filter { $0.kind == .owed || $0.kind == .owe }
        let sums = finamiWithDebts(own: s.ownFundsToday(today), owed: debts.filter { $0.kind == .owed }.map(\.remaining), owe: debts.filter { $0.kind == .owe }.map(\.remaining))
        let masked = hidden || s.aggregatesMasked || debts.contains { s.paymentMasked($0.id) }
        let value = masked ? "••••" : s.allTotalsNeedRate ? Store.needsRateText : sums.map { finamiShortMoney($0.total) } ?? "Недоступно"
        return Button { window = .debts } label: {
            FinamiLookCard(.withDebts) {
                VStack(alignment: .leading, spacing: 6) {
                    FinamiLookHeading(title: "Разом з боргами", value: value, strong: true)
                    if !masked, !compact, !s.allTotalsNeedRate, let sums {
                        Text("\(finamiShortMoney(s.ownFundsToday(today))) на рахунках + \(finamiShortMoney(sums.owed)) мені винні − \(finamiShortMoney(sums.owe)) я винен")
                            .font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }.buttonStyle(.plain)
    }

    // MARK: Income and expenses

    private func flow(_ title: String, _ value: Int64, share: Double, color: Color, masked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            FinamiLookPair(masked ? "••••" : finamiShortMoney(value)) { Text(title) }.font(.subheadline)
            if charts && !masked { FinamiLookBar(share: share, color: color) }
        }
    }
    private func cashflow(_ compact: Bool, hidden: Bool) -> some View {
        let figures = s.dashboardMetrics(today), masked = hidden || s.aggregatesMasked, top = max(figures.income, figures.expense)
        let difference = figures.income.subtractingReportingOverflow(figures.expense).partialValue, month = finamiMonthName(today).lowercased()
        return Button(action: openMonthReport) {
            FinamiLookCard(.cashflow) {
                VStack(alignment: .leading, spacing: 10) {
                    FinamiLookHeading(title: "Доходи та витрати", value: month)
                    if masked || figures.income > 0 { flow("Доходи", figures.income, share: finamiShare(figures.income, of: top), color: look.incomeBar, masked: masked) }
                    else { Text("Доходів за \(month) ще немає").font(.subheadline).foregroundStyle(look.muted) }
                    flow("Витрати", figures.expense, share: finamiShare(figures.expense, of: top), color: look.expenseBar, masked: masked)
                    if !masked && !compact && figures.income > 0 {
                        FinamiLookPair((difference > 0 ? "+" : "") + finamiShortMoney(difference), color: difference >= 0 ? look.positive : look.warning, weight: .semibold) { Text("Різниця").foregroundStyle(look.muted) }.font(.subheadline)
                    }
                }
            }
        }.buttonStyle(.plain).accessibilityHint("Відкрити звіти")
    }
    /// The blocks are about this month, so Reports open on it and not on the year.
    private func openMonthReport() {
        focusMonth = ""
        if s.db.preferences?.reportsPeriod != "month" { s.changeAppearance { $0.reportsPeriod = "month" } }
        shell.selectTab(3)
    }

    // MARK: Categories

    private func categoryRow(_ share: FinamiLookCategoryShare, color: Color) -> some View {
        let parts = finamiCategoryParts(share.name)
        return HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            // One icon for one category: the one from its name, or none.
            if let emoji = parts.emoji { Text(emoji).font(.subheadline).accessibilityHidden(true) }
            Text(parts.name).font(.subheadline).foregroundStyle(share.isRest ? look.muted : look.ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1).frame(maxWidth: .infinity, alignment: .leading)
            Text(share.percent).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(look.ink).fixedSize()
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel("\(parts.name), \(share.percent), \(finamiShortMoney(share.amount))")
    }
    private func categories(_ compact: Bool, hidden: Bool) -> some View {
        let figures = s.dashboardMetrics(today), month = finamiMonthName(today).lowercased()
        return Button(action: openMonthReport) {
            FinamiLookCard {
                VStack(alignment: .leading, spacing: 10) {
                    FinamiLookHeading(title: "Категорії витрат", value: month)
                    // Even the order of the categories would say something about hidden sums.
                    if hidden || s.aggregatesMasked { Text(finamiHiddenCategoriesText).font(.subheadline).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true) }
                    else if let shares = finamiLookCategoryShares(figures.categories, limit: compact ? 2 : 4) {
                        if shares.isEmpty { Text("Витрат за \(month) ще немає").font(.subheadline).foregroundStyle(look.muted) }
                        else {
                            let colors = shares.indices.map { shares[$0].isRest ? look.muted : FinamiDesignCategoryChart.categoryColor(at: $0) }
                            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
                            layout {
                                if charts { FinamiLookCategoryRing(shares: shares, colors: colors, total: finamiShortMoney(figures.expense), side: compact ? 92 : 124) }
                                VStack(alignment: .leading, spacing: 7) {
                                    if !charts { Text(finamiShortMoney(figures.expense)).font(.title3.weight(.semibold)).monospacedDigit() }
                                    ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in categoryRow(share, color: colors[index]) }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    } else { Text("Не вдалося порахувати категорії.").font(.subheadline).foregroundStyle(look.warning) }
                }
            }
        }.buttonStyle(.plain).accessibilityHint("Відкрити звіти")
    }
}

/// «Четвер, 17 грудня».
func finamiLookToday(_ date: Date) -> String {
    finamiWeekdayName(date) + ", " + date.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA")))
}

// MARK: - Mark as paid

/// One button cannot know which payment a person means, so the button opens the list and the payment is chosen there.
struct FinamiLookPayList: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiMask) private var blockMasked
    @State private var checkout: FinamiPayment?
    @State private var details: FinamiPayment?
    private func section(_ title: String, _ rows: [FinamiDuePayment], late: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(late ? look.warning : look.muted).padding(.top, 6)
            ForEach(rows, id: \.occurrence.id) { row in
                HStack(spacing: 8) {
                    let face = Group {
                        FinamiLookLine(row.payment.name, detail: finamiLookDay(row.occurrence.date) + " · " + (late ? "прострочено" : finamiDaysUntilText(row.occurrence.date, now: Date())),
                                       value: blockMasked || s.paymentMasked(row.payment.id) ? "••••" : finamiShortMoney(row.occurrence.amount, row.payment.currency)) {
                            if row.payment.subscription { FinamiSubscriptionTile(id: row.payment.id, name: row.payment.name, tint: look.accent, side: 34) }
                            else { FinamiLookIcon(symbol: "creditcard", mark: late ? .red : .violet) }
                        }.frame(minHeight: 52).contentShape(Rectangle())
                    }
                    // The app opens and confirms only the earliest unpaid date of a payment, so later dates wait for their turn.
                    if row.isFirstUnpaid { Button { details = row.payment } label: { face }.buttonStyle(.plain) } else { face }
                    if row.isFirstUnpaid {
                        Button { checkout = row.payment } label: { FinamiLookRound(symbol: "checkmark", side: 36, mark: .green) }.buttonStyle(.plain)
                            .accessibilityLabel("Сплачено: \(row.payment.name)").accessibilityIdentifier("qa.look.pay." + row.payment.id)
                    } else { Color.clear.frame(width: 44, height: 44) }
                }
            }
        }
    }
    var body: some View {
        let late = s.lookOverdue(), schedule = s.lookPlanned(), planned = schedule ?? []
        FinamiLookWindow("Що оплатити") {
            // nil: a schedule could not be calculated completely, which is not the same as having nothing to pay.
            if schedule == nil {
                FinamiLookNote(text: "Не вдалося повністю розрахувати платежі до кінця місяця. Перевір дати й суми в графіках платежів.")
            } else if late.isEmpty && planned.isEmpty { FinamiLookEmpty(text: "До кінця місяця платежів немає.") }
            if !late.isEmpty { section("Прострочено", late, late: true) }
            if !planned.isEmpty { section("До кінця \(finamiLookMonthGenitive(Date()))", planned, late: false) }
            if !late.isEmpty || !planned.isEmpty {
                Text("Зелена позначка відкриває підтвердження: там можна вибрати рахунок і дату.").font(.footnote).foregroundStyle(look.muted).padding(.top, 6)
            }
            FinamiLookLink(title: "Усі платежі й календар", symbol: "calendar") { FinamiAllUpcomingPayments(maskAmounts: blockMasked) }
        }
        .sheet(item: $checkout) { FinamiPaymentCheckout(payment: $0, onComplete: {}).environment(\.finamiMask, blockMasked).environmentObject(s) }
        .sheet(item: $details) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, blockMasked).environmentObject(s) }
    }
}

// MARK: - Editing the home

struct FinamiLookHomeEditor: View {
    private enum Part { case order, sizes, add }
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var part = Part.order
    @State private var confirmReset = false

    static func tone(_ block: FinamiLookBlock) -> FinamiLook.Tone {
        switch block {
        case .balance: return .balance
        case .attention: return .attention
        case .reminders: return .reminders
        case .subscriptions: return .subscriptions
        case .toPay, .installments: return .toPay
        case .withDebts: return .withDebts
        case .cashflow: return .cashflow
        default: return .plain
        }
    }
    private func symbol(_ block: FinamiLookBlock) -> String {
        DashboardKind(rawValue: block.rawValue)?.icon ?? (block == .withDebts ? "person.2" : block == .limits ? "speedometer" : "square")
    }
    private func face(_ block: FinamiLookBlock) -> some View {
        let tone = Self.tone(block), paint = look.card(tone == .balance && look.skin == .night ? .plain : tone)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return shape.fill(paint.fill).overlay { if let border = paint.border { shape.strokeBorder(border, lineWidth: 1) } }.padding(.vertical, 3)
    }
    private func orderRow(_ block: FinamiLookBlock, _ layout: FinamiLookHomeLayout) -> some View {
        HStack(spacing: 8) {
            Button { s.changeLookHome { $0.hide(block) } } label: {
                Image(systemName: "minus").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 24, height: 24).background(look.mark(.red).fill, in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("Сховати блок «\(block.title)»").accessibilityIdentifier("qa.look.hide." + block.rawValue)
            Text(block.title).font(.subheadline).foregroundStyle(look.ink).frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(.borderless)
            .accessibilityAction(named: "Вище") { s.changeLookHome { $0.step(block, by: -1) } }
            .accessibilityAction(named: "Нижче") { s.changeLookHome { $0.step(block, by: 1) } }
    }
    private func sizeRow(_ block: FinamiLookBlock, _ layout: FinamiLookHomeLayout) -> some View {
        let compact = layout.compact.contains(block)
        return VStack(alignment: .leading, spacing: 4) {
            Text(block.title).font(.subheadline).foregroundStyle(look.ink)
            FinamiLookSegments(options: [(true, "Малий"), (false, "Стандартний")], selection: Binding(get: { compact }, set: { value in s.changeLookHome { $0.setCompact(block, value) } }), identifier: "qa.look.size." + block.rawValue)
        }.padding(.vertical, 2)
    }
    private func dot(_ title: String) -> Color {
        switch title {
        case "Гроші": return look.incomeBar
        case "Платежі": return look.dayBar
        default: return look.mark(.violet).fill
        }
    }
    private func tiles(_ group: FinamiLookBlockGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) { Circle().fill(dot(group.title)).frame(width: 8, height: 8).accessibilityHidden(true); Text(group.title).font(.subheadline.weight(.semibold)) }.foregroundStyle(look.ink)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 8) {
                ForEach(group.blocks) { block in
                    Button { s.changeLookHome { $0.show(block) } } label: {
                        VStack(spacing: 6) {
                            Image(systemName: symbol(block)).font(.system(size: 18)).accessibilityHidden(true)
                            Text(block.title).font(.caption).multilineTextAlignment(.center).lineLimit(typeSize.isAccessibilitySize ? nil : 3).minimumScaleFactor(0.85)
                        }.foregroundStyle(look.ink).padding(.horizontal, 6).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 84)
                            .background(look.row, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(look.action(.green).ink)
                                    .frame(width: 20, height: 20).background(look.action(.green).fill, in: Circle()).padding(5).accessibilityHidden(true)
                            }.contentShape(Rectangle())
                    }.accessibilityLabel("Показати блок «\(block.title)»").accessibilityIdentifier("qa.look.show." + block.rawValue)
                }
            }
        }.buttonStyle(.borderless)
    }
    private var plainRow: some View { Color.clear }
    var body: some View {
        let layout = s.lookHome, hidden = layout.hiddenGroups
        NavigationStack {
            FinamiList {
                Section {
                    FinamiLookSegments(options: [(Part.order, "Порядок"), (.sizes, "Розміри"), (.add, "Додати")], selection: $part, identifier: "qa.look.edit.part")
                    if part == .order { Text("Тягни за ≡, щоб переставити · «−» ховає блок").font(.footnote).foregroundStyle(look.muted) }
                }.listRowBackground(plainRow).listRowSeparator(.hidden).listRowInsets(.init(top: 4, leading: 4, bottom: 4, trailing: 4))
                if part != .add {
                    Section {
                        if layout.shown.isEmpty { FinamiLookEmpty(text: "Усі блоки сховано. Додай потрібні нижче.", icon: "square.grid.2x2").listRowBackground(plainRow) }
                        ForEach(layout.shown) { block in
                            Group { if part == .order { orderRow(block, layout) } else { sizeRow(block, layout) } }
                                .listRowBackground(face(block)).listRowSeparator(.hidden).listRowInsets(.init(top: 5, leading: 8, bottom: 5, trailing: 10))
                        }.onMove { from, to in s.changeLookHome { $0.move(from: from, to: to) } }
                            .moveDisabled(part != .order)
                    }
                }
                if part != .sizes {
                    Section {
                        FinamiLookHeading(title: "Сховані блоки", value: hidden.isEmpty ? "усі блоки показано" : "\(layout.hiddenCount) · натисни «＋»").foregroundStyle(look.ink)
                        ForEach(hidden) { tiles($0) }
                        Button("Повернути як було") { confirmReset = true }.buttonStyle(FinamiLookButtonStyle()).padding(.top, 8)
                            .accessibilityIdentifier("qa.look.home.reset")
                    }.listRowBackground(plainRow).listRowSeparator(.hidden).listRowInsets(.init(top: 8, leading: 4, bottom: 4, trailing: 4))
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(part == .order ? .active : .inactive))
            .finamiPage().navigationTitle("Блоки головної").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() }.fontWeight(.semibold).accessibilityIdentifier("qa.look.edit.done") } }
            .confirmationDialog("Повернути звичайний порядок?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Повернути як було") { s.changeLookHome { $0.reset() } }
                Button("Скасувати", role: .cancel) {}
            } message: { Text("Зміняться лише порядок, розміри й показ блоків. Записи та суми залишаться.") }
        }.finamiSheetStyle(large: true)
    }
}
