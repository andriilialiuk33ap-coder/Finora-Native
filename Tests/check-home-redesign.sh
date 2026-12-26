#!/usr/bin/env bash
# 2026-12-10: the approved home mock-up — main figure choice, subscriptions with logos, category icons, reminders, budget.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'
  sed -n '/^enum FinamiHeroFigure:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'
  sed -n '/^enum SubscriptionPeriod:/,/^func currencyMoney(/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Helpers.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); print("PASS: " + label) }
// Main figure
check(FinamiHeroFigure.stored(nil) == .ownFunds && FinamiHeroFigure.stored("future") == .ownFunds, "unknown or missing choice keeps «Власні кошти»")
check(FinamiHeroFigure.stored("monthExpense") == .monthExpense && FinamiHeroFigure.stored("hidden") == .hidden, "stored choices read back")
check(Set(FinamiHeroFigure.allCases.map(\.title)).count == FinamiHeroFigure.allCases.count, "every choice has its own title")
// Monthly sum of subscriptions
func sub(_ id: String, _ amount: Int64, _ period: SubscriptionPeriod = .month, _ currency: String = "UAH", active: Bool = true) -> SubscriptionRecord {
    var r = SubscriptionRecord(); r.id = id; r.amount = amount; r.period = period; r.currency = currency; r.active = active; return r
}
check(SubscriptionRecord.monthlyUAH([], hidden: []) == 0, "no subscriptions, zero")
check(SubscriptionRecord.monthlyUAH([sub("a", 30000), sub("b", 120000, .year)], hidden: []) == 40000, "month plus a twelfth of a year")
check(SubscriptionRecord.monthlyUAH([sub("w", 1200, .week)], hidden: []) == 5200, "a week counts 52 a year")
check(SubscriptionRecord.monthlyUAH([sub("a", 30000), sub("off", 99900, active: false)], hidden: []) == 30000, "paused subscriptions are left out")
check(SubscriptionRecord.monthlyUAH([sub("a", 30000), sub("u", 2000, .month, "USD")], hidden: []) == nil, "another currency hides the sum")
check(SubscriptionRecord.monthlyUAH([sub("a", 30000), sub("p", 9900)], hidden: ["p"]) == nil, "a hidden subscription hides the sum")
check(SubscriptionRecord.monthlyUAH([sub("x", Int64.max), sub("y", 100)], hidden: []) == nil, "overflow hides the sum")
check(SubscriptionRecord.monthlyUAH([sub("w", Int64.max / 10, .week)], hidden: []) == nil, "weekly overflow hides the sum")
check(SubscriptionRecord.monthlyUAH([sub("n", -100)], hidden: []) == nil, "a negative price hides the sum")
// «через N днів»
var kyiv = Calendar(identifier: .gregorian); kyiv.timeZone = TimeZone(identifier: "Europe/Kyiv")!
let now = kyiv.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 23, minute: 30))!
func day(_ n: Int) -> Date { kyiv.date(byAdding: .day, value: n, to: kyiv.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 0, minute: 10))!)! }
check(finamiDaysUntilText(day(0), now: now, calendar: kyiv) == "сьогодні", "today")
check(finamiDaysUntilText(day(1), now: now, calendar: kyiv) == "завтра", "tomorrow, though under an hour away")
check(finamiDaysUntilText(day(-1), now: now, calendar: kyiv) == "прострочено", "past is overdue")
for (n, text) in [(2, "через 2 дні"), (5, "через 5 днів"), (11, "через 11 днів"), (12, "через 12 днів"), (21, "через 21 день"), (22, "через 22 дні"), (25, "через 25 днів"), (101, "через 101 день"), (111, "через 111 днів")] {
    check(finamiDaysUntilText(day(n), now: now, calendar: kyiv) == text, text)
}
// Category icons and emoji
check(finamiLeadingEmoji("🍽️ Ресторани") != nil && finamiLeadingEmoji("🛒Продукти") == "🛒" && finamiLeadingEmoji("Ресторани") == nil && finamiLeadingEmoji("") == nil && finamiLeadingEmoji("2024 рік") == nil, "leading emoji only")
check(finamiCategorySymbol("Мобільний звʼязок") == "iphone" && finamiCategorySymbol("Мобільний зв'язок") == "iphone" && finamiCategorySymbol("Зв’язок") == "iphone", "every apostrophe form")
check(finamiCategorySymbol("Без категорії") == "questionmark", "uncategorised is a question mark")
check(finamiCategorySymbol("Ресторани") == "fork.knife" && finamiCategorySymbol("Алкоголь") == "wineglass" && finamiCategorySymbol("Дискаунтери") == "cart" && finamiCategorySymbol("Тютюнові вироби") == "smoke", "categories from the owner's screenshots")
check(finamiCategorySymbol("Щось інше") == nil, "unknown keeps the caller's fallback")
// Letter tiles
check(finamiNameInitial("тренажерний зал") == "Т" && finamiNameInitial("  42 Spotify") == "S" && finamiNameInitial("123") == "•" && finamiNameInitial("") == "•", "initial letter")
check(finamiStableSlot("Netflix", count: 8) == finamiStableSlot("netflix", count: 8) && (0..<8).contains(finamiStableSlot("Зал", count: 8)) && finamiStableSlot("x", count: 0) == 0, "stable colour slot")
SWIFT
swiftc -warnings-as-errors "$tmp/Helpers.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"

