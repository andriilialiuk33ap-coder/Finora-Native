import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

@MainActor final class Store: ObservableObject {
  @Published private(set) var db = Database() {
    didSet {
      mutationVersion &+= 1
      // Anything that is not only appearance counts as financial, so a new field can never leave an old forecast in the cache.
      if !assigningAppearanceOnly { financialRevision &+= 1 }
      // Only revisions change here. Every cache names the revisions it was built from (FinamiStamped),
      // so a cache added later cannot be forgotten in this list and return results for old data.
      let privacyChanged = oldValue.preferences?.hideAmounts != db.preferences?.hideAmounts || oldValue.preferences?.designHiddenSubscriptions != db.preferences?.designHiddenSubscriptions
      if privacyChanged { privacyRevision &+= 1 }
      if assigningAppearanceOnly { return }
      paymentRevision &+= 1
      // An unchanged array shares its storage with the old one, so these comparisons end at once for untouched data.
      let operationsChanged = oldValue.operations != db.operations
      if operationsChanged {
        operationsRevision &+= 1
        // check-61 pins this cache to FinamiBoundedCache with an explicit reset, as in its own harness.
        dashboardMonthCache.removeAll()
      }
      if oldValue.accounts != db.accounts { accountsChanged(from: oldValue.accounts) }
      if oldValue.obligations != db.obligations || oldValue.subscriptions != db.subscriptions { scheduleRevision &+= 1 }
      let rulesChanged = oldValue.merchantRules != db.merchantRules
      if rulesChanged { rulesRevision &+= 1 }
      if operationsChanged || rulesChanged || oldValue.expenseCategories != db.expenseCategories || oldValue.incomeCategories != db.incomeCategories
          || oldValue.hiddenExpenseCategories != db.hiddenExpenseCategories || oldValue.hiddenIncomeCategories != db.hiddenIncomeCategories { categoryRevision &+= 1 }
    }
  }
  private func accountsChanged(from old: [Account]) {
    let new = db.accounts, idsChanged = old.map(\.id) != new.map(\.id)
    if idsChanged || old.map(\.code) != new.map(\.code) { accountCodesRevision &+= 1 }
    if idsChanged || old.map(\.reconciliationDate) != new.map(\.reconciliationDate) || old.map(\.reconciliationNet) != new.map(\.reconciliationNet) { accountLedgerRevision &+= 1 }
  }
  // Revisions of the data behind the caches. Each one only grows.
  /// Operations changed.
  private var operationsRevision: UInt64 = 0
  /// Account ids or currencies changed.
  private var accountCodesRevision: UInt64 = 0
  /// Account ids or reconciliation anchors changed.
  private var accountLedgerRevision: UInt64 = 0
  /// Obligations or subscriptions changed.
  private var scheduleRevision: UInt64 = 0
  /// Saved merchant rules changed.
  private var rulesRevision: UInt64 = 0
  /// Global hiding or hidden subscriptions changed (also as an appearance-only change).
  private var privacyRevision: UInt64 = 0
  /// Changes only with the data behind category suggestions: operations, saved rules and available categories.
  private(set) var categoryRevision: UInt64 = 0
  private var cachedUpcoming = FinamiStamped<[FinamiPayment]>()
  var upcomingPayments: [FinamiPayment] {
    cachedUpcoming.value(for: [scheduleRevision]) { makeUpcomingPayments() }
  }
  private var cachedRises = FinamiStamped<[FinamiPriceRise]>()
  /// Debits that are larger than the price of their subscription. A payment that is answered changes the schedule.
  func priceRises(_ now: Date = Date()) -> [FinamiPriceRise] {
    let data = db, payments = upcomingPayments
    return cachedRises.value(for: [operationsRevision, scheduleRevision, accountCodesRevision, paymentRevision, now.finamiDayStamp()]) { finamiPriceRises(data, payments: payments, now: now) }
  }
  private var cachedRules = FinamiStamped<FinamiMerchantRules>()
  var merchantRuleIndex: FinamiMerchantRules {
    let rules = db.merchantRules ?? [:]
    return cachedRules.value(for: [rulesRevision]) { FinamiMerchantRules(rules) }
  }
  private var cachedForecast = FinamiStamped<FinamiSpendingForecast?>()
  /// The assistant and its details use one forecast. It depends on the operations and the calendar day only.
  func spendingForecast(_ now: Date = Date()) -> FinamiSpendingForecast? {
    let operations = db.operations
    return cachedForecast.value(for: [operationsRevision, now.finamiDayStamp()]) { FinamiAssistant.forecast(operations, now: now) }
  }
  /// №7: every limit of a month with the part carried over. The only place where screens take a limit from.
  func monthLimits(_ date: Date, now: Date = Date()) -> [String: FinamiMonthLimit] {
    let before = Calendar.current.date(byAdding: .month, value: -1, to: date).map { month($0) } ?? []
    return db.limits.filter { $0.value > 0 }.reduce(into: [:]) { result, row in
      result[row.key] = .calculate(row.key, limit: row.value, carry: db.limitCarry, operations: before, month: date, now: now)
    }
  }
  /// ПМ2: the end of this month in «Звіти».
  struct MonthOutlook {
    let value: FinamiMonthOutlook
    /// Left out of the sum, so the block has to name it.
    let hidden: Bool, withoutRate: Bool, repayments: Bool
  }
  private var cachedOutlook = FinamiStamped<MonthOutlook?>()
  /// nil: a schedule or a sum cannot be calculated completely. Privacy of the totals is checked by the screen.
  func monthOutlook(_ now: Date = Date()) -> MonthOutlook? {
    let data = db, rate = currentRate
    let rateStamp = UInt64(bitPattern: Int64(rate?.hashValue ?? 0))
    return cachedOutlook.value(for: [operationsRevision, scheduleRevision, paymentRevision, privacyRevision, rateStamp, now.finamiDayStamp()]) {
      let calendar = Calendar.current, today = calendar.startOfDay(for: now)
      guard let end = calendar.dateInterval(of: .month, for: now)?.end, let due = duePayments(before: end)?.filter({ $0.occurrence.date >= today }) else { return nil }
      let records = data.paidRecords ?? []
      // A debt is spending only when its last payment was recorded as spending: usually the purchase itself already was.
      var spends: [String: Bool] = [:]
      for payment in due.map(\.payment) where spends[payment.id] == nil {
        let last = records.filter { $0.paymentID == payment.id && $0.operationID != nil }.max { $0.paidDate < $1.paidDate }?.operationID
        let operation = last.flatMap { id in data.operations.first { $0.id == id } }
        spends[payment.id] = operation.map { $0.expenseValue > 0 } ?? (payment.subscription || payment.kind == ObligationKind.recurring.title)
      }
      var known: [FinamiKnownPayment] = [], hidden = false, withoutRate = false, repayments = false
      for row in due {
        guard spends[row.payment.id] == true else { repayments = true; continue }
        guard !paymentMasked(row.payment.id) else { hidden = true; continue }
        let sum = row.occurrence.amount
        guard let amount = row.payment.currency == "UAH" ? sum : rate.flatMap({ fxMinor(sum, rate: $0) }) else { withoutRate = true; continue }
        known.append(.init(name: row.payment.name, date: row.occurrence.date, amount: amount, original: sum, currency: row.payment.currency))
      }
      guard let value = FinamiAssistant.outlook(data.operations, linked: Set(records.compactMap(\.operationID)), payments: known, now: now) else { return nil }
      return MonthOutlook(value: value, hidden: hidden, withoutRate: withoutRate, repayments: repayments)
    }
  }
  private var cachedCash: (revision: UInt64, day: Date, schedule: Bool, value: FinamiCashBase)?
  func knownCashBase(schedule: Bool, now: Date) -> FinamiCashBase? {
    guard let cachedCash, cachedCash.revision == financialRevision, cachedCash.schedule == schedule,
          cachedCash.day == Calendar.current.startOfDay(for: now) else { return nil }
    return cachedCash.value
  }
  private var cachedOwnToday: (revision: UInt64, day: Date, value: Int64)?
  /// At the end of today, the same moment as in Cash Flow. 2026-12-09 · S1: totalOwnFunds is this same value.
  func ownFundsToday(_ now: Date = Date()) -> Int64 {
    let calendar = Calendar.current, day = calendar.startOfDay(for: now)
    if let cachedOwnToday, cachedOwnToday.revision == financialRevision, cachedOwnToday.day == day { return cachedOwnToday.value }
    let value = includedAccounts.reduce(Int64(0)) { $0 + uah(max(0, todayBalance($1, now: now)), account: $1) }
    cachedOwnToday = (financialRevision, day, value)
    return value
  }
  private var cachedTodayBalances = FinamiStamped<[String: Int64]>()
  /// 2026-12-09 · S1 (owner-approved): the balance at the end of today, without operations dated later. Own funds, debt,
  /// available credit and their totals all use it, so Home, Accounts, the account cards and the widget show the same moment.
  /// nativeBalance keeps the whole ledger, with later operations, for reconciliation, editors and exports.
  func todayBalance(_ a: Account, now: Date = Date()) -> Int64 {
    let calendar = Calendar.current, day = calendar.startOfDay(for: now)
    let stamp = [financialRevision, now.finamiDayStamp(calendar)]
    // The key holds what balance(a) reads from the account itself, so a changed copy is never answered from the cache.
    let key = ledgerKey(a)
    if let known = cachedTodayBalances.update(for: stamp, fresh: { [:] }, { $0[key] }) { return known }
    let moment = (calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)).addingTimeInterval(-0.001)
    let value = indexedLedger.balanceUntil(a, date: moment)
    cachedTodayBalances.update(for: stamp, fresh: { [:] }) { $0[key] = value }
    return value
  }
  /// What balance(a) reads from the account itself, so a changed copy is never answered from a cache.
  private func ledgerKey(_ a: Account) -> String {
    [a.id, String(a.opening), a.reconciliationDate.map { String($0.timeIntervalSinceReferenceDate) } ?? "-", a.reconciliationNet.map { String($0) } ?? "-"].joined(separator: "|")
  }
  private var cachedPlanned = FinamiStamped<[String: FinamiPlanned]>()
  /// 4 (2026-12-09, owner-approved): operations of the account dated after today. S1 leaves them out of every balance;
  /// this keeps them visible. change: what they will do to the balance (native units), nil when it does not fit.
  func plannedAfterToday(_ a: Account, now: Date = Date()) -> FinamiPlanned {
    let calendar = Calendar.current, day = calendar.startOfDay(for: now)
    let stamp = [financialRevision, now.finamiDayStamp(calendar)], key = ledgerKey(a)
    if let known = cachedPlanned.update(for: stamp, fresh: { [:] }, { $0[key] }) { return known }
    let moment = (calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)).addingTimeInterval(-0.001)
    let later = indexedLedger.history(a.id).filter { $0.date > moment }
    let (change, overflow) = nativeBalance(a).subtractingReportingOverflow(todayBalance(a, now: now))
    let value = FinamiPlanned(count: later.count, change: overflow ? nil : change, operations: later)
    cachedPlanned.update(for: stamp, fresh: { [:] }) { $0[key] = value }
    return value
  }
  /// «Заплановано: 2 · −1 200,00 ₴», or nil when nothing is dated after today. The count is not an amount; the sum follows
  /// `masked` and the privacy of every planned operation.
  func plannedText(_ planned: FinamiPlanned, masked: Bool, code: String = "UAH") -> String? {
    guard planned.count > 0 else { return nil }
    let amount = masked || privateAmounts || privacyPolicy.masksPlanned(planned.operations) ? "••••" : planned.change.map { ($0 > 0 ? "+" : "") + currencyMoney($0, code) } ?? "—"
    return "Заплановано: \(planned.count) · " + amount
  }
  private var cachedPlans: [(revision: UInt64, day: Date, settings: ForecastPreferences, plan: FinamiCashPlan)] = []
  /// The complete forecast of one scenario. Other financial data and other days are dropped, never reused.
  func knownCashPlan(_ settings: ForecastPreferences, now: Date = Date()) -> FinamiCashPlan? {
    let day = Calendar.current.startOfDay(for: now)
    return cachedPlans.first { $0.revision == financialRevision && $0.day == day && $0.settings == settings }?.plan
  }
  /// revision: the one the data was read from. A result for older data is not kept.
  func rememberCash(_ result: FinamiCashWork.Result, settings: ForecastPreferences, revision: UInt64, now: Date) {
    guard revision == financialRevision else { return }
    let day = Calendar.current.startOfDay(for: now)
    cachedCash = (revision, day, settings.includeSchedule != false, result.base)
    cachedPlans.removeAll { $0.revision != revision || $0.day != day || $0.settings == settings }
    if cachedPlans.count >= 4 { cachedPlans.removeFirst() }
    cachedPlans.append((revision, day, settings, result.plan))
  }
  private var cachedCaptureIndex = FinamiStamped<FinamiCaptureIdentityIndex>()
  /// Similar operations in the inbox. A screen asks for them many times, also while a person is typing.
  var captureIndex: FinamiCaptureIdentityIndex {
    let database = db
    return cachedCaptureIndex.value(for: [financialRevision]) { FinamiCaptureBatch.index(database) }
  }
  private var cachedPrivacyPolicy = FinamiStamped<FinamiPrivacyPolicy>()
  // Every change, also of appearance only. Saving uses it to never overwrite anything newer.
  private var mutationVersion: UInt64 = 0
  /// 10: the version the reminder date cache (FinamiReminderViews) is built for; any database change makes it stale.
  var reminderDatesVersion: UInt64 { mutationVersion }
  var cachedReminderDates: (version: UInt64, made: Date, until: Date, dates: [String: Date])?
  /// Every change except appearance only. For the results of calculations: a new color does not make them old. They must
  /// still check privacy themselves, because it belongs to appearance.
  private(set) var financialRevision: UInt64 = 0
  /// Notifications follow the saved reminders. Every write goes through it, so no screen has to remember them.
  private(set) lazy var reminderSync: FinamiReminderSync = makeReminderSync()
  /// R2 (2026-12-09): active reminders that had no notification on this iPhone after the last pass of reminderSync.
  /// Written only by trackMissingReminders, never by a view; Home and Reminders read it.
  @Published var remindersWithoutNotification = 0
  /// Set only by a successful restore that brought active reminders; the root alert clears it.
  @Published var offerReminderActivation = false
  // How many commands wait for another save.
  @Published private(set) var restartGeneration: UInt64 = 0
  @Published private(set) var waitingSaves = 0
  private var backgroundCommitInProgress = false
  private var writeBusyMessage: String { "Зберігається попередня зміна. Повтори дію після завершення." }
  private var assigningAppearanceOnly = false
  private var paymentRevision: UInt64 = 0
  // Derived from the whole journal and read many times while a screen is drawn.
  // Both lists depend only on operation fields, so they are rebuilt together when the journal changes.
  private var cachedAttention = FinamiStamped<(attention: [String], review: [String])>()
  private var attentionIndex: (attention: [String], review: [String]) {
    let operations = db.operations
    return cachedAttention.value(for: [operationsRevision]) {
      var attention: [String] = [], review: [String] = []
      for operation in operations {
        if operation.needsCaptureAttention { attention.append(operation.id) }
        if operation.requiresReview { review.append(operation.id) }
      }
      return (attention: attention, review: review)
    }
  }
  /// Saved operations that need attention (journal order). Pending captured events are counted separately.
  var attentionOperationIDs: [String] { attentionIndex.attention }
  /// Saved operations whose type or receipt treatment still needs review (journal order).
  var reviewOperationIDs: [String] { attentionIndex.review }
  var savedAttentionCount: Int { attentionIndex.attention.count }
  private var cachedInsights = FinamiStamped<[FinamiInsight]>()
  func assistantInsights(_ now: Date = Date()) -> [FinamiInsight] {
    let operations = db.operations, budget = db.budget
    return cachedInsights.value(for: [operationsRevision, now.finamiDayStamp(), UInt64(bitPattern: budget)]) {
      FinamiAssistant.insights(operations, budget: budget, now: now, money: { finamiShortMoney($0) })
    }
  }
  private var cachedRecurring = FinamiStamped<[FinamiRecurringCandidate]>()
  var recurringCandidates: [FinamiRecurringCandidate] {
    let operations = db.operations, accounts = db.accounts
    return cachedRecurring.value(for: [operationsRevision, accountCodesRevision, Date().finamiDayStamp()]) {
      finamiRecurringCandidates(operations: operations, accounts: accounts)
    }
  }
  private var cachedCategoryHistory = FinamiStamped<FinamiCategoryHistory>()
  var categoryHistory: FinamiCategoryHistory {
    let operations = db.operations
    return cachedCategoryHistory.value(for: [operationsRevision]) { FinamiCategoryHistory(operations: operations) }
  }
  private var cachedPaymentLookup: (revision: UInt64, value: FinamiPaymentLookup)?
  var paymentLookup: FinamiPaymentLookup {
    if let cachedPaymentLookup, cachedPaymentLookup.revision == paymentRevision { return cachedPaymentLookup.value }
    let value = FinamiPaymentLookup(operations: db.operations, records: db.paidRecords ?? [])
    cachedPaymentLookup = (paymentRevision, value)
    return value
  }
  private var ledgerIndex = FinamiStamped<FinamiLedgerIndex>()
  private var dashboardMonthCache: FinamiBoundedCache<DateInterval, [Operation]> = .init(limit: 12)
  private var dashboardMetricsCache = FinamiStamped<FinamiBoundedCache<DateInterval, FinamiDashboardMetrics>>()
  func dashboardMetrics(_ date: Date) -> FinamiDashboardMetrics {
    guard let interval = Calendar.current.dateInterval(of: .month, for: date) else { return FinamiDashboardMetrics(operations: month(date), now: Date()) }
    let now = Date(), stamp = [operationsRevision, now.finamiDayStamp()]
    if let cached = dashboardMetricsCache.update(for: stamp, fresh: { .init(limit: 12) }, { $0[interval] }) { return cached }
    let metrics = FinamiDashboardMetrics(operations: month(date), now: now)
    dashboardMetricsCache.update(for: stamp, fresh: { .init(limit: 12) }) { $0[interval] = metrics }
    return metrics
  }
  private struct ActivityKey: Hashable { let account: String; let currency: String; let month: Date }
  private var activityCache = FinamiStamped<FinamiBoundedCache<ActivityKey, AccountActivity>>()
  private var historyCache = FinamiStamped<FinamiBoundedCache<FinamiHistoryQuery, [Operation]>>()
  /// Every financial change (payment links, account names, hidden accounts) and every privacy change.
  private var historyStamp: [UInt64] { [financialRevision, privacyRevision] }
  func queryHistory(_ query: FinamiHistoryQuery) -> [Operation] {
    let stamp = historyStamp
    if let cached = historyCache.update(for: stamp, fresh: { .init(limit: 32) }, { $0[query] }) { return cached }
    let source = query.account == "all" ? db.operations : historyForAccount(query.account)
    let names = Dictionary(db.accounts.map{($0.id,$0.name)},uniquingKeysWith:{first,_ in first})
    let privacy = privacyPolicy
    let results = query.apply(to:source, names:names, maskedAccounts:privacy.maskedAccounts, maskedOperations:privacy.maskedOperations, forceMask:privacy.global)
    historyCache.update(for: stamp, fresh: { .init(limit: 32) }) { $0[query] = results }
    return results
  }
  // Snapshot immutable inputs on MainActor, filter/sort elsewhere. Never return
  // results for an obsolete ledger or privacy setting.
  func searchOperationsInBackground(_ term: String, expectedVersion: UInt64, masked: Bool) async -> [Operation]? {
    guard expectedVersion == mutationVersion, masked == privateAmounts, !Task.isCancelled else { return nil }
    let rows = db.operations
    let privacy = privacyPolicy
    let accounts = db.accounts
    let query = FinamiHistoryQuery(kind: "all", account: "all", category: "all", search: term, sort: .newest, hideAmounts: masked)
    let work = Task.detached(priority: .userInitiated) {
      let names = Dictionary(accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
      return query.apply(to: rows, names: names, maskedAccounts: privacy.maskedAccounts, maskedOperations: privacy.maskedOperations, forceMask: privacy.global, isCancelled: { Task.isCancelled })
    }
    let result = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
    guard expectedVersion == mutationVersion, masked == privateAmounts, !Task.isCancelled else { return nil }
    return result
  }
  private var reportCache = FinamiStamped<FinamiReportCache>()
  private var comparisonCache = FinamiStamped<FinamiComparisonCache>()
  func reportComparison(current: DateInterval, previous: DateInterval, account: String?, elapsed: Bool) -> (current: FinamiReportTotals, previous: FinamiReportTotals) {
    let operations = db.operations
    return comparisonCache.update(for: [operationsRevision], fresh: { FinamiComparisonCache() }) {
      $0.totals(operations:operations,current:current,previous:previous,account:account,elapsed:elapsed)
    }
  }
  private var indexedLedger: FinamiLedgerIndex {
    let operations = db.operations, accounts = db.accounts
    return ledgerIndex.value(for: [operationsRevision, accountLedgerRevision]) { FinamiLedgerIndex(operations: operations, accounts: accounts) }
  }
  private var scanJournalCache = FinamiStamped<FinamiScanJournal>()
  /// For the review of a screenshot, which asks about every record on every redraw.
  var scanJournal: FinamiScanJournal {
    let operations = db.operations
    return scanJournalCache.value(for: [operationsRevision]) { FinamiScanJournal(operations) }
  }
  /// For calculations outside the main thread. It shares its storage with the index of Store.
  var ledgerCopy: FinamiLedgerIndex { indexedLedger }
  func historyForAccount(_ id: String) -> [Operation] { indexedLedger.history(id) }
  func accountActivity(_ account: Account, month: Date) -> AccountActivity {
    let key = ActivityKey(account:account.id,currency:account.code,month:Calendar.current.dateInterval(of:.month,for:month)?.start ?? month)
    let stamp = [operationsRevision]
    if let cached = activityCache.update(for: stamp, fresh: { .init(limit: 64) }, { $0[key] }) { return cached }
    let result = AccountActivity(account: account, operations: indexedLedger.history(account.id), month: month)
    activityCache.update(for: stamp, fresh: { .init(limit: 64) }) { $0[key] = result }
    return result
  }
  func reportSnapshot(date: Date, annual: Bool, account: String?) -> FinamiReportSnapshot {
    let operations = db.operations
    return reportCache.update(for: [operationsRevision], fresh: { FinamiReportCache() }) {
      $0.snapshot(operations: operations, date: date, annual: annual, account: account, now: Date())
    }
  }
  /// A week or a custom period of the Reports tab, through the same one-entry cache.
  func reportSnapshot(interval: DateInterval, previous: DateInterval, bucket: Calendar.Component, account: String?) -> FinamiReportSnapshot {
    let operations = db.operations
    return reportCache.update(for: [operationsRevision], fresh: { FinamiReportCache() }) {
      $0.snapshot(operations: operations, interval: interval, previous: previous, bucket: bucket, account: account, now: Date())
    }
  }
  private var insightsCache: (key: String, value: FinamiReportInsights)?
  /// One entry, keyed like the comparison cache. The key includes the operations revision, so new data is never answered from it.
  func reportInsights(_ snapshot: FinamiReportSnapshot, account: String?, elapsed: Bool) -> FinamiReportInsights {
    guard snapshot.hasValidPeriod else { return FinamiReportInsights() }
    let day = Calendar.current.startOfDay(for: Date())
    let key = [snapshot.interval.start.timeIntervalSinceReferenceDate, snapshot.interval.end.timeIntervalSinceReferenceDate, day.timeIntervalSinceReferenceDate].map { String($0) }.joined(separator: "|") + "|" + (account ?? "all") + "|" + String(elapsed) + "|" + String(snapshot.totals.expense) + "|r" + String(operationsRevision) + "|p" + String(paymentRevision) + "|h" + (db.preferences?.designHiddenSubscriptions ?? []).sorted().joined(separator: ",") + String(privateAmounts)
    if let insightsCache, insightsCache.key == key { return insightsCache.value }
    let value = FinamiReportInsights(operations: db.operations, current: snapshot.interval, previous: snapshot.previousInterval, account: account, expense: snapshot.totals.expense, elapsed: elapsed)
      .explained(db.operations, account: account, newSubscriptions: finamiNewSubscriptions(
        names: Dictionary((db.subscriptions ?? []).filter { !paymentMasked($0.id) }.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }),
        records: (db.paidRecords ?? []).map { (payment: $0.paymentID, operation: $0.operationID, date: $0.paidDate) }, since: snapshot.interval.start))
    insightsCache = (key, value)
    return value
  }
  @Published var widgetRoute: String? = nil
  /// Shown above the tab bar for a few seconds with a button that returns it.
  @Published var undoOffer: FinamiUndoOffer? = nil
  /// How many pairs of similar operations wait for an answer. Counted outside the main thread, see `refreshSimilar`.
  @Published var similarCount = 0
  var similarStamp: [UInt64] = []
  @Published var error: String? = nil
  @Published var capturePending: [CapturedPayment] = []
  @Published var captureWarning: String? = nil
  // Events whose answer is being saved. Their buttons wait.
  @Published var captureAnswering: Set<String> = []
  @Published var captureRefreshInProgress = false
  // The queue and database version of a failed automatic save, and when the background timer may try again.
  var captureRetry: (queue: [String], version: UInt64, after: Date)? = nil
  // The last check that had nothing to save. The same queue and database can only give the same result.
  var captureIdle: FinamiCaptureIdle? = nil
  @Published private var ready = false
  private let url: URL = {
    let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    #if DEBUG && targetEnvironment(simulator)
    if ProcessInfo.processInfo.arguments.contains("--finami-qa") {
      return folder.appendingPathComponent("FinamiUITestData", isDirectory: true).appendingPathComponent("Finora.json")
    }
    #endif
    return folder.appendingPathComponent("Finora.json")
  }()
  private var appearanceURL: URL { url.deletingLastPathComponent().appendingPathComponent("FinamiAppearance.json") }
  private var draftURL: URL { url.deletingLastPathComponent().appendingPathComponent(FinamiDraftFile.name) }
  /// A failure is not reported: the draft is only a convenience, and the app is already in the background.
  func keepDraft(_ draft: FinamiOperationDraft) { try? FinamiDraftFile.save(draft, to: draftURL) }
  func dropDraft(_ id: String) { FinamiDraftFile.clear(draftURL, id: id) }
  func operationDraft() -> FinamiOperationDraft? { ready ? FinamiDraftFile.load(draftURL, ledger: db) : nil }
  @Published private(set) var loading = true
  private var loadingStarted = false
  // Keep the first frame responsive and never show or mutate an empty ledger while the real database is loading.
  func loadDatabase() async {
    guard loading, !loadingStarted else { return }
    loadingStarted = true; ready = false
    let file = url, settingsFile = appearanceURL
    do {
      let result = try await Task.detached(priority:.userInitiated) { () throws -> (Database, String?) in
        let manager = FileManager.default
        #if DEBUG && targetEnvironment(simulator)
        try FinamiQAFixtures.reset(file: file, settingsFile: settingsFile)
        #endif
        try manager.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        var loaded = Database()
        var warning: String?
        if manager.fileExists(atPath:file.path) {
          loaded = try JSONDecoder().decode(Database.self,from:Data(contentsOf:file,options:.mappedIfSafe))
          if loaded.appearanceRevision != nil, manager.fileExists(atPath:settingsFile.path) {
            do { loaded.preferences = try FinamiAppearanceSidecar<AppearancePreferences>.resolve(base:loaded.preferences,revision:loaded.appearanceRevision,data:Data(contentsOf:settingsFile)) }
            catch {
              var safe = loaded.preferences ?? .init(); safe.hideAmounts = true; loaded.preferences = safe
              warning = "Налаштування оформлення не читаються. Суми приховано до ручного підтвердження. Фінансові дані збережено."
            }
          }
        } else if !FinamiLocalSnapshots.urls(for: file).isEmpty {
          throw FinamiMissingLedger()
        }
        #if DEBUG && targetEnvironment(simulator)
        try FinamiQAFixtures.populate(&loaded, file: file)
        #endif
        try FinamiDatabaseSafety.validate(loaded)
        // Restore derived report labels using the same rules as JSON restore.
        guard finamiSynchronizeRefundLinks(&loaded.operations) else { throw FinamiDatabaseSafety.Failure.refundLink }
        #if DEBUG && targetEnvironment(simulator)
        try FinamiQAFixtures.persistIfMissing(loaded, file: file)
        #endif
        let (scanMigrated, migrationWarning) = FinamiScanStorage.migrateOnLoad(loaded, file: file)
        var migrated = scanMigrated
        migrated.adoptAttentionBlock()
        let warnings = [warning, migrationWarning].compactMap { $0 }.joined(separator: " · ")
        return (migrated, warnings.isEmpty ? nil : warnings)
      }.value
      db = result.0; error = result.1; ready = true
      checkUnfinishedSaves()
    } catch let missing as FinamiMissingLedger { self.error = missing.localizedDescription
    } catch let loadError { self.error = "База не читається. Запис заблоковано, щоб не втратити дані. " + loadError.localizedDescription }
    loading = false
  }
  /// Only for a missing file and only after an explicit answer. The local copies stay until their usual term.
  func startWithEmptyDatabase() {
    guard !loading, !ready, !FileManager.default.fileExists(atPath: url.path) else { return }
    var empty = Database()
    empty.adoptAttentionBlock()
    db = empty; error = nil; ready = true
  }
  var ledgerFileMissing: Bool { !loading && !ready && !FileManager.default.fileExists(atPath: url.path) }
  @discardableResult func change(forceSnapshot: Bool = false, _ update: (inout Database) -> Void) -> Bool {
    guard let (copy, newlyCaptured) = prepareChange(update) else { return false }
    let saved = write(copy, forceSnapshot: forceSnapshot)
    if saved && newlyCaptured > 0 { FinamiSavedNotification.post(count: newlyCaptured) }
    return saved
  }
  // BEGIN_BACKGROUND_SAVING
  private var restartingLedger = false
  // Saving outside the main thread. Data is never shown as saved before it is on the disk. The end of the process can stop
  // a save at any moment. Then the file has the complete old or the complete new data, and the next launch says what is
  // missing.
  //
  // Only a typed command can wait for another save. It changes its own records and is checked with the newest data when its
  // turn comes. Any other change is refused with a message and never waits: some of them replace a part of the database
  // that was read earlier, so a late one would remove newer data.

  /// One change. The database stays reserved until its copy is written or rejected.
  private struct ReservedSave {
    let before: Database
    let revision: String
    let time: FinamiSaveTime
    /// Makes the complete new database from before, outside the main thread.
    let draft: @Sendable () throws -> Database
  }
  /// Marks of changes by a person, from their start to the end of each save. Only the end of the process leaves some here.
  private lazy var saveMarks = FinamiServiceList(file: url.deletingLastPathComponent().appendingPathComponent("FinamiUnfinishedSaves.json"))
  private var warnedAboutMarks = false
  // What the last process could not write, until a person can see the message.
  private var missingSaves: [String] = []
  private var unknownSaves = false
  /// Only while the database is being loaded: later the list can also have saves that are still running.
  private func checkUnfinishedSaves() {
    unknownSaves = saveMarks.damaged
    missingSaves = finamiUnfinishedSaves(saveMarks.items, saved: db.appearanceRevision)
    if missingSaves != saveMarks.items { saveMarks.save(missingSaves) }
  }
  /// Only while the app is on the screen. After a launch in the background, the marks stay for the next one.
  func reportUnfinishedSaves() {
    var texts: [String] = []
    if !missingSaves.isEmpty {
      texts.append("Finami закрився до завершення запису. Незбережених змін: \(missingSaves.count). Попередні дані не пошкоджено. Перевір останню дію та за потреби повтори її.")
      let reported = Set(missingSaves)
      missingSaves = []
      saveMarks.save(saveMarks.items.filter { !reported.contains($0) })
    }
    if unknownSaves {
      unknownSaves = false
      texts.append("Не вдалося прочитати список незавершених змін, тому невідомо, чи записано останню дію. Фінансова база відкрилася без помилок. Перевір останню дію.")
      saveMarks.forgetDamagedFile()
    }
    guard !texts.isEmpty else { return }
    error = ([error].compactMap { $0 } + texts).joined(separator: "\n\n")
  }
  /// A failed mark never stops the financial save itself, because that would be worse. It is shown once and in Health Check.
  private func mark(_ revision: String) {
    guard !saveMarks.save(saveMarks.items + [revision]), !warnedAboutMarks else { return }
    warnedAboutMarks = true
    error = "Зміна зберігається, але її службову позначку записати не вдалося. Якщо Finami закриється до завершення, він може не попередити про втрачену зміну. Перевір вільне місце на iPhone."
  }
  private func unmark(_ revision: String) { saveMarks.save(saveMarks.items.filter { $0 != revision }) }
  var saveMarksFailed: Bool { saveMarks.writeFailed }
  var saveMarksDamaged: Bool { saveMarks.damaged }
  /// The change is applied to a copy in the same moment in which its button was pressed.
  private func reserveSave(_ update: (inout Database) -> Void) -> ReservedSave? {
    guard !backgroundCommitInProgress else { error = writeBusyMessage; return nil }
    guard ready else { error = "Запис заблоковано. Віднови базу з копії."; return nil }
    var copy = db
    update(&copy)
    let revision = UUID().uuidString
    copy.appearanceRevision = revision
    let draft = copy
    mark(revision)
    backgroundCommitInProgress = true
    return ReservedSave(before: db, revision: revision, time: FinamiSaveTime(), draft: { draft })
  }
  private func writeReserved(_ save: ReservedSave, forceSnapshot: Bool) async -> Bool {
    let before = save.before, draft = save.draft
    do {
      let prepared = try await Task.detached(priority: .userInitiated) {
        try FinamiMutationPreparation.encoded(before: before, candidate: draft())
      }.value
      guard await commitReserved(prepared.database, data: prepared.data, forceSnapshot: forceSnapshot) else { return false }
      if prepared.captured > 0 { FinamiSavedNotification.post(count: prepared.captured) }
      return true
    } catch { self.error = error.localizedDescription; return false }
  }
  /// It was confirmed by a person, so closing its screen never stops it. completion runs when the database is free again,
  /// before the next command, so it can change something itself.
  private func finishSave(_ save: ReservedSave, forceSnapshot: Bool, completion: @MainActor (Bool) -> Void = { _ in }) async -> Bool {
    let saved = await writeReserved(save, forceSnapshot: forceSnapshot)
    unmark(save.revision)
    backgroundCommitInProgress = false
    completion(saved)
    startNextCommand()
    save.time.end()
    return saved
  }
  /// For buttons. false: nothing has started, and error says why. true: completion is called exactly once, after the data
  /// is on the disk or was rejected. Until then the screen keeps its data and does not allow editing it.
  @discardableResult func startSaving(forceSnapshot: Bool = false, _ update: (inout Database) -> Void, completion: @escaping @MainActor (Bool) -> Void = { _ in }) -> Bool {
    guard let save = reserveSave(update) else { return false }
    Task { @MainActor in _ = await finishSave(save, forceSnapshot: forceSnapshot, completion: completion) }
    return true
  }

  private struct WaitingCommand {
    let command: FinamiCommand
    let revision: String
    let time: FinamiSaveTime
    let forceSnapshot: Bool
    let completion: @MainActor (Bool) -> Void
  }
  private var waitingCommands: [WaitingCommand] = [] { didSet { waitingSaves = waitingCommands.count } }
  /// Only something unusual can make so many commands wait. Then a message is better than a longer queue.
  static let waitingLimit = 50
  /// For buttons that change one record. false: the database is blocked, and error says why. true: completion is called
  /// exactly once, as in startSaving. During another save the command waits, in the order in which the buttons were
  /// pressed. Nobody can know the result before its turn, so an editor waits too.
  @discardableResult func perform(_ command: FinamiCommand, forceSnapshot: Bool = false, completion: @escaping @MainActor (Bool) -> Void = { _ in }) -> Bool {
    guard ready else { error = "Запис заблоковано. Віднови базу з копії."; return false }
    guard !restartingLedger else { error = writeBusyMessage; return false }
    guard waitingCommands.count < Self.waitingLimit else {
      error = "Забагато змін чекає на запис. Цю зміну не додано. Дочекайся завершення й повтори її."
      return false
    }
    let revision = UUID().uuidString
    mark(revision)
    waitingCommands.append(WaitingCommand(command: command, revision: revision, time: FinamiSaveTime(), forceSnapshot: forceSnapshot, completion: completion))
    startNextCommand()
    return true
  }
  /// Called after everything that releases the database.
  private func startNextCommand() {
    guard !backgroundCommitInProgress, !waitingCommands.isEmpty else { return }
    let next = waitingCommands.removeFirst()
    let before = db, command = next.command, revision = next.revision
    backgroundCommitInProgress = true
    // Nothing else can change the database now, so it is the newest one until the end.
    let save = ReservedSave(before: before, revision: revision, time: next.time, draft: {
      var copy = before
      try command.apply(to: &copy)
      copy.appearanceRevision = revision
      return copy
    })
    Task { @MainActor in _ = await finishSave(save, forceSnapshot: next.forceSnapshot, completion: next.completion) }
  }
  @discardableResult func changeInBackground(forceSnapshot: Bool = true, _ update: (inout Database) -> Void) async -> Bool {
    guard let save = reserveSave(update) else { return false }
    return await finishSave(save, forceSnapshot: forceSnapshot)
  }

  enum AutomaticSave { case saved, postponed, failed }
  /// For changes that nobody is waiting for. Anything a person does while the copy is being prepared wins: the copy is
  /// dropped without a message, and the caller starts again from the new data. The database is reserved only while its
  /// file is being replaced. It has no mark of an unfinished save: its events stay in their queue.
  func saveAutomatically(_ candidate: Database, expectedVersion: UInt64) async -> AutomaticSave {
    func current() -> Bool {
      ready && !backgroundCommitInProgress && waitingCommands.isEmpty && expectedVersion == mutationVersion && !Task.isCancelled
    }
    guard current() else { return .postponed }
    let time = FinamiSaveTime()
    defer { time.end() }
    var revised = candidate
    revised.appearanceRevision = UUID().uuidString
    let before = db, draft = revised
    do {
      let prepared = try await Task.detached(priority: .utility) {
        try FinamiMutationPreparation.encoded(before: before, candidate: draft)
      }.value
      guard current() else { return .postponed }
      backgroundCommitInProgress = true
      defer { backgroundCommitInProgress = false; startNextCommand() }
      guard await commitReserved(prepared.database, data: prepared.data, forceSnapshot: false) else { return .failed }
      if prepared.captured > 0 { FinamiSavedNotification.post(count: prepared.captured) }
      return .saved
    } catch {
      // A rejected copy of older data says nothing about the current data.
      guard current() else { return .postponed }
      self.error = error.localizedDescription
      return .failed
    }
  }
  // END_BACKGROUND_SAVING
  private func prepareChange(_ update: (inout Database) -> Void) -> (Database, Int)? {
    guard !backgroundCommitInProgress else { error = writeBusyMessage; return nil }
    guard ready else { error = "Запис заблоковано. Віднови базу з копії."; return nil }
    var copy = db; update(&copy)
    do { return try FinamiMutationPreparation.prepare(before: db, candidate: copy) }
    catch { self.error = error.localizedDescription; return nil }
  }
  @discardableResult func changeAppearance(_ update: (inout AppearancePreferences) -> Void) -> Bool {
    guard !backgroundCommitInProgress else { error = writeBusyMessage; return false }
    guard ready else { error = "Запис заблоковано. Віднови базу з копії."; return false }
    var prefs = db.preferences ?? .init(); update(&prefs)
    guard let revision = db.appearanceRevision, FileManager.default.fileExists(atPath:url.path) else {
      var copy = db; copy.preferences = prefs; return write(copy)
    }
    do {
      let data = try JSONEncoder().encode(FinamiAppearanceSidecar(revision:revision,preferences:prefs))
      try FinamiDiskWriteGate.writeAppearance(data, file: url, appearance: appearanceURL, revision: revision)
      assigningAppearanceOnly = true
      db.preferences = prefs
      assigningAppearanceOnly = false
      return true
    } catch { self.error = "Не вдалося зберегти налаштування: " + error.localizedDescription; return false }
  }
  // Heavy statement imports encode a snapshot off the UI thread. The live
  // version must be unchanged before committing, so no edit can be overwritten.
  var databaseVersion: UInt64 { mutationVersion }
  /// One write for the operations and everything chosen for them. nil: nothing was saved, and error says why.
  func saveStatement(_ operations: [Operation], choices: FinamiStatementChoices, expectedVersion: UInt64, recordUndo: Bool = false) async -> [String]? {
    guard !backgroundCommitInProgress else { error = writeBusyMessage; return nil }
    guard expectedVersion == mutationVersion else { error = "Дані змінилися. Повтори перевірку виписки."; return nil }
    guard ready else { error = "Запис заблоковано."; return nil }
    let version = mutationVersion
    let previous = db
    let time = FinamiSaveTime()
    defer { time.end() }
    do {
      let prepared = try await Task.detached(priority: .userInitiated) {
        try FinamiImportPreparation.prepare(before: previous, operations: operations, recordUndo: recordUndo, choices: choices)
      }.value
      guard version == mutationVersion, ready, !Task.isCancelled else { error = "Дані змінилися під час імпорту. Повтори перевірку виписки."; return nil }
      return await commitInBackground(prepared.database, data: prepared.bytes, expectedVersion: version) ? prepared.notes : nil
    } catch { self.error = "Не вдалося підготувати імпорт: " + error.localizedDescription; return nil }
  }
  private func commitInBackground(_ candidate: Database, data: Data, expectedVersion: UInt64, forceSnapshot: Bool = true) async -> Bool {
    guard !backgroundCommitInProgress else { error = writeBusyMessage; return false }
    guard ready, expectedVersion == mutationVersion, !Task.isCancelled else {
      error = "Дані змінилися. Повтори дію."; return false
    }
    backgroundCommitInProgress = true
    defer { backgroundCommitInProgress = false; startNextCommand() }
    return await commitReserved(candidate, data: data, forceSnapshot: forceSnapshot)
  }
  // The caller holds the reservation before this call and releases it afterwards, so db cannot change in between.
  private func commitReserved(_ candidate: Database, data: Data, forceSnapshot: Bool, restored: Bool = false) async -> Bool {
    let previous = db, healthy = ready
    let file = url, appearance = appearanceURL
    holdReminders(for: candidate, restored: restored)
    do {
      // Once disk replacement begins, closing the initiating view must not stop it.
      // Publishing the matching state is part of that transaction.
      try await Task.detached(priority: .userInitiated) {
        try FinamiLocalSnapshots.persist(before: previous, candidate: candidate, bytes: data,
                                         file: file, appearance: appearance, healthy: healthy, forceSnapshot: forceSnapshot)
      }.value
      db = candidate
      ready = true
      releaseReminders(saved: true)
      return true
    } catch {
      releaseReminders(saved: false)
      self.error = "Не вдалося зберегти: " + error.localizedDescription; return false
    }
  }
  private func write(_ copy: Database, forceSnapshot: Bool = false, restored: Bool = false) -> Bool {
    do {
      var candidate = copy; candidate.appearanceRevision = UUID().uuidString
      return commit(candidate,data:try JSONEncoder().encode(candidate), forceSnapshot: forceSnapshot, restored: restored)
    } catch { self.error = "Не вдалося зберегти: " + error.localizedDescription; return false }
  }
  private func commit(_ copy: Database, data: Data, forceSnapshot: Bool = false, restored: Bool = false) -> Bool {
    holdReminders(for: copy, restored: restored)
    do {
      try FinamiLocalSnapshots.persist(before: db, candidate: copy, bytes: data, file: url,
                                      appearance: appearanceURL, healthy: ready, forceSnapshot: forceSnapshot)
      db = copy
      ready = true
      releaseReminders(saved: true)
      return true
    } catch {
      releaseReminders(saved: false)
      self.error = "Не вдалося зберегти: \(error.localizedDescription)"; return false
    }
  }
  func totals(_ operations: [Operation], _ kind: Kind) -> Int64 {
    if kind == .expense {return operations.reduce(0) { $0 + $1.expenseValue }}
    if kind == .income {return operations.reduce(0) { $0 + $1.incomeValue }}
    return operations.reduce(0) { $0 + ($1.kind == kind ? $1.amount : 0) }
  }
  /// The month until the end of today: later operations are planned and belong to no sum of what was spent or received.
  func doneMonth(_ d: Date) -> [Operation] {
    let planFrom = finamiPlannedFrom(Date())
    return month(d).filter { $0.date < planFrom }
  }
  func month(_ date: Date) -> [Operation] {
    let cal = Calendar.current
    guard let interval = cal.dateInterval(of:.month,for:date) else { return db.operations.filter { sameMonth($0.date,date) } }
    if let cached = dashboardMonthCache[interval] { return cached }
    let values = db.operations.filter { $0.date >= interval.start && $0.date < interval.end }
    dashboardMonthCache[interval] = values
    return values
  }
  var currentRate: Decimal? { fxRate(db.currencyPreferences?.usdRate ?? "") }
  func nativeBalance(_ a: Account) -> Int64 {
    indexedLedger.balance(a)
  }
  /// Operations with a later date are not part of it, unlike nativeBalance.
  func balance(_ a: Account, at date: Date) -> Int64 { indexedLedger.balanceAt(a, date: date) }
  /// S1: as of the end of today, like «Власні кошти» on Home.
  func cardPosition(_ a: Account) -> CardPosition { CardPosition(net:todayBalance(a),limit:a.limit) }
  func ownFunds(_ a: Account) -> Int64 { cardPosition(a).own }
  func debt(_ a: Account) -> Int64 { cardPosition(a).used }
  func available(_ a: Account) -> Int64 { cardPosition(a).available }
  func unusedCredit(_ a: Account) -> Int64 { cardPosition(a).unused }
  /// 6 (2026-12-09): a total over the included accounts counts a USD account as 0 while no rate is set. Then screens
  /// show this text instead of the smaller sum; masking still comes first.
  static let needsRateText = "Потрібен курс USD"
  var allTotalsNeedRate: Bool { currentRate == nil && includedAccounts.contains { $0.code == "USD" } }
  var creditTotalsNeedRate: Bool { currentRate == nil && includedAccounts.contains { $0.code == "USD" && $0.isCredit } }
  func uah(_ n: Int64, account a: Account) -> Int64 { a.code == "USD" ? currentRate.flatMap{fxMinor(n,rate:$0)} ?? 0 : n }
  var includedAccounts: [Account] { db.accounts.filter { $0.excludedFromTotals != true } }
  var totalCreditLimit: Int64 { includedAccounts.filter(\.isCredit).reduce(0) { $0 + uah($1.limit, account: $1) } }
  private var debtTotals: FinamiDebtTotals { FinamiDebtTotals(includedAccounts, balance: { todayBalance($0) }, uah: { uah($0, account: $1) }) }
  var totalCreditUsed: Int64 { debtTotals.credit }
  /// 2026-12-22, owner's decision: a minus on an ordinary card has its own line next to own funds, which do not count it.
  func otherMinusText(masked: Bool) -> String? {
    debtTotals.otherText(masked: masked || privacyPolicy.masksBalanceTotals, needsRate: allTotalsNeedRate) { finamiExactMoney($0) }
  }
  /// S1: one value with Home's «Власні кошти».
  var totalOwnFunds: Int64 { ownFundsToday() }
  var totalAvailableCredit: Int64 { includedAccounts.filter(\.isCredit).reduce(0){$0+uah(unusedCredit($1),account:$1)} }
  func balance(_ a: Account) -> Int64 {
    let n=todayBalance(a)
    guard a.code == "USD" else{return n}
    guard let rate=currentRate else{return 0}
    return fxMinor(n,rate:rate) ?? 0
  }
  var privacyPolicy: FinamiPrivacyPolicy {
    // Account hiding is a financial change (s.change), global hiding and hidden subscriptions are privacy changes.
    let database = db, global = privateAmounts
    return cachedPrivacyPolicy.value(for: [financialRevision, privacyRevision]) {
      let hidden = Set(database.preferences?.designHiddenSubscriptions ?? [])
      let linked = hidden.isEmpty ? Set<String>() : Set((database.paidRecords ?? []).filter { hidden.contains($0.paymentID) }.compactMap(\.operationID))
      return FinamiPrivacyPolicy(global: global, maskedAccounts: Set(database.accounts.filter { $0.hideAmounts == true }.map(\.id)), maskedOperations: linked, hiddenSubscriptions: !hidden.isEmpty)
    }
  }
  func operationAmountsMasked(_ o: Operation) -> Bool { privacyPolicy.masks(o) }
  /// For every value made from several operations, accounts or payments. Use it for charts, percentages, comparisons,
  /// rankings and warnings too: they can reveal a hidden amount without showing it. visibleMoney checks only the
  /// global switch, so it is for one record whose own privacy has already been checked.
  var aggregatesMasked: Bool { privacyPolicy.masksAggregates }
  func aggregateMoney(_ n: Int64, _ code: String = "UAH") -> String { aggregatesMasked ? "••••" : currencyMoney(n, code) }
  func accountMasked(_ id: String?) -> Bool { privateAmounts || (id.map { privacyPolicy.maskedAccounts.contains($0) } ?? false) }
  func paymentMasked(_ id: String) -> Bool { privateAmounts || (db.preferences?.designHiddenSubscriptions ?? []).contains(id) } // finami-privacy-allow: the helper itself
  /// A suggestion repeats the amounts of its charges, so it is as private as its account, charges and subscription.
  func recurringMasked(_ candidate: FinamiRecurringCandidate) -> Bool {
    if accountMasked(candidate.account) || !privacyPolicy.maskedOperations.isDisjoint(with: candidate.operationIDs) { return true }
    let hidden = Set(db.preferences?.designHiddenSubscriptions ?? [])
    guard !hidden.isEmpty else { return false }
    let merchant = finamiMerchantKey(candidate.merchant)
    return (db.subscriptions ?? []).contains { hidden.contains($0.id) && finamiMerchantKey($0.name) == merchant }
  }
  var privateAmounts: Bool { db.preferences?.hideAmounts == true }
  func visibleMoney(_ n: Int64, _ code: String = "UAH") -> String { privateAmounts ? "••••" : currencyMoney(n,code) }
  func displayed(_ n:Int64)->String {
    if privateAmounts { return "••••" }
    let mode=db.currencyPreferences?.display ?? "dual"
    guard let rate=currentRate, let usd=fxMinor(n,rate:rate,divide:true) else{return money(n)}
    if mode == "USD" {return "≈ "+currencyMoney(usd,"USD")}
    if mode == "dual" {return money(n)+" · ≈ "+currencyMoney(usd,"USD")}
    return money(n)
  }
  func accountName(_ id: String) -> String { db.accounts.first { $0.id == id }?.name ?? "Рахунок" }
  // Recovery never publishes unvalidated financial data or writes through normal editing paths.
  func recoveryOriginal() throws -> Data {
    guard !loading, !ready, !backgroundCommitInProgress else { throw CocoaError(.fileReadUnknown) }
    return try Data(contentsOf: url)
  }
  func validateRecovery(_ data: Data) throws {
    var candidate = try JSONDecoder().decode(Database.self, from: data)
    try FinamiDatabaseSafety.validate(candidate)
    guard finamiSynchronizeRefundLinks(&candidate.operations) else { throw FinamiDatabaseSafety.Failure.refundLink }
  }
  func applyRecovery(_ data: Data, expectedOriginal: Data) {
    do {
      guard try recoveryOriginal() == expectedOriginal else { throw CocoaError(.fileWriteUnknown) }
      // Preserve local attachment references and use the existing quarantining commit.
      restoreDatabase(data, localSnapshot: true, recovery: true)
    } catch { self.error = "Відновлення не виконано: " + error.localizedDescription }
  }
  func restore(_ data: Data) { restoreDatabase(data, localSnapshot: false) }
  func restoreSnapshot(_ snapshot: URL) {
    do {
      guard snapshotURLs().contains(snapshot) else { throw CocoaError(.fileReadNoSuchFile) }
      restoreDatabase(try Data(contentsOf: snapshot), localSnapshot: true)
    } catch { self.error = "Не вдалося відкрити локальну копію: " + error.localizedDescription }
  }
  /// A copy is read, checked and written outside the main thread. The database is reserved from the tap to the end, so
  /// nothing can change it in between, and the old data stays on the screen until the new one is on the disk.
  private func restoreDatabase(_ data: Data, localSnapshot: Bool, recovery: Bool = false) {
    guard !backgroundCommitInProgress, waitingCommands.isEmpty else { error = writeBusyMessage; return }
    guard !loading else { error = "Дочекайся завантаження бази."; return }
    let file = url, appearance = appearanceURL, revision = UUID().uuidString, time = FinamiSaveTime()
    mark(revision)
    backgroundCommitInProgress = true
    Task { @MainActor in
      do {
        let prepared = try await Task.detached(priority: .userInitiated) { () throws -> (Database, Data) in
          var decoded = try Self.restorable(data, localSnapshot: localSnapshot, recovery: recovery, file: file, appearance: appearance)
          decoded.appearanceRevision = revision
          return (decoded, try JSONEncoder().encode(decoded))
        }.value
        if await commitReserved(prepared.0, data: prepared.1, forceSnapshot: true, restored: true) {
          error = nil
          // 8 (2026-12-09, owner-approved): a restored copy never sets its notifications by itself; ask once, right away.
          let now = Date()
          if !recovery, (prepared.0.reminders ?? []).contains(where: { finamiReminderNotifies($0, now: now) }) { offerReminderActivation = true }
        }
      } catch let failure as FinamiRestoreFailure { self.error = failure.rawValue }
      catch { self.error = "Не вдалося відновити JSON: \(error.localizedDescription)" }
      unmark(revision)
      backgroundCommitInProgress = false
      startNextCommand()
      time.end()
    }
  }
  /// The copy ready to be written, or the reason why it cannot replace the database.
  nonisolated private static func restorable(_ data: Data, localSnapshot: Bool, recovery: Bool, file: URL, appearance: URL) throws -> Database {
    var decoded = try JSONDecoder().decode(Database.self, from: data)
    try FinamiDatabaseSafety.validate(decoded)
    let accountCodes = Dictionary(uniqueKeysWithValues: decoded.accounts.map { ($0.id, $0.code) })
    guard !decoded.accounts.isEmpty,
      Set(decoded.accounts.map(\.id)).count == decoded.accounts.count,
      decoded.accounts.allSatisfy({ ["UAH","USD"].contains($0.code) && $0.opening >= -1_000_000_000_000 && $0.opening <= 1_000_000_000_000 && ($0.creditLimit ?? 0) >= 0 && ($0.creditLimit ?? 0) <= 1_000_000_000_000 && ($0.reconciliationNet.map{$0 >= -1_000_000_000_000 && $0 <= 1_000_000_000_000} ?? true) && (($0.reconciliationDate == nil) == ($0.reconciliationNet == nil)) }),
      (!decoded.accounts.contains(where:{$0.code=="USD"}) || fxRate(decoded.currencyPreferences?.usdRate ?? "") != nil),
      Set(decoded.operations.map(\.id)).count == decoded.operations.count,
      finamiExchangeBalance(decoded.exchangeDiary ?? []) != nil,
      finamiValidPartnerGroups(decoded.partnerGroups ?? []),
      Set((decoded.removedInstallments ?? []).map(\.id)).count == (decoded.removedInstallments ?? []).count,
      (decoded.removedInstallments ?? []).allSatisfy({ $0.kind == .installment && $0.target >= 0 && $0.paid >= 0 && $0.paid <= $0.target && $0.monthly >= 0 && $0.target <= 1_000_000_000_000 }),
      Set(decoded.obligations.map(\.id)).isDisjoint(with: (decoded.removedInstallments ?? []).map(\.id)),
      decoded.obligations.allSatisfy({ o in (o.importedSchedule ?? []).allSatisfy { $0.amount >= 0 && $0.amount <= 1_000_000_000_000 } && (o.currentDuePaid.map { $0 >= 0 && $0 < o.monthly && $0 <= o.paid } ?? true) }),
      (decoded.balanceObservations ?? [:]).values.allSatisfy({ $0.available >= 0 && $0.available <= 1_000_000_000_000 && ["UAH","USD"].contains($0.currency) }),
      decoded.operations.allSatisfy({ o in
        o.amount > 0 && o.amount <= 1_000_000_000_000
          && finamiValidGroupedBankParts(o)
          && (o.sourceMinor.map { $0 > 0 && $0 <= 1_000_000_000_000 } ?? true)
          && (o.destinationMinor.map { $0 > 0 && $0 <= 1_000_000_000_000 } ?? true)
          && (accountCodes[o.account] != "USD" || (o.sourceMinor != nil && fxRate(o.exchangeRate ?? "") != nil))
          && (o.kind != .transfer || accountCodes[o.destination] != "USD" || o.destinationMinor != nil)
          && accountCodes[o.account] != nil
          && (o.kind != .transfer
            || (o.account != o.destination
              && accountCodes[o.destination] != nil))
      })
    else { throw CocoaError(.fileReadCorruptFile) }
    guard finamiSynchronizeRefundLinks(&decoded.operations) else { throw FinamiRestoreFailure.refunds }
    if localSnapshot {
      // Verify all referenced bytes before replacing the ledger.
      _ = try FinamiScanStorage.portable(decoded, file: file)
    } else if !(decoded.scanFileHashes ?? [:]).isEmpty {
      throw FinamiRestoreFailure.localFiles
    }
    if recovery, decoded.appearanceRevision != nil, FileManager.default.fileExists(atPath: appearance.path) {
      do { decoded.preferences = try FinamiAppearanceSidecar<AppearancePreferences>.resolve(base: decoded.preferences, revision: decoded.appearanceRevision, data: Data(contentsOf: appearance)) }
      catch { var safe = decoded.preferences ?? .init(); safe.hideAmounts = true; decoded.preferences = safe }
    }
    decoded = FinamiScanStorage.externalized(decoded, file: file)
    return decoded
  }
  func importLegacy(_ data: Data) {
    do {
      let old = try JSONDecoder().decode(Legacy.self, from: data)
      var incoming: [Operation] = []
      for (kind, rows) in [(Kind.expense, old.items), (.income, old.incomes)] {
        for row in rows {
          guard let minor = finamiLegacyMinor(row.amt), row.ts.isFinite, abs(row.ts) < 1e14
          else { throw CocoaError(.fileReadCorruptFile) }
          incoming.append(
            Operation(
              kind: kind, amount: minor,
              date: Date(timeIntervalSince1970: row.ts / 1000), category: row.cat ?? "Інше",
              note: row.note ?? "", account: db.accounts.first(where:{$0.code=="UAH"})?.id ?? cash))
        }
      }
      var count = 0
      startSaving(forceSnapshot: true, { d in
        for o in finamiLegacyNew(incoming, existing: d.operations) {
          d.operations.append(o)
          count += 1
          if o.kind == .income {
            if !d.incomeCategories.contains(o.category) { d.incomeCategories.append(o.category) }
          } else if !d.expenseCategories.contains(o.category) {
            d.expenseCategories.append(o.category)
          }
        }
        if d.budget == 0, let b = old.budget, let minor = finamiLegacyMinor(b) {
          d.budget = minor
        }
      }, completion: { saved in
        if saved { self.error = "Імпортовано операцій: \(count). Дублікати пропущено. Борги, цілі та розстрочки перенеси вручну." }
      })
    } catch { self.error = "Не вдалося прочитати стару базу: \(error.localizedDescription)" }
  }
  /// For checks that only read. Store is still the only writer of this file.
  var databaseFile: URL { url }
  func snapshotURLs() -> [URL] { FinamiLocalSnapshots.urls(for: url) }
  var storageHealthy: Bool { ready }
  func backupData() throws -> Data {
    guard ready, !loading else { throw CocoaError(.fileReadCorruptFile) }
    return try JSONEncoder().encode(FinamiScanStorage.portable(db, file: url))
  }
  /// The same copy without stopping the screen: photos make it large.
  func backupInBackground() async throws -> Data {
    guard ready, !loading else { throw CocoaError(.fileReadCorruptFile) }
    let data = db, file = url
    return try await Task.detached(priority: .utility) { try JSONEncoder().encode(FinamiScanStorage.portable(data, file: file)) }.value
  }
  func backup() throws -> DataFile { DataFile(data: try backupData()) }
  func stageScanImage(_ data: Data) throws -> String {
    guard ready, !loading else { throw CocoaError(.fileWriteUnknown) }
    return try FinamiScanStorage.files(for: url).stage(data)
  }
  func scanImageData(_ id: String) -> Data? {
    if let inline = db.scanImages?[id] { return inline }
    guard let hash = db.scanFileHashes?[id] else { return nil }
    return try? FinamiScanStorage.files(for: url).read(hash)
  }

  func csv() -> DataFile {
    func q(_ s: String) -> String { finamiCSVText(s) }
    func number(_ minor: Int64) -> String { finamiCSVNumber(amountText(minor)) }
    let calendar = Calendar.current
    let privacy = privacyPolicy
    let names = Dictionary(db.accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    let rows = db.operations.map { o in
      let hidden = privacy.masks(o)
      return [
        q(finamiExportDate(o.date, calendar: calendar)), o.displayKindTitle, hidden ? "" : number(o.amount), q(o.categoryText(hidden ? nil : amountText)),
        q(names[o.account] ?? "Рахунок"), q(o.destination.isEmpty ? "" : names[o.destination] ?? "Рахунок"),
        q(o.note), q(o.entryCurrency ?? "UAH"), q(o.originalCurrency ?? "UAH"), hidden ? "" : o.originalMinor.map(number) ?? q("невідомо"), hidden ? "" : finamiCSVNumber(o.exchangeRate ?? ""), hidden ? "" : number(o.bankFee ?? 0), q(o.sourceBank ?? ""),
      ].joined(separator: ";")
    }
    return DataFile(
      data: Data(
        ("\u{FEFF}" + q(finamiExportDateTitle(calendar)) + ";Тип;Сума UAH;Категорія;Рахунок;Куди;Примітка;Валюта введення;Оригінальна валюта;Оригінальна сума;Курс;Комісія UAH;Банк\n" + rows.joined(separator: "\n"))
          .utf8))
  }
}

