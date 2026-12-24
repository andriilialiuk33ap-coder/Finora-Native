import SwiftUI
import UserNotifications

/// When a complete copy (JSON or encrypted) was last saved. Not a part of the database: it belongs to this iPhone.
enum FinamiExportStamp { static let key = "finami.lastExport" }

/// Everything the checks read, copied once. They run outside the main thread and cannot change anything.
private struct FinamiHealthInput {
    let database: Database
    let schedules: [FinamiHealthSchedule]
    let hidden: Set<String>
    let pending: [Date]
    let waiting: Int
    let file: URL
    let exported: Date?
    var settings: FinamiHealthSettings
    let now: Date

    // Reads the newest copy and every photo it needs. Restoring has further checks of its own.
    private func newestCopy(_ isCancelled: () -> Bool) -> FinamiHealthCopy {
        guard let newest = FinamiLocalSnapshots.urls(for: file).first else { return .missing }
        do {
            let copy = try JSONDecoder().decode(Database.self, from: Data(contentsOf: newest))
            try FinamiDatabaseSafety.validate(copy)
            let photos = FinamiScanStorage.files(for: file)
            for hash in Set((copy.scanFileHashes ?? [:]).values) {
                // The caller checks it too and drops the whole report.
                if isCancelled() { return .missing }
                try autoreleasepool { _ = try photos.read(hash) }
            }
            return .readable(newest.resourceValuesDate)
        } catch { return .damaged(newest.resourceValuesDate) }
    }
    private func failure() -> FinamiHealthFailure? {
        do { try FinamiDatabaseSafety.validate(database); return nil }
        catch { return FinamiHealthFailure(detail: error.localizedDescription, operation: (error as? FinamiDatabaseSafety.OperationFailure)?.id) }
    }
    private func balances() -> [FinamiHealthBalance] {
        // One index for all accounts. Every account used to search the whole journal again.
        let compared = database.accounts.contains { database.balanceObservations?[$0.id] != nil && !hidden.contains($0.id) }
        let index = FinamiLedgerIndex(operations: compared ? database.operations : [], accounts: database.accounts)
        return database.accounts.compactMap { account -> FinamiHealthBalance? in
            guard let seen = database.balanceObservations?[account.id], seen.currency == account.code else { return nil }
            let difference: Int64? = hidden.contains(account.id) ? nil
                : finamiReconcile(account: account, operations: index.history(account.id), observedAt: seen.date, reported: seen.available).difference
            return FinamiHealthBalance(account: account.id, name: account.name, currency: account.code, date: seen.date, difference: difference)
        }
    }
    /// nil only when it was cancelled.
    func report(isCancelled: () -> Bool) -> FinamiHealthReport? {
        let day: (Date) -> String = { $0.formatted(.finamiDate.day().month(.wide).year().locale(Locale(identifier: "uk_UA"))) }
        let similar = finamiReviewPairs(database.operations, separate: Set(database.separatePairs ?? [])).count
        if isCancelled() { return nil }
        let issues = finamiAuditIssues(operations: database.operations, accounts: database.accounts, records: database.paidRecords ?? [])
        if isCancelled() { return nil }
        let unreadable = try? CaptureInbox.scan(in: CaptureInbox.folder()).unreadable
        var checked = settings
        checked.parser = finamiNotificationSelfTest()
        var items = finamiScheduleHealth(schedules, now: now)
        items += finamiIncomeHealth(finamiExpectedIncomes(database.forecast))
        if isCancelled() { return nil }
        items += finamiRecordHealth(operations: database.operations.count, issues: issues, failure: failure(), similar: similar)
        if isCancelled() { return nil }
        items += finamiBalanceHealth(balances(), now: now, money: { currencyMoney($0, $1) }, day: day)
        items += finamiInboxHealth(unreadable: unreadable, pending: pending, waiting: waiting, now: now)
        if isCancelled() { return nil }
        let copy = newestCopy(isCancelled)
        if isCancelled() { return nil }
        items += finamiBackupHealth(copy: copy, exported: exported, hasData: finamiHasUserData(database), now: now, day: day)
        items += finamiSettingsHealth(checked)
        return FinamiHealthReport(items: items)
    }
}