python3 - <<'PY'
from pathlib import Path
home = Path('Finora/FinamiLookHome.swift').read_text()
def body(name, source=home): return source.split('private func ' + name + '(')[1].split('\n    }\n')[0]
subs = body('subscriptions')
assert 's.paymentMasked(payment.id)' in subs and 'hidden || s.privateAmounts || records.contains' in subs and 'masked ? nil : SubscriptionRecord.monthlyUAH(records, hidden: hiddenIDs)' in subs and 'FinamiSubscriptionTile(' in subs
cats = body('categories')
assert 'if hidden || s.aggregatesMasked { Text(finamiHiddenCategoriesText)' in cats and cats.index('finamiHiddenCategoriesText') < cats.index('finamiShortMoney(')
print('PASS: subscriptions and categories keep their privacy')
balance = body('balance')
assert 'balanceText(figures.value(choice)' in balance and 'masked: masked)' in balance and 'masked ? "••••" : value.map' in home
assert 'masked ? "••••"' in body('withDebts') and 'if !masked, !compact' in body('withDebts') and 'if !masked && !compact' in body('cashflow')
print('PASS: every figure of Home follows its own privacy')
row = Path('Finora/FinamiLookOperations.swift').read_text()
lines = row.split('struct FinamiLookOperationRow: View {')[1].split('\n}\n')[0]
assert 'mask || s.operationAmountsMasked(o)' in lines and 'guard !hidden else { return "••••" }' in lines and 'return hidden ? "••••" : s.visibleMoney' in lines and 'FinamiLookOperationIcon(' in lines
print('PASS: journal rows hide both sums and use the category icon')
polish = Path('Finora/FinamiPolish.swift').read_text()
assert 'finamiCategorySymbol(category) ?? "arrow.up.right"' in polish
print('PASS: one category symbol table')
brand = Path('Finora/FinamiBrandViews.swift').read_text()
assert 'struct FinamiSubscriptionTile' in brand and '"finami.subscription.image." + id' in brand and 'finamiThumbnailJPEG(data, maxPixels: 256)' in brand
assert 'FinamiSubscriptionTile(id: payment.id' in home
editor = Path('Finora/FinamiSubscriptionViews.swift').read_text()
assert 'FinamiSubscriptionPhotoRow(id: r.id' in editor and 'removeObject(forKey: finamiSubscriptionPhotoKey(r.id))' in editor
print('PASS: own subscription photo stays on the device and goes with the subscription')
assert 'finamiCategoryTint(o.category)' in Path('Finora/FinamiOperations.swift').read_text() and 'return .gray' in brand
print('PASS: category tiles keep one colour per category')
nav = Path('Finora/FinamiNavigation.swift').read_text()
assert 'blockRows(visibleBlocks)' in nav and 'DashboardItem.retiredOnStudio.contains($0.kind)' in nav
print('PASS: «Порядок блоків» does not list retired or hidden blocks')
ops = Path('Finora/FinamiOperations.swift').read_text()
assert 'qa.operations.clearFilters' in ops and 'qa.operations.filters.apply' in ops and 'qa.operations.inbox' in ops and 'incomingShort' in ops
sums = ops.split('private func lookSums(')[1].split('\n  }\n')[0]
assert sums.index('else if hidden { Text("••••")') < sums.index('finamiShortMoney(') and 'Сума завелика' in sums and '"-"' not in sums
print('PASS: Operations — filters can be cleared, one inbox, hidden and too large sums are named, a real minus')
rep = Path('Finora/FinamiLookReports.swift').read_text()
assert 'qa.reports.period' in rep and 'qa.reports.summary' in rep and 'finamiBreakdown(' in rep and 'groups.refunded' in rep
print('PASS: Reports — period, summary, groups and refunds')
menu = Path('Finora/FinamiLookMenu.swift').read_text()
assert 'FinamiScreenIntro(' not in menu
for ident in ('qa.calendar.open', 'qa.studio.inbox', 'qa.statements.open', 'qa.smart.hub', 'qa.assistant.open', 'qa.recurring.open', 'qa.quick.design', 'qa.more.dashboard.settings', 'qa.reminders.open', 'qa.planning.open', 'qa.next.insights'):
    assert menu.count('"' + ident + '"') == 1, ident
