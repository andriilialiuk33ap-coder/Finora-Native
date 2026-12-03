#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Build 126: the designs start over with the owner's eight references. Original stays the default and unchanged.
for name in "Grid Precision" "Ledger Compact" "Titanium Mono" "Studio Crisp" "Crimson Pulse" "Aurora Surface" "Bento Analytics" "Bank Classic"; do
  for file in Finora/FinamiUI.swift Finora/FinamiDesignPolicy.swift Finora/FinamiQAFixtures.swift FinamiWidgets/FinamiWidgets.swift; do
    grep -q "\"$name\"" "$file" || { echo "FAIL: $name is missing in $file"; exit 1; }
  done
done
grep -q 'row(FinamiDesign.structured)' Finora/FinamiApprovedDesignStudio.swift && grep -q 'row(FinamiDesign.expressive)' Finora/FinamiApprovedDesignStudio.swift \
  || { echo "FAIL: the gallery offers the two variants first"; exit 1; }
if grep -nE 'row\((FinamiDesign\.(flow|modules)|\[\.testMain\])\)' Finora/FinamiApprovedDesignStudio.swift; then
  echo "FAIL: the older designs are not offered any more"; exit 1
fi
grep -q 'static let others: \[Self\] = \[\.darkClassic\]' Finora/FinamiUI.swift || { echo "FAIL: only Original stays in its own section"; exit 1; }
grep -q 'FinamiReferenceHome(design: design, items: items)' Finora/FinamiSignatureHomes.swift || { echo "FAIL: the new designs have their home"; exit 1; }
grep -q 'if design.isReference { referenceDock(palette) }' Finora/FinamiFusionCrystal.swift || { echo "FAIL: the new designs have their tab bar"; exit 1; }

# Nobody gets a design chosen for them, and Original is never replaced.
grep -q 'var design: String? = nil' Finora/IzanamiFeatures.swift || { echo "FAIL: a new person keeps Original"; exit 1; }
grep -q 'preferences.design ?? "Dark Classic"' Finora/FinamiTheme.swift || { echo "FAIL: without a choice the app keeps Original"; exit 1; }
grep -q 'if self == .darkClassic || isReference { return nil }' Finora/FinamiDesignSystem.swift || { echo "FAIL: Original and the new designs are never replaced"; exit 1; }
grep -q 'store.adoptNewDesignIfRetired()' Finora/Finora.swift || { echo "FAIL: older designs are replaced after a successful start"; exit 1; }
grep -q 'arguments.contains("--finami-qa-concept") || arguments.contains("--finami-qa-keep-retired-design")' Finora/FinamiDesignSystem.swift \
  || { echo "FAIL: a QA launch that names a design keeps it"; exit 1; }
grep -qF 'arguments.contains("--finami-qa") && !arguments.contains("--finami-qa-adopt")' Finora/FinamiDesignSystem.swift || { echo "FAIL: only QA can retain retired designs"; exit 1; }
grep -qF '#if DEBUG && targetEnvironment(simulator)' Finora/FinamiDesignSystem.swift || { echo "FAIL: QA exception must not ship"; exit 1; }
grep -qF 'app.launchArguments = ["--finami-qa", "--finami-qa-keep-retired-design"]' UITests/FinamiUITests.swift || { echo "FAIL: wallet relaunch must retain the old layout without resetting the fixture"; exit 1; }
grep -qF 'row.minY >= top && row.maxY <= bottom && element.isHittable' UITests/FinamiUITests.swift || { echo "FAIL: appearance rows must not be tapped behind navigation"; exit 1; }
for kept in 'p.selectFinamiAccent(previousAccent)' 'p.mode = previousMode' 'p.font = previousFont'; do
  grep -qF "$kept" Finora/FinamiDesignSystem.swift || { echo "FAIL: the replacement keeps $kept"; exit 1; }
done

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
echo "PASS: eight designs of the references, Original kept, older designs replaced once, privacy unchanged"
