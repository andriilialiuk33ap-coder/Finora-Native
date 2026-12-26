import SwiftUI

/// The top of the assistant: what deserves attention now, and why.
struct FinamiAssistantPanel: View {
    @EnvironmentObject private var s: Store
    @State private var window: FinamiLookPlace?
    private func tint(_ tone: FinamiInsight.Tone) -> Color {
        switch tone {
        case .good: return .finamiPositive
        case .neutral: return .accentColor
        case .warning: return .finamiWarning
        }
    }
    private func row(_ insight: FinamiInsight) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: insight.icon).font(.headline).foregroundStyle(tint(insight.tone)).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(insight.title).font(.subheadline.weight(.semibold))
                Text(insight.detail).font(.subheadline).foregroundStyle(.secondary)
                Text(insight.basis).font(.caption2).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }
    var body: some View {
        // A single hidden account could be restored from totals, so hidden amounts switch the analysis off.
        let masked = s.privacyPolicy.masksAggregates
        let insights = masked ? [] : s.assistantInsights()
        Panel {
            Label("Що варто знати зараз", systemImage: "sparkles").font(.headline)
            if masked { Text("Частину сум приховано. Поради з’являться, коли всі суми будуть видимі.").font(.subheadline).foregroundStyle(.secondary) }
            else if insights.isEmpty { Text("Порад поки немає. Для денного ліміту задай місячний бюджет.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(insights) { insight in
                row(insight)
                if insight.id != insights.last?.id { Divider() }
            }
            if !masked && s.db.budget <= 0 { Button("Задати бюджет") { window = .budgets } }
            NavigationLink { FinamiSmartCategoriesView() } label: { Label("Розкласти операції без категорії", systemImage: "wand.and.stars").frame(minHeight: 44) }
                .accessibilityIdentifier("qa.assistant.categories")
            NavigationLink { FinamiCommitmentsView() } label: { Label("Майбутні платежі", systemImage: "calendar.badge.clock").frame(minHeight: 44) }
                .accessibilityIdentifier("qa.assistant.commitments")
            NavigationLink { FinamiLearnedAnswersView() } label: { Label("Навчені відповіді", systemImage: "brain").frame(minHeight: 44) }
        }.finamiLookWindow($window)
    }
}

/// Suggestions from saved rules, known shops and the user's own journal. Nothing changes before confirmation.
struct FinamiSmartCategoriesView: View {
    @EnvironmentObject private var s: Store
    private struct Row: Identifiable {
        let operation: Operation
        let category: String
        let reason: String
        var id: String { operation.id }
    }
    @State private var rows: [Row] = []
    @State private var skipped: Set<String> = []
    @State private var loaded = false
    // Exactly what the user is asked to confirm, even if the list changes behind the dialog.
    @State private var confirming: [FinamiCategoryOffer] = []
    @State private var outdated = 0
    private var chosen: [Row] { rows.filter { !skipped.contains($0.id) } }
    private func reload() {
        let open = s.db.operations.filter { ($0.kind == .expense || $0.kind == .income) && $0.category == "Без категорії" && !$0.note.isEmpty }
        // The same shop is recognized once, however many operations it has.
        var known: [String: (category: String, reason: String)] = [:]
        rows = open.sorted { $0.date > $1.date }.compactMap { operation in
            let key = operation.kind.rawValue + ":" + operation.note
            let answer = known[key] ?? (category: s.smartCategory(operation.note, kind: operation.kind), reason: s.categoryReason(operation.note, kind: operation.kind) ?? "Збережене правило або відомий магазин")
            known[key] = answer
            return answer.category == "Без категорії" ? nil : Row(operation: operation, category: answer.category, reason: answer.reason)
        }
        loaded = true
    }
    private func apply(_ offers: [FinamiCategoryOffer]) {
        let answers = finamiCurrentOffers(offers, operations: s.db.operations, suggestion: { s.smartCategory($0.note, kind: $0.kind) })
        outdated = offers.count - answers.count
        guard answers.isEmpty || s.change({ d in
            // Only the category changes.
            for index in d.operations.indices {
                if let category = answers[d.operations[index].id] { d.operations[index].category = category }
            }
        }) else { return }
        skipped = []
        reload()
    }
    private func toggle(_ row: Row) {
        if !skipped.insert(row.id).inserted { skipped.remove(row.id) }
    }
    private func label(_ row: Row) -> some View {
        let selected = !skipped.contains(row.id)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(selected ? Color.accentColor : Color.secondary).frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(finamiMerchantDisplay(row.operation.note)).font(.subheadline.weight(.semibold))
                Text(row.category).font(.subheadline)
                Text(row.reason).font(.caption).foregroundStyle(.secondary)
                Text(row.operation.date.formatted(FinamiDateText.day)).font(.caption2).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    var body: some View {
        FinamiList {
            Section { Text("Підказки беруться зі збережених правил, відомих магазинів і твоїх попередніх операцій. Зніми позначку, якщо підказка не підходить. Суми й баланс не змінюються.").font(.caption) }
            if outdated > 0 { Label("Не змінено: \(outdated). Операції або підказки встигли змінитися, перевір оновлений список.", systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(Color.finamiWarning) }
            if loaded && rows.isEmpty { Text("Немає операцій, для яких є надійна підказка.").foregroundStyle(.secondary) }
            ForEach(rows) { row in
                Button { toggle(row) } label: { label(row) }
                    .buttonStyle(.plain).accessibilityAddTraits(skipped.contains(row.id) ? [] : .isSelected)
            }
            if !rows.isEmpty { Button("Застосувати: \(chosen.count)") { outdated = 0; confirming = chosen.map { .init(id: $0.id, kind: $0.operation.kind, note: $0.operation.note, category: $0.category) } }.disabled(chosen.isEmpty).accessibilityIdentifier("qa.assistant.categories.apply") }
        }.finamiPage().navigationTitle("Категорії")
            .onAppear(perform: reload)
            // Only what suggestions depend on. Other changes leave the list alone.
            .onChange(of: s.categoryRevision) { _ in reload() }
            .confirmationDialog("Змінити категорії вибраних операцій?", isPresented: Binding(get: { !confirming.isEmpty }, set: { if !$0 { confirming = [] } }), titleVisibility: .visible) {
                // The dialog clears its state while closing, so the button keeps its own copy.
                let offers = confirming
                Button("Застосувати: \(offers.count)") { apply(offers) }
            }
    }
}
