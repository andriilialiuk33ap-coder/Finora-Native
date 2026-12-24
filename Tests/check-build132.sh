#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Preferences.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ c: @autoclosure () -> Bool, _ name: String) { precondition(c(), name); print("PASS: " + name) }
check(Set(FinamiDesignPolicy.activeDesigns) == Set(FinamiStudioTokens.clarity + FinamiStudioTokens.finance + FinamiDesignPolicy.readyLooks), "known design keys: the ready looks and the eight earlier ones")
check(FinamiDesignPolicy.readyLooks.count == 8 && Set(FinamiDesignPolicy.readyLooks).isDisjoint(with: FinamiDesignPolicy.studioDesigns), "only the eight looks can be chosen")
for old in FinamiDesignPolicy.studioDesigns { check(FinamiDesignPolicy.currentDesign(old) == "Finami Accent", "an earlier style opens Accent " + old) }
check(FinamiDesignPolicy.readyLooks.allSatisfy(FinamiDesignPolicy.looks.contains) && FinamiDesignPolicy.looks.filter { !FinamiDesignPolicy.readyLooks.contains($0) }.allSatisfy { FinamiDesignPolicy.currentDesign($0) == "Finami Accent" }, "a look that is not ready opens Accent")
for (old, new) in [("Dark Classic","Ink Balance"),("Bank Classic","Studio Orbit"),("Wallet Stack","Studio Orbit"),("Bento Focus","Studio Atlas"),("Horizon","Studio Prism"),("Daily Limit","Studio Pulse"),("Original Neo Classic","Ivory Ledger"),("Grid Precision","Nordic Slate"),("Aurora Glass","Metro Glass"),("unknown","Ivory Ledger")] { check(FinamiDesignPolicy.currentDesign(old) == "Finami Accent" && FinamiDesignPolicy.legacyDesign(old) == new, "migration " + old) }
check(FinamiDesignPolicy.currentDesign(nil) == "Finami Accent", "fresh installation")
var adopted = AppearancePreferences(); adopted.applyFinamiDesign("Metro Glass"); adopted.applyStudioBlueprint("Metro Glass")
adopted.designRadius = 3; adopted.cardTemplate = "Minimal"; adopted.designAccent = "rose"; adopted.font = "serif"; adopted.mode = "dark"
adopted.hideAmounts = true; adopted.designHiddenSubscriptions = ["secret"]; adopted.accountsHideCredit = true; adopted.noCharts = true; adopted.designEditorConfirm = true
adopted.adoptLook(FinamiDesignPolicy.currentDesign(adopted.design))
check(adopted.design == "Finami Accent" && adopted.designRadius == nil && adopted.cardTemplate == "За дизайном", "the shape of a removed style does not follow into Accent")
check(adopted.designAccent == "rose" && adopted.font == "serif" && adopted.mode == "dark" && adopted.noCharts == true && adopted.designEditorConfirm == true, "colour, font, theme, charts and input choices stay")
check(adopted.hideAmounts == true && adopted.designHiddenSubscriptions == ["secret"] && adopted.accountsHideCredit == true, "hidden amounts stay hidden")
let once = adopted; adopted.adoptLook("Ivory Ledger"); check(adopted.finamiStyleSnapshot == once.finamiStyleSnapshot, "a removed style cannot be adopted")
let profiles = FinamiDesignPolicy.activeDesigns.map(FinamiDesignPolicy.interfaceProfile)
for (i, profile) in profiles.enumerated() {
    check(profile.panelPadding > 0 && profile.rowSpacing > 0 && (1...3).contains(profile.menuColumns), "B138 valid interface profile " + FinamiDesignPolicy.activeDesigns[i])
    check(!profiles.dropFirst(i + 1).contains(profile), "B138 unique interface profile " + FinamiDesignPolicy.activeDesigns[i])
}
check(FinamiAntiBug.safeFraction(2, over: 1) == 1 && FinamiAntiBug.safeFraction(-1, over: 5) == 0 && FinamiAntiBug.safeFraction(1, over: 0) == 0 && FinamiAntiBug.safeFraction(.nan, over: 1) == 0, "B138 safe progress bounds")
check(FinamiDesignPolicy.fraction(10, 20, masked: true) == nil, "B138 private progress is not displayed")
for key in FinamiDesignPolicy.activeDesigns {
    check(FinamiDesignPolicy.legacyDesign(key) == key && FinamiDesignPolicy.currentDesign(key) == (FinamiDesignPolicy.readyLooks.contains(key) ? key : "Finami Accent"), "idempotent " + key)
    var p = AppearancePreferences()
    p.hideAmounts = true; p.accountsHideOwn = true; p.accountsHideCredit = true; p.designHiddenSubscriptions = ["secret"]; p.operationsFilter = "expense"; p.designUpcomingFields = ["date"]
    p.designAccent = "rose"; p.font = "rounded"; p.mode = "dark"; p.cardTemplate = "Minimal"; p.designRadius = 22; p.designLayout = "grid"; p.modernCompactSpacing = false; p.noCharts = true; p.simpleHome = true
    p.setDesignStyle("dailyJournal", for: "operations"); p.setDesignChart("None", block: "categories")
    p.selectStudioLayout(key, keepSimple: true)
    let d = try JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(p))
    check(d.design == key && d.hideAmounts == true && d.accountsHideOwn == true && d.accountsHideCredit == true && d.designHiddenSubscriptions == ["secret"] && d.operationsFilter == "expense" && d.designUpcomingFields == ["date"], "private settings retained " + key)
    check(d.designAccent == "rose" && d.font == "rounded" && d.mode == "dark" && d.cardTemplate == "Minimal" && d.designRadius == 22 && d.finamiLayout == "grid" && d.modernCompactSpacing == false && d.noCharts == true && d.designChart("categories") == "None" && d.designStyle(for: "operations") == "dailyJournal" && d.simpleHome == true, "appearance settings survive coding " + key)
    p.selectStudioLayout("Dark Classic"); check(p.design == key, "reject retired selection " + key)
}
var fresh = AppearancePreferences(); fresh.selectStudioLayout("Ivory Ledger")
check(fresh.finamiLayout == "list" && fresh.modernCompactSpacing == true && fresh.noCharts == false && fresh.designChart("categories") == "Donut" && fresh.designChart("periods") == "Bar Chart", "compact defaults")
var accountAppearance = AppearancePreferences()
accountAppearance.hideAmounts = true
accountAppearance.selectHomeAccountTemplate("physical")
accountAppearance.selectHomeAccountRight("count")
let restoredAccountAppearance = try JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(accountAppearance))
check(restoredAccountAppearance.homeAccountLayout == "physical" && restoredAccountAppearance.homeAccountRight == "count" && restoredAccountAppearance.finamiLayout == "cards" && restoredAccountAppearance.hideAmounts == true, "account template and right survive coding without privacy change")
check(fresh.finamiSpacing == 8, "compact spacing"); fresh.modernCompactSpacing = false; check(fresh.finamiSpacing == 14, "comfortable spacing")
fresh.hideAmounts = true; fresh.noCharts = true; fresh.designAccent = "rose"; fresh.designRadius = 30; fresh.resetStudioAppearance()
check(fresh.designAccent == nil && fresh.designRadius == nil && fresh.mode == "preset" && fresh.font == "preset" && fresh.finamiSpacing == 8 && fresh.noCharts == true && fresh.hideAmounts == true, "reset appearance without changing privacy")
// B133: upgrade a previously customized installation without touching privacy or account options.
for name in FinamiDesignPolicy.activeDesigns {
    var p = AppearancePreferences()
    p.selectStudioLayout(name)
    p.designAccent = "emerald"; p.designRadius = 0; p.cardTemplate = "Minimal"; p.font = "rounded"; p.mode = "light"
    p.hideAmounts = true; p.accountsHideOwn = true; p.accountsHideCredit = true; p.noCharts = true
    p.collapsedDashboard = ["ownFunds"]; p.designHiddenSubscriptions = ["private"]; p.homeAccountFields = ["own"]
    p.individualCardStyles = ["personal":"original"]; p.operationsFilter = "expense"; p.designUpcomingFields = ["date"]
    let snapshot = p.finamiStyleSnapshot
    p.applyStudioBlueprint(name)
    check(p.design == name && p.theme == "Preset" && p.designAccent == nil && p.designRadius == nil && p.cardTemplate == "За дизайном" && p.font == "preset" && p.mode == "preset", "B133 standard blueprint " + name)
    check(p.hideAmounts == true && p.accountsHideOwn == true && p.accountsHideCredit == true && p.noCharts == true && p.collapsedDashboard == ["ownFunds"] && p.designHiddenSubscriptions == ["private"] && p.homeAccountFields == ["own"] && p.individualCardStyles == ["personal":"original"] && p.operationsFilter == "expense" && p.designUpcomingFields == ["date"], "B133 privacy and personal data settings " + name)
    for component in ["editor", "subscriptions", "upcoming", "installments"] {
        check(FinamiDesignPolicy.validatedStyle(p.designStyle(for: component), component: component) != nil, "B139 blueprint component " + name + " " + component)
    }
    p.restoreFinamiStyle(snapshot)
    check(p.designAccent == "emerald" && p.designRadius == 0 && p.cardTemplate == "Minimal" && p.hideAmounts == true && p.noCharts == true, "B133 undo " + name)
}
check(!FinamiDesignPolicy.masksAccountType(credit: false, hideOwn: false, hideCredit: true), "B136 credit switch does not hide debit")
check(FinamiDesignPolicy.masksAccountType(credit: true, hideOwn: false, hideCredit: true), "B136 credit switch hides credit")
check(!FinamiDesignPolicy.masksAccountType(credit: true, hideOwn: true, hideCredit: false), "B136 own switch does not hide credit")
check(FinamiDesignPolicy.masksAccountType(credit: false, hideOwn: true, hideCredit: false), "B136 own switch hides debit")
let uk = Locale(identifier: "uk_UA")
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 0)!
let date = cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))!
check(date.formatted(.dateTime.day().month(.abbreviated).locale(uk)).contains("груд"), "Ukrainian abbreviated month")
check(date.formatted(.dateTime.weekday(.wide).locale(uk)).lowercased().contains("субот"), "Ukrainian weekday")
check(date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: uk)).contains("груд"), "Ukrainian standalone date")
check(FinamiDesignPolicy.chartTitle("None") == "Без діаграми" && FinamiDesignPolicy.styleTitle("compactLedger") == "Компактний журнал", "localized labels preserve keys")
SWIFT
swiftc -warnings-as-errors WidgetShared/FinamiStudioTokens.swift Finora/FinamiDesignPolicy.swift "$tmp/Preferences.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
import re
r=lambda p: Path(p).read_text()
sources = {p.name: p.read_text() for p in Path('Finora').glob('*.swift')}
g = sources['FinamiLookGallery.swift']
assert 'guard FinamiDesign.readyLooks.contains(design)' in g and set(re.findall(r'styleRow\(FinamiDesign\.(\w+)\)', g)) == {'claudeLooks', 'gptLooks'}
for gone in ('AppearanceView', 'FinamiDesignLab', 'FinamiDesignGallery', 'FinamiDesignApplyBar', 'FinamiDesignThumbnail', 'FinamiHomeThumbnail', 'FinamiStudioThumbnail', 'FinamiAppearancePicker', 'FinamiAccentPicker', 'FinamiDesignSizePicker', '"Finami Design"', 'Попередні вигляди"'):
    assert not [n for n, t in sources.items() if re.search(re.escape(gone) + (r'\b' if gone[-1].isalnum() else ''), t)], gone + ' is removed'
