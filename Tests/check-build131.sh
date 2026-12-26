#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Preferences.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); print("PASS: " + label) }
let names = FinamiDesignPolicy.readyLooks
check(names.count == 8 && Set(names).count == 8, "eight unique looks")
check(FinamiStudioTokens.resolve("Dark Classic", dark: true) == nil && FinamiStudioTokens.shown("Dark Classic", dark: true) == FinamiStudioTokens.resolve("Finami Accent", dark: true), "a removed name takes the colours of Акцент")
for name in names {
    for dark in [false,true] {
        let t = FinamiStudioTokens.resolve(name, dark: dark)!
        check(t == FinamiStudioTokens.shown(name, dark: dark), "own colours " + name)
        let pairs = [(t.ink,t.background),(t.ink,t.surface),(t.muted,t.background),(t.muted,t.surface),(t.accent,t.surface),(t.accent,t.background),(t.onAccent,t.accent),(t.onSoft,t.soft)]
        check(pairs.allSatisfy { FinamiStudioTokens.contrast($0.0,$0.1) >= 4.5 }, "text contrast " + name + (dark ? " dark" : " light"))
    }
    var p = AppearancePreferences()
    p.design = names.first { $0 != name }!; p.hideAmounts = true; p.accountsHideOwn = true; p.designHiddenSubscriptions = ["private"]; p.operationsFilter = "expense"; p.designUpcomingFields = ["date"]
    let before = p.design!, old = p.finamiStyleSnapshot
    p.adoptLook(name)
    check(p.design == name, "chosen " + name)
    let decoded = try JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(p))
    check(decoded.design == name && decoded.hideAmounts == true && decoded.accountsHideOwn == true && decoded.designHiddenSubscriptions == ["private"] && decoded.operationsFilter == "expense" && decoded.designUpcomingFields == ["date"], "preference roundtrip " + name)
    p.restoreFinamiStyle(old)
    check(p.design == before && p.hideAmounts == true && p.accountsHideOwn == true && p.designHiddenSubscriptions == ["private"] && p.operationsFilter == "expense", "undo preserves privacy " + name)
}
SWIFT
swiftc -warnings-as-errors WidgetShared/FinamiStudioTokens.swift Finora/FinamiDesignPolicy.swift "$tmp/Preferences.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
read=lambda name: Path(name).read_text(encoding='utf-8')
home=read('Finora/FinamiLookHome.swift'); gallery=read('Finora/FinamiLookGallery.swift'); ui=read('Finora/FinamiUI.swift'); dock=read('Finora/FinamiFusionCrystal.swift'); parts=read('Finora/FinamiLookParts.swift')
for name in ('Accent','Premium','Hybrid','Night'):
    assert f'"Finami {name}"' in ui and f'"Finami GPT {name}"' in ui, name
assert 'FinamiHomeScreen()' in read('Finora/Finora.swift') and 'FinamiStudioTokens.shown(name, dark: scheme == .dark)' in read('FinamiWidgets/FinamiWidgets.swift')
print('PASS: eight looks, one home, and the widgets share its colours')
assert 's.privacyPolicy.masksBalanceTotals' in home and 's.paymentMasked(' in home and 'masked: hidden || s.accountMasked(account.id)' in home and 's.aggregatesMasked' in home
assert '?? "Недоступно"' in home and 'Store.needsRateText' in home
print('PASS: common privacy, and a sum that cannot be counted says so')
assert 'private var charts: Bool { s.db.preferences?.noCharts != true }' in home and 'if charts {' in home and 'charts && !ownHidden' in home and 'chooseLook(' in gallery
print('PASS: the switch of charts')
assert 'ForEach(layout.shown)' in home and 'layout.compact.contains(block)' in home and 'isHidden([.subscriptions], stored)' in home
print('PASS: chosen, small and masked blocks retained')
for write in ('s.perform(', 'd.operations', 'd.accounts', 'd.obligations', 'd.subscriptions', 'd.paidRecords'):
    assert write not in home, write
assert home.count('s.change {') == 1 and 'blocks[index].hideAmounts = card ? nil : true' in home and '48 520' not in home and '1 240' not in home
print('PASS: Home changes only its own look and eye, never the records; no sample data')
assert 'Усі блоки сховано. Натисни олівець' in home and 'qa.look.home.edit' in home and 'Записи та суми залишаться' in home
print('PASS: an empty Home says how to bring the blocks back, and that the records stay')
header=home.split('private var header: some View {')[1].split('var body: some View')[0]
assert 'FinamiHideAmountsButton()' in header and 'FinamiLookRound(symbol: "pencil")' in header
round_button=parts.split('struct FinamiLookRound: View {')[1].split('\n}\n')[0]
assert 'var side: CGFloat = 44' in round_button and '.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())' in round_button
bar=dock.split('private func studioDock(')[1].split('var body: some View')[0]
assert 'Circle().fill(look.filled.fill)' in bar and '.frame(width: 48, height: 48)' in bar and '.contentShape(Rectangle())' in bar and 'qa.concept.add' in bar
print('PASS: the buttons of the header and the «+» have explicit rendered hit surfaces')
ui_tests=read('UITests/FinamiUITests.swift')
scenario=ui_tests.split('func testLookAddButtonAndPrivacyEye()')[1].split('\n    }\n')[0]
assert 'add.frame.width, 43.5' in scenario and 'add.frame.height, 43.5' in scenario and 'waitHittable(add' in scenario and 'add.tap()' in scenario and 'qa.concept.add.manual' in scenario
assert 'qa.amounts.toggle' in scenario and scenario.count('XCTAssertFalse(sum.label.contains("приховано")') == 2 and 'XCTAssertTrue(sum.label.contains("приховано")' in scenario
print('PASS: hit target assertions, the actual quick action and the eye in a UI test')
assert 'qa.categories.scroll' in read('Finora/FinamiPlanningViews.swift') and 'qa.payment.scroll' in read('Finora/FinamiPayments.swift')
assert ui_tests.count('scrollID: "qa.categories.scroll", collection: true, showsDock: true, requiresHit: false') == 2
assert 'revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)' in ui_tests
assert 'XCTAssertTrue(confirm.isEnabled);confirm.tap()' in ui_tests and 'payment-operation-persisted' in ui_tests and 'category-persisted' in ui_tests
print('PASS: named viewport checks preserve payment and category persistence assertions')
viewport=ui_tests.split('private func revealControl(')[1].split('func testAppearanceSheetsSelectionAndPersistence')[0]
assert '!row.isNull && !row.isInfinite && !row.isEmpty' in viewport and 'if !requiresHit || element.isHittable' in viewport
print('PASS: viewport checks reject empty frames before requesting hit points')
PY
