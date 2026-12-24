#!/usr/bin/env bash
# 2026-12-23 (owner, І1): every account has a small card with a pattern of its own. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
typealias Mark = FinamiCardMark
let own = Mark(tint: .violet, pattern: .dots)
check(own.stored == "violet.dots" && Mark.resolve(stored: own.stored, id: "a", credit: false) == own, "a chosen card is stored by name and read back")
check(Mark.Tint.allCases.allSatisfy { tint in Mark.Pattern.allCases.allSatisfy { Mark.resolve(stored: Mark(tint: tint, pattern: $0).stored, id: "x", credit: true) == Mark(tint: tint, pattern: $0) } }, "every pair can be stored")
let fresh = Mark.resolve(stored: nil, id: "a", credit: false)
check(fresh.tint == .auto && fresh == Mark.resolve(stored: nil, id: "a", credit: false), "without a choice the colour is the bank's and the pattern never jumps")
check(Mark.resolve(stored: nil, id: "a", credit: true) == Mark(tint: .auto, pattern: .rings), "a credit card has rings")
check(Set((0..<30).map { Mark.resolve(stored: nil, id: "account-\($0)", credit: false).pattern }) == [.wave, .stripes, .dots], "other cards differ from each other, rings stay for credit")
check(Mark.resolve(stored: "neon.wave", id: "a", credit: false) == Mark(tint: .auto, pattern: .wave) && Mark.resolve(stored: "blue.stars", id: "a", credit: false) == Mark(tint: .blue, pattern: fresh.pattern), "a name of a newer version falls back only in its unknown part")
for broken in ["", ".", "blue", "blue.wave.x"] { _ = Mark.resolve(stored: broken, id: "", credit: false) }
check(Mark.resolve(stored: "", id: "a", credit: false) == fresh, "a broken name is the usual card")
let colours = Mark.Tint.allCases.compactMap(\.colours)
check(colours.count == Mark.Tint.allCases.count - 1 && Set(colours.map(\.base)).count == colours.count && colours.allSatisfy { $0.base != $0.light }, "every colour is different and its pattern can be seen")
check(Set(Mark.Tint.allCases.map(\.title)).count == Mark.Tint.allCases.count && Set(Mark.Pattern.allCases.map(\.title)).count == Mark.Pattern.allCases.count, "VoiceOver names every choice")
let old = try JSONDecoder().decode(AccountCardOptions.self, from: Data(#"{"style":"premium"}"#.utf8))
check(old.mark == nil && old.style == "premium", "an older backup opens")
SWIFT
sed -n '/^struct AccountCardOptions:/,/^}/p' Finora/Domain/Ledger/LedgerModels.swift > "$tmp/Options.swift"
{ echo 'import Foundation'; cat "$tmp/Options.swift"; } > "$tmp/AccountCardOptions.swift"; rm "$tmp/Options.swift"
swiftc -swift-version 5 "$tmp/main.swift" "$tmp/AccountCardOptions.swift" Finora/FinamiCardMark.swift -o "$tmp/check"
"$tmp/check"
