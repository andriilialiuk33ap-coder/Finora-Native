#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Historical fixture is retained for compatibility; never offered by the B132 gallery.
grep -q 'case testMain = "Test Main"' Finora/FinamiUI.swift || { echo "FAIL: the test of the main design is missing"; exit 1; }
grep -q 'var design: String? = nil' Finora/IzanamiFeatures.swift || { echo "FAIL: nobody gets a design chosen for them"; exit 1; }
grep -q 'preferences.design ?? "Dark Classic"' Finora/FinamiTheme.swift || { echo "FAIL: without a choice the app keeps Original"; exit 1; }
if grep -rn '"Test Main"' Finora --include='*.swift' | grep -vE '^Finora/(FinamiUI|FinamiDesignPolicy|FinamiQAFixtures)\.swift:'; then
  echo "FAIL: only the design, its policy and the QA fixture name the test design"; exit 1
fi
# Build 126: the designs start over (check-build126.sh). The test design is not offered in the gallery any more.
if grep -q 'row(\[\.testMain\])' Finora/FinamiApprovedDesignStudio.swift; then echo "FAIL: the test design is not offered any more"; exit 1; fi
for file in Finora/FinamiDesignPolicy.swift Finora/FinamiQAFixtures.swift FinamiWidgets/FinamiWidgets.swift; do
  grep -q '"Test Main"' "$file" || { echo "FAIL: Test Main is missing in $file"; exit 1; }
done
# Its own home was removed; a stored "Test Main" shows the nearest Studio home (check-build126.sh).
if [ -e Finora/FinamiClearHome.swift ]; then echo "FAIL: the retired test home is back"; exit 1; fi
echo "PASS: historical test design decodes, is never selectable and opens a Studio home"