@MainActor private extension Store {
    func healthInput(exported: Date?, allowed: Bool?, scheduled: Set<String>, now: Date = Date()) -> FinamiHealthInput {
        let single = Set(db.obligations.filter { ($0.kind == .installment || $0.kind == .recurring) && $0.monthly <= 0 && $0.confirmedSchedule == nil }.map(\.id))
        let schedules = upcomingPayments.map { payment in
            FinamiHealthSchedule(id: payment.id, name: payment.name, target: payment.subscription ? .subscription(payment.id) : .obligation(payment.id),
                                 first: payment.firstDate, amount: payment.amount, lumpSum: !payment.subscription && single.contains(payment.id),
                                 occurrences: { payment.occurrences(in: $0) })
        }
        var settings = FinamiHealthSettings()
        settings.needsRate = db.accounts.contains { $0.code == "USD" } || upcomingPayments.contains { $0.currency == "USD" }
        settings.hasRate = currentRate != nil
        settings.reminders = (db.reminders ?? []).filter { finamiReminderNotifies($0, now: now) }.map(\.requestID)
        settings.notifiesSaved = db.capturePreferences?.notifySaved == true
        settings.allowed = allowed
        settings.scheduled = scheduled
        settings.listFailed = saveMarksFailed || reminderSync.listFailed
        settings.listDamaged = saveMarksDamaged || reminderSync.listDamaged
        settings.waitingSaves = waitingSaves
        settings.waitingReminders = reminderSync.waitingCount
        return FinamiHealthInput(database: db, schedules: schedules, hidden: Set(db.accounts.map(\.id).filter { accountMasked($0) }),
                                 pending: capturePending.map(\.date), waiting: savedAttentionCount, file: databaseFile,
                                 exported: exported, settings: settings, now: now)
    }
}

private extension FinamiHealthItem.Status {
    var title: String {
        switch self {
        case .good: return "Добре"
        case .skipped: return "Не перевірено"
        case .review: return "Перевірити"
        case .problem: return "Помилка"
        }
    }
    var icon: String {
        switch self {
        case .good: return "checkmark.circle.fill"
        case .skipped: return "minus.circle"
        case .review: return "exclamationmark.circle.fill"
        case .problem: return "xmark.octagon.fill"
        }
    }
    var color: Color {
        switch self {
        case .good: return .finamiPositive
        case .skipped: return .secondary
        case .review: return .finamiWarning
        case .problem: return .red
        }
    }
}

