#!/usr/bin/env bash
# Audit 22.12 (6, 24, AI3-41): «Приховати суми» also covers the fields of the editors. The saved sum is not shown,
# an unchanged form keeps it, and an emptied field never becomes zero.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ label: String) { if ok { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
check(FinamiHiddenText.conceals(hidden: true, typing: false, text: "120,00"), "a saved sum is not shown")
check(FinamiHiddenText.conceals(hidden: true, typing: false, text: "0"), "a saved zero looks the same as any sum")
check(!FinamiHiddenText.conceals(hidden: true, typing: true, text: "5"), "the new number is seen while it is typed")
check(!FinamiHiddenText.conceals(hidden: true, typing: false, text: ""), "an empty field is an ordinary one")
check(!FinamiHiddenText.conceals(hidden: false, typing: false, text: "120,00"), "visible sums stay visible")
check(FinamiHiddenText.result(typed: "", saved: "120,00") == "120,00", "nothing typed: the saved sum stays")
check(FinamiHiddenText.result(typed: "  ", saved: "120,00") == "120,00", "spaces are nothing too")
check(FinamiHiddenText.result(typed: "0", saved: "120,00") == "0", "a typed zero is an answer")
check(FinamiHiddenText.result(typed: "75", saved: "120,00") == "75", "a new sum replaces the saved one")
if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/FinamiHiddenText.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
# Every field that opens with a saved sum says when it is hidden.
bad=0
need() { grep -F -- "$2" "Finora/$1" | grep -q 'hidden:' || { echo "FAIL: $1: $2 shows a saved sum"; bad=1; }; }
for name in limitText ownText usedText actualText opening; do need FinamiAccountViews.swift "text: \$$name,"; done
for name in target remainingText paid monthly; do need FinamiObligationViews.swift "text: \$$name,"; done
need BankImport.swift 'FinamiField(title, text: text, keyboard: .decimalPad, hidden: masked)'
grep -Fq 'if !masked && sums.unusual(' Finora/BankImport.swift
grep -Fq 'if !statementMasked, !s.paymentMasked(o.id)' Finora/BankImport.swift
grep -Fq 'if !masked {' Finora/BankImport.swift
need FinamiSubscriptionViews.swift 'FinamiField("Тариф"'
for name in workday weekend planned reserve amount; do need FinamiCashFlowView.swift "text: \$$name,"; done
for name in total remaining monthly; do need FinamiScan.swift "text: \$$name,"; done
need FinamiPayments.swift 'text: $chargedText,'
grep -F 'text:$exactReceived' Finora/FinamiOperations.swift | grep -qv 'hidden:' && { echo "FAIL: the received sum of an operation is shown"; bad=1; }
grep -qF 'value: amount)' Finora/FinamiOperations.swift && { echo "FAIL: the calculator shows the saved sum"; bad=1; }
grep -qF 'amount = !masked && limit(category) > 0 ? amountText(limit(category)) : ""' Finora/FinamiLookMoney.swift || { echo "FAIL: the budget alert opens with the saved limit"; bad=1; }
[ "$bad" = 0 ] || exit 1
echo "PASS: every editor covers its saved sums"
