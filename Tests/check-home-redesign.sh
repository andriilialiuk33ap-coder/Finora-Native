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
home = Path('Finora/FinamiStudioHomes.swift').read_text().split('struct FinamiStudioThumbnail')[0]
lay = home.split('private func layout(')[1].split('private func backdrop(')[0]
for key in ('ivoryLedger', 'nordicSlate', 'metroGlass', 'inkBalance'):
    line = lay.split(f'case .{key}:')[1].split('case .')[0]
    assert 'subscriptionsBlock(p)' in line and 'categoriesBlock(p)' in line, key
neo = home.split('@ViewBuilder private func neoHome(')[1].split('}')[0]
assert 'subscriptionsBlock(p)' in neo and 'categoriesBlock(p)' in neo
print('PASS: all eight homes draw subscriptions and categories in the Studio style')
assert '.subscriptions, .categories]' in home.split('private var customKinds')[1].split('\n')[0]
print('PASS: subscriptions and categories are no longer handed to the old concept view')
subs = home.split('@ViewBuilder private func subscriptionsBlock(')[1].split('@ViewBuilder private func categoriesBlock(')[0]
assert 's.paymentMasked(row.id)' in subs and 'hidden(.subscriptions)' in subs and 'monthlyUAH(' in subs and 'FinamiSubscriptionTile(' in subs
cats = home.split('@ViewBuilder private func categoriesBlock(')[1].split('private func queueLabel(')[0]
assert 'blockHidden ? []' in cats and 'finamiHiddenCategoriesText' in cats and 'total > 0' in cats and 'max(Int64(1)' in cats
print('PASS: subscriptions and categories keep their privacy and guard division')
hero = home.split('private var heroValue: String {')[1].split('private func heroContents(')[0]
assert 'flow.masked ? "••••"' in hero and 'hidden(.budget)' in hero and 'hidden(.forecast)' in hero
assert 'block(.ownFunds, when: heroFigure != .hidden)' in home and 'Picker("Головне число"' in home
print('PASS: every main figure follows its own privacy; the figure can be left out')
assert 'qa.studio.budget.set' in home and 'reminderIcon(reminder)' in home and 'NavigationLink("Усі нагадування")' not in home
print('PASS: budget invitation and reminders title row')
row = Path('Finora/FinamiConceptViews.swift').read_text()
assert 'var studio = false' in row and 'emoji: categoryEmoji' in row and 'legacyMerchant' in row
assert home.count('pro: false, studio: true') == 2
print('PASS: Studio journal rows use category icons; legacy rows unchanged')
polish = Path('Finora/FinamiPolish.swift').read_text()
assert 'finamiCategorySymbol(category) ?? "arrow.up.right"' in polish
print('PASS: one category symbol table')
brand = Path('Finora/FinamiBrandViews.swift').read_text()
assert 'struct FinamiSubscriptionTile' in brand and '"finami.subscription.image." + id' in brand and 'finamiThumbnailJPEG(data, maxPixels: 256)' in brand
assert 'FinamiSubscriptionTile(id: row.id' in home
editor = Path('Finora/FinamiSubscriptionViews.swift').read_text()
assert 'FinamiSubscriptionPhotoRow(id: r.id' in editor and 'removeObject(forKey: finamiSubscriptionPhotoKey(r.id))' in editor
print('PASS: own subscription photo stays on the device and goes with the subscription')
assert 'finamiCategoryTint(categoryName)' in row and 'return .gray' in brand
print('PASS: category tiles keep one colour per category')
nav = Path('Finora/FinamiNavigation.swift').read_text()
assert 'blockRows(visibleBlocks)' in nav and 'DashboardItem.retiredOnStudio.contains($0.kind)' in nav
print('PASS: «Порядок блоків» does not list retired or hidden Studio blocks')
ops = Path('Finora/FinamiOperations.swift').read_text()
assert 'qa.operations.type.clear' in ops and 'studioFilters' in ops and 'qa.operations.filters.apply' in ops and 'if !studio {\n          Button { operationSettings = true }' in ops
assert '"Вхідні · \\(count)"' in ops and 'incomingShort' in ops and 'finamiExactMoney(abs(net))' in ops and 'guard net != Int64.min' in ops
assert 'studioRow ? (o.kind == .transfer' in ops and 'emoji: emoji' in ops
print('PASS: Operations — types inside «Фільтри», one filter sheet, short inbox, one minus sign, category rows')
rep = Path('Finora/FinamiReports.swift').read_text()
assert 'if studio { studioControls(snapshot) } else { controls(snapshot) }' in rep and 'explainRates' in rep
assert 'if studio { dayStrip(x) } else { spendingBars(x, extra) }' in rep and 'top > 0 ? Double(values[i]) / Double(top) : 0' in rep
assert 'func studioGroups(' in rep and 'group.categories.count == 1' in rep and 'func studioFlow(' in rep and '!added.overflow && added.partialValue > 0' in rep
assert 'if !studio { Text("Повернення зменшують' in rep
print('PASS: Reports — period capsules, day strip, groups like categories, income and expense card')
more = Path('Finora/FinamiMoreView.swift').read_text()
menu = more.split('private struct FinamiStudioMenu:')[1]
assert 'FinamiScreenIntro(' not in more and 'bigCards' not in menu and 'daily;' not in menu
for title in ('section("Планування"', 'section("Гроші й банки"', 'section("Налаштування"', 'section("Допомога і перевірка"'):
    assert title in menu, title