# Nothing that was switched on there stays without its switch.
for kept in ('designEditorConfirm', 'designEditorKeyboard', 'designEditorHaptics', 'designEditorLastAccountEnabled', 'noCharts', '$0.font', 'FinamiHiddenAmountsView()'):
    assert kept in g, kept + ' has its switch in «Дизайн»'
assert '$0.adoptLook(target)' in r('Finora/FinamiDesignSystem.swift')
assert '.navigationBarTitleDisplayMode(.inline)' in r('Finora/FinamiTheme.swift')
assert 'qa.design.accountLayout' in r('Finora/FinamiAccountViews.swift')
assert 'testOnlyEightLooksAvailable' in r('UITests/FinamiUITests.swift')
assert 'if !studio, prefs.designReportStyle' in r('Finora/FinamiReports.swift')
assert '  push:' in r('.github/workflows/quick-compile.yml') and '  pull_request:' in r('.github/workflows/quick-compile.yml')
assert '  push:' not in r('.github/workflows/simulator.yml') and '  workflow_call:' in r('.github/workflows/simulator.yml')
for p in [*Path('Finora').glob('*.swift'), *Path('FinamiWidgets').glob('*.swift')]:
 for line in p.read_text().splitlines():
  assert '.formatted(date:' not in line, f'unlocalized date in {p}'
  if '.formatted(.dateTime' in line or '.formatted(.finamiDate' in line or '.formatted(Date.FormatStyle(' in line: assert re.search(r'\.locale\(Locale\(identifier:\s*"uk_UA"\)\)', line), f'unlocalized date in {p}'
