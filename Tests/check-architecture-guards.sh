#!/usr/bin/env bash
# Guards for two rules that keep the app consistent:
# 1. Amount hiding is decided by the Store helpers (accountMasked, paymentMasked, operationAmountsMasked, privacyPolicy),
#    not by inline checks a new screen could get wrong. A deliberate exception carries "finami-privacy-allow".
# 2. Store caches name the revisions they were built from (FinamiStamped); none is reset by hand in didSet.
set -euo pipefail
cd "$(dirname "$0")/.."

if grep -rnE 'accounts\.first\(where: *\{ *\$0\.id *== *[^}]+\}\)\?\.hideAmounts *== *true' Finora --include='*.swift'; then
  echo "FAIL: use s.accountMasked(id) instead of reading hideAmounts of one account inline"; exit 1
fi
if grep -rnE 'designHiddenSubscriptions \?\? \[\]\)\.contains\(' Finora --include='*.swift' | grep -v 'finami-privacy-allow'; then
  echo "FAIL: use s.paymentMasked(id) for hidden subscriptions and payments"; exit 1
fi
echo "PASS: amount hiding goes through the Store privacy helpers"

if grep -nE '^\s*private var cached\w+\s*:' Finora/FinamiStore.swift | grep -v 'revision'; then
  echo "FAIL: a Store cache without revisions; use FinamiStamped"; exit 1
fi
if grep -nE '\bcached\w+ *= *nil\b|\b(historyCache|activityCache|reportCache|comparisonCache|dashboardMetricsCache)\.removeAll\(\)' Finora/FinamiStore.swift; then
  echo "FAIL: Store caches are invalidated by revisions, not by hand"; exit 1
fi
grep -q 'struct FinamiStamped<Value>' Finora/FinamiStamped.swift || { echo "FAIL: FinamiStamped missing"; exit 1; }
echo "PASS: Store caches are keyed by data revisions"
