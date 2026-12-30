#!/usr/bin/env bash
# 2026-12-23 (owner's goal): one change is seen by every screen. The real Store, with all its caches, goes through hundreds of
# changes. After each one it must answer exactly like a new Store that has just read the same data, and the screens that show
# the same figure must agree with each other.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences|AppearancePreferences):'
  sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
{ echo 'import Foundation'
  sed -n '/^enum OperationSort:/,/^}/p' Finora/IzanamiFeatures.swift
  sed -n '/^struct FinamiPlanned:/,/^}/p' Finora/FinamiConceptAccountRow.swift
  sed -n '/^func finamiPaymentCount/,/^}/p' Finora/FinamiRedesignParts.swift
  sed -n '/^func finamiExactMoney(/,/^}/p; /^func finamiRealMinus(/p' Finora/FinamiDesignSystem.swift
  sed -n '/^func finamiShortMoney(/,/^}/p' Finora/FinamiSignatureHomes.swift
  sed -n '/^func currencyMoney(/p' Finora/IzanamiFeatures.swift
  sed -n '/^func money(/p; /^func sameMonth(/,/^}/p' Finora/Finora.swift
  sed -n '/^struct FinamiCalendarEvent:/,/^}/p' Finora/FinamiIntelligence.swift | sed '/var tint: Color/d'
  echo '@MainActor extension Store {'
  sed -n '/^@MainActor extension Store {/,/^}/p' Finora/FinamiIntelligence.swift | sed -n '/complete is false when/,$p'
} > "$tmp/Parts.swift"
# The Store itself: its data, revisions, caches and figures. Only saving and SwiftUI are left out.
{ echo 'import Foundation'
  sed -n '/^@MainActor final class Store/,/^  @Published var widgetRoute/p' Finora/FinamiStore.swift | sed '$d' \
    | sed -e 's/: ObservableObject {/ {/' -e 's/@Published //' -e 's/private(set) var db/var db/' -e '/lazy var reminderSync/d' \
          -e '/func rememberCash(/,/^  }/d' -e 's/private var assigningAppearanceOnly/var assigningAppearanceOnly/'
  sed -n '/^  func totals(/,/^  func accountName(/p' Finora/FinamiStore.swift
  echo '}'
  sed -n '/^private struct FinamiBoundedCache</,$p' Finora/FinamiStore.swift | sed 's/^private struct/struct/'
  sed -n -e '/^extension Store {/,/END_PAYMENT_STORE_CORE/p' -e '/END_PAYMENT_STORE_CORE/q' Finora/FinamiPayments.swift
  # The widget is another screen: what it would get, without writing the file.
  sed -n '/^struct FinamiHiddenPayment: Identifiable {/,/^}/p' Finora/FinamiHiddenAmounts.swift
  echo '@MainActor enum FinamiWidgetBridge {'
  sed -n '/^  \/\/ WIDGET_SNAPSHOT_BEGIN/,/^  \/\/ WIDGET_SNAPSHOT_END/p' Finora/FinamiWidgetBridge.swift
  echo '}'
} > "$tmp/Store.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { if !ok { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
// Every shop, account and amount is invented. The order of the changes is the same in every run.
struct Dice: RandomNumberGenerator { var state: UInt64; mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state } }
var dice = Dice(state: 0x9E37_79B9_7F4A_7C15)
let cal = Calendar.current, now = Date()
func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now))!.addingTimeInterval(43_200) }
let shops = ["Bread House", "Coffee Point", "Metro Taxi", "Book Shop"], categories = ["Продукти", "Кафе", "Таксі", "Книги", "Без категорії"]

