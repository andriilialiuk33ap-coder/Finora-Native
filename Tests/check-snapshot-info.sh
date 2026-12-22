#!/usr/bin/env bash
# Audit 22.12 (AI3-42, AI3-81): the recovery screen says what is in every copy, and a contract payment starts with the
# account that paid it before. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ label: String) { if ok { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let made = Date(timeIntervalSinceReferenceDate: 1_000_000)
func info(_ json: String) -> FinamiSnapshotInfo? { FinamiSnapshotInfo(Data(json.utf8), made: made) }
let full = info(#"{"accounts":[{"id":"a"},{"id":"b"}],"operations":[{"date":900000,"amount":5},{"date":950000},{"date":2000000}]}"#)
check(full?.operations == 3 && full?.accounts == 2, "operations and accounts are counted")
check(full?.last == Date(timeIntervalSinceReferenceDate: 950_000), "a planned operation is not the last one")
check(info(#"{"accounts":[],"operations":[]}"#) == FinamiSnapshotInfo(operations: 0, accounts: 0, last: nil), "an empty copy")
check(info("{\"accounts\":[") == nil && info("") == nil, "a damaged copy has no description")
check(info(#"{"accounts":[{"id":"a"}],"operations":[{"date":"x"}]}"#) == nil, "a damaged date is a damaged copy")
if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/FinamiSnapshotInfo.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
need() { grep -qF -- "$2" "Finora/$1" || { echo "FAIL: $1: $3"; exit 1; }; }
need FinamiRecoveryView.swift 'FinamiSnapshotInfo(' "the copies have no description"
need FinamiRecoveryView.swift 'FinamiBackupCrypto.open(' "an encrypted copy cannot be opened"
need FinamiObligationViews.swift 'saveBlocker' "an inactive «Зберегти» has no reason"
need FinamiObligationViews.swift 'usualAccount' "the payment starts with cash"
need AutomationView.swift 'Адресу скопійовано' "the copy button says nothing"
need FinamiReports.swift 'queueAnswer' "the queue buttons say nothing"
echo "PASS: the screens explain themselves"
