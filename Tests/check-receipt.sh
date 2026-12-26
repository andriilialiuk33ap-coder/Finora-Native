#!/usr/bin/env bash
# Ф3 (owner, 2026-12-26): a photo of the receipt belongs to its operation. It has a field of its own: `scanImageID` means
# «recorded from a screenshot», and such a record takes no part in the matching with a statement.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () throws -> Bool, _ label: String) rethrows { if try !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
let day = Date(timeIntervalSince1970: 1_796_000_000)
func op(_ id: String) -> Operation { Operation(id: id, kind: .expense, amount: 1_000, date: day, category: "Інше", note: id, account: "card") }
func edit(_ o: Operation) -> FinamiEditConflictGuard<Operation> { FinamiEditConflictGuard(saved: o) }
func after(_ c: FinamiCommand, _ d: Database) throws -> Database { var x = d; try c.apply(to: &x); return x }
func fails(_ c: FinamiCommand, _ d: Database) -> Bool { (try? after(c, d)) == nil }
let one = FinamiReceiptPhoto(id: "receipt-1", hash: String(repeating: "a", count: 64)), two = FinamiReceiptPhoto(id: "receipt-2", hash: String(repeating: "b", count: 64))
var d = Database()
d.accounts += [Account(id: "card", name: "Card", opening: 0)]
d.operations = [op("a"), op("b"), op("c")]
d.scanFileHashes = ["screenshot": String(repeating: "c", count: 64)]

let first = try after(.saveReceipt(one, edit(d.operations[1])), d), added = first.operations[1]
var plain = added; plain.receiptID = nil
check(added.receiptID == "receipt-1" && plain == d.operations[1] && first.operations.map(\.id) == ["a", "b", "c"], "only the photo changes and the operation keeps its place")
check(first.scanFileHashes == ["screenshot": String(repeating: "c", count: 64), "receipt-1": one.hash], "the file is named beside the screenshots, so a backup takes it")
check(added.scanImageID == nil && added.sourceLabel == op("b").sourceLabel && FinamiOperationDraft.kept(added), "a typed operation stays a typed one")
let second = try after(.saveReceipt(two, edit(added)), first)
check(second.operations[1].receiptID == "receipt-2" && second.scanFileHashes?["receipt-1"] == nil && second.scanFileHashes?["receipt-2"] == two.hash, "a new photo replaces the old one")
let none = try after(.saveReceipt(nil, edit(second.operations[1])), second)
check(none.operations == d.operations && none.scanFileHashes == d.scanFileHashes, "a removed photo leaves nothing")
check(fails(.saveReceipt(one, edit(d.operations[1])), second), "an operation changed meanwhile is not overwritten")
check(fails(.saveReceipt(one, edit(op("gone"))), d), "a deleted operation gets no photo")
var shared = first; shared.operations[2].receiptID = "receipt-1"
try check(try after(.saveReceipt(nil, edit(added)), shared).scanFileHashes?["receipt-1"] == one.hash, "a photo used by another operation stays")

let removed = try after(.removeOperation("b", edit(added)), first)
let back = try after(.restoreOperation(FinamiRemovedOperation(operation: added, place: 1)), removed)
check(removed.scanFileHashes?["receipt-1"] == one.hash && back.operations[1] == added, "«Повернути» returns the operation with its photo")
let stored = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(first))
check(stored.operations[1].receiptID == "receipt-1", "the photo survives saving")
var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(op("old"))) as! [String: Any]; old["receiptID"] = nil
try check(try JSONDecoder().decode(Operation.self, from: JSONSerialization.data(withJSONObject: old)).receiptID == nil, "an older record has none")
var edited = added; edited.amount = 2_000
try check(try after(.saveOperation(edited, currencies: [:], learn: false, edit(added)), first).operations.last?.receiptID == "receipt-1", "an edited operation keeps its photo")
check(FinamiRepeatDraft.make(added, accounts: d.accounts, masked: false)?.receiptID == nil, "a copy is another purchase and has no photo")
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiEditConflict.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/MoneyCore.swift Finora/FinamiOperationDraft.swift Finora/FinamiQualityCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
window = Path('Finora/FinamiLookOperations.swift').read_text(encoding='utf-8')
receipt = Path('Finora/FinamiLookReceipt.swift').read_text(encoding='utf-8')
assert 'FinamiLookReceiptTile(' in window and 'hidden: hidden(o)' in window and 'divided = $0' in window
tile = receipt.split('struct FinamiLookReceiptTile')[1].split('\n}\n')[0]
assert tile.index('if hidden') < tile.index('Image(uiImage:'), 'the hidden state comes before the photo'
assert 'if hidden' in receipt.split('struct FinamiLookReceiptPage')[1]
assert 'receiptID' in Path('Finora/FinamiStatementLinks.swift').read_text(encoding='utf-8') and 'receiptID' in Path('Finora/FinamiAuditCore.swift').read_text(encoding='utf-8')
# The app is closed by the system when it opens the camera without this text.
assert 'INFOPLIST_KEY_NSCameraUsageDescription: "' in Path('project.yml').read_text(encoding='utf-8')
assert receipt.count('UIImagePickerController.isSourceTypeAvailable(.camera)') == 1 and 'default: denied = true' in receipt and receipt.count('.modifier(FinamiReceiptSource(') == 2
print('PASS: the camera has its permission text, and a refusal or a missing camera leaves the gallery')
print('PASS: hidden sums hide the receipt too, and a pair joined into a transfer keeps it')
PY
