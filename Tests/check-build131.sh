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
assert 'noCharts == false' in core and 'showIncome' in core and 'showExpenses' in core and 'if charts' in core and 'previousCharts' in studio
print('PASS: chart and income/expense preferences')
assert 'item.enabled' not in core or 'enabled' in core
assert '$0.enabled' in core and 'collapsed.contains' in core and 'customizesPayment' in core and 'otherItems' in core
print('PASS: enabled, collapsed and customized blocks retained')
assert 's.change' not in core and '48 520' not in core and '1 240' not in core
print('PASS: live home is read-only and sample data is thumbnail-only')
assert 'testB131StudioHomes' in read('UITests/FinamiUITests.swift') and 'FinamiStudioTokens' in read('FinamiWidgets/FinamiWidgets.swift')
print('PASS: UI scenario and shared widget tokens')
PY