print('PASS: gallery, compact navigation, chart override, manual CI and localized display routes')
settings=r('Finora/FinamiAccountCards.swift').split('struct FinamiHomeAccountsSettings:')[1].split('struct FinamiHomeAccountSettings:')[0]
assert settings.count('navigate: true)') == 2 and 'qa.home.accounts.settings.scroll' in settings
assert 'selectHomeAccountTemplate(value)' in settings and 'selectHomeAccountRight(value)' in settings and '.pickerStyle(.menu)' not in settings
ui=r('UITests/FinamiUITests.swift')
wallet=ui.split('func testRetiredWalletMigratesToAccent()')[1].split('func testAccountVisibilityHidesAndShowsOnHome()')[0]
assert '--finami-qa-adopt' in wallet and wallet.count('qa.home.design.Studio Orbit') == 1 and wallet.count('qa.home.design.Finami Accent') == 2 and 'qa.home.design.Bank Classic' not in wallet
assert wallet.count('XCTAssertFalse(app.staticTexts["qa.wallet.total"].exists)') == 3
account=ui.split('func testHomeAccountTemplateAndRightPersist()')[1].split('func testMoreReselectReturnsToRoot()')[0]
assert 'qa.home.accounts.template.option.physical' in account and 'qa.home.accounts.right.option.count' in account and 'qa.home.accounts.right.cancel' in account and 'visible(stripe); visible(metric)' in account
print('PASS: explicit account selection routes, cancellation, migration and persistence assertions')
menu=ui.split('private func openMenuItem(')[1].split('func testHiddenAccountMasksDerivedAmounts()')[0]
assert 'app.scrollViews["qa.more.scroll"]' in menu and 'menu.buttons[identifier]' in menu and 'revealControl(item,' in menu and 'showsDock: true' in menu and 'item.tap()' in menu
assert 'descendants(matching: .any)' not in menu and 'app.swipeUp()' not in menu
assert r('Finora/FinamiMoreView.swift').count('accessibilityIdentifier("qa.more.scroll")') == 2
print('PASS: menu query scoped to the named scroll view and actual button')
scan=r('Finora/FinamiScan.swift')
assert 'accessibilityIdentifier("qa.scan.installment.scroll")' in scan
confirm=ui.split('private func confirmScanSwitch(')[1].split('func testPumbZeroNextPaymentOCR()')[0]
assert 'revealScanControl(toggle, requiresHit: false' in confirm and 'bounds.contains(f)' in confirm and 'toggle.isEnabled' in confirm and 'point.tap()' in confirm
assert 'toggle.isHittable' not in confirm and 'toggle.tap()' not in confirm and 'awaitValue(toggle, "1"' in confirm
print('PASS: OCR confirmation uses visible geometry, enabled state, real tap and observed switch value')
pumb=ui.split('func testPumbZeroNextPaymentOCR()')[1].split('func testHomeAccountTemplateAndRightPersist()')[0]
assert pumb.count('["qa.scan.confirm.date", "qa.scan.confirm.all"]') == 2
assert 'revealScanControl(save)' in pumb and 'save.tap()' in pumb and 'ocr-pumb-saved-after-relaunch' in pumb
privacy=ui.split('func testHiddenAccountMasksDerivedAmounts()')[1].split('private func enter(')[0]
assert 'XCTAssertEqual(amount.label, "••••")' in privacy and 'qa.insights.cashflow' in privacy and 'XCTAssertFalse' in privacy
print('PASS: privacy masks, both OCR confirmations, save and relaunch assertions retained')
PY

