import SwiftUI

// The windows of «Ще» in the new look: goals, budgets and accounts.

// MARK: - Goals

struct FinamiLookGoals: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @State private var opened: String?
    @State private var prepared = false
    @State private var adding: FinamiLookNew?
    @State private var edit: Obligation?

    private var goals: [Obligation] { s.db.obligations.filter { $0.kind == .goal }.sorted(by: finamiLookOpenFirst) }
    private func face(_ o: Obligation, masked: Bool) -> some View {
        let done = o.remaining == 0, percent = masked ? "" : "\(finamiPercent(o.paid, of: o.target) ?? 0)%"
        return VStack(alignment: .leading, spacing: 6) {
            FinamiLookLine(o.name, detail: masked ? "•••• з ••••" : "\(finamiShortMoney(o.paid)) з \(finamiShortMoney(o.target))", value: done ? "готово" : percent, valueColor: done ? look.positive : nil) {
                FinamiLookIcon(symbol: "target", mark: .orange)
            }
            if !masked { FinamiLookBar(share: finamiShare(o.paid, of: o.target), color: look.incomeBar, height: 6).padding(.leading, 46) }
        }.padding(.vertical, 6)
    }
    private func details(_ o: Obligation, masked: Bool) -> some View {
        let monthly = finamiGoalMonthly(remaining: o.remaining, until: o.due, now: Date())
        return VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                Button { edit = o } label: { FinamiLookField(label: "До", value: o.due.formatted(.finamiDate.day().month(.wide).year().locale(Locale(identifier: "uk_UA")))) }
                if o.remaining > 0 {
                    FinamiLookField(label: "Лишилось", value: masked ? "••••" : finamiShortMoney(o.remaining), chevron: false)
                    FinamiLookField(label: "Треба щомісяця", value: masked ? "••••" : monthly.map { "≈ " + finamiShortMoney($0) } ?? "термін минув", last: true, chevron: false)
                }
            }.buttonStyle(.plain)
            FinamiLookButtons {
                if o.remaining > 0 { Button("Відкласти…") { edit = o }.buttonStyle(FinamiLookButtonStyle(role: .main(.orange))).accessibilityIdentifier("qa.look.goal.add") }
                Button("Змінити") { edit = o }.buttonStyle(FinamiLookButtonStyle())
            }
        }
    }
    private func row(_ o: Obligation) -> some View {
        let masked = s.paymentMasked(o.id)
        return FinamiLookExpandable(o.id, opened: $opened) { face(o, masked: masked) } details: { details(o, masked: masked) }
    }
    @ViewBuilder private func summary(_ all: [Obligation]) -> some View {
        if all.isEmpty { FinamiLookEmpty(text: "Цілей ще немає. Натисни «＋», щоб додати першу.", icon: "target") }
        else {
            let masked = all.contains { s.paymentMasked($0.id) }
            VStack(alignment: .leading, spacing: 2) {
                Text(masked ? "••••" : finamiSafeSum(all.map(\.paid)).map { finamiShortMoney($0) } ?? "Недоступно").font(.title.weight(.bold)).monospacedDigit()
                Text("відкладено на \(all.count) " + finamiUkrainianCount(all.count, "ціль", "цілі", "цілей")).font(.subheadline).foregroundStyle(look.muted)
            }.accessibilityElement(children: .combine)
        }
    }
    var body: some View {
        let all = goals
        FinamiLookWindow("Цілі", mark: .orange, addLabel: "Додати ціль", add: { adding = .goal }) {
            summary(all)
            ForEach(all) { row($0) }
            if !all.isEmpty { FinamiLookNote(text: "Прогрес цілі не змінює залишків рахунків.") }
        }
        .onAppear { if !prepared { prepared = true; opened = goals.first { $0.remaining > 0 }?.id } }
        .finamiLookAdd($adding)
        .sheet(item: $edit) { ObligationEditor(.saved($0)).environmentObject(s) }
    }
}

// MARK: - Budgets

