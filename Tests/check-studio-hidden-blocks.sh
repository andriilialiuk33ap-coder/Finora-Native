#!/usr/bin/env bash
# 2026-12-10: a block switched off, collapsed or retired is not drawn on the Studio homes (owner's request),
# and reordering «Блоки головної» while a retired block is left out of the list keeps every block.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^enum DashboardKind:/,/^extension DashboardKind/p' Finora/IzanamiFeatures.swift | sed '$d'; sed -n '/^enum DashboardSize:/,/^struct DashboardSettings:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); print("PASS: " + label) }
let drawn: Set<DashboardKind> = [.ownFunds, .cashflow, .forecast, .budget, .accounts, .recent, .obligations, .review, .reminders, .attention]
var all = DashboardItem.defaults
func enable(_ kind: DashboardKind, _ on: Bool) { if let i = all.firstIndex(where: { $0.kind == kind }) { all[i].enabled = on } }
for kind in [DashboardKind.balance, .subscriptions, .categories, .paymentCalendar, .attention, .obligations] { enable(kind, true) }
let none = DashboardItem.studioOthers(all, collapsed: [], drawnByStudio: drawn, customized: { _ in false })
check(none.map(\.kind) == all.filter { $0.enabled && !drawn.contains($0.kind) && $0.kind != .balance }.map(\.kind), "others keep the stored order")
check(!none.contains { $0.kind == .balance }, "«Загальний баланс» is retired from the Studio homes")
check(none.contains { $0.kind == .subscriptions } && none.contains { $0.kind == .categories }, "enabled blocks the Studio home does not draw are handed on")
check(!none.contains { drawn.contains($0.kind) }, "blocks the Studio home draws itself are not drawn twice")
let collapsed = DashboardItem.studioOthers(all, collapsed: ["subscriptions", "obligations"], drawnByStudio: drawn, customized: { $0.kind == .obligations })
check(!collapsed.contains { $0.kind == .subscriptions }, "a collapsed block is hidden, not drawn as a row")
check(!collapsed.contains { $0.kind == .obligations }, "a collapsed customized payments block is hidden too")
let customized = DashboardItem.studioOthers(all, collapsed: [], drawnByStudio: drawn, customized: { $0.kind == .obligations })
check(customized.contains { $0.kind == .obligations }, "customized payment options are still handed on")
enable(.subscriptions, false)
check(!DashboardItem.studioOthers(all, collapsed: [], drawnByStudio: drawn, customized: { _ in false }).contains { $0.kind == .subscriptions }, "a switched-off block is not drawn")
check(DashboardItem.studioOthers([], collapsed: ["x"], drawnByStudio: drawn, customized: { _ in true }).isEmpty, "empty list stays empty")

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
// ChatGPT's stage 2 (taken in the 2026-12-21 merge): a customized home follows the saved order
let kinds: [DashboardKind] = [.ownFunds, .recent, .paymentCalendar, .reminders, .accounts, .budget, .forecast, .cashflow]
let original = kinds.map { DashboardItem(kind: $0, enabled: true, size: .medium) }
let ids = original.map(\.id)
let reorderedHome = DashboardItem.reordering(original, shown: ids, to: Array(ids.reversed()))
let restored = try JSONDecoder().decode([DashboardItem].self, from: JSONEncoder().encode(reorderedHome))
let visible = DashboardItem.studioOrder(restored, collapsed: [])
check(visible.map(\.id) == Array(ids.reversed()), "home follows saved order across native and shared blocks after reload")
let retired = DashboardItem(kind: .balance, enabled: true, size: .large)
let off = DashboardItem(kind: .goals, enabled: false, size: .medium)
let reduced = DashboardItem.studioOrder(original + [retired, off, original[0]], collapsed: [ids[3]])
check(reduced.map(\.id) == ids.filter { $0 != ids[3] }, "hidden, retired and duplicate items never reappear")
check(DashboardItem.studioFactsAnchor(visible, focused: false) == .forecast, "combined card uses the first active component")
check(DashboardItem.studioFactsAnchor(visible, focused: true) == .budget, "account focus skips global forecast")
check(DashboardItem.studioFactsAnchor([original[7]], focused: false) == .cashflow, "monthly summary fallback")
check(DashboardItem.studioFactsAnchor([], focused: false) == nil, "empty list has no anchor")
SWIFT
swiftc "$tmp/Models.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"

python3 - <<'PY'
from pathlib import Path
home = Path('Finora/FinamiStudioHomes.swift').read_text().split('struct FinamiStudioThumbnail')[0]
reminders = home.split('@ViewBuilder private func reminders(')[1].split('private func reminderAccess(')[0]
assert 'else { reminderAccess(p, limit: 3) }' not in reminders and reminders.count('reminderAccess(') == 1
print('PASS: the reminders card follows its switch')
assert 'DashboardItem.studioOthers(items, collapsed: collapsed' in home
print('PASS: the Studio home uses the pure selector')
assert 'if s.db.dashboard != nil' in home and 'orderedLayout(p)' in home
ordered = home.split('private func orderedLayout(')[1].split('private func backdrop(')[0]
assert 'DashboardItem.studioOrder(items, collapsed: collapsed)' in ordered and 'ForEach(visible)' in ordered
assert 'items: [item], paymentMaskScope: shared' in ordered and 'orderedBlock(item.kind, p)' in ordered
assert '(paymentMaskScope ?? items).contains' in Path('Finora/FinamiConceptViews.swift').read_text()
assert 'if neobank { neoFeed(p) } else { recent(p) }' in ordered
for name in ['ownFunds','cashflow','accounts','budget','obligations','subscriptions','categories','attention','review','reminders']:
    assert 'case .'+name+':' in ordered, name
print('PASS: a customized home draws every block in the saved order, a single shared tile keeps the privacy of its group')
panel = home.split('private func editPanel(')[1].split('private func ')[0]
assert 'shared.contains($0.id) || $0.kind == .review || $0.kind == .forecast || (neobank && $0.kind == .budget)' in panel
facts = home.split('private func neoFacts(')[1].split('private func ')[0]
assert '.allowsHitTesting(!editing).accessibilityHidden(editing)' in facts
print('PASS: «Змінити головну» can hide the forecast, the review and the facts-card budget; the facts card is inert while editing')
features = Path('Finora/IzanamiFeatures.swift').read_text()
settings = features.split('struct DashboardSettings: View {')[1].split('\nfunc finamiStudioHomeShown')[0]
helper = features.split('func setDashboardBlock(')[1].split('\n    }\n')[0]
assert 'setShown(item.id, v)' in settings and 's.setDashboardBlock(id, shown: value, clearCollapsed: studio && value)' in settings and 'DashboardItem.reordering(' in settings
assert 'preferences.collapsedDashboard = ids.filter' in helper
print('PASS: switching a block on clears its collapsed mark in the same write')
calendar = Path('Finora/FinamiIntelligence.swift').read_text()
assert calendar.index('Text("Прострочено: \\(overdue.count)")') < calendar.index('"Немає платежів на цей день"')
print('PASS: overdue payments come before the chosen day')
own = home.split('private func sizes(')[1].split('private func size(')[0]
assert 'case .ownFunds: return [.medium, .large]' in own and 'size(.ownFunds) == .small' not in home
print('PASS: «Власні кошти» has no one-line duplicate of «Рахунки»')
intro = home.split('@ViewBuilder private func introduction(')[1].split('private func filterChips(')[0]
assert '.contains(where: active)' in intro and '!active(.ownFunds) ||' not in intro
print('PASS: a block removed on purpose is not nagged about')
PY