struct FinamiHealthView: View {
    // A result belongs to exactly this state. Anything newer hides it until the next check, including a changed privacy setting.
    private struct Run: Equatable {
        let version: UInt64
        let pending: Int
        let ready: Bool
        let exported: Double
        let attempt: Int
    }
    private struct Finished {
        let run: Run
        let date: Date
        let report: FinamiHealthReport
    }
    /// ПД2: «Перевірка даних» is the same check, shown as one row for each page.
    var overview = false
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.scenePhase) private var phase
    @AppStorage(FinamiExportStamp.key) private var exported: Double = 0
    @State private var attempt = 0
    @State private var leftApp = false
    @State private var finished: Finished?
    @State private var subscription: SubscriptionRecord?
    @State private var obligation: Obligation?
    @State private var operation: Operation?

    private var run: Run {
        Run(version: s.databaseVersion, pending: s.capturePending.count, ready: s.storageHealthy && !s.loading, exported: exported, attempt: attempt)
    }
    private func check(_ current: Run) async {
        guard current.ready else { return }
        // Several changes in a row, such as an import, need one check.
        do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        let scheduled = Set(await center.pendingNotificationRequests().map(\.identifier))
        guard !Task.isCancelled, run == current else { return }
        let allowed = status == .authorized || status == .provisional || status == .ephemeral
        let input = s.healthInput(exported: exported > 0 ? Date(timeIntervalSince1970: exported) : nil, allowed: allowed, scheduled: scheduled)
        let task = Task.detached(priority: .userInitiated) { input.report(isCancelled: { Task.isCancelled }) }
        // A detached task does not stop with its screen by itself.
        let report = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        guard let report, !Task.isCancelled, run == current else { return }
        finished = Finished(run: current, date: input.now, report: report)
    }

    private func summaryText(_ report: FinamiHealthReport) -> String {
        let problems = report.count(.problem), reviews = report.count(.review), skipped = report.count(.skipped)
        switch report.status {
        case .problem: return "Помилок: \(problems)" + (reviews > 0 ? ", ще перевірити: \(reviews)" : "")
        case .review: return "Варто перевірити: \(reviews)"
        case .skipped: return "Помилок не знайдено, не перевірено: \(skipped)"
        case .good: return "Усе гаразд"
        }
    }
    @ViewBuilder private func summary(_ current: Finished?) -> some View {
        if !s.storageHealthy && !s.loading {
            Label("Базу не відкрито, тому перевірку не виконано.", systemImage: FinamiHealthItem.Status.problem.icon)
                .foregroundStyle(.red).accessibilityIdentifier("qa.health.status")
        } else if let current {
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text(summaryText(current.report)).foregroundStyle(.primary)
                } icon: {
                    Image(systemName: current.report.status.icon).foregroundStyle(current.report.status.color)
                }.font(.headline)
                Text("Перевірено " + current.date.formatted(FinamiDateText.dayTime)).font(.caption).foregroundStyle(.secondary)
            }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.health.status")
        } else {
            ProgressView("Перевірка…").accessibilityIdentifier("qa.health.progress")
        }
    }
    private func label(_ item: FinamiHealthItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.status.icon).font(.title3).foregroundStyle(item.status.color).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                // The status is written too, so it never depends on colour alone.
                Text(item.status.title).font(.caption.weight(.medium)).foregroundStyle(item.status.color)
                Text(item.detail).font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 4).frame(minHeight: 44).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    // Editors have their own navigation, so they open in sheets.
    private func edit(_ target: FinamiHealthItem.Target) {
        switch target {
        case .subscription(let id): subscription = s.db.subscriptions?.first { $0.id == id }
        case .obligation(let id): obligation = s.db.obligations.first { $0.id == id }
        case .operation(let id): operation = s.db.operations.first { $0.id == id }
        default: break
        }
    }
    @ViewBuilder private func destination(_ target: FinamiHealthItem.Target) -> some View {
        switch target {
        case .audit: FinamiAuditView()
        case .duplicates: FinamiNextReviewView()
        case .inbox: FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true)
        case .automation: AutomationCenter()
        case .reconciliation: FinamiReconciliation()
        case .copies: SnapshotView()
        case .export: Settings()
        case .currency: CurrencySettings()
        case .reminders: ReminderList()
        case .diagnostics: FinamiDiagnostics()
        case .cashFlow: FinamiPlanningView()
        case .obligation, .subscription, .operation: EmptyView()
        }
    }
    @ViewBuilder private func row(_ item: FinamiHealthItem) -> some View {
        let identifier = "qa.health.item." + item.id
        switch item.target {
        case nil:
            label(item).accessibilityIdentifier(identifier)
        case .obligation?, .subscription?, .operation?:
            Button { if let target = item.target { edit(target) } } label: {
                HStack { label(item); Image(systemName: "square.and.pencil").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true) }
            }.buttonStyle(.plain).accessibilityIdentifier(identifier)
        case let target?:
            NavigationLink { destination(target) } label: { label(item) }.accessibilityIdentifier(identifier)
        }
    }
    // MARK: «Перевірка даних»

    private func mark(_ status: FinamiHealthItem.Status) -> FinamiLook.Mark {
        switch status {
        case .good: return .green
        case .skipped: return .blue
        case .review: return .orange
        case .problem: return .red
        }
    }
    @ViewBuilder private func page(_ check: FinamiHealthCheck) -> some View {
        switch check {
        case .reconcile: FinamiReconciliation()
        case .similar: FinamiNextReviewView()
        case .quality: FinamiAuditView()
        case .state: FinamiHealthView()
        }
    }
    private func title(_ check: FinamiHealthCheck) -> String {
        switch check {
        case .reconcile: return "Звірка з банком"
        case .similar: return "Схожі операції"
        case .quality: return "Якість даних"
        case .state: return "Стан застосунку"
        }
    }
    private func symbol(_ check: FinamiHealthCheck) -> String {
        switch check {
        case .reconcile: return "checkmark.circle"
        case .similar: return "doc.on.doc"
        case .quality: return "checkmark.seal"
        case .state: return "heart.text.square"
        }
    }
    private func overviewRow<Page: View>(_ title: String, _ text: String, symbol: String, mark: FinamiLook.Mark, id: String, @ViewBuilder page: @escaping () -> Page) -> some View {
        NavigationLink(destination: page) {
            HStack(spacing: 12) {
                FinamiLookIcon(symbol: symbol, mark: mark)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(look.ink)
                    Text(text).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            }.padding(.vertical, 6).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("qa.look.checks." + id)
    }
    private func headline(_ report: FinamiHealthReport) -> String {
        let count = report.attention
        if count > 0 { return "Є \(count) " + finamiUkrainianCount(count, "річ, яку варто глянути", "речі, які варто глянути", "речей, які варто глянути") }
        return report.status == .good ? "Усе гаразд" : "Помилок не знайдено, частину не перевірено"
    }
    private func overviewList(_ shown: Finished?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                FinamiLookCard {
                    if !s.storageHealthy && !s.loading {
                        Text("Базу не відкрито, тому перевірку не виконано.").font(.headline).foregroundStyle(look.danger)
                    } else if let shown {
                        HStack(spacing: 12) {
                            FinamiLookIcon(symbol: shown.report.status.icon, mark: mark(shown.report.status))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(headline(shown.report)).font(.headline).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true)
                                Text("Перевірено " + shown.date.formatted(FinamiDateText.dayTime)).font(.footnote).foregroundStyle(look.muted)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.accessibilityElement(children: .combine)
                    } else { ProgressView("Перевірка…").frame(maxWidth: .infinity, minHeight: 44) }
                }.accessibilityIdentifier("qa.look.checks.summary")
                FinamiLookCard {
                    VStack(spacing: 2) {
                        ForEach(FinamiHealthCheck.allCases, id: \.self) { check in
                            let result = shown?.report.result(of: check)
                            overviewRow(title(check), result?.text ?? "Ще не перевірено", symbol: symbol(check), mark: mark(result?.status ?? .skipped), id: "\(check)") { page(check) }
                        }
                        overviewRow("Діагностика", "Журнали й технічні дані", symbol: "stethoscope", mark: .blue, id: "diagnostics") { FinamiDiagnostics() }
                    }
                }
                Button("Перевірити ще раз") { attempt += 1 }.buttonStyle(FinamiLookButtonStyle(role: .main(.blue))).disabled(shown == nil).accessibilityIdentifier("qa.look.checks.run")
                Text("Перевірка лише читає дані на цьому iPhone і нічого не змінює.").font(.footnote).foregroundStyle(look.muted)
            }.padding(16)
        }.accessibilityIdentifier("qa.look.checks.scroll")
    }
    private func fullList(_ shown: Finished?) -> some View {
        FinamiList {
        FinamiScreenIntro(title: "Стан даних", detail: "Перевірка локальної бази та резервних копій без змін у даних.", icon: "heart.text.square")
            Section {
                Text("Що перевіряється").font(.headline)
                Text("Графіки платежів, операції й оплати, залишки, вхідні події, резервні копії та налаштування.").font(.subheadline)
                summary(shown)
                Button("Перевірити ще раз") { attempt += 1 }.disabled(shown == nil).accessibilityIdentifier("qa.health.run")
                Text("Перевірка лише читає дані на цьому iPhone. Вона нічого не виправляє, не видаляє й не надсилає. «Добре» стосується лише перелічених правил.").font(.caption).foregroundStyle(.secondary)
            }
            if let shown {
                ForEach(FinamiHealthItem.Area.allCases) { area in
                    Section(area.title) { ForEach(shown.report.items(in: area)) { row($0) } }
                }
            }
        }
        .modifier(FinamiOriginalListSurface())
        .accessibilityIdentifier("qa.health.scroll")
    }
    var body: some View {
        let current = run
        let shown = finished.flatMap { $0.run == current ? $0 : nil }
        Group { if overview { overviewList(shown) } else { fullList(shown) } }
        .finamiPage().navigationTitle(overview ? "Перевірка даних" : "Перевірка стану")
        .task(id: current) { await check(current) }
        // A permission may have changed in iPhone settings.
        .onChange(of: phase) { value in
            if value == .background { leftApp = true }
            else if value == .active && leftApp { leftApp = false; attempt += 1 }
        }
        .sheet(item: $subscription) { SubscriptionEditor(.saved($0)).environment(\.finamiMask, s.paymentMasked($0.id)) }
        .sheet(item: $obligation) { ObligationEditor(.saved($0)) }
        .sheet(item: $operation) { OpEditor(.saved($0)) }
    }
}