for ident in ('qa.commitments.open', 'qa.more.credits', 'qa.studio.inbox', 'qa.statements.open', 'qa.smart.hub', 'qa.assistant.open', 'qa.recurring.open', 'qa.quick.design', 'qa.more.dashboard.settings'):
    assert menu.count(ident) == 1, ident
assert 'Toggle("Дрібні іконки"' in menu and '"Конвертер", "arrow.triangle.2.circlepath"' in menu
print('PASS: «Ще» — search first, four sections, every destination and identifier kept once')
# ChatGPT's editor (taken in the 2026-12-21 merge): the number pad starts empty when the amount is hidden, a removal shows
# the balances only when nothing is hidden.
assert 'padDraft = (editorMasked || s.operationAmountsMasked(o)) ? "" : amount' in ops and 'disabled(!padValid)' in ops
# 2026-12-22: the editor and the window of an operation say the same lines, so the text lives in one place.
removal = Path('Finora/FinamiLookOperations.swift').read_text()
assert 'FinamiRemovalPreview.after(saved' in removal and 'masked || operationAmountsMasked(saved)' in removal and 's.removalLines(saved, masked: editorMasked)' in ops
print('PASS: the number pad and the removal note keep hidden amounts hidden')
# 2026-12-21, ChatGPT's review of the merge: each fix is wired where the person sees it.
look = Path('Finora/FinamiLookHome.swift').read_text()
assert 'maskAmounts: s.privateAmounts, uncategorized: true)' in look and 'ForEach(state.compactRows' in look and 'FinamiLookCalendar()' in look.split('ForEach(state.compactRows')[1].split('} else {')[0]
assert 'finamiReviewEntries(s.db.operations, ids: Set(ids), inbox: showsInbox, uncategorized: uncategorized, account: account)' in Path('Finora/FinamiReports.swift').read_text()
concept = Path('Finora/FinamiConceptViews.swift').read_text()
# Since 2026-12-22 (owner) the new home draws no block of the older homes at all.
assert 'FinamiConceptDashboard(' not in look and 'var collapsible = true' in concept and '(s.db.preferences?.collapsedDashboard ?? []).contains' not in concept and 'if collapsible { Button { toggle(item) }' in concept
assert 'preset.appliedScheme(mode: p.mode)' in Path('Finora/IzanamiFeatures.swift').read_text()
gallery = Path('Finora/FinamiLookGallery.swift').read_text()
assert 'target.appliedScheme(mode: prefs.mode) ?? scheme' in gallery and 'design.appliedScheme(mode: prefs.mode) ?? scheme' in gallery and 'target.scheme ??' not in gallery
assert 'повернення перевищили витрати' in Path('Finora/FinamiLookReports.swift').read_text()
print('PASS: «Без категорії», the small attention block, folding, the preview theme and the refunds text use the fixed rules')
# ChatGPT's second review: the ten kinds the borrowed dashboard hands to DashboardTile fold nothing either.
tile = Path('Finora/FinamiCustomDashboardViews.swift').read_text().split('struct DashboardTile: View {')[1].split('\nstruct ')[0]
assert 'DashboardTile(item:item,date:date,collapsible:collapsible)' in concept
assert 'var collapsible = true' in tile and 'var collapsed: Bool { collapsible && (s.db.preferences?.collapsedDashboard' in tile
assert '} else if collapsible {\n            Button { toggleCollapsed() }' in tile and '.contextMenu' not in tile
assert 'FinamiFoldMenu(enabled: collapsible, collapsed: collapsed, toggle: toggleCollapsed)' in tile
menu = Path('Finora/FinamiCustomDashboardViews.swift').read_text().split('private struct FinamiFoldMenu')[1].split('struct DashboardTile')[0]
assert 'if enabled { content.contextMenu' in menu and 'else { content }' in menu
print('PASS: a borrowed tile (Цілі, Борги, кредит, календар, прогноз…) is drawn open and never changes the earlier homes\' folding')
dock = Path('Finora/FinamiFusionCrystal.swift').read_text()
assert 'if index > 0 { Divider().padding(.leading, 46) }' in dock and 'side: 32)' in dock
print('PASS: «Швидка дія» — one grouped card with lower rows')
edit = home.split('private func block<Content: View>(')[1].split('private func compactRow(')[0]
assert 'if editing {' in edit and '.allowsHitTesting(false)' in edit and 'hideButton(kind)' in edit
assert "storedHeroFigure == .hidden" in edit and 'DashboardItem.retiredOnStudio.contains(item.kind)' in edit
assert 'FinamiSignatureMenu(editHome: { editing = true })' in home and '.onDisappear { editing = false }' in home
print('PASS: «Змінити головну» — a minus on every block, hidden ones come back with a plus, the mode ends with the page')
assert 'ivoryLinks' not in home
assert 'active(.review) && !active(.attention)' in home
print('PASS: no links card on «Класичний», one attention card')
PY