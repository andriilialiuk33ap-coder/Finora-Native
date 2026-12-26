#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# 2026-12-26: the drawings of every earlier design were removed. A stored name is mapped once, at the start (check-one-look.sh).
grep -q 'store.adoptNewDesignIfRetired()' Finora/Finora.swift || exit 1
grep -qF 'static func shown(_ name: String?) -> FinamiDesign { FinamiDesign(rawValue: FinamiDesignPolicy.currentDesign(name)) ?? .finamiAccent }' Finora/FinamiDesignSystem.swift || { echo "FAIL: a removed name must open Акцент"; exit 1; }
# B131 splits the geometry guard from the hit-point query so off-screen lazy rows
# never ask XCTest to resolve a hit point. Verify both parts and the appearance
# caller's mandatory hit check, rather than the old single expression.
python3 - <<'PYTHON'
from pathlib import Path
import re
source = Path('UITests/FinamiUITests.swift').read_text()
appearance = source.split('private func revealAppearanceControl(', 1)[1].split('private func revealEditorControl(', 1)[0]
viewport = source.split('private func revealControl(', 1)[1].split('func testAppearanceSheetsSelectionAndPersistence()', 1)[0]
signature = viewport.split('{', 1)[0]
assert 'requiresHit: Bool = true' in signature, 'hit check must be enabled by default'
assert 'revealControl(element,' in appearance and 'requiresHit:' not in appearance, 'appearance must use mandatory hit check'
assert 'visible(bar, ' in viewport and 'max(frame.minY, bar?.frame.maxY ?? 0, window.minY) + 8' in viewport, 'top must exclude navigation'
assert 'bottom = min(bottom, save.frame.minY - 16)' in viewport, 'bottom must exclude the bar with «Зберегти»'
assert 'bottom = min(bottom, dock.frame.minY - 8)' in viewport and 'bottom = min(bottom, keyboard.frame.minY - 8)' in viewport, 'bottom must exclude dock and keyboard'
assert 'showsDock: true' in appearance, 'appearance root must exclude the dock'
assert re.search(r'if\s+!row\.isNull\s*&&\s*!row\.isInfinite\s*&&\s*!row\.isEmpty\s*&&\s*row\.minY\s*>=\s*top\s*&&\s*row\.maxY\s*<=\s*bottom[^{}]*\{\s*if\s+!requiresHit\s*\|\|\s*element\.isHittable\s*\{\s*return\s*\}\s*\}', viewport), 'appearance rows must be fully visible before hit check'
print('PASS: appearance geometry precedes mandatory hit check, outside navigation, dock and keyboard')
PYTHON
grep -qF '$0.adoptLook(target)' Finora/FinamiDesignSystem.swift || exit 1

echo "PASS: removed designs open the main look, the look changes and nothing else"
