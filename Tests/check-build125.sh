#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# «ТЕСТ ОСНОВНИЙ» is a test of the main design. It is in the gallery, but it is never the default.
grep -q 'case testMain = "Test Main"' Finora/FinamiUI.swift || { echo "FAIL: the test of the main design is missing"; exit 1; }
grep -q 'var design: String? = nil' Finora/IzanamiFeatures.swift || { echo "FAIL: nobody gets a design chosen for them"; exit 1; }
grep -q 'preferences.design ?? "Dark Classic"' Finora/FinamiTheme.swift || { echo "FAIL: without a choice the app keeps Original"; exit 1; }
if grep -rn '"Test Main"' Finora --include='*.swift' | grep -vE '^Finora/(FinamiUI|FinamiDesignPolicy|FinamiQAFixtures)\.swift:'; then
  echo "FAIL: only the design, its policy and the QA fixture name the test design"; exit 1
fi
grep -q 'row(\[\.testMain\])' Finora/FinamiApprovedDesignStudio.swift || { echo "FAIL: the test design has its own row in the gallery"; exit 1; }
grep -q '\$0 != \.testMain' Finora/FinamiUI.swift || { echo "FAIL: the test design is not one of the other designs"; exit 1; }
grep -q 'case .testMain: FinamiClearHome(items: items)' Finora/FinamiSignatureHomes.swift || { echo "FAIL: the test design has its own home"; exit 1; }
for file in Finora/FinamiDesignPolicy.swift Finora/FinamiQAFixtures.swift FinamiWidgets/FinamiWidgets.swift; do
  grep -q '"Test Main"' "$file" || { echo "FAIL: Test Main is missing in $file"; exit 1; }
done

# Its totals are hidden together with every other total, and a bar never shows a hidden amount.
grep -q 'private var masked: Bool { s.privacyPolicy.masksAggregates }' Finora/FinamiClearHome.swift || { echo "FAIL: the test design shows hidden totals"; exit 1; }
grep -q 'if !masked {' Finora/FinamiClearHome.swift || { echo "FAIL: the bar of the test design shows a hidden amount"; exit 1; }
echo "PASS: the test of the main design is in the gallery and is never the default"
