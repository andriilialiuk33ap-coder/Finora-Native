#!/usr/bin/env bash
# 2026-12-17 (owner): the number pad on «Звірити баланс» could not be closed. A tap outside the edited field and a
# «Готово» bar close the keyboard everywhere. UIKit does not compile here, so this checks the source; the behaviour
# itself is checked by the UI test testNumberPadKeyboardCloses on a simulator.
# 2026-12-21 (build 143): on iOS 26 SwiftUI already holds an empty accessory view in its fields, so the UIKit bar was
# never added. «Готово» is now a keyboard toolbar of the shared page.
set -euo pipefail
cd "$(dirname "$0")/.."
f=Finora/FinamiKeyboardDismiss.swift
fail() { echo "FAIL: $1"; exit 1; }
grep -q '\.finamiKeyboardDismissal()' Finora/Finora.swift || fail "Root does not install the keyboard closing"
[ "$(grep -c 'finamiKeyboardDismissal()' Finora/*.swift | awk -F: '{s+=$2} END {print s}')" -eq 2 ] || fail "installed more than once or defined twice"
grep -q 'cancelsTouchesInView = false' "$f" || fail "the tap would take the touch from the button under it"
grep -q 'shouldRecognizeSimultaneouslyWith' "$f" || fail "the tap must not block scrolling or other gestures"
for t in numberPad decimalPad phonePad asciiCapableNumberPad; do grep -q "\.$t" "$f" || fail "no «Готово» for $t"; done
if grep -v '^ *//' "$f" | grep -q 'inputAccessoryView'; then fail "SwiftUI owns the accessory view of its fields"; fi
grep -q 'ToolbarItemGroup(placement: .keyboard)' "$f" || fail "no «Готово» above the number pad"
grep -q 'if visible && keyboard.numberPad' "$f" || fail "«Готово» must follow the number pad and only the page on screen"
# CI build 151: after the name field the number pad had no «Готово» for 18 s. The item comes a moment after the field.
grep -q 'field.reloadInputViews()' "$f" || fail "a keyboard that is already open must ask for its bar again"
grep -q '\.finamiNumberPadDone()' Finora/FinamiTheme.swift || fail "the shared page does not add «Готово»"
[ "$(grep -v '^ *//' Finora/*.swift | grep -c 'finamiNumberPadDone()\|placement: *\.keyboard')" -eq 3 ] || fail "«Готово» would be shown twice"
# FinamiList and FinamiForm sit inside a page. With finamiPage() of their own, one screen would add «Готово» twice.
if grep -v 'func finamiPage()' Finora/*.swift | grep 'finamiPage()' | grep -v 'finamiPage()\.navigationTitle('; then fail "finamiPage() belongs to a screen with a title, once"; fi
# Every screen with a number pad uses the shared page. An alert closes the keyboard with its own buttons.
for page in $(grep -lE '\.(numberPad|decimalPad)' Finora/*.swift | grep -v FinamiKeyboardDismiss); do
  grep -q 'finamiPage()' "$page" || fail "$page has a number pad outside the shared page"
done
grep -q 'current is UITextField || current is UITextView' "$f" || fail "a tap in a text field would close its own keyboard"
grep -q 'if editing === view' "$f" || fail "a field focused by the tapped button would lose its keyboard"
grep -q 'qa.keyboard.done' "$f" || fail "the bar has no identifier for the UI test"
grep -q 'func testNumberPadKeyboardCloses()' UITests/FinamiUITests.swift || fail "no UI test"
grep -qF '"testNumberPadKeyboardCloses":"--finami-qa-design-fixture"' UITests/FinamiUITests.swift || fail "keyboard test needs the QA credit card"
if command -v swiftc >/dev/null; then swiftc -parse "$f" UITests/FinamiUITests.swift; fi
echo "PASS: keyboard closing (source checks)"