python3 - <<'PYTEST'
from pathlib import Path
def read(p): return Path(p).read_text()
r = read('Finora/FinamiReminderViews.swift')
d = read('Finora/FinamiCustomDashboardViews.swift')
assert 'qa.reminders.add' in r and 'qa.dashboard.reminders.add' in d and 'qa.dashboard.reminders.open' in d
print('PASS: B134 reminder entry from list and dashboard')
assert 'finamiReminderNotifies($0, now: now)' in r and 'finamiReminderNotifies($0, now: now)' in d and 'static func nextDate(' in r
print('PASS: B134 recurring reminder status and next system trigger')
assert 's.perform(.saveReminder(draft, opened))' in r and 's.perform(.removeReminders([reminderToDelete]))' in r and 'ReminderScheduler.check(draft)' in r
print('PASS: B134 checked reminder save and deletion routes retained')
assert 'authorization == .denied' in r and 'pendingNotificationRequests()' in r and 'UIApplication.openSettingsURLString' in r
print('PASS: B134 notification status and permission route')
h = read('Finora/FinamiStudioHomes.swift')
assert 'equalHeight: true' in h and 'fixedSize(horizontal: false, vertical: true)' in h and 'ViewThatFits(in: .horizontal)' in h
print('PASS: B134 aligned grid and adaptive account rows')
# 2026-12-09: the old period chart (FinamiDesignPeriodChart) was removed unused; the Reports bars choose months for a year themselves.
reports = read('Finora/FinamiReports.swift')
assert 'if annual { return .month }' in reports and 'showsLegend: false' in reports and 'categoryColor(at:' in reports
print('PASS: B134 calendar axis and a single category list with matching colors')
PYTEST

