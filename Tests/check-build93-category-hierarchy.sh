#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
# Compile the real Foundation-only hierarchy helper, without SwiftUI dependencies.
printf 'import Foundation\n' > "$tmp/Hierarchy.swift"
sed -n '/^enum FinamiCategoryHierarchy {/,$p' Finora/FinamiCategoryCore.swift >> "$tmp/Hierarchy.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let h = FinamiCategoryHierarchy.self
func check(_ ok: Bool, _ label: String) { precondition(ok,label); print("PASS: " + label) }
check(h.group("🚕 Таксі", parents: [:]) == "Транспорт", "taxi")
check(h.group("🏎️ Таксі", parents: [:]) == "Транспорт", "custom emoji")
check(h.group("🎲 Підписка", parents: [:]) == "Підписки та сервіси", "subscription alias")
check(h.group("☕ Кава", parents: ["☕ Кава":"Робота"]) == "Робота", "explicit grouping")
check(h.group("Власна категорія", parents: [:]) == "Власна категорія", "custom category preserved")
check(h.groups(["🚕 Таксі","⛽ Паливо","☕ Кава"], parents: [:]) == ["Транспорт","Їжа та напої"], "unique ordered groups")
SWIFT
swiftc -warnings-as-errors "$tmp/Hierarchy.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
