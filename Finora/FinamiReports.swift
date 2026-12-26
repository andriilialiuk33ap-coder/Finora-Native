import SwiftUI

struct Reports: View {
    var body: some View { FinamiLookReports() }
}

// Live list of the selected report's unresolved entries, without changing balances.
struct FinamiReportReviewList: View {
    @EnvironmentObject private var s: Store
    let ids: [String]
    let account: String?
    let maskAmounts: Bool
    var includeInbox = false
    var inboxOnly = false
    /// Without the saved operations, which have their own rows in «Черга справ».
    var eventsOnly = false
    /// The chosen records include captured purchases that only lack a category.
    var uncategorized = false
    private enum ReviewSheet: Identifiable {
        case operation(Operation), incoming(CapturedPayment)
        var id: String {
            switch self {
            case .operation(let value): return "operation-" + value.id
            case .incoming(let value): return "incoming-" + value.id
            }
        }
    }
    @State private var reviewSheet: ReviewSheet?
    @State private var states: [String: FinamiCaptureState] = [:]
    /// A cancellation says nothing else, so it leaves the queue.
    private func keepCharge(_ e: CapturedPayment) {
        if !s.answerCapture(FinamiCaptureAnswer(event: e, operation: nil), completion: { _ in refreshStates() }) { refreshStates() }
    }
    @Environment(\.dynamicTypeSize) private var typeSize
    private enum InboxFilter: String, CaseIterable {
        case all = "Усі", wallet = "Apple Pay", bank = "Банківські повідомлення"
        case duplicate = "Можливі дублікати", missing = "Без суми", account = "Уточнити рахунок"
        case saved = "Уточнити збережені"
    }
    @State private var scope = InboxFilter.all
    @State private var queueAnswer = ""
    @State private var confirmingAll = false
    @Environment(\.finamiLook) private var look
    // 2026-12-23 (owner, idea 3, variant 3б): a tick confirms one event and the button under the list all of them.
    private func suggestion(_ e: CapturedPayment) -> FinamiCaptureState.Ready? {
        guard let ready = states[e.id]?.ready, states[e.id]?.duplicate != true, !inboxMasked(ready.event) else { return nil }
        return ready
    }
    private func confirmAll(_ shown: [FinamiCaptureState.Ready]) {
        guard !confirmingAll else { return }
        confirmingAll = true; queueAnswer = ""
        s.confirmSuggestions(shown) { saved in
            confirmingAll = false; refreshStates()
            if saved < shown.count { queueAnswer = "Підтверджено \(saved) з \(shown.count). Решту перевір окремо." }
        }
    }
    // ВО1: several rows are chosen and answered together.
    @State private var choosing = false
    @State private var chosen: Set<String> = []
    @State private var checked = Date()
    private var showsEvents: Bool { showsInbox && scope != .saved }
    private var showsSaved: Bool { !eventsOnly && (scope == .all || scope == .saved) }
    private var chosenEvents: [CapturedPayment] { showsEvents ? filteredEvents.filter { chosen.contains($0.id) } : [] }
    private var chosenSaved: [Operation] { showsSaved ? entries.filter { chosen.contains($0.id) } : [] }
    private var shownIDs: Set<String> { Set((showsEvents ? filteredEvents.map(\.id) : []) + (showsSaved ? entries.map(\.id) : [])) }
    private func stopChoosing() { choosing = false; chosen = [] }
    private func reread() async {
        await s.refreshCapturesInBackground(force: true)
        refreshStates(); checked = Date(); queueAnswer = s.queueAnswer()
    }
    @ViewBuilder private var choiceBar: some View {
        if choosing {
            FinamiInboxChoiceBar(events: chosenEvents, saved: chosenSaved) { text in stopChoosing(); queueAnswer = text; refreshStates() }
        }
    }
    @ToolbarContentBuilder private var choiceButtons: some ToolbarContent {
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            if choosing { Button(chosen == shownIDs ? "Зняти" : "Усі") { chosen = chosen == shownIDs ? [] : shownIDs }.accessibilityIdentifier("qa.inbox.choose.all") }
            if choosing || !shownIDs.isEmpty {
                Button(choosing ? "Готово" : "Вибрати") { if choosing { stopChoosing() } else { queueAnswer = ""; choosing = true } }.accessibilityIdentifier("qa.inbox.choose")
            }
        }
    }
    /// The queue is read again by itself while the app is open; the button does it at once.
    private var refreshRow: some View {
        HStack(spacing: 8) {
            Text("Оновлюється саме · перевірено о " + checked.formatted(.finamiDate.hour().minute().locale(Locale(identifier: "uk_UA")))).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button { Task { await reread() } } label: { FinamiLookRound(symbol: "arrow.clockwise", side: 34, mark: .blue).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(.borderless).disabled(s.captureRefreshInProgress).accessibilityLabel("Перечитати вхідні операції").accessibilityIdentifier("qa.inbox.retry")
        }
    }
    @ViewBuilder private var confirmBar: some View {
        let shown = !choosing && showsInbox && scope != .saved ? filteredEvents.compactMap(suggestion) : []
        if !shown.isEmpty {
            Button(confirmingAll ? "Підтверджую…" : "Підтвердити \(shown.count)") { confirmAll(shown) }
                .buttonStyle(FinamiLookButtonStyle(role: .main(.green))).disabled(confirmingAll || !s.captureAnswering.isEmpty)
                .padding(10).background(look.sheet, in: RoundedRectangle(cornerRadius: look.corner, style: .continuous))
                .padding(.horizontal, 12).padding(.vertical, 6).accessibilityIdentifier("qa.inbox.confirm.all")
        }
    }
    /// The event with its suggestion and a tick. An event without a tick still needs a choice.
    private func tickRow(_ e: CapturedPayment, _ ready: FinamiCaptureState.Ready) -> some View {
        HStack(spacing: 8) {
            Button { reviewSheet = .incoming(e) } label: {
                HStack(spacing: 12) {
                    FinamiIconTile(icon: e.source == "Apple Pay" ? "wallet.pass.fill" : "message.fill", tint: .orange, side: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.merchant.isEmpty ? (e.source == "Bank message" ? "Повідомлення банку" : e.source) : e.merchant).font(.subheadline.weight(.semibold))
                        Text(ready.operation.category + " · " + s.accountName(ready.operation.account)).font(.caption).foregroundStyle(.secondary)
                        Text(e.date.formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(.secondary)
                    }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Text(inboxAmount(ready.event)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("qa.inbox.event." + e.id)
            Button { if !s.confirmSuggestion(ready, completion: { saved in if !saved { refreshStates() } }) { refreshStates() } } label: {
                FinamiLookRound(symbol: "checkmark", side: 34, mark: .green).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.borderless).disabled(confirmingAll || s.captureAnswering.contains(e.id))
                .accessibilityLabel("Підтвердити: " + ready.operation.category).accessibilityIdentifier("qa.inbox.confirm." + e.id)
        }
    }
    private var filteredEvents: [CapturedPayment] {
        finamiInboxNewestFirst(s.capturePending.filter { event in
            switch scope {
            case .all: return true
            case .wallet: return event.source == "Apple Pay"
            case .bank: return event.source == "Bank message"
            case .duplicate: return states[event.id]?.duplicate == true
            case .missing: return event.amountMissing == true
            case .account: return event.account.isEmpty || event.ambiguousCard == true
            case .saved: return false
            }
        })
    }
    private var showsInbox: Bool { includeInbox || inboxOnly }
    private func refreshStates() { if showsInbox { states = s.captureStates() } }
    private func inboxMasked(_ e: CapturedPayment) -> Bool {
        maskAmounts || e.account.isEmpty || s.accountMasked(e.account)
    }
    private func inboxAmount(_ e: CapturedPayment) -> String {
        if e.amountMissing == true { return "—" }
        if inboxMasked(e) { return "••••" }
        return (e.directionUnknown == true ? "" : e.incoming ? "+" : "−") + s.visibleMoney(e.minor, e.currency)
    }
    // Inbox and saved operations that still need an answer form one list, as the counter on the home screen promises.
    private var entries: [Operation] {
        finamiReviewEntries(s.db.operations, ids: Set(ids), inbox: showsInbox, uncategorized: uncategorized, account: account)
    }
    private func reason(_ o: Operation) -> String {
        if o.kind.needsReview { return "Вибери тип операції" }
        if o.kind == .receipt && o.requiresReview { return o.category == "Без категорії" ? "Вибери категорію зарахування" : "Вибери, чи це дохід" }
        return "Обрати категорію"
    }
    private func reasonLabel(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle").font(.caption.weight(.medium)).foregroundStyle(Color.finamiWarning)
    }
    private func inboxRow(_ e: CapturedPayment) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            FinamiIconTile(icon: e.source == "Apple Pay" ? "wallet.pass.fill" : "message.fill", tint: .orange, side: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(e.merchant.isEmpty ? (e.source == "Bank message" ? "Повідомлення банку" : e.source) : e.merchant).font(.subheadline.weight(.semibold))
                Text((e.source == "Bank message" ? "Банк" : e.source) + " · " + (e.account.isEmpty ? "Рахунок не визначено" : s.accountName(e.account)) + " · " + e.date.formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(.secondary)
                ForEach(finamiCaptureReasons(e, state: states[e.id] ?? .init(), autoEnabled: e.source == "Apple Pay" ? (s.db.capturePreferences?.walletAuto ?? false) : (s.db.capturePreferences?.messageAuto ?? false)), id: \.self) { reasonLabel($0) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(inboxAmount(e)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    @ViewBuilder private var inboxSection: some View {
        let events = filteredEvents
        Section("Нові події (\(events.count))") {
            if events.isEmpty { Text(scope == .all ? "Немає нових повідомлень" : "За цим фільтром немає подій").foregroundStyle(.secondary) }
            ForEach(events) { e in
                if choosing { FinamiInboxChoiceRow(id: e.id, chosen: $chosen) { inboxRow(e) } }
                // Two debits of one sum, or another shop, are compared in the event itself.
                else if let charges = states[e.id]?.cancelledCharges, charges.count == 1, !finamiShopsDiffer(e.merchant, charges[0].note) {
                    FinamiCancelledChargeRow(event: e, charge: charges[0], open: { reviewSheet = .incoming(e) }, keep: { keepCharge(e) }, done: refreshStates)
                }
                else if let ready = suggestion(e) { tickRow(e, ready) }
                else {
                    Button { reviewSheet = .incoming(e) } label: { inboxRow(e) }
                        .buttonStyle(.plain).accessibilityIdentifier("qa.inbox.event." + e.id)
                }
            }
            if let warning = s.captureWarning { Text(warning).font(.caption).foregroundStyle(Color.finamiWarning) }
            if !inboxOnly {
            Button("Оновити чергу") { s.refreshCaptures(auto: false); queueAnswer = s.queueAnswer() }.disabled(s.captureRefreshInProgress).accessibilityIdentifier("qa.inbox.refresh")
            Button("Повторити автоматичну обробку") { Task { await s.refreshCapturesInBackground(force: true); queueAnswer = s.queueAnswer() } }
                .disabled(s.captureRefreshInProgress).accessibilityIdentifier("qa.inbox.retry")
            }
            if !queueAnswer.isEmpty { Text(queueAnswer).font(.caption).foregroundStyle(.secondary) }
        }
    }
    @ViewBuilder private var savedSection: some View {
        let entries = self.entries
        Section(showsInbox ? "Збережені, потребують уточнення (\(entries.count))" : "") {
            if entries.isEmpty { Text("Усі операції уточнено").foregroundStyle(.secondary) }
            ForEach(entries) { o in
                let row = VStack(alignment: .leading, spacing: 4) {
                    OperationRow(o: o).environment(\.finamiMask, maskAmounts || s.accountMasked(o.account))
                    reasonLabel(reason(o))
                }
                if choosing { FinamiInboxChoiceRow(id: o.id, chosen: $chosen) { row } }
                else { Button { reviewSheet = .operation(o) } label: { row }.buttonStyle(.plain).accessibilityIdentifier("qa.review.operation." + o.id) }
            }
        }
    }
    var body: some View {
        FinamiList {
            if inboxOnly {
                Section {
                    Picker("Показати", selection: $scope) {
                        ForEach(InboxFilter.allCases.filter { !eventsOnly || $0 != .saved }, id: \.self) { filter in Text(filter.rawValue).tag(filter) }
                    }.pickerStyle(.menu).accessibilityIdentifier("qa.inbox.filter")
                    refreshRow
                }
                if scope != .saved { inboxSection }
                if showsSaved { savedSection }
            }
            else { Section { Text("Оберіть операцію та уточніть її тип або категорію. Дохід — лише справжнє надходження, а не переказ власних коштів або кредит.").font(.caption) }; savedSection; if includeInbox { inboxSection } }
        }.accessibilityIdentifier(inboxOnly ? "qa.inbox.scroll" : "qa.review.scroll").finamiPage().navigationTitle(choosing ? "Вибрано \(chosenEvents.count + chosenSaved.count)" : inboxOnly ? "Вхідні операції" : "Уточнення операцій")
            .toolbar { choiceButtons }
            .safeAreaInset(edge: .bottom, spacing: 0) { if choosing { choiceBar } else { confirmBar } }
            .onAppear { if showsInbox { s.refreshCaptures(auto: false) }; refreshStates() }
            .onChange(of: scope) { _ in chosen = [] }
            .onChange(of: s.capturePending) { _ in refreshStates(); checked = Date() }
            .onChange(of: s.databaseVersion) { _ in refreshStates() }
            .sheet(item: $reviewSheet) { item in
                switch item {
                case .operation(let operation): OpEditor(.saved(operation), categoryNavigation: true)
                case .incoming(let event): CaptureReview(event: event)
                }
            }
    }
}

struct FinamiReportCategoryOperations: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiMask) private var mask
    let category: String
    let interval: DateInterval
    let account: String?
    @State private var selected: Operation?
    private var operations: [Operation] {
        s.db.operations.filter { o in
            o.date >= interval.start && o.date < interval.end && o.share(of: category) != 0 && (account == nil || o.account == account || (o.kind == .transfer && o.destination == account))
        }.sorted { $0.date > $1.date }
    }
    /// Only a part of a split purchase belongs to this category.
    private func part(_ o: Operation) -> String? {
        o.splitParts.isEmpty ? nil : "У цій категорії: " + (mask || s.operationAmountsMasked(o) ? "••••" : s.visibleMoney(o.share(of: category)))
    }
    var body: some View {
        FinamiList {
            ForEach(operations) { o in
                Button { selected = o } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        OperationRow(o: o)
                        if let part = part(o) { Text(part).font(.caption).foregroundStyle(.secondary) }
                    }
                }.buttonStyle(.plain)
            }
        }.finamiPage().navigationTitle(category).sheet(item: $selected) { OpEditor(.saved($0)) }
    }
}

/// Operations with a later date. They are named under the figures of a report and are in none of them.
struct FinamiPlannedNote: View {
    let planned: FinamiReportTotals
    let masked: Bool
    var color = Color.secondary
    private var text: String {
        if masked { return "Є заплановані операції з пізнішою датою. У підсумках їх ще немає." }
        let parts = [planned.expense != 0 ? "витрати " + currencyMoney(planned.expense, "UAH") : nil, planned.incoming != 0 ? "надходження " + currencyMoney(planned.incoming, "UAH") : nil].compactMap { $0 }
        return "Ще заплановано" + (parts.isEmpty ? " операцій: \(planned.count)" : ": " + parts.joined(separator: ", ")) + ". У підсумках цього ще немає."
    }
    var body: some View {
        if planned.count > 0 {
            Text(text).font(.footnote).foregroundStyle(color).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("qa.reports.planned")
        }
    }
}
