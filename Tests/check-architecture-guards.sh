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

# A dialog with "presenting:" gives its record to the message too. Without the parameter Swift reports
# "unable to type-check this expression in reasonable time" in some other line of the same body.
python3 - <<'PY'
import re
from pathlib import Path
bad = []
for path in sorted(Path('Finora').rglob('*.swift')):
    text = path.read_text(encoding='utf-8')
    for match in re.finditer(r'\bpresenting:', text):
        tail = re.split(r'\.(?:confirmationDialog|alert)\(', text[match.end():], maxsplit=1)[0]
        message = re.search(r'\bmessage:\s*\{\s*', tail)
        if message and not re.match(r'\w+\s+in\b', tail[message.end():]):
            bad.append(f'{path}:{text.count(chr(10), 0, match.start()) + 1}')
if bad:
    raise SystemExit('FAIL: message of a presenting dialog needs a parameter: ' + ', '.join(bad))
PY
echo "PASS: dialogs with a record pass it to their message"

# Raw build logs need a sign-in; annotations do not. Every job that runs xcodebuild (simulator, UI tests, IPA) publishes its own errors.
python3 - <<'PY'
import re
from pathlib import Path
bad = []
for path in sorted(Path('.github/workflows').glob('*.yml')):
    jobs = path.read_text(encoding='utf-8').split('\njobs:\n', 1)[-1]
    for job in re.split(r'^(?=  [\w-]+:\n)', jobs, flags=re.M):
        if re.search(r'\bxcodebuild (?!-version)', job) and 'Publish failure details as annotations' not in job:
            bad.append(f'{path}: {job.split(":", 1)[0].strip()}')
if bad:
    raise SystemExit('FAIL: a job that compiles or tests does not publish its errors: ' + ', '.join(bad))
PY
echo "PASS: jobs that compile or test publish their errors"
