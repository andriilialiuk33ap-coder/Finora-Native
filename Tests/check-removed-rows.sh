#!/usr/bin/env bash
# 2026-12-22, owner's decision (№74, AI3-74): a row of a statement whose operation was deleted by hand is not recorded again
# by the next import until the owner turns it on. A statement removed as a whole can be imported again.
# The same day (№48): a due time inside the hour that is skipped in spring never moves a payment.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
let day = Date(timeIntervalSince1970: 1_796_000_000)
func row(_ signed: Int64, _ note: String, _ offset: Double = 0) -> BankRow { BankRow(source: "ПУМБ", date: day.addingTimeInterval(offset), signed: signed, note: note) }
let coffee = row(-9_000, "Coffee"), bread = row(-4_000, "Bread", 60), second = row(-9_000, "Coffee")
func operation(_ id: String, _ row: BankRow, batch: String = "batch") -> Operation {
    var o = Operation(id: id, kind: .expense, amount: -row.signed, date: row.date, note: row.note, account: "card"); o.bankKey = row.key; o.importBatch = batch; return o
}
var d = Database()
d.accounts.append(Account(id: "card", name: "Card", opening: 0)); d.accounts.append(Account(id: "other", name: "Other", opening: 0))
d.operations = [operation("coffee", coffee), operation("bread", bread)]
func removing(_ id: String, _ d: Database) throws -> Database {
    var d = d; let o = d.operations.first { $0.id == id }!
    try FinamiCommand.removeOperation(id, FinamiEditConflictGuard(saved: o)).apply(to: &d); return d
}
func removed(_ rows: [BankRow], _ d: Database, _ account: String = "card") -> [String] {
    let fresh = FinamiStatementMatchIndex(operations: d.operations, account: account).newRows(rows)
    let marks = finamiRemovedRows(fresh, keys: d.removedBankKeys?[account] ?? [])
    return fresh.filter { marks.contains($0.id) }.map(\.note)
}
let without = try removing("coffee", d)
check(removed([coffee, bread], without) == ["Coffee"], "only the deleted row is held back")
check(removed([coffee, bread], without, "other").isEmpty, "another account is not affected")
let again = finamiRemovedRows([coffee, second], keys: [coffee.key])
check(again == [coffee.id], "one deletion holds back one of two equal rows")
check(try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(without)).removedBankKeys == ["card": [coffee.key]], "the mark survives a backup")
check(try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(d)).removedBankKeys == nil, "an older copy has none")
var manual = d; manual.operations.append(Operation(id: "manual", kind: .expense, amount: 100, date: day, account: "card"))
check(try removing("manual", manual).removedBankKeys == nil, "an operation without a bank row leaves no mark")
// Turned on by hand: recorded, and the mark is gone, so a second deletion holds it back once again.
let recorded = try FinamiImportPreparation.prepare(before: without, operations: without.operations + [operation("coffee2", coffee, batch: "new")], recordUndo: false).database
check(recorded.removedBankKeys == nil, "a recorded row loses its mark")
check(try removing("coffee2", recorded).removedBankKeys == ["card": [coffee.key]], "and gets one mark after the next deletion")
check(try FinamiImportPreparation.prepare(before: without, operations: without.operations, recordUndo: false).database.removedBankKeys == ["card": [coffee.key]], "another import keeps the mark")
// «Повернути» right after a deletion.
func returned(_ id: String, _ before: Database, after change: (inout Database) -> Void = { _ in }) throws -> Database {
    let place = before.operations.firstIndex { $0.id == id }!
    var d = try removing(id, before); change(&d)
    try FinamiCommand.restoreOperation(.init(operation: before.operations[place], place: place)).apply(to: &d); return d
}
for id in ["coffee", "bread"] {
    let back = try returned(id, d)
    check(back.operations == d.operations && back.removedBankKeys == nil, "\(id) returns exactly as it was, in its place and without a mark")
}
check(try returned("manual", manual).operations == manual.operations, "so does an operation typed by hand")
check(try returned("coffee", d, after: { $0.operations = [] }).operations.map(\.id) == ["coffee"], "a shorter list does not break it")
func refused(_ change: (inout Database) -> Void) -> Bool { do { _ = try returned("coffee", d, after: change); return false } catch { return error is FinamiEditConflict } }
check(refused { $0 = recorded }, "a row that the bank file has recorded again is not doubled")
check(refused { $0 = d }, "nor is an operation that is already back")
var both = d; both.operations.append(operation("coffee3", second))
let one = try returned("coffee", both, after: { d in try! FinamiCommand.removeOperation("coffee3", FinamiEditConflictGuard(saved: both.operations[2])).apply(to: &d) })
check(one.removedBankKeys == ["card": [coffee.key]], "of two equal deleted rows only one mark goes")
// Both sides of a transfer come from statements of their own accounts.
var pair = Database(); pair.accounts = d.accounts
var transfer = Operation(id: "pair", kind: .transfer, amount: 9_000, date: day, account: "card", destination: "other")
transfer.bankKey = "out"; transfer.destinationBankKey = "in"; pair.operations = [transfer]
check(try returned("pair", pair).operations == pair.operations && returned("pair", pair).removedBankKeys == nil, "a transfer returns with both sides")
check(try removing("pair", pair).removedBankKeys == ["card": ["out"], "other": ["in"]], "both sides of a transfer are remembered")
transfer.destinationBankKey = nil
transfer.groupedBankParts = [.init(key: "a", date: day, amount: 4_000, note: "A"), .init(key: "b", date: day, amount: 5_000, note: "B")]
var grouped = Database(); grouped.rememberRemoved(transfer)
check(grouped.removedBankKeys == ["card": ["out"], "other": ["a", "b"]], "and every part of a grouped transfer")