main = menu.split('struct FinamiLookMenu: View {')[1].split('\n}\n')[0].split('var body: some View {')[1]
assert main.index('searchField') < main.index('pins') < main.index('FinamiLookPlaceGroup.menu') and 'hiddenPlaces' in main
payments = Path('Finora/FinamiLookPayments.swift').read_text()
assert 'case .calendar: FinamiLookPaymentsHub()' in menu and 'case .recurring: FinamiLookPaymentsHub(regular: true)' in menu
assert payments.count('if let switcher { FinamiLookPaymentsSwitch(regular: switcher) }') == 1 and Path('Finora/FinamiLookCalendar.swift').read_text().count('if let switcher { FinamiLookPaymentsSwitch(regular: switcher) }') == 1
sources = ''.join(f.read_text() for f in Path('Finora').rglob('*.swift'))
for double in ('FinamiCreditCenter', 'FinamiEnvelopesView', 'struct Budgets: View', 'struct SubscriptionsView'): assert double not in sources, double
assert 'NavigationLink("Курси й показ валют") { CurrencySettings() }' in sources and 'FinamiAccountSettings() }' in Path('Finora/FinamiLookMoney.swift').read_text()
print('PASS: М2 — one page for one thing, the doubles are gone')
print('PASS: «Ще» — search first, every destination and identifier kept once, hidden rows can be found')
# ChatGPT's editor (taken in the 2026-12-21 merge): the number pad starts empty when the amount is hidden, a removal shows
# no sum at all (owner, 2026-12-23).
assert 'padDraft = hidden ? "" : amount' in ops and 'disabled(!padValid)' in ops
# 2026-12-22: the editor and the window of an operation say the same lines, so the text lives in one place.
removal = Path('Finora/FinamiLookOperations.swift').read_text()
for name, text in (('window', removal), ('editor', ops)):
    question = text.split('confirmationDialog("Видалити запис?"')[1][:420]
    assert 'message:' not in question and 'Залишки' not in text and 'removalLines' not in text, name