struct FinamiLookBudgets: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var opened: String?
    @State private var showOthers = false
    /// nil: closed; "" is the limit of the whole month.
    @State private var editing: String?
    @State private var amount = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var masked: Bool { s.aggregatesMasked }
    private func money(_ value: Int64) -> String { masked ? "••••" : finamiShortMoney(value) }
    private func limit(_ category: String) -> Int64 { category.isEmpty ? s.db.budget : s.db.limits[category] ?? 0 }
    /// While amounts are hidden the field opens empty, so the stored sum never appears in it.
    private func start(_ category: String) { amount = !masked && limit(category) > 0 ? amountText(limit(category)) : ""; editing = category }
    private func save(_ category: String) {
        // Visible amounts: an empty field means «without a limit», as zero always did. Hidden amounts: it keeps the limit.
        switch finamiLimitInput(amount, masked: masked, parse: cents) {
        case .keep: return
        case .invalid: s.error = "Некоректна сума"
        case .set(let value): s.change { d in if category.isEmpty { d.budget = value } else { d.limits[category] = value } }
        }
    }
    private func operations(_ category: String, _ month: [Operation]) -> Int { month.filter { $0.share(of: category) != 0 }.count }
    private func face(_ category: String, usage: FinamiBudgetUsage, limit: Int64) -> some View {
        let over = limit > 0 && usage.actual > limit && !masked
        let percent = masked || limit <= 0 ? "" : "\(finamiPercent(usage.actual, of: limit) ?? 0)%"
        return VStack(alignment: .leading, spacing: 6) {
            FinamiLookLine(category, detail: limit > 0 ? money(usage.actual) + " з " + money(limit) : money(usage.actual) + " · без ліміту", value: percent, valueColor: over ? look.danger : nil) {
                FinamiLookIcon(symbol: finamiCategorySymbol(category) ?? "tag", mark: over ? .red : .blue)
            }
            if limit > 0 && !masked { FinamiLookBar(share: finamiShare(usage.actual, of: limit), color: over ? look.dangerBar : look.dayBar, height: 6).padding(.leading, 46) }
        }.padding(.vertical, 6)
    }
    private func details(_ category: String, usage: FinamiBudgetUsage, limit: Int64, count: Int) -> some View {
        let over = usage.actual > limit
        return VStack(alignment: .leading, spacing: 10) {
            if !masked && limit > 0 {
                Text(over ? "Перевищено на " + finamiShortMoney(usage.actual - limit) : "Лишилось " + finamiShortMoney(limit - usage.actual))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(over ? look.danger : look.ink)
            }
            VStack(spacing: 0) {
                if usage.planned > 0 { FinamiLookField(label: "Записано на майбутні дати", value: money(usage.planned), chevron: false) }
                NavigationLink { FinamiLookCategoryOperations(category: category, month: today) } label: { FinamiLookField(label: "Операції", value: String(count), last: true) }
            }.buttonStyle(.plain)
            Button(limit > 0 ? "Змінити ліміт" : "Задати ліміт") { start(category) }.buttonStyle(FinamiLookButtonStyle(role: .main(.blue))).accessibilityIdentifier("qa.look.budget.limit")
        }
    }
    // MARK: Limits with rings (ПЛ2а)

    private var previousMonth: String { finamiLookMonthGenitive(Calendar.current.date(byAdding: .month, value: -1, to: today) ?? today) }
    private func carry(_ category: String) -> Binding<Bool> {
        Binding(get: { s.db.limitCarry?.contains(category) == true }, set: { value in s.change { $0.carryLimit(category, value) } })
    }
    /// Hidden sums: only whether the switch is on, not whether anything was left.
    private func carryText(_ limit: FinamiMonthLimit, on: Bool) -> String {
        if !on { return "залишок не переноситься" }
        if masked { return "залишок переноситься" }
        return limit.carried > 0 ? "+ " + finamiShortMoney(limit.carried) + " з " + previousMonth : "з " + previousMonth + " нічого не перейшло"
    }
    private func limitFace(_ category: String, usage: FinamiBudgetUsage, limit: FinamiMonthLimit) -> some View {
        let row = FinamiLookLimit(category: category, spent: masked ? 0 : usage.actual, limit: limit.total), over = row.level == .over && !masked, on = carry(category).wrappedValue
        return HStack(spacing: 12) {
            FinamiLookShareRing(share: row.share, text: masked ? "••" : "\(row.percent)%", color: over ? look.dangerBar : look.expenseBar,
                                extra: masked || over ? 0 : finamiShare(limit.carried, of: limit.total))
            VStack(alignment: .leading, spacing: 2) {
                Text(category).font(.headline).foregroundStyle(look.ink)
                Text(masked ? "лишилось •••• з ••••" : over ? "перевищено на " + finamiShortMoney(row.left == .min ? .max : -row.left) : "лишилось " + finamiShortMoney(row.left) + " з " + finamiShortMoney(limit.total))
                    .foregroundStyle(over ? look.danger : look.muted)
                Text(carryText(limit, on: on)).foregroundStyle(on && !masked && limit.carried > 0 ? look.positive : look.muted)
            }.font(.footnote).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
    }
    /// The switch is beside the button, not inside it: a tap on the row opens its details.
    private func limitCard(_ category: String, _ month: [Operation], _ limit: FinamiMonthLimit) -> some View {
        let usage = FinamiBudgetUsage.calculate(month, now: today, category: category), isOpen = opened == category
        return FinamiLookCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { opened = isOpen ? nil : category } } label: {
                        limitFace(category, usage: usage, limit: limit).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityValue(isOpen ? "Розгорнуто" : "Згорнуто").accessibilityIdentifier("qa.look.row." + category)
                    Toggle("Переносити залишок: " + category, isOn: carry(category)).labelsHidden().tint(look.accent).frame(minWidth: 52, minHeight: 44)
                        .accessibilityIdentifier("qa.look.budget.carry." + category)
                }
                if isOpen { details(category, usage: usage, limit: limit.total, count: operations(category, month)) }
            }
        }
    }
    /// What came from the month before and what is left in all limits together. An exceeded limit does not lower the others.
    @ViewBuilder private func carriedSummary(_ month: [Operation], _ limits: [String: FinamiMonthLimit]) -> some View {
        let left = finamiSafeSum(limits.map { max(0, FinamiLookLimit(category: $0.key, spent: FinamiBudgetUsage.calculate(month, now: today, category: $0.key).actual, limit: $0.value.total).left) })
        if let carried = finamiSafeSum(limits.values.map(\.carried)), let left {
            FinamiLookCard {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Перейшло з " + previousMonth).font(.footnote).foregroundStyle(look.muted)
                        Text(masked ? "••••" : carried > 0 ? "+ " + finamiShortMoney(carried) : finamiShortMoney(0)).font(.headline).monospacedDigit().foregroundStyle(carried > 0 && !masked ? look.positive : look.ink)
                    }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Лишилось разом").font(.footnote).foregroundStyle(look.muted)
                        Text(money(left)).font(.headline).monospacedDigit().foregroundStyle(look.ink)
                    }.accessibilityElement(children: .combine)
                }.fixedSize(horizontal: false, vertical: true)
            }.accessibilityIdentifier("qa.look.budget.carried")
        }
        FinamiLookPair("Переносити", color: look.muted) { Text("Ліміти категорій") }.font(.footnote).foregroundStyle(look.muted).accessibilityHidden(true)
    }
    private func row(_ category: String, _ month: [Operation]) -> some View {
        let usage = FinamiBudgetUsage.calculate(month, now: today, category: category), limit = limit(category)
        return FinamiLookExpandable(category, opened: $opened) { face(category, usage: usage, limit: limit) } details: {
            details(category, usage: usage, limit: limit, count: operations(category, month))
        }
    }
    private func remainder(_ usage: FinamiBudgetUsage, _ budget: Int64) -> String {
        let days = FinamiHomeMonth(today)?.daysLeft ?? 1
        let time = "\(days) " + finamiUkrainianCount(days, "день", "дні", "днів") + " до кінця місяця"
        if masked { return time }
        return finamiBudgetText(usage, budget: budget) { finamiShortMoney($0) } + " · " + time
    }
    @ViewBuilder private func summary(_ month: [Operation]) -> some View {
        let budget = s.db.budget
        if budget > 0 {
            let usage = FinamiBudgetUsage.calculate(month, now: today), over = usage.actual > budget && !masked
            Button { start("") } label: {
                VStack(alignment: .leading, spacing: 8) {
                    FinamiLookPair(masked ? "" : "\(finamiPercent(usage.actual, of: budget) ?? 0)%", color: over ? look.danger : look.muted) {
                        (Text(money(usage.actual)).font(.title2.weight(.bold)) + Text(" з " + money(budget)).font(.subheadline).foregroundColor(look.muted)).monospacedDigit()
                    }.font(.subheadline)
                    if !masked { FinamiLookBar(share: finamiShare(usage.actual, of: budget), color: over ? look.dangerBar : look.dayBar) }
                    Text(remainder(usage, budget)).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("Змінити бюджет місяця").accessibilityIdentifier("qa.look.budget.month")
        } else { FinamiLookEmpty(text: "Бюджет місяця не задано. Натисни «＋», щоб задати.", icon: "chart.pie") }
    }
    var body: some View {
        let month = s.month(today), limits = s.monthLimits(today)
        // Limits for a category that was renamed or removed stay reachable too.
        let limited = limits.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let others = s.db.expenseCategories.filter { limits[$0] == nil }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        FinamiLookWindow("Бюджети й ліміти", mark: .blue, addLabel: "Задати бюджет місяця", add: { start("") }) {
            summary(month)
            if limited.isEmpty { FinamiLookEmpty(text: "Лімітів для категорій ще немає.", icon: "tag") }
            else { carriedSummary(month, limits) }
            ForEach(limited, id: \.self) { category in if let limit = limits[category] { limitCard(category, month, limit) } }
            if !others.isEmpty {
                Button { showOthers.toggle() } label: { FinamiLookField(label: "Категорії без ліміту", value: "\(others.count) " + (showOthers ? "⌃" : "⌄"), last: true, chevron: false) }
                    .buttonStyle(.plain).accessibilityValue(showOthers ? "Розгорнуто" : "Згорнуто").accessibilityIdentifier("qa.look.budget.others")
                if showOthers { ForEach(others, id: \.self) { row($0, month) } }
            }
            FinamiLookNote(text: "Враховано чисті витрати до кінця сьогоднішнього дня. Переноситься лише залишок минулого місяця: перевитрата новий ліміт не зменшує.")
        }
        .finamiDay($today)
        .alert(editing?.isEmpty == false ? "Ліміт: " + (editing ?? "") : "Бюджет місяця", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }), presenting: editing) { category in
            TextField(masked ? "Нова сума, ₴ (0 = без ліміту)" : "Сума, ₴ (0 = без ліміту)", text: $amount).keyboardType(.decimalPad)
            Button("Скасувати", role: .cancel) { editing = nil }
            Button("Зберегти") { save(category); editing = nil }
        } message: { _ in
            if masked { Text("Суми приховано. Порожнє поле залишить ліміт як був.") }
        }
    }
}
/// The operations behind one limit: exactly those that the limit counts.
struct FinamiLookCategoryOperations: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let category: String
    let month: Date
    @State private var edit: Operation?
    private func row(_ operation: Operation) -> some View {
        let account = s.db.accounts.first { $0.id == operation.account }
        return Button { edit = operation } label: {
            FinamiLookLine(operation.note.isEmpty ? operation.category : operation.note, detail: finamiLookDay(operation.date) + " · " + (account?.name ?? "рахунок видалено"),
                           value: s.operationAmountsMasked(operation) ? "••••" : finamiShortMoney(operation.share(of: category))) { FinamiLookAccountIcon(account: account, width: 30) }.frame(minHeight: 56).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body: some View {
        let rows = s.month(month).filter { $0.share(of: category) != 0 }.sorted { $0.date > $1.date }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if rows.isEmpty { FinamiLookEmpty(text: "Операцій цього місяця немає.", icon: "tray") }
                ForEach(rows) { operation in
                    if operation.id != rows.first?.id { Divider().overlay(look.line) }
                    row(operation)
                }
            }.padding(16)
        }.background(look.sheet.ignoresSafeArea()).finamiPage().navigationTitle(category).navigationBarTitleDisplayMode(.inline)
            .sheet(item: $edit) { OpEditor(.saved($0)).environmentObject(s) }
    }
}