python3 - <<'PYTEST'
from pathlib import Path
read=lambda p: Path(p).read_text()
h=read('Finora/FinamiStudioHomes.swift'); t=read('UITests/FinamiUITests.swift')
for route in ('inbox','payments','reminders'):
    assert f'qa.studio.queue.{route}' in h and f'qa.studio.queue.{route}' in t
assert h.count('actionQueue(p)') == 1 and 's.attentionCount' in h
assert 's.change' not in h.split('struct FinamiStudioThumbnail')[0]
assert 'FinamiAntiBug' not in read('Finora/FinamiPaymentCore.swift') + read('Finora/FinamiStatementReconciliation.swift')
assert 'r.diagnosticStatus' in read('Finora/BankImport.swift')
assert 'finamiSafeProgressFraction(' in read('Finora/FinamiObligationViews.swift')
for f in ('FinamiTheme.swift','FinamiUI.swift','FinamiConceptViews.swift','FinamiMoreView.swift','FinamiReports.swift'):
    assert 'interfaceProfile(' in read('Finora/'+f), f
print('PASS: B138 action-center routes, independent core, shared presentation and UI coverage')
PYTEST

python3 - <<'PYTEST'
from pathlib import Path
r=lambda p: Path(p).read_text()
for name in ['FinamiAccountViews','FinamiReports','FinamiBudgetViews','FinamiReminderViews','FinamiUpcomingPaymentsView','FinamiObligationViews','FinamiSubscriptionViews','FinamiPlanningViews','FinamiCommitmentsView','FinamiCashFlowView','FinamiSettingsView','FinamiHealthView','AutomationView','FinamiSmart','FinamiPlanningView','FinamiUI']:
    assert 'FinamiScreenIntro(' in r('Finora/'+name+'.swift'), name