/// Why a copy cannot replace the database.
private enum FinamiRestoreFailure: String, Error {
  case refunds = "Копія містить некоректні зв’язки повернень."
  case localFiles = "Це локальна копія з окремими файлами. Для перенесення використай повний JSON або зашифровану копію."
}

// MARK: Settings – access is limited to the local snapshot list and this Store's write reservation.
@MainActor extension Store {
  func removeLocalCopy(_ item: URL) async -> Bool {
    guard ready, !loading, !backgroundCommitInProgress, waitingCommands.isEmpty else { error = writeBusyMessage; return false }
    let file = url
    backgroundCommitInProgress = true
    defer { backgroundCommitInProgress = false; startNextCommand() }
    do {
      try await Task.detached(priority: .userInitiated) {
        try FinamiDiskWriteGate.withLock(file: file) {
          let folder = FinamiLocalSnapshots.folder(for: file)
          guard FinamiSnapshotGuard.permits(item, in: folder, current: FinamiLocalSnapshots.urls(for: file), readable: {
            (try? FinamiScanStorage.portable($0, file: file)) != nil
          }) else { throw CocoaError(.fileReadCorruptFile) }
          try FileManager.default.removeItem(at: item)
        }
      }.value
      return true
    } catch {
      self.error = "Копію не видалено. Для видалення копії із залишками на рахунках, оплатами, операціями, договорами чи підписками потрібна ще одна придатна копія з даними. Перевір список копій."
      return false
    }
  }

