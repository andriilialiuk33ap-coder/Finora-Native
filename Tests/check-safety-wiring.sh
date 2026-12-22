#!/usr/bin/env bash
# AI3-89: three deliberate breaks were not noticed by any test. The rules were tested, the places that call them were not.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
python3 - <<'PY'
import re
read = lambda name: open(name, encoding='utf-8').read().replace('\r\n', '\n')
def body(text, start):
    i = text.index(start); depth = 0
    for j in range(text.index('{', i), len(text)):
        depth += (text[j] == '{') - (text[j] == '}')
        if depth == 0: return text[i:j + 1]
store = read('Finora/FinamiStore.swift')
today = body(store, 'func todayBalance(')
assert re.search(r'let value = indexedLedger\.balanceUntil\(a, date: moment\)', today), 'FAIL: the balance of today counts planned operations'
assert '-0.001' in today and 'value: 1, to: day' in today, 'FAIL: the balance of today does not end today'
own = body(store, 'func ownFundsToday(')
assert 'todayBalance($1' in own and 'nativeBalance' not in own, 'FAIL: own funds count planned operations'
bridge = body(read('Finora/FinamiWidgetBridge.swift'), 'static func update(')
assert 'locked: locked, privateAmounts: store.privateAmounts, storageHealthy: store.storageHealthy, loading: store.loading' in bridge, 'FAIL: the widget ignores the lock or the privacy'
assert 'guard enabled, availability == .ready else { invalidate(url); return }' in bridge, 'FAIL: the widget keeps its sums'
root = read('Finora/Finora.swift')
assert 'enabled:widgetShare,locked:lockEnabled' in root, 'FAIL: the widget is not told about the lock'
print('PASS: the store and the widget use the tested rules')
PY
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
{ echo 'import Foundation'; sed -n '/^struct FinamiPrivacyPolicy/,/^}/p' Finora/FinamiHistoryQuery.swift; } > "$tmp/Policy.swift"
cat > "$tmp/main.swift" <<'SWIFT'
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
func policy(_ global: Bool = false, accounts: Set<String> = [], operations: Set<String> = [], subscriptions: Bool = false) -> FinamiPrivacyPolicy {
    FinamiPrivacyPolicy(global: global, maskedAccounts: accounts, maskedOperations: operations, hiddenSubscriptions: subscriptions)
}
check(policy(accounts: ["a"]).masksBalanceTotals, "a hidden account hides the total of balances")
check(policy(true).masksBalanceTotals, "so does the global switch")
check(!policy(operations: ["o"], subscriptions: true).masksBalanceTotals && !policy().masksBalanceTotals, "nothing else does")
check(policy(operations: ["o"]).masksAggregates && policy(subscriptions: true).masksAggregates, "sums of operations are hidden by both")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Policy.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