# 2026-12-10 (owner): «Ще» has no «Інструменти» title card any more; the search is at the very top.
assert 'FinamiScreenIntro(' not in r('Finora/FinamiMoreView.swift')
# 2026-12-09 · Operations A (owner-approved): the Studio page starts with the search instead of the «Журнал» card.
ops=r('Finora/FinamiOperations.swift')
# ChatGPT's journal (2026-12-21 merge): the filter button sits beside the search; the amount opens the number pad.
assert 'FinamiScreenIntro(' not in ops and 'searchField' in ops and 'journalSearch' in ops and 'qa.editor.amount.pad' in ops and 'amount = padDraft' in ops and 'qa.editor.date' in ops and 'date = draft; showing = false' in ops and 'qa.operations.inbox' in ops
assert 'calendarMode ? searched.filter' in r('Finora/FinamiUpcomingPaymentsView.swift')
assert 'qa.budgets.limitFilter' in r('Finora/FinamiBudgetViews.swift')
assert 'typeSize.isAccessibilitySize' in r('Finora/FinamiReports.swift')
print('PASS: B139 shared page compositions, payment date filter, budget filter and adaptive reports (source checks)')
PYTEST

python3 - <<'PYTEST'
from pathlib import Path
r=lambda name: Path('Finora/'+name+'.swift').read_text()
menu=r('FinamiMoreView').split('private struct FinamiStudioMenu:')[1]
assert menu.count('qa.reminders.open') == 1 and 'tile("Нагадування"' in menu
assert 'tile("Бюджети"' in menu and 'design.isFinanceStudio' in menu
assert 'design.corner' in menu and 'Обраний дизайн:' in menu
assert 'typeSize >= .xxLarge' in menu and 'min(2,' in menu
amount=r('FinamiModernComponents')
assert 'struct FinamiAdaptiveAmountLine' in amount and 'ViewThatFits(in: .horizontal)' in amount and 'private var stacked' in amount
budget=r('FinamiBudgetViews')
assert 'if !s.privacyPolicy.masksAggregates {' in budget and 'usage.planned > 0' in budget and 'ProgressView(value: plannedFraction)' in budget
assert 'FinamiAdaptiveAmountLine' in budget
commit=r('FinamiCommitmentsView')
assert commit.count('CalendarView()') == 1 and 'CalendarView().environment(\\.finamiMask, masked)' in commit
assert commit.count('FinamiAdaptiveAmountLine(') == 2
rem=r('FinamiReminderViews')
assert 'DisclosureGroup("Вимкнені та минулі' in rem and 'Дозвіл на сповіщення є' in rem
assert 'private var accountFilter' in r('FinamiReports') and 'private var currentPeriodButton' in r('FinamiReports')
assert 'dynamicTypeSize < .xxLarge' in r('FinamiAccountViews') and 'dynamicTypeSize >= .xxLarge' in r('FinamiOperations')
print('PASS: B140 responsive controls, planned budget, calendar privacy, reminder archive and design selection (source checks)')
PYTEST
