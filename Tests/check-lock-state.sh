#!/usr/bin/env bash
# Audit 22.12 (2): with the lock on, leaving Finami for a bank app removed the open editor and everything typed in it.
# The screens now stay below the lock. Without a cover above the sheets they are closed, as before: safety comes first.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
var failures = 0
func check(_ ok: Bool, _ label: String) { if ok { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
var s = FinamiLockState()
check(s.locked(enabled: true) && !s.keepsScreens(enabled: true), "after a start nothing is built below the lock")
check(!s.locked(enabled: false) && s.keepsScreens(enabled: false), "without the lock the screens are there")
s.opened()
check(!s.locked(enabled: true) && s.keepsScreens(enabled: true), "unlocked")
s.left(enabled: true, covered: true)
check(s.locked(enabled: true) && s.keepsScreens(enabled: true), "locked again: the editor stays below the cover")
check(s.asksOnReturn(enabled: true), "the first return asks for Face ID")
check(!s.asksOnReturn(enabled: true), "a refused Face ID does not ask again by itself")
s.left(enabled: true, covered: true)
check(s.keepsScreens(enabled: true) && s.asksOnReturn(enabled: true), "leaving while locked keeps the screens and asks once more")
s.opened()
check(!s.locked(enabled: true), "open again")
s.left(enabled: true, covered: false)
check(s.locked(enabled: true) && !s.keepsScreens(enabled: true), "no cover: the screens are closed")
s.left(enabled: true, covered: true)
check(!s.keepsScreens(enabled: true), "screens that were closed do not come back below a cover")
s = FinamiLockState(); s.left(enabled: true, covered: true)
check(!s.keepsScreens(enabled: true), "never opened: nothing is kept")
s = FinamiLockState(); s.left(enabled: false, covered: true)
check(!s.locked(enabled: false) && !s.asksOnReturn(enabled: false), "no lock: nothing happens")
s = FinamiLockState(); s.opened(); s.disabled()
check(s.locked(enabled: true), "switched off and on: it asks again")
if failures > 0 { fatalError("\(failures) checks failed") }
SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/FinamiLockState.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
# The screens are hidden and untouchable below the lock, and the cover does not go away on return.
grep -qF '.allowsHitTesting(!locked)' Finora/Finora.swift || { echo "FAIL: the screens below the lock can be touched"; exit 1; }
grep -qF '.accessibilityHidden(locked)' Finora/Finora.swift || { echo "FAIL: VoiceOver reads the screens below the lock"; exit 1; }
grep -qF 'guard covers[key]?.lock == nil else { return }' Finora/FinamiPrivacyShield.swift || { echo "FAIL: returning removes the lock"; exit 1; }
# The lock window keeps the action from the start, when scenePhase may still say background: the button would never work.
if grep -q 'phase != .background' Finora/Finora.swift; then echo "FAIL: unlocking depends on an old scenePhase"; exit 1; fi
echo "PASS: the lock covers the screens"
