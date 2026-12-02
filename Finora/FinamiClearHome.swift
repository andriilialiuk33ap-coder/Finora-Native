import SwiftUI

// «ТЕСТ ОСНОВНИЙ» (Ясний): a test of the main design. It is never the default; the owner turns it on in Finami Design.
// First how much can be spent today, then quick actions, the next payments and today's operations.

struct FinamiClearHome: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.finamiShell) private var shell
    let items: [DashboardItem]
    @State private var today = Date()
    @State private var edit: FinamiEdit<Operation>?
    @State private var payment: FinamiPayment?
    @State private var scan = false
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 52

    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    // If one amount is hidden, every total that contains it is hidden too.
    private var masked: Bool { s.privacyPolicy.masksAggregates }
    // Shown above in this design. The user's other blocks follow below.
    private var extra: [DashboardItem] { items.filter { ![.budget, .obligations, .recent, .review].contains($0.kind) } }
    private func amount(_ minor: Int64) -> String { masked ? "••••" : finamiShortMoney(minor) }
    private func paymentMasked(_ payment: FinamiPayment) -> Bool {
        s.privateAmounts || (s.db.preferences?.designHiddenSubscriptions ?? []).contains(payment.id)
    }
    private func daysText(_ count: Int) -> String {
        let last = count % 10, lastTwo = count % 100
        if last == 1 && lastTwo != 11 { return "\(count) день" }
        if (2...4).contains(last) && !(12...14).contains(lastTwo) { return "\(count) дні" }
        return "\(count) днів"
    }

    // MARK: Parts

    private func card<Content: View>(_ palette: FinamiHomePalette, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }
    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.headline).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
    private func hero(_ palette: FinamiHomePalette, title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(palette.muted).accessibilityAddTraits(.isHeader)
            Text(value).font(.system(size: heroSize, weight: .semibold)).tracking(-1).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.4).accessibilityIdentifier("qa.clear.limit")
            Text(detail).font(.footnote).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Today's limit

    @ViewBuilder private func limitCard(_ palette: FinamiHomePalette) -> some View {
        if let limit = s.dailyLimit(today) {
            card(palette) {
                if masked {
                    hero(palette, title: "Можна витратити сьогодні", value: "••••", detail: "Суми приховано")
                } else if limit.overspent {
                    hero(palette, title: "Місячний бюджет перевищено на", value: finamiWholeMoney(limit.spent - limit.budget), detail: "До кінця місяця " + daysText(limit.daysLeft))
                } else if limit.remaining < 0 {
                    hero(palette, title: "Із запланованим бюджет буде перевищено на", value: finamiWholeMoney(-limit.remaining), detail: "Заплановано " + finamiWholeMoney(limit.planned) + " до кінця місяця")
                } else if limit.left < 0 {
                    hero(palette, title: "Ліміт дня перевищено на", value: finamiWholeMoney(-limit.left), detail: "Денний ліміт " + finamiWholeMoney(limit.limit) + ". " + finamiWholeMoney(limit.remaining) + " на " + daysText(limit.daysLeft))
                } else {
                    hero(palette, title: "Можна витратити сьогодні", value: finamiWholeMoney(limit.left), detail: "Денний ліміт " + finamiWholeMoney(limit.limit) + ". " + finamiWholeMoney(limit.remaining) + " на " + daysText(limit.daysLeft))
                }
                // A bar would reveal hidden amounts.
                if !masked {
                    FinamiBudgetBar(spent: limit.spentFraction, elapsed: limit.elapsedFraction, fill: limit.remaining < 0 ? .orange : accent, track: palette.track, mark: palette.ink)
                        .padding(.top, 12)
                }
                let labels = Group {
                    Text("Витрачено " + amount(limit.spent))
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                    Text("з " + amount(limit.budget))
                }
                Group {
                    if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 4) { labels } } else { HStack { labels } }
                }.font(.footnote).foregroundStyle(palette.muted).padding(.top, 6)
                if limit.planned > 0 {
                    Text("Заплановано на майбутні дати " + amount(limit.planned)).font(.footnote).foregroundStyle(palette.muted).padding(.top, 4)
                }
            }
        } else {
            card(palette) {
                hero(palette, title: "Витрачено цього місяця", value: masked ? "••••" : finamiWholeMoney(s.monthSpending(today).actual), detail: "Задай місячний бюджет, і тут з’явиться ліміт на сьогодні.")
                NavigationLink { Budgets() } label: {
                    Text("Задати бюджет").font(.headline).foregroundStyle(finamiOnAccent(s.db.preferences, scheme: scheme))
                        .frame(maxWidth: .infinity, minHeight: 50).background(accent, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain).padding(.top, 12).accessibilityIdentifier("qa.clear.budget")
            }
        }
    }

    // MARK: Quick actions

    private func startNew(_ kind: Kind) {
        edit = .new(Operation(kind: kind, category: "Без категорії", account: s.db.accounts.first?.id ?? cash))
    }
    private func quick(_ palette: FinamiHomePalette, _ title: String, _ icon: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3.weight(.semibold)).foregroundStyle(accent)
                    .frame(width: 52, height: 52).background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
                Text(title).font(.caption.weight(.medium)).foregroundStyle(palette.ink).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity, minHeight: 76).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.clear.quick." + key)
    }
    @ViewBuilder private func quickActions(_ palette: FinamiHomePalette) -> some View {
        if s.db.preferences?.qualityQuickActions != false {
            let buttons = Group {
                quick(palette, "Витрата", "minus", "expense") { startNew(.expense) }
                quick(palette, "Дохід", "plus", "income") { startNew(.income) }
                quick(palette, "Переказ", "arrow.left.arrow.right", "transfer") { startNew(.transfer) }
                quick(palette, "Чек", "doc.viewfinder", "scan") { scan = true }
            }
            if typeSize.isAccessibilitySize {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) { buttons }
            } else {
                HStack(spacing: 8) { buttons }
            }
        }
    }

    // MARK: Payments and today

    private func paymentRow(_ palette: FinamiHomePalette, _ payment: FinamiPayment) -> some View {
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
    @ViewBuilder private func planned(_ palette: FinamiHomePalette) -> some View {
        let payments = s.upcomingPayments
        let shown = Array(payments.prefix(3))
        card(palette) {
            sectionTitle("Найближче").padding(.bottom, 4)
            if shown.isEmpty { Text("Немає запланованих платежів").font(.subheadline).foregroundStyle(palette.muted).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
            ForEach(shown) { payment in
                paymentRow(palette, payment)
                if payment.id != shown.last?.id { Rectangle().fill(palette.line).frame(height: 1) }
            }
            if payments.count > shown.count {
                NavigationLink { FinamiAllUpcomingPayments(maskAmounts: s.privateAmounts) } label: {
                    Text("Усі платежі: \(payments.count)").font(.subheadline.weight(.medium)).foregroundStyle(accent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain)
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.clear.payments")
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
    @ViewBuilder private func todaySection(_ palette: FinamiHomePalette) -> some View {
        let rows = s.operations(on: today)
        card(palette) {
            HStack(alignment: .firstTextBaseline) {
                sectionTitle("Сьогодні")
                Text(amount(s.totals(rows, .expense))).font(.subheadline).foregroundStyle(palette.muted).monospacedDigit()
            }.padding(.bottom, 4)
            if rows.isEmpty { Text("Операцій ще немає").font(.subheadline).foregroundStyle(palette.muted).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) }
            ForEach(Array(rows.prefix(4))) { operationRow($0) }
            if rows.count > 4 {
                Button { shell.selectTab(1) } label: {
                    Text("Усі операції: \(rows.count)").font(.subheadline.weight(.medium)).foregroundStyle(accent).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain)
            }
        }
    }

    // MARK: The screen

    @ViewBuilder private func page(_ palette: FinamiHomePalette) -> some View {
        VStack(spacing: 0) {
            FinamiHomeHeader(title: finamiDayTitle(today), reports: FinamiDesign.testMain.reportsInMenu, palette: palette)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    limitCard(palette)
                    quickActions(palette)
                    FinamiAttentionLink(color: accent)
                    planned(palette)
                    todaySection(palette)
                    if !extra.isEmpty { FinamiConceptDashboard(design: .testMain, pro: false, date: today, items: extra) }
                }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
            }
        }
        .foregroundStyle(palette.ink)
        .background(palette.background.ignoresSafeArea())
    }
    var body: some View {
        Group {
            if let palette = FinamiHomePalette.of(.testMain, scheme) { page(palette) }
        }
        .modifier(FinamiTodayModifier(today: $today))
        .sheet(item: $edit) { OpEditor($0) }
        .sheet(item: $payment) { FinamiPaymentDetails(payment: $0).environment(\.finamiMask, paymentMasked($0)) }
        .sheet(isPresented: $scan) {
            FinamiScanView().finamiInSheet("Закрити") { scan = false }.environmentObject(s)
        }
    }
}