@MainActor func start() -> Database {
    var d = Database()
    d.accounts = [Account(id: cash, name: "Готівка"), Account(id: "card", name: "Card", opening: 5_000_000), Account(id: "credit", name: "Credit", opening: 0), Account(id: "usd", name: "Dollars", opening: 100_000)]
    d.accounts[2].creditLimit = 2_000_000; d.accounts[3].currency = "USD"
    d.expenseCategories = categories; d.budget = 1_500_000
    d.currencyPreferences = CurrencyPreferences(); d.currencyPreferences?.usdRate = "41.5"
    d.obligations = [Obligation(id: "loan", kind: .installment, name: "Phone", target: 600_000, paid: 0, monthly: 100_000, due: day(3))]
    d.subscriptions = [SubscriptionRecord(id: "music", name: "Music", amount: 19_900, next: day(5))]
    d.preferences = AppearancePreferences()
    for i in 0..<40 {
        let income = i % 6 == 0, category = income ? "Зарплата" : categories[i % 5], account = i % 3 == 0 ? "card" : "credit"
        d.operations.append(Operation(id: "start\(i)", kind: income ? .income : .expense, amount: Int64(1_000 + i * 730), date: day(-i), category: category, note: shops[i % 4], account: account))
    }
    return d
}
/// What the screens show, by the name of the place.
@MainActor func answers(_ s: Store) -> [(String, String)] {
    let month = cal.dateInterval(of: .month, for: now)!, home = s.dashboardMetrics(now)
    let previous = s.dashboardMetrics(cal.date(byAdding: .month, value: -1, to: month.start)!)
    let report = s.reportSnapshot(date: now, annual: false, account: nil), year = s.reportSnapshot(date: now, annual: true, account: nil)
    let calendar = s.calendarEvents(interval: month), query = FinamiHistoryQuery(kind: "all", account: "all", category: "all", search: "", sort: .newest, hideAmounts: s.privateAmounts)
    var rows: [(String, String)] = []
    func add(_ place: String, _ parts: Any...) { rows.append((place, parts.map { "\($0)" }.joined(separator: " "))) }
    func sorted<V>(_ d: [String: V]) -> String { d.keys.sorted().map { "\($0)=\(d[$0]!)" }.joined(separator: ",") }
    add("Головна: витрати", home.expense, home.income, home.categories.map { $0.key + "=" + String($0.value) }, home.recent.map(\.id))
    add("Головна: минулий місяць", previous.expense, previous.income)
    add("Головна: власні кошти", s.ownFundsToday(now), s.totalCreditUsed, s.totalAvailableCredit, s.totalCreditLimit, s.allTotalsNeedRate)
    add("Головна: увага", s.attentionOperationIDs, s.reviewOperationIDs)
    let due: [String] = (s.duePayments(before: month.end) ?? []).map { $0.payment.name + $0.occurrence.id + String($0.occurrence.amount) }
    add("Що оплатити", due)
    let listed: [String] = s.queryHistory(query).map { $0.id + " " + String($0.amount) + " " + $0.category + " " + $0.account }
    add("Операції", listed)
    let search = FinamiHistoryQuery(kind: "all", account: "all", category: "all", search: "card", sort: .newest, hideAmounts: s.privateAmounts)
    add("Операції: пошук", s.queryHistory(search).map(\.id))
    add("Звіти", report.totals, report.planned, sorted(report.categories), sorted(report.accounts))
    add("Звіти: рік", year.totals, sorted(year.categories))
    let compared = s.reportInsights(report, account: nil, elapsed: true)
    add("Звіти: порівняння", compared.averagePerDay ?? -1, sorted(compared.previousCategories))
    add("Звіти: чому місяць дорожчий", compared.reasons, compared.otherChange)
    let events: [String] = calendar.events.map { ($0.id.hasPrefix("paid-") ? "paid" : $0.id) + $0.name + String($0.amount) + String($0.paid) }
    add("Календар", calendar.complete, events)
    let advice: [String] = s.assistantInsights(now).map { $0.id + $0.title + $0.detail }
    add("Помічник", advice, s.spendingForecast(now) as Any)
    add("Ліміти категорій", s.monthLimits(now).sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.base)+\($0.value.carried)" })
    let outlook = s.monthOutlook(now)
    add("Прогноз місяця", outlook?.value as Any, outlook?.hidden as Any, outlook?.withoutRate as Any, outlook?.repayments as Any)
    var hints: [String] = s.recurringCandidates.map(\.id)
    for shop in shops {
        let guess = s.categoryHistory.guess(shop, kind: .expense, allowed: s.db.expenseCategories)
        hints.append((guess?.category ?? "-") + (s.merchantRuleIndex.exact("expense:" + finamiCategoryMerchantKey(shop)) ?? "-"))
    }
    add("Підказки", hints)
    add("Подорожчала підписка", s.priceRises(now).map { $0.id + String($0.old) + String($0.new) + String($0.needsSheet) })
    add("Приховане", s.privacyPolicy.maskedAccounts.sorted(), s.privacyPolicy.maskedOperations.sorted(), s.privacyPolicy.global, s.aggregatesMasked)
    for a in s.db.accounts {
        let activity = s.accountActivity(a, month: now)
        add("Рахунки: " + a.id, a.name, s.todayBalance(a, now: now), s.nativeBalance(a), s.debt(a), s.available(a), s.plannedAfterToday(a, now: now), activity.income, activity.spending, activity.count)
    }
    return rows
}
/// Two screens, one figure.
@MainActor func disagreement(_ s: Store) -> String? {
    let month = cal.dateInterval(of: .month, for: now)!, home = s.dashboardMetrics(now), report = s.reportSnapshot(date: now, annual: false, account: nil)
    if home.expense != report.totals.expense || home.income != report.totals.income { return "Головна і Звіти: витрати чи доходи місяця" }
    if FinamiBudgetUsage.calculate(s.db.operations, now: now).actual != home.expense { return "Ліміт і Головна: витрати місяця" }
    for category in Set(s.db.operations.flatMap { [$0.expenseGroup] + $0.splitParts.map(\.category) }) where FinamiBudgetUsage.calculate(s.db.operations, now: now, category: category).actual != report.categories[category] ?? 0 {
        return "Ліміт категорії і Звіти: \(category)"
    }
    let year = s.reportSnapshot(date: now, annual: true, account: nil)
    if year.periods.values.reduce(Int64(0), { $0 + $1.expense }) != year.totals.expense || year.periods.values.reduce(Int64(0), { $0 + $1.income }) != year.totals.income { return "Звіт за рік: місяці разом і весь рік" }
    let hidden = Set(s.db.preferences?.designHiddenSubscriptions ?? []), widget = FinamiWidgetBridge.snapshot(of: s, now: now)
    if !s.privateAmounts {
        guard let widget else { return "Віджет без даних" }
        if widget.ownMasked != true && widget.ownUAH != s.ownFundsToday(now) { return "Віджет і Головна: власні кошти" }
        guard let data = try? JSONEncoder().encode(widget), FinamiWidgetSnapshot.decode(data, now: now) == widget else { return "Віджет не прочитає своїх даних" }
        let next = (s.duePayments(before: cal.date(byAdding: .year, value: 2, to: now)!) ?? []).filter { !hidden.contains($0.payment.id) }.min { $0.occurrence.date < $1.occurrence.date }
        if widget.dueDate != next?.occurrence.date || (next != nil && widget.dueAmount == nil) { return "Віджет і «Що оплатити»: найближчий платіж" }
    }
    // ПМ2: nil only when a schedule cannot be calculated.
    if let outlook = s.monthOutlook(now)?.value, outlook.spent != report.totals.expense || outlook.total != outlook.spent + outlook.known + outlook.ordinary { return "Прогноз і Звіти: витрати місяця" }
    if s.monthOutlook(now) == nil, s.duePayments(before: month.end) != nil { return "Прогноз місяця зник" }
    if home.categories.contains(where: { report.categories[$0.key] != $0.value }) { return "Головна і Звіти: категорії" }
    if report.accounts.values.reduce(Int64(0), { $0 + $1.expense }) != report.totals.expense { return "Звіти: рахунки разом і весь місяць" }
    let due = (s.duePayments(before: month.end) ?? []).filter { $0.occurrence.date >= month.start }.reduce(Int64(0)) { $0 + $1.occurrence.amount }
    let planned = s.calendarEvents(interval: month).events.filter { !$0.paid }.reduce(Int64(0)) { $0 + $1.amount }
    if due != planned { return "Що оплатити і Календар: сума до сплати \(due) \(planned)" }
    let own = s.includedAccounts.reduce(Int64(0)) { $0 + s.uah(max(0, s.todayBalance($1, now: now)), account: $1) }
    if own != s.ownFundsToday(now) { return "Рахунки і Головна: власні кошти" }
    return nil
}
@MainActor func edit<T>(_ value: T) -> FinamiEditConflictGuard<T> { FinamiEditConflictGuard(saved: value) }

