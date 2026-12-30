#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Preferences.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ c: @autoclosure () -> Bool, _ name: String) { precondition(c(), name); print("PASS: " + name) }
let removed = ["Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance", "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism",
               "Dark Classic", "Bank Classic", "Wallet Stack", "Bento Focus", "Horizon", "Daily Limit", "Original Neo Classic", "Grid Precision", "Aurora Glass", "Test Main", "", "unknown"]
check(FinamiDesignPolicy.readyLooks.count == 8 && Set(FinamiDesignPolicy.readyLooks).isDisjoint(with: removed), "only the eight looks can be chosen")
for old in removed { check(FinamiDesignPolicy.currentDesign(old) == "Finami Accent", "an earlier style opens Accent " + old) }
check(FinamiDesignPolicy.readyLooks == FinamiDesignPolicy.looks, "every look is ready")
check(FinamiDesignPolicy.currentDesign(nil) == "Finami Accent", "fresh installation")
var adopted = AppearancePreferences(); adopted.design = "Metro Glass"
adopted.designRadius = 3; adopted.cardTemplate = "Minimal"; adopted.designAccent = "rose"; adopted.font = "serif"; adopted.mode = "dark"
adopted.hideAmounts = true; adopted.designHiddenSubscriptions = ["secret"]; adopted.accountsHideCredit = true; adopted.noCharts = true; adopted.designEditorConfirm = true
adopted.adoptLook(FinamiDesignPolicy.currentDesign(adopted.design))
check(adopted.design == "Finami Accent" && adopted.designRadius == nil && adopted.cardTemplate == "За дизайном", "the shape of a removed style does not follow into Accent")
check(adopted.designAccent == "rose" && adopted.font == "serif" && adopted.mode == "dark" && adopted.noCharts == true && adopted.designEditorConfirm == true, "colour, font, theme, charts and input choices stay")
check(adopted.hideAmounts == true && adopted.designHiddenSubscriptions == ["secret"] && adopted.accountsHideCredit == true, "hidden amounts stay hidden")
let once = adopted; adopted.adoptLook("Ivory Ledger"); check(adopted.finamiStyleSnapshot == once.finamiStyleSnapshot, "a removed style cannot be adopted")
let profiles = FinamiDesignPolicy.readyLooks.map(FinamiDesignPolicy.interfaceProfile)
for (i, profile) in profiles.enumerated() {
    check(profile.panelPadding > 0 && profile.rowSpacing > 0, "B138 valid interface profile " + FinamiDesignPolicy.readyLooks[i])
    check(!profiles.dropFirst(i + 1).contains(profile), "B138 unique interface profile " + FinamiDesignPolicy.readyLooks[i])
}
check(FinamiAntiBug.safeFraction(2, over: 1) == 1 && FinamiAntiBug.safeFraction(-1, over: 5) == 0 && FinamiAntiBug.safeFraction(1, over: 0) == 0 && FinamiAntiBug.safeFraction(.nan, over: 1) == 0, "B138 safe progress bounds")
check(FinamiDesignPolicy.fraction(10, 20, masked: true) == nil, "B138 private progress is not displayed")
for key in FinamiDesignPolicy.readyLooks {
    check(FinamiDesignPolicy.currentDesign(key) == key, "idempotent " + key)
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
var fresh = AppearancePreferences(); fresh.selectStudioLayout("Finami Accent")
check(fresh.finamiLayout == "list" && fresh.modernCompactSpacing == true && fresh.noCharts == false && fresh.designChart("categories") == "Donut" && fresh.designChart("periods") == "Bar Chart", "compact defaults")
var accountAppearance = AppearancePreferences()
accountAppearance.hideAmounts = true
accountAppearance.selectHomeAccountTemplate("physical")
accountAppearance.selectHomeAccountRight("count")
let restoredAccountAppearance = try JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(accountAppearance))
check(restoredAccountAppearance.homeAccountLayout == "physical" && restoredAccountAppearance.homeAccountRight == "count" && restoredAccountAppearance.finamiLayout == "cards" && restoredAccountAppearance.hideAmounts == true, "account template and right survive coding without privacy change")
check(fresh.finamiInterfaceSpacing == 11, "compact spacing"); fresh.modernCompactSpacing = false; check(fresh.finamiInterfaceSpacing == 15, "comfortable spacing")
// B133: a removed style with its own settings becomes a look without touching privacy or account options.
for name in FinamiDesignPolicy.readyLooks {
    var p = AppearancePreferences()
    p.selectStudioLayout(name); p.design = "Studio Atlas"
    p.designAccent = "emerald"; p.designRadius = 0; p.cardTemplate = "Minimal"; p.font = "rounded"; p.mode = "light"
    p.hideAmounts = true; p.accountsHideOwn = true; p.accountsHideCredit = true; p.noCharts = true
    p.collapsedDashboard = ["ownFunds"]; p.designHiddenSubscriptions = ["private"]; p.homeAccountFields = ["own"]
    p.individualCardStyles = ["personal":"original"]; p.operationsFilter = "expense"; p.designUpcomingFields = ["date"]
    let snapshot = p.finamiStyleSnapshot
    p.adoptLook(name)
    check(p.design == name && p.theme == "Preset" && p.designRadius == nil && p.cardTemplate == "За дизайном" && p.designAccent == "emerald" && p.font == "rounded" && p.mode == "light", "B133 only the shape of the removed style goes " + name)
    check(p.hideAmounts == true && p.accountsHideOwn == true && p.accountsHideCredit == true && p.noCharts == true && p.collapsedDashboard == ["ownFunds"] && p.designHiddenSubscriptions == ["private"] && p.homeAccountFields == ["own"] && p.individualCardStyles == ["personal":"original"] && p.operationsFilter == "expense" && p.designUpcomingFields == ["date"], "B133 privacy and personal data settings " + name)
    for component in ["editor", "subscriptions", "calendar", "installments", "operations"] {
        check(FinamiDesignPolicy.validatedStyle(p.designStyle(for: component), component: component) != nil, "B139 component " + name + " " + component)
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
assert "designEditorKeyboard" not in g and "designEditorHaptics" not in g
assert "FinamiDesignKeyboard(" not in r("Finora/FinamiOperations.swift") and "qa.editor.amount.system" in r("Finora/FinamiOperations.swift") and ".keyboardType(.decimalPad)" in r("Finora/FinamiOperations.swift")
# Remaining design options retain their switches.
for kept in ('designEditorConfirm', 'designEditorLastAccountEnabled', 'noCharts', '$0.font', 'FinamiHiddenAmountsView()'):
    assert kept in g, kept + ' has its switch in «Дизайн»'
assert '$0.adoptLook(target)' in r('Finora/FinamiDesignSystem.swift')
assert '.navigationBarTitleDisplayMode(.inline)' in r('Finora/FinamiTheme.swift')
assert 'testOnlyEightLooksAvailable' in r('UITests/FinamiUITests.swift')
assert '  push:' in r('.github/workflows/quick-compile.yml') and '  pull_request:' in r('.github/workflows/quick-compile.yml')
assert '  push:' not in r('.github/workflows/simulator.yml') and '  workflow_call:' in r('.github/workflows/simulator.yml')
for p in [*Path('Finora').glob('*.swift'), *Path('FinamiWidgets').glob('*.swift')]:
 for line in p.read_text().splitlines():
  assert '.formatted(date:' not in line, f'unlocalized date in {p}'
  if '.formatted(.dateTime' in line or '.formatted(.finamiDate' in line or '.formatted(Date.FormatStyle(' in line: assert re.search(r'\.locale\(Locale\(identifier:\s*"uk_UA"\)\)', line), f'unlocalized date in {p}'
print('PASS: gallery, compact navigation, manual CI and localized display routes')
settings=r('Finora/FinamiAccountCards.swift').split('struct FinamiHomeAccountsSettings:')[1].split('struct FinamiHomeAccountSettings:')[0]
assert settings.count('navigate: true)') == 2 and 'qa.home.accounts.settings.scroll' in settings
assert 'selectHomeAccountTemplate(value)' in settings and 'selectHomeAccountRight(value)' in settings and '.pickerStyle(.menu)' not in settings
ui=r('UITests/FinamiUITests.swift')
names=ui.split('func testOldDesignNamesOpenAccent()')[1].split('\n    }\n')[0]
assert all(f'"{key}"' in names for key in ('horizon','bento','ivoryLedger','wallet')) and names.count('qa.home.design.Finami Accent') == 2
account=ui.split('func testHomeAccountTemplateAndRightPersist()')[1].split('func testMoreReselectReturnsToRoot()')[0]
assert 'qa.home.accounts.template.option.physical' in account and 'qa.home.accounts.right.option.count' in account and 'qa.home.accounts.right.cancel' in account and account.count('awaitValue(right, "Кількість операцій")') == 3 and account.count('awaitValue(template, "Банківська картка")') == 2
print('PASS: explicit account selection routes, cancellation, migration and persistence assertions')
menu=ui.split('private func openMenuRow(')[1].split('\n    }\n')[0]
assert 'app.scrollViews["qa.more.scroll"]' in menu and 'menu.buttons[identifier]' in menu and 'revealControl(row,' in menu and 'showsDock: true' in menu and 'row.tap()' in menu
assert 'awaitValue(group, "Згорнуто"' in menu and 'app.descendants' not in menu and 'app.swipeUp()' not in menu
assert r('Finora/FinamiLookMenu.swift').count('accessibilityIdentifier("qa.more.scroll")') == 1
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
h = read('Finora/FinamiLookHome.swift'); parts = read('Finora/FinamiLookParts.swift')
assert 'typeSize.isAccessibilitySize ? AnyLayout(VStackLayout' in h and 'fixedSize(horizontal: false, vertical: true)' in h and 'ViewThatFits(in: .horizontal)' in parts.split('struct FinamiLookPair<')[1].split('\n}\n')[0]
print('PASS: B134 rows and rings give way to large text')
reports = read('Finora/FinamiLookReports.swift')
assert 'if kind == .year { return .month }' in reports and 'categoryColor(at:' in reports
print('PASS: B134 a year by months and matching colours of categories')
PYTEST

python3 - <<'PYTEST'
from pathlib import Path
read=lambda p: Path(p).read_text()
queue=read('Finora/FinamiLookQueue.swift'); h=read('Finora/FinamiLookHome.swift'); t=read('UITests/FinamiUITests.swift')
routes=t.split('func testLookQueueRoutes()')[1].split('\n    }\n')[0]
for route in ('incoming','overdue','review'):
    assert f'return "{route}"' in queue and f'"{route}"' in routes, route
assert '"qa.look.attention." + id' in queue and 'let state = s.lookAttention()' in queue and 'let state = s.lookAttention(today)' in h
assert 's.change' not in queue.split('struct FinamiLookTaskPage')[1]
assert 'FinamiAntiBug' not in read('Finora/FinamiPaymentCore.swift') + read('Finora/FinamiStatementReconciliation.swift')
assert 'r.diagnosticStatus' in read('Finora/BankImport.swift')
assert 'finamiSafeProgressFraction(' in read('Finora/FinamiObligationViews.swift')
for f in ('FinamiTheme.swift','FinamiConceptViews.swift'):
    assert 'interfaceProfile(' in read('Finora/'+f), f
print('PASS: B138 action-center routes, independent core, shared presentation and UI coverage')
PYTEST

python3 - <<'PYTEST'
from pathlib import Path
r=lambda p: Path(p).read_text()
for name in ['FinamiReminderViews','FinamiObligationViews','FinamiCommitmentsView','FinamiCashFlowView','FinamiSettingsView','FinamiHealthView','AutomationView','FinamiUI']:
    assert 'FinamiScreenIntro(' in r('Finora/'+name+'.swift'), name
# «Ще», «Звіти», «Операції» and «Рахунки» start with their own content, without a title card.
for name in ['FinamiLookMenu','FinamiLookReports','FinamiLookAccountPages']: assert 'FinamiScreenIntro(' not in r('Finora/'+name+'.swift'), name
# 2026-12-09 · Operations A (owner-approved): the Studio page starts with the search instead of the «Журнал» card.
ops=r('Finora/FinamiOperations.swift')
# ChatGPT's journal (2026-12-21 merge): the filter button sits beside the search; the amount opens the number pad.
assert 'FinamiScreenIntro(' not in ops and 'searchField' in ops and 'openPad: {' in ops and 'amount = padDraft' in ops and 'qa.editor.date' in ops and 'date = draft; showing = false' in ops and 'qa.operations.inbox' in ops
assert 'typeSize.isAccessibilitySize' in r('Finora/FinamiLookReports.swift')
print('PASS: B139 shared page compositions and adaptive reports (source checks)')
PYTEST

python3 - <<'PYTEST'
from pathlib import Path
r=lambda name: Path('Finora/'+name+'.swift').read_text()
menu=r('FinamiLookMenu')
assert menu.count('"qa.reminders.open"') == 1 and 'case .reminders: ReminderList()' in menu and 'case .budgets: FinamiLookBudgets()' in menu and 'case .design: FinamiLookGallery()' in menu
assert 'count: typeSize.isAccessibilitySize ?' in menu and 'if typeSize.isAccessibilitySize {' in menu
amount=r('FinamiModernComponents')
assert 'struct FinamiAdaptiveAmountLine' in amount and 'ViewThatFits(in: .horizontal)' in amount and 'private var stacked' in amount
commit=r('FinamiCommitmentsView')
assert commit.count('CalendarView()') == 1 and 'CalendarView().environment(\\.finamiMask, masked)' in commit
assert commit.count('FinamiAdaptiveAmountLine(') == 2
rem=r('FinamiReminderViews')
assert 'DisclosureGroup("Вимкнені та минулі' in rem and 'Дозвіл на сповіщення є' in rem
assert 's.setFocusAccount($0)' in r('FinamiLookReports') and 'finamiIsCurrentPeriod(' in r('FinamiLookReports')
assert 'typeSize.isAccessibilitySize' in r('FinamiLookOperations') and 'dynamicTypeSize >= .xxLarge' in r('FinamiOperations')
print('PASS: B140 responsive controls, planned budget, calendar privacy, reminder archive and design selection (source checks)')
PYTEST