// MARK: - Accounts

extension Store {
    /// One account in the window «Рахунки» and in its block on Home.
    func lookAccountLine(_ a: Account, masked: Bool) -> FinamiLookLine<FinamiLookAccountIcon> {
        let detail = a.isCredit ? (masked ? "борг •••• · доступно ••••" : "борг \(finamiShortMoney(debt(a), a.code)) · доступно \(finamiShortMoney(available(a), a.code))")
            : [a.lastFour.map { "•• " + $0 }, a.excludedFromTotals == true ? "не в балансі" : nil].compactMap { $0 }.joined(separator: " · ")
        return FinamiLookLine(a.name, detail: detail, value: masked ? "••••" : finamiShortMoney(todayBalance(a), a.code)) { FinamiLookAccountIcon(account: a) }
    }
}

struct FinamiLookAccounts: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiShell) private var shell
    @Environment(\.dismiss) private var dismiss
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var opened: String?
    @State private var adding: FinamiLookNew?
    @State private var edit: Account?
    @State private var transfer: Operation?
    @State private var saving = false

    /// The month of one account. Transfers are neither income nor expenses.
    private func flow(_ a: Account, _ kind: Kind) -> String {
        let rows = s.doneMonth(today).filter { $0.account == a.id }
        if s.accountMasked(a.id) || rows.contains(where: { s.operationAmountsMasked($0) }) { return "••••" }
        return finamiShortMoney(s.totals(rows, kind))
    }
    private func include(_ a: Account) -> Binding<Bool> {
        Binding(get: { a.excludedFromTotals != true }, set: { value in
            guard !saving else { return }
            var next = a
            next.excludedFromTotals = value ? nil : true
            saving = s.perform(.saveAccount(next, balance: nil, FinamiEditConflictGuard(saved: a))) { _ in saving = false }
        })
    }
    /// The list of operations lives in its own tab; it opens with this account already chosen.
    private func operations(_ a: Account) { s.setFocusAccount(a.id); dismiss(); shell.selectTab(1) }
    private func details(_ a: Account) -> some View {
        let month = finamiMonthName(today).lowercased()
        return VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                if a.isCredit { FinamiLookField(label: "Кредитний ліміт", value: s.accountMasked(a.id) ? "••••" : finamiShortMoney(a.limit, a.code), chevron: false) }
                Button { operations(a) } label: { FinamiLookField(label: "Витрати · " + month, value: flow(a, .expense)) }
                Button { operations(a) } label: { FinamiLookField(label: "Доходи · " + month, value: flow(a, .income)) }
                Toggle("Враховувати в балансі", isOn: include(a)).font(.subheadline).frame(minHeight: 44).disabled(saving).accessibilityIdentifier("qa.look.account.include")
            }.buttonStyle(.plain)
            FinamiLookButtons {
                Button("Переказ") { transfer = Operation(kind: .transfer, category: "Без категорії", account: a.id) }.buttonStyle(FinamiLookButtonStyle(role: .main(.blue)))
                Button("Операції") { operations(a) }.buttonStyle(FinamiLookButtonStyle())
                Button("Змінити") { edit = a }.buttonStyle(FinamiLookButtonStyle())
            }
        }
    }
    private func row(_ a: Account) -> some View {
        let masked = s.accountMasked(a.id)
        return FinamiLookExpandable(a.id, opened: $opened) {
            s.lookAccountLine(a, masked: masked)
        } details: { details(a) }
    }
    private var summary: some View {
        let count = s.includedAccounts.count, masked = s.privacyPolicy.masksBalanceTotals, rate = s.allTotalsNeedRate
        return VStack(alignment: .leading, spacing: 2) {
            Text(masked ? "••••" : rate ? Store.needsRateText : finamiShortMoney(s.ownFundsToday(today))).font(.title.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text("на \(count) " + finamiUkrainianCount(count, "рахунку", "рахунках", "рахунках")).font(.subheadline).foregroundStyle(look.muted)
            if !masked && !rate && s.totalCreditUsed > 0 {
                Text("кредитка окремо: борг \(finamiShortMoney(s.totalCreditUsed)) · доступно \(finamiShortMoney(s.totalAvailableCredit))").font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
            }
            if let minus = s.otherMinusText(masked: masked) { Text(minus).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true) }
        }.accessibilityElement(children: .combine)
    }
    var body: some View {
        let accounts = finamiOrderedAccounts(s.db.accounts).filter { $0.hiddenInAccounts != true }, hidden = s.db.accounts.count - accounts.count
        FinamiLookWindow("Рахунки", mark: .blue, addLabel: "Додати рахунок", add: { adding = .account }) {
            summary
            if accounts.isEmpty { FinamiLookEmpty(text: hidden > 0 ? "Усі рахунки сховано." : "Рахунків ще немає.", icon: "wallet.pass") }
            let own = accounts.filter { !$0.isCredit }, credit = accounts.filter(\.isCredit)
            ForEach(own) { row($0) }
            if !credit.isEmpty {
                FinamiLookHeading(title: "Кредитні картки").padding(.top, 8)
                ForEach(credit) { row($0) }
            }
            FinamiLookLink(title: hidden > 0 ? "Видимість рахунків · сховано \(hidden)" : "Видимість рахунків", symbol: "eye") { FinamiAccountVisibilityView() }
            FinamiLookLink(title: "Картки рахунків і порядок", symbol: "creditcard") { Accounts() }
            FinamiLookLink(title: "Налаштування рахунків", symbol: "slider.horizontal.3") { FinamiAccountSettings() }
        }
        .finamiDay($today)
        .finamiLookAdd($adding)
        .sheet(item: $edit) { AccountEditor(.saved($0)).environmentObject(s) }
        .sheet(item: $transfer) { OpEditor(.new($0)).environmentObject(s) }
    }
}
