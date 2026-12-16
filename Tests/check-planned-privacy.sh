#!/usr/bin/env bash
# 2026-12-16 (ChatGPT, 16.12): «Заплановано» on a visible account showed the sum of a planned transfer to a hidden account,
# while the history hid it. The sum is now hidden when one of the planned operations is. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
# Only the policy: the rest of the file needs the history screen's types.
sed -n '/^struct FinamiPrivacyPolicy/,/^}/p' Finora/FinamiHistoryQuery.swift > "$tmp/Policy.swift"
# The Store itself needs SwiftUI. Its one line that shows the sum must ask the policy about the planned operations.
grep -q 'privacyPolicy.masksPlanned(planned.operations)' Finora/FinamiStore.swift || { echo "FAIL: plannedText does not check planned operations"; exit 1; }
grep -q 'operations: later)' Finora/FinamiStore.swift && grep -q 'operations: operations)' Finora/FinamiStore.swift \
  || { echo "FAIL: planned operations are not kept with the sum"; exit 1; }
echo "PASS: the planned sum asks the privacy of its operations"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
let later = Date().addingTimeInterval(3 * 86_400)
let toHidden = Operation(id: "t1", kind: .transfer, amount: 50_000, date: later, account: "card", destination: "safe")
let fromHidden = Operation(id: "t2", kind: .transfer, amount: 50_000, date: later, account: "safe", destination: "card")
let rent = Operation(id: "e1", kind: .expense, amount: 50_000, date: later, account: "card")
let subscription = Operation(id: "e2", kind: .expense, amount: 19_900, date: later, account: "card")
func policy(global: Bool = false, accounts: Set<String> = ["safe"], operations: Set<String> = []) -> FinamiPrivacyPolicy {
    FinamiPrivacyPolicy(global: global, maskedAccounts: accounts, maskedOperations: operations, hiddenSubscriptions: !operations.isEmpty)
}
check(policy().masksPlanned([toHidden]), "a planned transfer to a hidden account hides the sum")
check(policy().masksPlanned([rent, fromHidden]), "a planned transfer from a hidden account hides the sum, also among others")
check(!policy().masksPlanned([rent]), "an ordinary planned expense of a visible account keeps its sum")
check(!policy(accounts: []).masksPlanned([toHidden]), "a transfer between visible accounts keeps its sum")
check(policy(operations: ["e2"]).masksPlanned([rent, subscription]), "a payment of a hidden subscription hides the sum")
check(policy(global: true, accounts: []).masksPlanned([]), "the global switch hides it")
check(!policy().masksPlanned([]), "nothing planned hides nothing")
print("PASS: planned privacy")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift "$tmp/Policy.swift" "$tmp/main.swift" -o "$tmp/planned"
"$tmp/planned"