print('PASS: the number pad keeps hidden amounts hidden, the question about a removal names no account and no sum')
# 2026-12-23 (owner): hiding the sums keeps the page of Reports. Nothing replaces the page with a notice.
sources = {p.name: p.read_text() for p in Path('Finora').glob('*.swift')}
assert 'var body: some View { FinamiLookReports() }' in sources['FinamiReports.swift'] and not [n for n, t in sources.items() if 'FinamiPrivacyNotice' in t]
print('PASS: hidden sums keep the page of Reports open')
gallery_text = sources['FinamiLookGallery.swift']
assert '"Claude"' not in gallery_text and '"ChatGPT"' not in gallery_text and 'FinamiBrandSettings()' not in gallery_text and 'FinamiBrandSettings()' in sources['FinamiLookMenu.swift']
titles = sources['FinamiUI.swift'].split('var title: String {')[1].split('var id: String')[0]
assert 'ChatGPT' not in titles and 'Claude' not in titles
print('PASS: the styles are one list without the names of their authors')
calendar_filters = sources['FinamiLookCalendar.swift'].split('private var filters')[1].split('private func overdueRow')[0]
assert 'ScrollView(.horizontal' not in calendar_filters and calendar_filters.count('filter(') == 3
print('PASS: the three filters of the calendar share one line')
# 2026-12-21, ChatGPT's review of the merge: each fix is wired where the person sees it.
look = Path('Finora/FinamiLookHome.swift').read_text()
# ЧС1 (owner, 2026-12-23): the small block opens the queue, where every counted item has its row and its list.
queue = Path('Finora/FinamiLookQueue.swift').read_text()
assert 'count: state.total' in look and '{ FinamiLookQueue() }' in look and 'ForEach(state.rows' in look and 'ForEach(state.rows' in queue
assert 'maskAmounts: s.privateAmounts, uncategorized: true)' in queue and 'case .overdue: FinamiLookCalendar()' in queue and 'eventsOnly: true' in queue
assert 'lookAttention(now).total' in Path('Finora/FinamiLookMenu.swift').read_text()
assert 'finamiReviewEntries(s.db.operations, ids: Set(ids), inbox: showsInbox, uncategorized: uncategorized, account: account)' in Path('Finora/FinamiReports.swift').read_text()
concept = Path('Finora/FinamiConceptViews.swift').read_text()
# Since 2026-12-22 (owner) the new home draws no block of the older homes at all.
assert 'FinamiConceptDashboard(' not in look and 'DashboardTile(' not in look and 'collapsedDashboard' not in concept
assert 'preset.appliedScheme(mode: p.mode)' in Path('Finora/IzanamiFeatures.swift').read_text()
gallery = Path('Finora/FinamiLookGallery.swift').read_text()
assert 'target.appliedScheme(mode: prefs.mode) ?? scheme' in gallery and 'design.appliedScheme(mode: prefs.mode) ?? scheme' in gallery and 'target.scheme ??' not in gallery
assert 'повернення перевищили витрати' in Path('Finora/FinamiLookReports.swift').read_text()
print('PASS: «Без категорії», the small attention block, folding, the preview theme and the refunds text use the fixed rules')
# ChatGPT's second review: the ten kinds the borrowed dashboard hands to DashboardTile fold nothing either.
tile = Path('Finora/FinamiCustomDashboardViews.swift').read_text().split('struct DashboardTile: View {')[1].split('\nstruct ')[0]
assert 'var collapsible = true' in tile and 'var collapsed: Bool { collapsible && (s.db.preferences?.collapsedDashboard' in tile
assert '} else if collapsible {\n            Button { toggleCollapsed() }' in tile and '.contextMenu' not in tile
assert 'FinamiFoldMenu(enabled: collapsible, collapsed: collapsed, toggle: toggleCollapsed)' in tile
menu = Path('Finora/FinamiCustomDashboardViews.swift').read_text().split('private struct FinamiFoldMenu')[1].split('struct DashboardTile')[0]
assert 'if enabled { content.contextMenu' in menu and 'else { content }' in menu
print('PASS: a borrowed tile (Цілі, Борги, кредит, календар, прогноз…) is drawn open and never changes the earlier homes\' folding')
dock = Path('Finora/FinamiFusionCrystal.swift').read_text()
assert 'if index > 0 { Divider().padding(.leading, 46) }' in dock and 'side: 32)' in dock
print('PASS: «Швидка дія» — one grouped card with lower rows')
edit = home.split('struct FinamiLookHomeEditor: View {')[1].split('\n}\n')[0]
assert '$0.hide(block)' in edit and '$0.show(block)' in edit and 'ForEach(hidden) { tiles($0) }' in edit and '$0.reset()' in edit and 'confirmReset = true' in edit
print('PASS: «Блоки головної» — a minus on every block, hidden ones come back with a plus, the reset asks first')
# Owner's notes 2026-12-23, evening: Т1, Р3, the month of «Операції» and what «Звіти» leave out.
look_reports, look_editor = Path('Finora/FinamiLookReports.swift').read_text(), Path('Finora/FinamiLookEditor.swift').read_text()
assert 'uncounted(x)' in look_reports and 'FinamiReportReviewList(ids: x.reviewIDs' in look_reports and 'barName(' in look_reports
print('PASS: «Звіти» say how many operations wait for a decision, and the bars name the compared days')
operations = Path('Finora/FinamiOperations.swift').read_text()
look_filters = operations.split('private var lookFilters: some View {')[1].split('/// With a category filter')[0]
assert 'finamiMonthChoices(' in look_filters and 'usePeriod.toggle()' not in look_filters
print('PASS: any recent month can be chosen in «Операції» itself')
# Ф2 (owner, 2026-12-23, night): four equal lists, nothing to scroll, the search behind its icon.
assert 'ScrollView(' not in look_filters and look_filters.count('FinamiLookFilterMenu(') == 4 and 'lookChips' not in operations
assert all('qa.operations.quick.' + name in look_filters for name in ('month', 'type', 'account', 'category'))
assert 'qa.operations.search.toggle' in operations and 'FinamiLookFilterMenu(' in sources['FinamiLookCalendar.swift']
print('PASS: Ф2 — month, type, account and category in four equal lists; dates, sums, bank and order stay one tap away')
limits_block = sources['FinamiLookHome.swift'].split('private func limits(')[1].split('// MARK:')[0]
assert 'finamiLookLimits(s.monthLimits(today).mapValues(\\.total), masked: masked)' in limits_block and 'window = .budgets' in limits_block and '"••••"' in limits_block
print('PASS: Л3 — the rings of the limits follow the rules of the core and hide with the sums')
goals_block = sources['FinamiLookHome.swift'].split('private func goals(')[1].split('// MARK:')[0]
assert 's.paymentMasked(o.id)' in goals_block and 'window = .goals' in goals_block and 'Залишилося' in goals_block and 'finamiGoalMonthly(' in goals_block
print('PASS: Ц1б — goals with what is left and the monthly sum, a hidden goal shows neither its sums nor its share')
subscription = sources['FinamiSubscriptionViews.swift']
form = subscription.split('private var lookForm: some View {')[1].split('\n    }\n')[0]
assert all(part in form for part in ('periodMenu', 'priceField', 'historyFields', 'appearanceFields', 'currencyField', 'reminderMove', 'overdueNote', '$r.active', '$r.automatic', '$r.notes', 'confirm = true'))
assert form.index('priceField') < form.index('nextBinding') < form.index('historyFields') and subscription.count('FinamiField("Тариф"') == 1
print('PASS: П2 — the price and the date first, the rare things folded, every earlier field still there')
account = sources['FinamiAccountViews.swift']
form = account.split('private var lookForm: some View {')[1].split('\n    }\n')[0]
assert all(part in form for part in ('typeTiles', '$a.name', 'bankField', 'digitsField', 'limitField', 'balanceFields', 'ibanField', 'masksField', 'currencyField', 'visibilityFields', 'rateWarning'))
assert form.index('typeTiles') < form.index('$a.name') < form.index('balanceFields') < form.index('ibanField') < form.index('visibilityFields')
print('PASS: Р1 — the type first, then only the fields it needs, the rare ones folded')
insights = sources['FinamiNextViews.swift']
table = insights.split('private func lookTable(')[1].split('\n}\n')[0]
assert 's.privateAmounts ? "••••" : finamiTableNumber(' in table and 's.privateAmounts ? look.muted' in table and 'finamiInsightTotal(' in table
assert all(name in table for name in ('r.refunds', 'r.unclassifiedIn', 'r.unclassifiedOut', 'r.review', 'r.uncategorized', 'FinamiPositionHistoryView()', 'selection:$end'))
print('PASS: С3 — a table of months with its total; hidden sums give away neither the number nor its sign')
regular = sources['FinamiLookPayments.swift'].split('struct FinamiLookAllPayments')[1].split('// MARK: - Details of a payment')[0]
assert all(name in regular for name in ('FinamiRegularFilter', 'finamiOpensByItself(', 'FinamiCommitmentsView()', 'FinamiRecurringSuggestionsView()', 'Obligations(kind: .recurring)', '.paymentChoice', 's.paymentMasked(payment.id) ? "••••"'))
assert 'case .recurring: FinamiLookPaymentsHub(regular: true)' in sources['FinamiLookMenu.swift']
assert 'Загальний залишок' not in regular
print('PASS: РП2 — regular payments by date on one page, without «Загальний залишок»; the plan by months and the finished ones stay')
capture = sources['CaptureReview.swift']
form = capture.split('private func lookForm(')[1].split('\n    }\n')[0]
assert all(part in form for part in ('amountRow', 'directionRow', 'categorySelection(', 'learningRows', 'suggestionRow', 'availableRow', 'incomeNote', 'rateRows(', 'missingNote', 'receiptPicker', 'discard = true', 'if !captureMasked', 'FinamiSaveBar('))
asked = capture.split('private func question(')[1].split('\n    }\n')[0]
assert all(part in asked for part in ('matchRow(', 'if !captureMasked', 'accepted = similar', 'acceptedRepeat = repeated', 'qa.capture.separate'))
assert form.index('question(') < form.index('qa.capture.account') < form.index('DisclosureGroup')
assert 'struct FinamiSaveBar' in sources['FinamiLookParts.swift']
print('PASS: ПП3 — the question about a similar purchase first, what is ready with a mark, «Зберегти» at the bottom')
# З3: every window with «Зберегти» at the top has it at the bottom in the new look, with a summary.
place = sources['FinamiLookParts.swift'].split('struct FinamiSavePlace')[1].split('\n}\n')[0]
assert all(part in place for part in ('safeAreaInset(edge: .bottom', 'FinamiSaveBar(')) and 'confirmationAction' not in place
for name in ('FinamiOperations.swift', 'FinamiAccountViews.swift', 'FinamiObligationViews.swift', 'FinamiSubscriptionViews.swift', 'FinamiCashFlowView.swift', 'FinamiLookOperations.swift'):
    assert sources[name].count('.finamiSave(') == 1, name
    text = sources[name]
    for at in range(len(text)):
        at = text.find('confirmationAction', at)
        if at < 0: break
        assert 'Button("Зберегти"' not in text[at:at + 90], name + ': «Зберегти» at the top'
        break
    call = text.split('.finamiSave(')[1][:900]
    assert '"••••"' in call or 'saveSum' in call, name + ': the sum must respect the masks'
