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
let sections = h.sections(["🚕 Таксі", "☕ Кава", "🚗 Транспорт", "🚕 Таксі", "Власна категорія"], parents: [:])
check(sections.map(\.name) == ["Транспорт", "Їжа та напої", "Власна категорія"], "ordered section names")
check(sections[0].categories == ["🚕 Таксі", "🚗 Транспорт"], "exact existing categories without implicit group selection")
check(sections.flatMap(\.categories).count == 4, "each existing identity occurs once")
check(h.sections([], parents: [:]).isEmpty, "empty category list")
check(h.sections(["☕ Кава"], parents: ["☕ Кава":"Робота"])[0].name == "Робота", "explicit grouping in picker")
let totals: [String: Int64] = ["🚕 Таксі": 12345, "⛽ Паливо": -345, "☕ Кава": 500, "Власна категорія": 1]
let report = h.reportGroups(totals, parents: [:])!
check(report.first?.name == "Транспорт" && report.first?.amount == 12000, "group sums signed leaf totals")
check(report.reduce(0) { $0 + $1.amount } == totals.values.reduce(0,+), "group totals preserve cents")
check(report.flatMap(\.categories).count == totals.count, "all leaf categories represented exactly once")
check(h.reportGroups(["Таксі": Int64.max, "Паливо": 1], parents: [:]) == nil, "overflow rejected safely")
check(h.reportGroups([:], parents: [:])?.isEmpty == true, "empty group report")
check(h.reportGroups(["Кава": 100], parents: ["Кава": "Робота"])?.first?.name == "Робота", "user grouping respected")
SWIFT
swiftc -warnings-as-errors "$tmp/Hierarchy.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