// 03:30 does not exist on 28 March 2027 in Kyiv: a weekly payment moved to 04:30 and stayed there.
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date { calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))! }
let night = FinamiRecurrence.clearOfClockChange(at(3, 21, 3, 30), calendar: calendar)
check(night == at(3, 21, 4, 0), "the skipped hour becomes four o'clock of the same day")
var due = night
for _ in 0..<3 { due = FinamiRecurrence.nextDue(after: due, adding: .day, step: 7, calendar: calendar)! }
check(due == at(4, 11, 4, 0), "a weekly payment keeps its hour after the clock change")
check(FinamiRecurrence.clearOfClockChange(at(3, 21, 2, 59), calendar: calendar) == at(3, 21, 2, 59) && FinamiRecurrence.clearOfClockChange(at(3, 21, 4, 10), calendar: calendar) == at(3, 21, 4, 10), "other hours stay as chosen")
let local = Calendar.current
let early = local.date(bySettingHour: 3, minute: 20, second: 0, of: day)!, four = local.date(bySettingHour: 4, minute: 0, second: 0, of: day)!
var contracts = Database()
let loan = Obligation(id: "loan", kind: .recurring, name: "Rent", target: 0, monthly: 100, due: early)
try FinamiCommand.saveObligation(loan, payment: nil, FinamiEditConflictGuard(.new(loan))).apply(to: &contracts)
check(contracts.obligations[0].due == four, "a new contract")
var old = Database(); old.obligations = [loan]; var renamed = loan; renamed.name = "Flat"
try FinamiCommand.saveObligation(renamed, payment: nil, FinamiEditConflictGuard(saved: loan)).apply(to: &old)
check(old.obligations[0].due == early, "a contract whose date was not touched keeps it")
let music = SubscriptionRecord(id: "music", name: "Music", amount: 100, next: early)
try FinamiCommand.saveSubscription(music, FinamiEditConflictGuard(.new(music))).apply(to: &contracts)
check(contracts.subscriptions?.first?.next == four, "a new subscription")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiStatementMatch.swift Finora/FinamiImportPreparation.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
need() { grep -qF -- "$2" "$1" || { echo "FAIL: $3"; exit 1; }; }
need Finora/BankImport.swift '&& !removed.contains(row.id)) || includedMatches.contains(row.id)' "the import selects a deleted row by itself"
[ "$(grep -c 'let facts = self.facts, rows = facts.rows, removed = facts.removed' Finora/BankImport.swift)" = 2 ] && grep -q 'finamiRemovedRows(rows, keys:' Finora/FinamiStatementFacts.swift Finora/FinamiStatementRepeats.swift || { echo "FAIL: the screen and the import do not use the same rows"; exit 1; }
echo "PASS: the import screen holds deleted rows back"
