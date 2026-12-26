#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# A design is a theme of the whole app: every form, list and page gets its colours. A new screen has to use them too.
if grep -rnE '(^|[^A-Za-z0-9_.])(Form|List) ?[{(]' Finora --include='*.swift' | grep -v '^Finora/FinamiTheme.swift:'; then
  echo "FAIL: use FinamiForm and FinamiList, so the rows have the colours of the design"; exit 1
fi
if grep -rn '\.navigationTitle(' Finora --include='*.swift' | grep -v 'finamiPage()\.navigationTitle('; then
  echo "FAIL: every page has the background of the design: .finamiPage() before .navigationTitle"; exit 1
fi
grep -q 'environment(\\.finamiTheme, FinamiTheme.of(p))' Finora/IzanamiFeatures.swift || { echo "FAIL: the theme is set once for the whole app"; exit 1; }

# The files with an eye (FinamiNavigation and FinamiPolish have none since the old looks were deleted).
# An eye that cannot show amounts again must not do nothing: it opens the reasons and can show everything.
if grep -rnE '\.disabled\((s\.aggregatesMasked|aggregateMasked|blockMasked \|\| s\.privateAmounts|s\.privateAmounts \|\| \(block)' Finora --include='*.swift'; then
  echo "FAIL: an eye was switched off while amounts were hidden somewhere else"; exit 1
fi
for file in Finora/FinamiAccountCards.swift Finora/FinamiLookHome.swift Finora/FinamiCustomDashboardViews.swift Finora/FinamiSignatureHomes.swift; do
  grep -qE 'finamiHiddenAmounts\(|route = \.privacy' "$file" || { echo "FAIL: $file has an eye without the reasons"; exit 1; }
done
grep -q 'p.designHiddenSubscriptions = nil' Finora/FinamiHiddenAmounts.swift && grep -q 'p.reportsHiddenSections = nil' Finora/FinamiHiddenAmounts.swift \
  || { echo "FAIL: «Показати всі суми» has to clear every kind"; exit 1; }
echo "PASS: one theme on every page, and hidden amounts can always be shown again"