print('PASS: З3 — «Зберегти» at the bottom with what is saved, in six windows and in «Перевірка платежу»')
# І1: the chosen card is drawn by the one icon that all lists share.
assert 'FinamiCardMark.resolve(' in sources['FinamiLookParts.swift'] and 'FinamiCardMarkPage(accountID:' in sources['FinamiConceptAccountRow.swift'] and '$0.mark = nil' in sources['FinamiAccountCards.swift']
print('PASS: І1 — one icon for all lists, chosen in the window of the account')
look_form = operations.split('private var lookForm: some View {')[1].split('private var lookAccounts')[0]
assert 'FinamiLookTypePicker(' not in look_form and 'FinamiLookTypePicker(' in operations.split('private var lookAmount: some View {')[1].split('@ViewBuilder private var lookCategories')[0]
assert 'qa.look.type"' in look_editor
print('PASS: Т1 — the type is beside the sum, all types in one list')
installments = Path('Finora/FinamiLookWindows.swift').read_text().split('struct FinamiLookInstallments: View {')[1].split('extension Obligation {')[0]
# Owner's choice Б (2026-12-26): cards; the opened one has the large ring, the next payment and three figures.
assert 'side: 64' in installments and 'card: true' in installments and all(f'"{x}"' in installments for x in ['сплачено', 'лишилось', 'до']) and 'FinamiLookInstallmentArchive()' in installments and 'qa.look.installment.more' in installments and 'FinamiLookFigure(' not in installments
assert all(name in installments for name in ['"Змінити"', '"Нагадати"', '"Деталі й історія оплат"', '"В архів"'])
print('PASS: Р3 and Б — rings, cards, one line of totals, the rest under «⋯»')
# Owner's decisions 2026-12-23, night.
whole = ''.join(f.read_text() for f in Path('Finora').rglob('*.swift'))
assert 'Журнал USDT' not in whole and 'FinamiExchangeDiaryView' not in whole and 'saveExchange' not in whole and 'var exchangeDiary: [FinamiExchangeRecord]?' in whole
assert 'Button("Визначити категорію")' not in whole and 'Запам’ятати категорію для цього продавця' in whole
assert 'FinamiInboxDiagnostics()' not in Path('Finora/FinamiReports.swift').read_text() and 'FinamiInboxDiagnostics()' in Path('Finora/FinamiSmart.swift').read_text()
print('PASS: no USDT journal, no second way to find a category, «Журнали та звірка» in «Перевірка даних»')
assert home.count('case .attention: attention(compact)') == 1
print('PASS: one attention card')
PY
python3 - <<'PY'
import re
from pathlib import Path
core = Path('Finora/FinamiLookCore.swift').read_text(encoding='utf-8')
menu = core.split('static let menu: [Self] = [')[1].split('static let settings')[0]
ui = Path('UITests/FinamiUITests.swift').read_text(encoding='utf-8')
# CI build 157: a UI test looked in «Ще» for a group that is behind the gear.
wanted = set(re.findall(r'let group = app\.buttons\.matching\(NSPredicate\(format: "label BEGINSWITH %@", "([^"]+)"\)', ui))
wanted |= set(re.findall(r'openMenuRow\("[^"]+", group: "([^"]+)"\)', ui))
lost = wanted - set(re.findall(r'\.init\(title: "([^"]+)"', menu))
assert wanted and not lost, 'UI tests look in «Ще» for groups that are not there: ' + ', '.join(sorted(lost))
print('PASS: UI tests open only the groups that «Ще» has')
PY
python3 - <<'PY'
import re
from pathlib import Path
ui = Path('UITests/FinamiUITests.swift').read_text(encoding='utf-8')
app = [line for f in Path('Finora').rglob('*.swift') for line in f.read_text(encoding='utf-8').splitlines()]
# CI build 158: a UI test waited for a page by the name of its row, but the page has another title.
text = r'"((?:[^"\\]|\\.)*)"'
titles = {t for line in app if 'navigationTitle(' in line for t in re.findall(text, line.split('navigationTitle(', 1)[1])}
titles |= {t for line in app for args in re.findall(r'\btitle: ([^,]+)', line) for t in re.findall(text, args)}
# The window of a payment is named after its kind.
kinds = Path('Finora/Domain/PaymentModels.swift').read_text(encoding='utf-8').splitlines()
titles |= {t for line in kinds if 'return "' in line for t in re.findall(text, line)}
wanted = {t for t in re.findall(r'navigationBars\["([^"\\]+)"\]', ui) if not re.fullmatch(r'Вибрано \d+', t)}
lost = wanted - titles
assert wanted and not lost, 'UI tests wait for pages with titles that no page has: ' + ', '.join(sorted(lost))
print('PASS: UI tests wait for titles that exist')
PY
