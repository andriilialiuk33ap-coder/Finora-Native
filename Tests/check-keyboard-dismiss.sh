#!/usr/bin/env bash
# 2026-12-17 (owner): the number pad on «Звірити баланс» could not be closed. A tap outside the edited field and a
# «Готово» bar close the keyboard everywhere. UIKit does not compile here, so this checks the source; the behaviour
# itself is checked by the UI test testNumberPadKeyboardCloses on a simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
f=Finora/FinamiKeyboardDismiss.swift
fail() { echo "FAIL: $1"; exit 1; }
grep -q '\.finamiKeyboardDismissal()' Finora/Finora.swift || fail "Root does not install the keyboard closing"
[ "$(grep -c 'finamiKeyboardDismissal()' Finora/*.swift | awk -F: '{s+=$2} END {print s}')" -eq 2 ] || fail "installed more than once or defined twice"
grep -q 'cancelsTouchesInView = false' "$f" || fail "the tap would take the touch from the button under it"
grep -q 'shouldRecognizeSimultaneouslyWith' "$f" || fail "the tap must not block scrolling or other gestures"
for t in numberPad decimalPad phonePad asciiCapableNumberPad; do grep -q "\.$t" "$f" || fail "no «Готово» for $t"; done
grep -q 'field.inputAccessoryView == nil' "$f" || fail "an existing keyboard bar would be replaced"
grep -q 'current is UITextField || current is UITextView' "$f" || fail "a tap in a text field would close its own keyboard"
grep -q 'if editing === view' "$f" || fail "a field focused by the tapped button would lose its keyboard"
grep -q 'qa.keyboard.done' "$f" || fail "the bar has no identifier for the UI test"
grep -q 'func testNumberPadKeyboardCloses()' UITests/FinamiUITests.swift || fail "no UI test"
grep -qF '"testNumberPadKeyboardCloses":"--finami-qa-design-fixture"' UITests/FinamiUITests.swift || fail "keyboard test needs the QA credit card"
if command -v swiftc >/dev/null; then swiftc -parse "$f" UITests/FinamiUITests.swift; fi
echo "PASS: keyboard closing (source checks)"
