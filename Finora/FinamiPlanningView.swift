import SwiftUI

struct FinamiEnvelopesView: View {
    @EnvironmentObject private var s: Store
    // C1: the same month as Reports, remembered between launches.
    @AppStorage(FinamiFocusMonth.key) private var focusMonth = ""
    private var month: Date { FinamiFocusMonth.resolve(focusMonth) }
    var body: some View {
        FinamiList {
            Section { MonthControl(date: Binding(get: { month }, set: { focusMonth = FinamiFocusMonth.stored($0) })); Text("Конверти — це наявні ліміти категорій, а не окремі гроші. Вони не створюють переказів і не зменшують баланс.").font(.caption) }
            Section("Ліміти категорій") {
                let ops = s.month(month), limits = s.monthLimits(month)
                ForEach(s.db.expenseCategories.filter{ limits[$0] != nil },id:\.self) { category in
                    let usage = FinamiBudgetUsage.calculate(ops, now: Date(), month: month, category: category), spent = usage.actual
                    if let envelope = finamiEnvelope(limit:limits[category]?.total ?? 0,spent:spent) {
                        VStack(alignment:.leading,spacing:6) {
                            Text(category).font(.headline)
                            LabeledContent("Використано",value:s.aggregateMoney(envelope.spent))
                            LabeledContent(envelope.remaining < 0 && !s.aggregatesMasked ? "Перевищення" : "Залишок",value:s.aggregateMoney(abs(envelope.remaining)))
                            if !s.aggregatesMasked { ProgressView(value:max(0,min(1,Double(envelope.spent)/Double(envelope.limit)))).tint(envelope.remaining < 0 ? .orange : .accentColor) }
                            if usage.reserved > 0 { LabeledContent("Ще заплановано", value: s.aggregateMoney(usage.reserved)).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                if !s.db.limits.values.contains(where:{$0 > 0}) { Text("Налаштуй ліміти категорій у бюджетах.").foregroundStyle(.secondary) }
                NavigationLink("Змінити ліміти") { Budgets() }
            }
        }.finamiPage().navigationTitle("Ліміти категорій")
    }
}
struct FinamiCreditCenter: View {
    @EnvironmentObject private var s: Store
    @State private var payment: FinamiPayment?
    @State private var editAccount: Account?
    @State private var editLoan: Obligation?
    @Environment(\.finamiTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    private var studio: Bool { theme?.design.isStudio == true }
    private func creditTitle(_ name: String, icon: String, subtitle: String? = nil) -> some View {
        HStack(spacing: 10) {
            if studio { FinamiBrandTile(name: name, icon: icon, tint: .accentColor, side: 38) }
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline).fixedSize(horizontal: false, vertical: true)
                if let subtitle, studio { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
    var body: some View {
        FinamiList {
        FinamiScreenIntro(title: "Кредити", detail: "Ліміти, використані кошти та графіки погашення.", icon: "creditcard")
            Section("Кредитні рахунки") {
                LabeledContent("Загальний ліміт",value:!s.aggregatesMasked && s.creditTotalsNeedRate ? Store.needsRateText : s.aggregateMoney(s.totalCreditLimit))
                LabeledContent("Використано",value:!s.aggregatesMasked && s.creditTotalsNeedRate ? Store.needsRateText : s.aggregateMoney(s.totalCreditUsed))
                LabeledContent("Невикористаний ліміт",value:!s.aggregatesMasked && s.creditTotalsNeedRate ? Store.needsRateText : s.aggregateMoney(s.totalAvailableCredit))
                ForEach(s.includedAccounts.filter(\.isCredit)) { a in
                    VStack(alignment:.leading,spacing:6) {
                        creditTitle(a.name, icon: "creditcard.fill", subtitle: a.lastFour.map { "•••• " + $0 })
                        LabeledContent("Ліміт",value:a.hideAmounts == true || s.db.preferences?.accountsHideCredit == true ? "••••" : s.visibleMoney(a.limit,a.code))
                        LabeledContent("Борг за рахунком",value:a.hideAmounts == true || s.db.preferences?.accountsHideCredit == true ? "••••" : s.visibleMoney(s.debt(a),a.code))
                        LabeledContent("Власні кошти",value:a.hideAmounts == true || s.db.preferences?.accountsHideOwn == true ? "••••" : s.visibleMoney(s.ownFunds(a),a.code))
                        if a.limit > 0 && !s.privateAmounts && a.hideAmounts != true && s.db.preferences?.accountsHideCredit != true && (!studio || s.db.preferences?.noCharts == false) { ProgressView(value:max(0,min(1,Double(s.debt(a))/Double(a.limit)))) }
                        Button("Редагувати рахунок") { editAccount=a }.buttonStyle(.borderless)
                    }
                }
            }
            Section("Розстрочки та інші борги") {
                let loans = s.db.obligations.filter{ [.installment,.owe].contains($0.kind) && $0.remaining > 0 }
                ForEach(loans) { loan in
                    Button { editLoan = loan } label: {
                        VStack(alignment:.leading,spacing:6) {
                            creditTitle(loan.name, icon: "calendar.badge.clock", subtitle: loan.kind.title)
                            LabeledContent("Загальна сума",value:s.visibleMoney(loan.target))
                            LabeledContent("Залишок",value:s.visibleMoney(loan.remaining))
                            LabeledContent("Щомісячний платіж",value:loan.monthly > 0 ? s.visibleMoney(loan.monthly) : "Не задано")
                            LabeledContent("До сплати",value:s.visibleMoney(loan.nextCharge))
                            Text(loan.due.formatted(.finamiDate.day().month(.wide).year().locale(Locale(identifier: "uk_UA")))).font(.caption).foregroundStyle(.secondary)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if loans.isEmpty { Text("Немає активних боргів.").foregroundStyle(.secondary) }
                Text("Борги за картками і розстрочками показані окремо: вони можуть використовувати спільний ліміт. Не додаємо їх автоматично.").font(.caption)
                NavigationLink("Розстрочки") { Obligations(kind:.installment) }
            }
            Section("Найближчі платежі") {
                ForEach(Array(s.upcomingPayments.prefix(12))) { p in
                    Button { payment = p } label: { VStack(alignment:.leading) { Text(p.name); LabeledContent(p.date.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))),value:s.paymentMasked(p.id) ? "••••" : s.visibleMoney(p.amount,p.currency)).font(.caption) } }.buttonStyle(.plain)
                }
                NavigationLink("Повний календар") { CalendarView() }
            }
        }.finamiPage().navigationTitle("Кредити").sheet(item:$payment) { FinamiPaymentDetails(payment:$0) }.sheet(item:$editAccount) { AccountEditor(.saved($0)) }.sheet(item:$editLoan) { ObligationEditor(.saved($0)) }
    }
}
