#!/usr/bin/env bash
# 2026-12-20: a home block or a block size that this version does not know must not make the whole database unreadable.
# It happens when a backup comes from a newer version, or when two versions with different blocks share one file.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -v '^struct DashboardItem:' | grep -v '^struct AppearancePreferences:'
  sed -n '/^struct AppearancePreferences:/,/^}/p' Finora/IzanamiFeatures.swift
  sed -n '/^enum DashboardKind:/,/^extension DashboardKind/p' Finora/IzanamiFeatures.swift | sed '$d'
  sed -n '/^enum DashboardSize:/,/^struct DashboardSettings:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); print("PASS: " + label) }
func stored(_ blocks: Any) throws -> Data {
    var db = Database()
    db.budget = 4200
    db.operations = [Operation(kind: .expense, amount: 12345, category: "Інше", note: "Кава", account: cash)]
    db.dashboard = DashboardItem.defaults
    var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(db)) as! [String: Any]
    object["dashboard"] = blocks
    return try JSONSerialization.data(withJSONObject: object)
}
func opened(_ blocks: Any, _ label: String) -> Database {
    do { return try JSONDecoder().decode(Database.self, from: stored(blocks)) }
    catch { print("FAIL: \(label): \(error)"); exit(1) }
}
let known: [String: Any] = ["kind": "recent", "enabled": true, "size": "Великий", "hideAmounts": true, "categoryCount": 4]
let first = opened([known, ["kind": "crystalBall", "enabled": true, "size": "Середній"], ["kind": "budget", "enabled": true, "size": "Компактний"]], "unknown block")
check(first.operations.count == 1 && first.operations[0].amount == 12345 && first.budget == 4200, "an unknown block leaves the operations and the budget readable")
check(first.dashboard?.map(\.kind) == [.recent, .budget], "only the unknown block is left out, the order stays")
check(first.dashboard?[0].size == .large && first.dashboard?[0].hideAmounts == true && first.dashboard?[0].categoryCount == 4, "known blocks keep their settings")
let sized = opened([["kind": "recent", "enabled": true, "size": "Гігантський", "hideAmounts": true], ["kind": "budget", "enabled": false, "size": "Гігантський"]], "unknown size")
check(sized.dashboard?.map(\.kind) == [.recent, .budget] && sized.dashboard?[0].size == .medium, "an unknown size reads as the middle one")
check(sized.dashboard?[0].enabled == true && sized.dashboard?[1].enabled == false && sized.dashboard?[0].hideAmounts == true, "with an unknown size the switch and the hidden amounts stay")
let damaged = opened("not a list", "damaged list")
check(damaged.dashboard == nil && damaged.operations.count == 1, "a damaged list reads as no list: the default home opens with the data")
check(opened([7, NSNull(), ["enabled": true], known], "damaged entries").dashboard?.map(\.kind) == [.recent], "damaged entries are left out")
check(opened([], "empty list").dashboard?.isEmpty == true, "an empty list stays an empty list")
check(opened(NSNull(), "null").dashboard == nil, "no list stays no list")
// What is written is read back unchanged, so an ordinary save loses nothing.
var full = Database(); full.dashboard = DashboardItem.defaults
full.dashboard?[0].template = "soft"; full.dashboard?[1].showPaymentDate = false; full.dashboard?[2].categorySelection = ["🛒 Продукти"]
let again = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(full))
check(try! JSONEncoder().encode(again.dashboard!.map(\.id)) == JSONEncoder().encode(full.dashboard!.map(\.id)), "every known block is read back")
check(again.dashboard?[0].template == "soft" && again.dashboard?[1].showPaymentDate == false && again.dashboard?[2].categorySelection == ["🛒 Продукти"], "every option is read back")
// Financial records stay strict: an unknown kind of operation must stop the opening instead of disappearing.
var strict = try JSONSerialization.jsonObject(with: JSONEncoder().encode(full)) as! [String: Any]
var operation = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Operation(kind: .expense, amount: 1, category: "Інше", note: "", account: cash))) as! [String: Any]
operation["kind"] = "teleport"; strict["operations"] = [operation]
let strictData = try JSONSerialization.data(withJSONObject: strict)
check((try? JSONDecoder().decode(Database.self, from: strictData)) == nil, "an unknown operation still stops the opening, nothing financial is dropped")
SWIFT
swiftc Finora/BankCore.swift Finora/MoneyCore.swift Finora/AutomationCore.swift Finora/FinamiScanCore.swift Finora/FinamiRecurrence.swift "$tmp/Models.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
