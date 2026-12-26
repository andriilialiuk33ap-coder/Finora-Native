#!/usr/bin/env bash
# 2026-12-10: the settings of the stored blocks («Блоки головної» of the global search). What the new Home draws is in
# check-look.sh. Reordering «Блоки головної» while a retired block is left out of the list keeps every block.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^enum DashboardKind:/,/^extension DashboardKind/p' Finora/IzanamiFeatures.swift | sed '$d'; sed -n '/^enum DashboardSize:/,/^struct DashboardSettings:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); print("PASS: " + label) }
// Reordering the list that leaves «Загальний баланс» out.
let stored = DashboardItem.defaults
let shown = stored.filter { !DashboardItem.retiredOnStudio.contains($0.kind) }.map(\.id)
var order = shown; order.swapAt(0, 1)
let moved = DashboardItem.reordering(stored, shown: shown, to: order)
check(moved.count == stored.count && Set(moved.map(\.id)) == Set(stored.map(\.id)), "reordering keeps every block")
check(moved.filter { shown.contains($0.id) }.map(\.id) == order, "shown blocks take the new order")
let balanceIndex = stored.firstIndex { $0.kind == .balance }!
check(moved[balanceIndex].kind == .balance, "the retired block keeps its place")
check(DashboardItem.reordering(stored, shown: shown, to: Array(order.dropLast())).map(\.id) == stored.map(\.id), "a short order changes nothing")
check(DashboardItem.reordering(stored, shown: shown, to: Array(order.dropLast()) + [order[0]]).map(\.id) == stored.map(\.id), "a duplicated id changes nothing")
check(DashboardItem.reordering(stored, shown: ["missing"], to: ["missing"]).map(\.id) == stored.map(\.id), "an unknown id changes nothing")
let kinds: [DashboardKind] = [.ownFunds, .recent, .paymentCalendar, .reminders, .accounts, .budget, .forecast, .cashflow]
let original = kinds.map { DashboardItem(kind: $0, enabled: true, size: .medium) }
let ids = original.map(\.id)
let reorderedHome = DashboardItem.reordering(original, shown: ids, to: Array(ids.reversed()))
let restored = try JSONDecoder().decode([DashboardItem].self, from: JSONEncoder().encode(reorderedHome))
check(restored.map(\.id) == Array(ids.reversed()), "the saved order survives a reload")
SWIFT
swiftc "$tmp/Models.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"

python3 - <<'PY'
from pathlib import Path
features = Path('Finora/IzanamiFeatures.swift').read_text()
settings = features.split('struct DashboardSettings: View {')[1].split('\n}\n')[0]
helper = features.split('func setDashboardBlock(')[1].split('\n    }\n')[0]
assert 'setShown(item.id, v)' in settings and 's.setDashboardBlock(id, shown: value, clearCollapsed: value)' in settings and 'DashboardItem.reordering(' in settings
assert 'preferences.collapsedDashboard = ids.filter' in helper
print('PASS: switching a block on clears its collapsed mark in the same write')
calendar = Path('Finora/FinamiIntelligence.swift').read_text()
assert calendar.index('Text("Прострочено: \\(overdue.count)")') < calendar.index('"Немає платежів на цей день"')
print('PASS: overdue payments come before the chosen day')
home = Path('Finora/FinamiLookHome.swift').read_text()
hidden = home.split('private func isHidden(')[1].split('\n    }\n')[0]
assert '$0.hideAmounts == true' in hidden and home.count('isHidden([') >= 12
print('PASS: the eye of a stored block still hides the same sum on the new Home')
PY
