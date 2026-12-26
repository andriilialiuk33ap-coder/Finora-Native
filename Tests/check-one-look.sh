#!/usr/bin/env bash
# 2026-12-26 (owner): the code of the old designs was deleted. This check keeps it out and proves that every stored old
# name still opens «Акцент» with nothing else changed.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Preferences.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); print("PASS: " + label) }
let removed = ["Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance", "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism",
               "Dark Classic", "Bank Classic", "Wallet Stack", "Bento Focus", "Horizon", "Daily Limit", "Test Main", "", "finami accent", "unknown"]
for name in removed {
    precondition(FinamiDesignPolicy.currentDesign(name) == "Finami Accent" && FinamiStudioTokens.resolve(name, dark: false) == nil, name)
    precondition(FinamiStudioTokens.shown(name, dark: true) == FinamiStudioTokens.resolve("Finami Accent", dark: true), name)
    var stored = AppearancePreferences()
    stored.design = name; stored.hideAmounts = true; stored.designHiddenSubscriptions = ["invented"]; stored.noCharts = true
    var read = try JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(stored))
    precondition(read.design == name, "a stored name is read as it is: " + name)
    read.adoptLook(FinamiDesignPolicy.currentDesign(read.design))
    precondition(read.design == "Finami Accent" && read.hideAmounts == true && read.designHiddenSubscriptions == ["invented"] && read.noCharts == true, name)
}
check(true, "every removed or unknown name opens Accent, privacy and charts stay")
for name in FinamiDesignPolicy.readyLooks { precondition(FinamiDesignPolicy.currentDesign(name) == name && FinamiStudioTokens.resolve(name, dark: true) != nil, name) }
check(FinamiDesignPolicy.readyLooks.count == 8, "the eight looks open as they are")
SWIFT
swiftc -swift-version 5 "$tmp/Preferences.swift" Finora/FinamiDesignPolicy.swift WidgetShared/FinamiStudioTokens.swift "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
python3 - <<'PY'
import re
from pathlib import Path
sources = {p.as_posix(): p.read_text(encoding='utf-8') for root in ('Finora', 'WidgetShared', 'FinamiWidgets') for p in Path(root).rglob('*.swift')}
assert len(sources) > 100 and 'Finora/FinamiStudioHomes.swift' not in sources
code = {name: re.sub(r'//[^\n]*', '', text) for name, text in sources.items()}
gone = ['usesNewLook', 'isStudio', 'FinamiStudioHome', 'finamiStudioHomeShown', 'plainForm', 'plainPeriod', 'legacyDesign', 'studioDesigns', 'activeDesigns',
        'applyStudioBlueprint', 'resetStudioAppearance', 'studioOthers', 'studioOrder', 'studioFactsAnchor', 'legacyMerchant', 'isOriginalNext',
        'FinamiPrivacyNotice', 'FinamiTimelineLoader', 'FinamiSignatureMenu', 'FinamiConceptDashboard', 'accountLayout']
for word in gone:
    found = [name for name, text in code.items() if re.search(r'\b' + word, text)]
    assert not found, (word, found)
assert not [name for name, text in code.items() if re.search(r'\b(struct|class|enum) Classic', text)]
print('PASS: no screens, branches or switches of the old designs')
names = ['Ivory Ledger', 'Nordic Slate', 'Metro Glass', 'Ink Balance', 'Studio Orbit', 'Studio Pulse', 'Studio Atlas', 'Studio Prism', 'Dark Classic', 'Bento Focus']
for name in names:
    # Fixtures store old names on purpose: the UI test opens them.
    found = [f for f, text in code.items() if '"' + name + '"' in text and not f.endswith('FinamiQAFixtures.swift')]
    assert not found, (name, found)
design = sources['Finora/FinamiUI.swift'].split('enum FinamiDesign: String')[1].split('var title: String')[0]
raw = re.findall(r'\w+ = "(Finami [^"]+)"', design)
assert len(raw) == 8 and len(set(raw)) == 8, raw
policy = sources['Finora/FinamiDesignPolicy.swift']
assert all('"' + name + '"' in policy for name in raw)
print('PASS: the design list is exactly the eight looks')
ui = Path('UITests/FinamiUITests.swift').read_text(encoding='utf-8')
assert 'func testOldDesignNamesOpenAccent()' in ui and not re.search(r'usesNewLook|func test(B131|Studio|Retired)', ui)
print('PASS: UI tests use the looks')
PY
