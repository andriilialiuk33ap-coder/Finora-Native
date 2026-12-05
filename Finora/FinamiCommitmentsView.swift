import SwiftUI

@MainActor extension Store {
    /// Every unpaid date of installments, debts, regular payments and subscriptions, including missed ones.
    func commitmentPlan(months: Int, now: Date = Date()) -> FinamiCommitmentPlan? {
        let calendar = Calendar.current
        guard let first = calendar.dateInterval(of: .month, for: now)?.start,
              let end = calendar.date(byAdding: .month, value: months, to: first) else { return nil }
        guard let due = duePayments(before: end) else { return nil }
        let items = due.map { FinamiCommitment(date: $0.occurrence.date, amount: $0.occurrence.amount, currency: $0.payment.currency, group: $0.payment.kind) }
        return finamiCommitmentPlan(items, now: now, months: months, calendar: calendar)
    }
}

struct FinamiCommitmentsView: View {
    @EnvironmentObject private var s: Store
    @State private var months = 6
    private var masked: Bool { s.privacyPolicy.masksAggregates }

    private func amounts(_ values: [String: Int64]) -> String {
        if masked { return "••••" }
        return values.isEmpty ? "—" : values.sorted { $0.key < $1.key }.map { finamiShortMoney($0.value, $0.key) }.joined(separator: " · ")
    }
    private func title(_ month: FinamiCommitmentMonth) -> String {
        sameMonth(month.start, Date()) ? "До кінця місяця" : monthName(month.start).capitalized
    }
    // One hue and direct amounts. Dollars have no bar: the two currencies are never compared.
    @ViewBuilder private func bar(_ month: FinamiCommitmentMonth, highest: Int64) -> some View {
        let value = month.totals["UAH"] ?? 0
        if !masked && s.db.preferences?.noCharts == false && highest > 0 && value > 0 {
            GeometryReader { geometry in
                Capsule().fill(Color.accentColor).frame(width: max(4, geometry.size.width * CGFloat(Double(value) / Double(highest))), height: 8)
            }.frame(height: 8).accessibilityHidden(true)
        }
    }
    private func row(_ month: FinamiCommitmentMonth, highest: Int64) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title(month)).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                Text(amounts(month.totals)).font(.headline).monospacedDigit().multilineTextAlignment(.trailing)
            }
            bar(month, highest: highest)
            ForEach(month.groups.keys.sorted(), id: \.self) { group in
                HStack(alignment: .firstTextBaseline) {
                    Text(group).frame(maxWidth: .infinity, alignment: .leading)
                    Text(amounts(month.groups[group] ?? [:])).monospacedDigit()
                }.font(.caption).foregroundStyle(.secondary)
            }
            if month.count == 0 { Text("Немає запланованих платежів").font(.caption).foregroundStyle(.secondary) }
        }.padding(.vertical, 4).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func content(_ plan: FinamiCommitmentPlan) -> some View {
        let highest = plan.months.map { $0.totals["UAH"] ?? 0 }.max() ?? 0
        Section("Разом") {
            LabeledContent("За графіками", value: amounts(plan.totals))
            if plan.overdueCount > 0 {
                LabeledContent("Прострочено: \(plan.overdueCount)", value: amounts(plan.overdue)).foregroundStyle(.orange)
            }
            if !masked, highest > 0, let peak = plan.months.first(where: { $0.totals["UAH"] == highest }) {
                LabeledContent("Найбільше в гривні", value: title(peak))
            }
        }
        Section("По місяцях") { ForEach(plan.months) { row($0, highest: highest) } }
    }
    var body: some View {
        let suggestions = s.recurringSuggestions.count
        FinamiList {
            Section {
                NavigationLink { CalendarView() } label: { Label("Переглянути в календарі", systemImage: "calendar") }
                NavigationLink("Список усіх платежів") { FinamiAllUpcomingPayments() }
                Picker("Період", selection: $months) { ForEach([3, 6, 12], id: \.self) { Text("\($0) міс.").tag($0) } }
                    .pickerStyle(.segmented).accessibilityIdentifier("qa.commitments.period")
                Text("Розстрочки, борги, регулярні платежі та підписки за графіками. Звичайні щоденні витрати сюди не входять. Гривня й долар рахуються окремо.").font(.caption).foregroundStyle(.secondary)
            }
            if let plan = s.commitmentPlan(months: months) { content(plan) }
            else {
                Section {
                    Text("Не вдалося порахувати всі платежі. Перевір суми й дати графіків.").foregroundStyle(.orange)
                    NavigationLink("Знайти причину") { FinamiHealthView() }.accessibilityIdentifier("qa.commitments.health")
                }
            }
            if suggestions > 0 {
                Section {
                    NavigationLink("Можливі регулярні платежі: \(suggestions)") { FinamiRecurringSuggestionsView() }
                    Text("Їх не враховано, доки ти не додаси їх до графіка.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section { NavigationLink("Календар платежів") { CalendarView().environment(\.finamiMask, masked) } }
        }.finamiPage().navigationTitle("Майбутні платежі").modifier(FinamiOriginalListSurface())
    }
}
