#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Build 126: the designs start over with the owner's eight references. Original stays the default and unchanged.
for name in "Grid Precision" "Ledger Compact" "Titanium Mono" "Studio Crisp" "Crimson Pulse" "Aurora Surface" "Bento Analytics" "Bank Classic"; do
  for file in Finora/FinamiUI.swift Finora/FinamiDesignPolicy.swift Finora/FinamiQAFixtures.swift FinamiWidgets/FinamiWidgets.swift; do
    grep -q "\"$name\"" "$file" || { echo "FAIL: $name is missing in $file"; exit 1; }
  done
done
grep -q 'row(FinamiDesign.clarity)' Finora/FinamiApprovedDesignStudio.swift && grep -q 'row(FinamiDesign.financeStudio)' Finora/FinamiApprovedDesignStudio.swift || { echo "FAIL: only new Studio series"; exit 1; }
if grep -nE 'row\(FinamiDesign\.(structured|expressive|flow|modules|others|primary)\)' Finora/FinamiApprovedDesignStudio.swift; then exit 1; fi
grep -q 'FinamiReferenceHome(design: design, items: items)' Finora/FinamiSignatureHomes.swift || { echo "FAIL: the new designs have their home"; exit 1; }
grep -q 'if design.isReference { referenceDock(palette) }' Finora/FinamiFusionCrystal.swift || { echo "FAIL: the new designs have their tab bar"; exit 1; }

# B132 explicitly retires all earlier user-selectable designs. Legacy QA is DEBUG-only.
grep -q 'if isStudio { return nil }' Finora/FinamiDesignSystem.swift || exit 1
grep -q 'store.adoptNewDesignIfRetired()' Finora/Finora.swift || exit 1
grep -qF 'arguments.contains("--finami-qa") && !arguments.contains("--finami-qa-adopt")' Finora/FinamiDesignSystem.swift || { echo "FAIL: only QA can retain retired designs"; exit 1; }
grep -qF '#if DEBUG && targetEnvironment(simulator)' Finora/FinamiDesignSystem.swift || { echo "FAIL: QA exception must not ship"; exit 1; }
grep -qF 'app.launchArguments = ["--finami-qa", "--finami-qa-keep-retired-design"]' UITests/FinamiUITests.swift || { echo "FAIL: wallet relaunch must retain the old layout without resetting the fixture"; exit 1; }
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
assert 'bar.frame.maxY' in viewport and 'max(frame.minY, bar.frame.maxY, window.minY) + 8' in viewport, 'top must exclude navigation'
assert 'bottom = min(bottom, dock.frame.minY - 8)' in viewport and 'bottom = min(bottom, keyboard.frame.minY - 8)' in viewport, 'bottom must exclude dock and keyboard'
assert 'showsDock: root' in appearance, 'appearance root must exclude the dock'
assert re.search(r'if\s+!row\.isNull\s*&&\s*!row\.isInfinite\s*&&\s*!row\.isEmpty\s*&&\s*row\.minY\s*>=\s*top\s*&&\s*row\.maxY\s*<=\s*bottom[^{}]*\{\s*if\s+!requiresHit\s*\|\|\s*element\.isHittable\s*\{\s*return\s*\}\s*\}', viewport), 'appearance rows must be fully visible before hit check'
print('PASS: appearance geometry precedes mandatory hit check, outside navigation, dock and keyboard')
PYTHON
grep -qF 'p.selectStudioLayout(target, keepSimple: true)' Finora/FinamiDesignSystem.swift || exit 1

# A design is only presentation: totals are hidden with every other total, bars and shares only for shown amounts.
file=Finora/FinamiReferenceHomes.swift
grep -q 'private var masked: Bool { s.privacyPolicy.masksAggregates }' "$file" || { echo "FAIL: the new homes show hidden totals"; exit 1; }
grep -qE 'operationAmountsMasked' "$file" && grep -q 'paymentMasked' "$file" && grep -q 'figure.hidden' "$file" \
  || { echo "FAIL: the new homes ignore hidden operations, payments or accounts"; exit 1; }
if grep -nE '\.change(Appearance)?\(|db\.operations\.(append|remove)|\.save\(' "$file"; then
  echo "FAIL: a home screen of a design never writes data"; exit 1
fi
# Bank Classic shows only the last four digits that Finami stores.
if grep -nE 'cardNumber|fullNumber|pan\b' "$file"; then echo "FAIL: a card shows only its last four digits"; exit 1; fi
echo "PASS: eight designs of the references, legacy fixtures preserved, old gallery retired, privacy unchanged"
