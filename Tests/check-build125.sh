#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Nobody gets a design chosen for them: without a choice, or with a name that was removed, the app draws «Акцент».
grep -q 'var design: String? = nil' Finora/IzanamiFeatures.swift || { echo "FAIL: nobody gets a design chosen for them"; exit 1; }
grep -qF 'FinamiTheme(design: .shown(preferences.design), preferences: preferences)' Finora/FinamiTheme.swift || { echo "FAIL: the theme does not follow the stored name"; exit 1; }
grep -qF '?? "Finami Accent" }' Finora/FinamiDesignPolicy.swift || { echo "FAIL: without a choice the app opens Акцент"; exit 1; }
if grep -rn '"Test Main"' Finora WidgetShared FinamiWidgets --include='*.swift'; then echo "FAIL: the test design is back"; exit 1; fi
echo "PASS: no design is chosen for anybody, the test design is gone"