  func restartLedger(_ mode: FinamiRestartMode, expected: UInt64) async -> Bool {
    guard ready, !loading, !backgroundCommitInProgress, waitingCommands.isEmpty, !captureRefreshInProgress,
          expected == databaseVersion, !Task.isCancelled else {
      error = "Дані змінилися або триває запис. Відкрий підтвердження знову."; return false
    }
    let old = db, file = url, revision = UUID().uuidString, time = FinamiSaveTime()
    restartingLedger = true
    backgroundCommitInProgress = true
    mark(revision)
    defer {
      unmark(revision)
      restartingLedger = false
      backgroundCommitInProgress = false
      startNextCommand()
      time.end()
    }
    do {
      let prepared = try await Task.detached(priority: .userInitiated) { () throws -> (Database, Data) in
        guard FileManager.default.fileExists(atPath: file.path) else { throw CocoaError(.fileReadNoSuchFile) }
        try FinamiDatabaseSafety.validate(old)
        _ = try FinamiScanStorage.portable(old, file: file)
        let inbox = try CaptureInbox.scan(in: CaptureInbox.folder())
        guard inbox.events.isEmpty, inbox.unreadable == 0 else { throw FinamiRestartIssue.inbox }
        var next = mode.make(from: old)
        next.adoptAttentionBlock()
        next.appearanceRevision = revision
        try FinamiDatabaseSafety.validate(next)
        let bytes = try JSONEncoder().encode(next)
        _ = try JSONDecoder().decode(Database.self, from: bytes)
        return (next, bytes)
      }.value
      guard !Task.isCancelled, expected == databaseVersion else { return false }
      // persist() verifies the on-disk revision and writes a protected copy before the atomic replacement.
      guard await commitReserved(prepared.0, data: prepared.1, forceSnapshot: true, restored: mode == .full) else { return false }
      undoOffer = nil
      offerReminderActivation = false
      capturePending = []
      captureIdle = nil
      captureRetry = nil
      let prefs = UserDefaults.standard
      prefs.set(false, forKey: "finami.widgets.shareAmounts")
      prefs.set(false, forKey: FinamiAutoCopy.enabledKey)
      if mode == .full {
        for name in prefs.dictionaryRepresentation().keys where
          name.hasPrefix("finami.icons.") || name.hasPrefix("finami.brand.image.") || name.hasPrefix("finami.subscription.image.") {
          prefs.removeObject(forKey: name)
        }
        prefs.removeObject(forKey: "finami.brand.enabled")
      } else {
        for a in old.accounts { prefs.removeObject(forKey: "finami.icons.account.v1." + a.id) }
      }
      if FileManager.default.fileExists(atPath: draftURL.path) {
        do { try FileManager.default.removeItem(at: draftURL) }
        catch { self.error = "Базу скинуто. Не вдалося прибрати чернетку операції." }
      }
      restartGeneration &+= 1
      return true
    } catch {
      self.error = "Скидання скасовано. " + error.localizedDescription
      return false
    }
  }
}

// Small MainActor-owned LRU. Clearing still invalidates all dependent financial data.
private struct FinamiBoundedCache<Key: Hashable, Value> {
  let limit: Int
  private var values: [Key: Value] = [:]
  private var order: [Key] = []
  init(limit: Int) { self.limit = limit }
  subscript(key: Key) -> Value? {
    mutating get {
      guard let value = values[key] else { return nil }
      order.removeAll { $0 == key }; order.append(key)
      return value
    }
    set {
      order.removeAll { $0 == key }; values[key] = newValue
      if newValue != nil { order.append(key) }
      if order.count > limit { values.removeValue(forKey: order.removeFirst()) }
    }
  }
  mutating func removeAll() { values.removeAll(); order.removeAll() }
}