/// One change of the kind a person makes. nil: nothing to change now.
@MainActor func change(_ kind: Int, _ d: inout Database, removed: inout FinamiRemovedOperation?) throws -> String? {
    let one = d.operations.indices.randomElement(using: &dice)
    switch kind {
    case 0:
        let income = Int.random(in: 0...2, using: &dice) == 0, amount = Int64.random(in: 100...900_000, using: &dice), date = day(Int.random(in: -40...4, using: &dice))
        let note = shops.randomElement(using: &dice)!, category = categories.randomElement(using: &dice)!, account = ["card", "credit", cash].randomElement(using: &dice)!
        let o = Operation(id: "new\(dice.next())", kind: income ? .income : .expense, amount: amount, date: date, category: category, note: note, account: account)
        try FinamiCommand.saveOperation(o, currencies: [:], learn: true, FinamiEditConflictGuard<Operation>(.new(o))).apply(to: &d); return "нова операція"
    case 1:
        guard let one else { return nil }; let old = d.operations[one]; var o = old; o.amount += 5_000
        try FinamiCommand.saveOperation(o, currencies: [:], learn: false, edit(old)).apply(to: &d); return "інша сума"
    case 2:
        guard let one else { return nil }; let old = d.operations[one]; var o = old; o.category = categories.randomElement(using: &dice)!; o.date = day(Int.random(in: -35...3, using: &dice)); o.account = "card"
        try FinamiCommand.saveOperation(o, currencies: [:], learn: true, edit(old)).apply(to: &d); return "інша категорія, дата й рахунок"
    case 3:
        guard let one, d.operations.count > 10 else { return nil }; let o = d.operations[one]
        try FinamiCommand.removeOperation(o.id, edit(o)).apply(to: &d); removed = FinamiRemovedOperation(operation: o, place: one); return "видалення"
    case 4:
        guard let back = removed, !d.operations.contains(where: { $0.id == back.operation.id }) else { return nil }
        try FinamiCommand.restoreOperation(back).apply(to: &d); removed = nil; return "повернення видаленої"
    case 5:
        guard let p = finamiUpcomingPayments(d).randomElement(using: &dice) else { return nil }
        try FinamiCommand.confirmPayment(FinamiPaymentRequest(payment: p, mode: .markOnly, paidDate: now)).apply(to: &d); return "платіж позначено"
    case 6:
        guard let p = finamiUpcomingPayments(d).randomElement(using: &dice) else { return nil }
        try FinamiCommand.confirmPayment(FinamiPaymentRequest(payment: p, mode: .newOperation, paidDate: now, accountID: "card", separate: Set(d.operations.map { FinamiSimilarRecord($0) }))).apply(to: &d); return "оплата з рахунку"
    case 7:
        guard let last = d.paidRecords?.last else { return nil }; try FinamiCommand.undoPayment(last.id).apply(to: &d); return "скасування оплати"
    case 8:
        let old = d.accounts[1]; var a = old; a.name = "Card \(dice.next() % 90)"
        try FinamiCommand.saveAccount(a, balance: nil, edit(old)).apply(to: &d); return "назва рахунку"
    case 9: d.accounts[2].creditLimit = Int64.random(in: 0...4_000_000, using: &dice); return "кредитний ліміт"
    case 10: d.accounts[Int.random(in: 1...3, using: &dice)].excludedFromTotals = Bool.random(using: &dice); return "рахунок поза підсумком"
    case 11: d.accounts[1].hideAmounts = Bool.random(using: &dice); return "прихований рахунок"
    case 12: d.currencyPreferences?.usdRate = ["40", "42.15", "", "43.7"].randomElement(using: &dice)!; return "курс"
    case 13: d.budget = Int64.random(in: 0...3_000_000, using: &dice); return "бюджет"
    case 14: let i = Int.random(in: 0..<d.subscriptions!.count, using: &dice); d.subscriptions![i].amount += 100; d.subscriptions![i].active.toggle(); return "підписка"
    case 15: d.obligations.append(Obligation(id: "debt\(dice.next())", kind: .owe, name: "Debt", target: Int64.random(in: 1_000...90_000, using: &dice), due: day(Int.random(in: 0...9, using: &dice)))); return "новий борг"
    case 16: guard d.obligations.count > 2 else { return nil }; d.obligations.removeLast(); return "борг видалено"
    case 17: d.merchantRules?.removeAll(); return "навчання очищено"
    case 18: d.expenseCategories = Bool.random(using: &dice) ? categories : Array(categories.dropFirst()); return "список категорій"
    case 19: let a = d.accounts[Bool.random(using: &dice) ? 1 : 3]; try FinamiCommand.correctBalance(a, net: Int64.random(in: 0...9_000_000, using: &dice), date: now, limit: nil).apply(to: &d); return "звірка балансу"
    case 22: d.operations.append(Operation(id: "ask\(dice.next())", kind: .unclassifiedCredit, amount: 7_700, date: day(-1), category: "Без категорії", note: "Transfer", account: "card")); return "надходження, яке треба уточнити"
    case 23:
        let r = d.subscriptions![0]
        d.operations.append(Operation(id: "music\(dice.next())", kind: .expense, amount: r.amount + Int64.random(in: 0...3_000, using: &dice), date: day(0).addingTimeInterval(-43_000), category: "Інше", note: "Music", account: "card"))
        d.subscriptions![0].next = day(1); d.subscriptions![0].active = true; return "списання за підписку"
    case 24:
        guard let buy = d.operations.filter({ $0.kind == .expense && $0.split == nil && $0.date <= now }).randomElement(using: &dice) else { return nil }
        var o = Operation(id: "back\(dice.next())", kind: .refund, amount: max(1, buy.amount / 2), date: day(0), category: buy.category, note: buy.note, account: buy.account); o.refundOriginalID = buy.id
        d.operations.append(o); return "повернення покупки"
    case 25:
        var o = Operation(id: "split\(dice.next())", kind: .expense, amount: 50_000, date: day(Int.random(in: -9...2, using: &dice)), category: "Продукти", note: "Market", account: "card")
        o.split = [FinamiSplitPart(category: "Кафе", amount: 12_000)]; d.operations.append(o); return "покупка на дві категорії"
    case 26: d.operations.append(Operation(id: "move\(dice.next())", kind: .transfer, amount: 40_000, date: day(-1), category: "Без категорії", note: "Move", account: "card", destination: cash)); return "переказ між рахунками"
    case 28: let c = categories.randomElement(using: &dice)!; d.limits[c] = Int64.random(in: 0...900_000, using: &dice); d.carryLimit(c, Bool.random(using: &dice)); return "ліміт категорії"
    case 27: d.subscriptions!.append(SubscriptionRecord(id: "free\(dice.next())", name: "Free", amount: 0, next: day(0))); return "підписка без суми"
    case 20: d.preferences?.hideAmounts = Bool.random(using: &dice); return "око: приховати суми"
    default: d.preferences?.designHiddenSubscriptions = Bool.random(using: &dice) ? ["music"] : []; return "прихована підписка"
    }
}
@MainActor func run() {
    let live = Store(); live.db = start()
    var removed: FinamiRemovedOperation?, done: [String: Int] = [:], refused = 0, changed: Set<String> = []
    var before = Dictionary(uniqueKeysWithValues: answers(live))
    for step in 0..<300 {
        let kind = step < 58 ? step % 29 : Int.random(in: 0...28, using: &dice)
        var candidate = live.db, name: String?
        do { name = try change(kind, &candidate, removed: &removed) } catch { refused += 1; continue }
        guard let name else { continue }
        // Like the app: hiding and design are saved as an appearance-only change.
        live.assigningAppearanceOnly = kind == 20 || kind == 21; live.db = candidate; live.assigningAppearanceOnly = false
        done[name, default: 0] += 1
        let fresh = Store(); fresh.db = live.db
        let shown = answers(live)
        for (a, b) in zip(shown, answers(fresh)) where a.1 != b.1 { check(false, "after «\(name)» \(a.0) still shows old data\n  \(a.1)\n  \(b.1)") }
        if let text = disagreement(live) { check(false, "after «\(name)» two screens differ: " + text) }
        for (place, value) in shown where before[place] != nil && before[place] != value { changed.insert(place) }
        before = Dictionary(uniqueKeysWithValues: shown)
    }
    let total = done.values.reduce(0, +)
    check(done.count == 29, "all 29 kinds of changes were made (\(done.count); \(refused) refused): \(done.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    check(total > 200, "\(total) changes: every screen shows the same as after a new start")
    check(true, "Home, Reports, limits, calendar, accounts, the forecast and the widget agree after each of them")
    check(before.keys.allSatisfy { changed.contains($0) }, "every one of \(before.count) places really changed at least once: " + before.keys.filter { !changed.contains($0) }.joined(separator: ", "))
}
/// The reason names a new subscription. Another name, or another payment instead of the old one, leaves the operations and the
/// number of payments as they were, and the report must still not repeat the old answer.
@MainActor func reasonsFollowPayments() {
    let s = Store(); var d = start()
    d.operations.append(Operation(id: "first", kind: .expense, amount: 9_000_000, date: cal.dateInterval(of: .month, for: now)!.start, category: "Кафе", note: "First", account: "card"))
    d.paidRecords = [FinamiPaidRecord(paymentID: "music", scheduledDate: now, paidDate: now, amount: 9_000_000, currency: "UAH", accountID: "card", operationID: "first")]
    s.db = d
    func reason() -> String { "\(s.reportInsights(s.reportSnapshot(date: now, annual: false, account: nil), account: nil, elapsed: true).reasons)" }
    check(reason().contains("Music"), "the report names the new subscription")
    d.subscriptions![0].name = "Radio"; s.db = d
    check(reason().contains("Radio") && !reason().contains("Music"), "a renamed subscription is renamed in the reasons of the report")
    d.paidRecords![0].operationID = "start1"; s.db = d
    check(!reason().contains("Radio"), "a payment moved to another operation is no longer the reason")
}
/// An installment in the archive keeps its name and kind, so its paid months do not leave the calendar of installments.
@MainActor func archivedPaymentsStay() {
    let s = Store(); var d = start()
    let contract = Obligation(id: "old", kind: .installment, name: "Old phone", target: 300_000, paid: 100_000, monthly: 100_000, due: now)
    d.obligations.append(contract)
    d.paidRecords = (d.paidRecords ?? []) + [FinamiPaidRecord(id: "oldpaid", paymentID: "old", scheduledDate: now, paidDate: now, amount: 100_000, currency: "UAH")]
    s.db = d
    func event() -> FinamiCalendarEvent? { s.calendarEvents(interval: cal.dateInterval(of: .month, for: now)!).events.first { $0.id == "paid-oldpaid" } }
    check(event()?.name == "Old phone", "a paid month is in the calendar")
    _ = finamiRemoveInstallment("old", from: &d); s.db = d
    check(event()?.name == "Old phone" && event()?.kind == ObligationKind.installment.title, "and stays there as an installment after the contract goes to the archive")
    _ = finamiRestoreInstallment("old", into: &d); s.db = d
    check(event()?.name == "Old phone" && event()?.kind == ObligationKind.installment.title, "and after it comes back")
}
@MainActor func hiddenContractWidget() {
    let s = Store()
    var db = start()
    db.preferences?.designHiddenSubscriptions = ["loan"]
    s.db = db
    check(s.paymentMasked("loan") && !s.paymentMasked("music"),"contract alone is hidden")
    let next = FinamiWidgetBridge.snapshot(of:s,now:now)
    check(next?.dueAmount == 19_900 && next?.dueDate == day(5),"widget skips hidden contract for visible subscription")
    db.preferences?.designHiddenSubscriptions = ["loan","music"]
    s.db = db
    let none = FinamiWidgetBridge.snapshot(of:s,now:now)
    check(none != nil && none?.dueAmount == nil && none?.dueDate == nil,"no hidden payment payload")
    db.preferences?.designHiddenSubscriptions = ["music"]
    s.db = db
    check(FinamiWidgetBridge.snapshot(of:s,now:now)?.dueAmount == 100_000,"visible contract returns")
    db.preferences?.hideAmounts = true
    s.db = db
    check(s.paymentMasked("loan") && FinamiWidgetBridge.snapshot(of:s,now:now)?.dueAmount == nil,"global privacy wins")
}
@MainActor func individualPaymentVisibility() {
    var d = start()
    d.removedInstallments = [Obligation(id:"archive",kind:.installment,name:"Old",target:2000,paid:2000,monthly:1000)]
    let ids = ["music","loan","archive","gone"]
    d.preferences?.designHiddenSubscriptions = ids
    let rows = FinamiHiddenPayment.rows(in:d)
    check(rows.count == 4 && Set(rows.map(\.id)) == Set(ids),"one row per contract, subscription, archive or retained history")
    let s = Store()
    for row in rows {
        var p = d.preferences!
        p.hideAmounts = true
        row.reveal(in:&p)
        check(p.designHiddenSubscriptions == ids && p.hideAmounts == true,"global privacy blocks individual reveal")
        p.hideAmounts = false
        row.reveal(in:&p)
        var copy = d
        copy.preferences = p
        s.db = copy
        check(ids.allSatisfy { s.paymentMasked($0) == ($0 != row.id) },"show only " + row.id)
    }
    var p = d.preferences!
    for row in rows { row.reveal(in:&p) }
    check(p.designHiddenSubscriptions == nil,"last row clears only the payment mask list")
}
await individualPaymentVisibility()
await hiddenContractWidget()
await archivedPaymentsStay()
await run()
await reasonsFollowPayments()
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" "$tmp/Parts.swift" "$tmp/Store.swift" Finora/FinamiStamped.swift Finora/FinamiScanJournal.swift Finora/FinamiIncomingChoice.swift WidgetShared/FinamiWidgetData.swift Finora/FinamiReportCore.swift Finora/FinamiQualityCore.swift Finora/FinamiDebtTotals.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift Finora/FinamiPlanningCore.swift Finora/FinamiPriceRise.swift Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiAuditCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiDateText.swift Finora/FinamiEditConflict.swift Finora/FinamiHistoryQuery.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiLookOperationsCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/FinamiStatementLinks.swift Finora/FinamiStatementMatch.swift Finora/MoneyCore.swift "$tmp/main.swift" -o "$tmp/test" 2>"$tmp/errors" || { grep 'error:' "$tmp/errors" >&2; exit 1; }
"$tmp/test"
