#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Preferences.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); print("PASS: " + label) }
let names = FinamiStudioTokens.clarity + FinamiStudioTokens.finance
check(names.count == 8 && Set(names).count == 8, "eight unique studio identifiers")
check(FinamiStudioTokens.resolve("Dark Classic", dark: true) == nil, "legacy palette unchanged")
for name in names {
    check(FinamiDesignPolicy.profile(name) != nil, "style profile " + name)
    for dark in [false,true] {
        let t = FinamiStudioTokens.resolve(name, dark: dark)!
        let pairs = [(t.ink,t.background),(t.ink,t.surface),(t.muted,t.background),(t.muted,t.surface),(t.accent,t.surface),(t.accent,t.background),(t.onAccent,t.accent),(t.onSoft,t.soft)]
        check(pairs.allSatisfy { FinamiStudioTokens.contrast($0.0,$0.1) >= 4.5 }, "text contrast " + name + (dark ? " dark" : " light"))
    }
    var p = AppearancePreferences()
    p.design = "Dark Classic"; p.hideAmounts = true; p.accountsHideOwn = true; p.designHiddenSubscriptions = ["private"]; p.operationsFilter = "expense"; p.designUpcomingFields = ["date"]
    let old = p.finamiStyleSnapshot
    p.applyFinamiDesign(name)
    let decoded = try JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(p))
    check(decoded.design == name && decoded.hideAmounts == true && decoded.accountsHideOwn == true && decoded.designHiddenSubscriptions == ["private"] && decoded.operationsFilter == "expense" && decoded.designUpcomingFields == ["date"], "preference roundtrip " + name)
    p.restoreFinamiStyle(old)
    check(p.design == "Dark Classic" && p.hideAmounts == true && p.accountsHideOwn == true && p.designHiddenSubscriptions == ["private"] && p.operationsFilter == "expense", "undo preserves privacy " + name)
}
SWIFT
swiftc -warnings-as-errors WidgetShared/FinamiStudioTokens.swift Finora/FinamiDesignPolicy.swift "$tmp/Preferences.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
read=lambda name: Path(name).read_text()
home=read('Finora/FinamiStudioHomes.swift'); core=home.split('struct FinamiStudioThumbnail')[0]; studio=read('Finora/FinamiApprovedDesignStudio.swift'); ui=read('Finora/FinamiUI.swift'); routes=read('Finora/FinamiSignatureHomes.swift'); migration=read('Finora/FinamiDesignSystem.swift'); dock=read('Finora/FinamiFusionCrystal.swift')
for key in ('ivoryLedger','nordicSlate','metroGlass','inkBalance','studioOrbit','studioPulse','studioAtlas','studioPrism'):
    assert f'case .{key}:' in home and f'.{key}' in ui and f'"{key}"' in read('Finora/FinamiQAFixtures.swift')
assert 'FinamiStudioHome(' in routes and 'isStudio' in migration and 'studioDock' in dock
print('PASS: eight real home routes and legacy migration protection')
assert 's.privacyPolicy.masksAggregates' in core and 's.paymentMasked' in core and 'accountFigure(item, masked: hidden(.accounts))' in core and 'hidden(.recent)' in core and 'plan.isComplete' in core
print('PASS: common privacy and completeness guards')
assert 'noCharts == false' in core and 'showIncome' in core and 'showExpenses' in core and 'if charts' in core and 'p.selectStudioLayout(design.rawValue)' in studio
print('PASS: chart and income/expense preferences')
assert 'item.enabled' not in core or 'enabled' in core
assert '$0.enabled' in core and 'collapsed.contains' in core and 'customizesPayment' in core and 'otherItems' in core
print('PASS: enabled, collapsed and customized blocks retained')
assert 's.change' not in core and '48 520' not in core and '1 240' not in core
print('PASS: live home is read-only and sample data is thumbnail-only')
assert core.count('s.enableStudioIndicators()') == 1 and 'Button("Увімкнути основні показники") { s.enableStudioIndicators() }' in core
assert 'enableStudioIndicators()' not in core.split('var body: some View {')[-1]
store=read('Finora/FinamiStore.swift').split('func enableStudioIndicators()')[1].split('// BEGIN_BACKGROUND_SAVING')[0]
assert 'change { d in' in store and 'd.dashboard = blocks' in store and 'preferences.collapsedDashboard =' in store
assert 'd.preferences = preferences' in store and 'hideAmounts' not in store and 'd.operations' not in store and 'd.accounts' not in store
print('PASS: explicit studio configuration command preserves financial records and privacy settings')
assert 'testB131StudioHomes' in read('UITests/FinamiUITests.swift') and 'FinamiStudioTokens' in read('FinamiWidgets/FinamiWidgets.swift')
print('PASS: UI scenario and shared widget tokens')
ui_tests=read('UITests/FinamiUITests.swift')
header=core.split('private func headerButton(')[1].split('private var capitalValue')[0]
assert 'RoundedRectangle(cornerRadius: 12).fill(p.surface)' in header and '.frame(width: 46, height: 46)' in header and '.contentShape(Rectangle())' in header
# Both interfaces add from the round button in the middle of the dock; the header opens the accounts.
assert 'label: { headerButton("wallet.pass", p) }' in header and 'qa.studio.accounts.open' in header and 'headerButton("plus", p)' not in header
studio_dock=dock.split('private func studioDock(')[1].split('private var dock:')[0]
assert 'Circle().fill(design.isLook ? look.filled.fill : accent)' in studio_dock and '.frame(width: 48, height: 48)' in studio_dock and '.contentShape(Rectangle())' in studio_dock
assert 'qa.concept.add' in studio_dock and 'if design.isFinanceStudio {' not in studio_dock
print('PASS: studio add and accounts controls have explicit rendered hit surfaces')
scenario=ui_tests.split('func testB131StudioHomes()')[1].split('private var revealingText')[0]
assert 'add.frame.width, 43.5' in scenario and 'add.frame.height, 43.5' in scenario and 'add.isHittable' in scenario and 'add.tap()' in scenario and 'qa.concept.add.manual' in scenario
print('PASS: studio hit target assertions and actual quick-action opening retained')
assert 'qa.categories.scroll' in read('Finora/FinamiPlanningViews.swift') and 'qa.payment.scroll' in read('Finora/FinamiPayments.swift')
assert ui_tests.count('scrollID: "qa.categories.scroll", collection: true, showsDock: true, requiresHit: false') == 2
assert 'revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)' in ui_tests
assert 'XCTAssertTrue(confirm.isEnabled);confirm.tap()' in ui_tests and 'payment-operation-persisted' in ui_tests and 'category-persisted' in ui_tests
print('PASS: named viewport checks preserve payment and category persistence assertions')
viewport=ui_tests.split('private func revealControl(')[1].split('func testAppearanceSheetsSelectionAndPersistence')[0]
assert '!row.isNull && !row.isInfinite && !row.isEmpty' in viewport and 'if !requiresHit || element.isHittable' in viewport
print('PASS: viewport checks reject empty frames before requesting hit points')
PY
