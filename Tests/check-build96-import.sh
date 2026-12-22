#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); print("PASS: " + label) }
var before = Database()
let date = Date(timeIntervalSince1970: 1800000000)
let purchase = Operation(id:"p", kind:.expense, amount:12345, date:date, category:"Food", account:cash)
before.operations = [purchase]
let refund = Operation(id:"r", kind:.refund, amount:345, date:date, category:"Old", account:cash, refundOriginalID:"p")
let result = try FinamiImportPreparation.prepare(before:before, operations:[purchase,refund], recordUndo:true)
let decoded = try JSONDecoder().decode(Database.self, from:result.bytes)
check(before.operations == [purchase], "preparation does not mutate source")
check(result.database.operations == decoded.operations && decoded.operations[1].category == "Food", "encoded candidate matches normalized refund")
let undo = try JSONDecoder().decode(FinamiBalanceUndo.self, from:decoded.reconciliationUndo!)
check(undo.restore(current:decoded.operations) == before.operations, "confirmed import preserves exact undo")
let noUndo = try FinamiImportPreparation.prepare(before:before, operations:[purchase,refund], recordUndo:false)
check(noUndo.database.reconciliationUndo == nil, "ordinary import does not create undo")
var invalid = refund; invalid.amount = 12346
check((try? FinamiImportPreparation.prepare(before:before, operations:[purchase,invalid], recordUndo:false)) == nil, "unsafe refund rejected")
// NEW-102: the owner sees which refund holds the purchase and what to do, never only that a link is wrong.
do { _ = try FinamiImportPreparation.prepare(before:before, operations:[refund], recordUndo:false); check(false, "a purchase with a refund was deleted") }
catch { check(error.localizedDescription.contains("«Повернення") && error.localizedDescription.contains("відв’яжи"), "deleting a purchase names its refund: " + error.localizedDescription) }
do { var d = before; d.operations = [purchase, refund]; var next = d; next.operations.removeFirst(); _ = try FinamiMutationPreparation.prepare(before: d, candidate: next); check(false, "an ordinary deletion went through") }
catch { check(error is FinamiRefundConflict, "an ordinary deletion names the refund too") }
before.paidRecords = [.init(paymentID:"sub",scheduledDate:date,paidDate:date,amount:12345,currency:"UAH",accountID:cash,operationID:"p")]
var changed = purchase; changed.amount += 1
check((try? FinamiImportPreparation.prepare(before:before, operations:[changed], recordUndo:false)) == nil, "linked debit change rejected")
check((try? FinamiImportPreparation.prepare(before:before, operations:[], recordUndo:false)) == nil, "linked debit deletion rejected")
var note = purchase; note.note = "statement"
check((try? FinamiImportPreparation.prepare(before:before, operations:[note], recordUndo:false)) != nil, "linked debit note update accepted")
var fx = Database()
fx.accounts.append(Account(id:"usd", name:"USD", opening:20000, currency:"USD"))
fx.currencyPreferences = .init(usdRate:"42")
let group = Operation(id:"fx", kind:.transfer, amount:42000, date:date, account:"usd", destination:cash, groupedBankParts:[.init(key:"a",date:date,amount:20000,note:"A"), .init(key:"b",date:date.addingTimeInterval(1),amount:22000,note:"B")], sourceMinor:1000,destinationMinor:42000,entryCurrency:"USD",exchangeRate:"42")
fx.operations = [group]
check((try? FinamiImportPreparation.prepare(before:fx, operations:[group], recordUndo:false)) != nil, "valid grouped transfer survives import")
check((try? FinamiImportPreparation.prepare(before:fx, operations:[], recordUndo:false)) == nil, "grouped transfer deletion rejected")
var groupNote = group; groupNote.note = "reviewed"
check((try? FinamiImportPreparation.prepare(before:fx, operations:[groupNote], recordUndo:false)) != nil, "grouped transfer note update accepted")
// Ordinary mutations share the same production validator in both Store paths.
var ordinary = Database()
ordinary.operations = [purchase]
var candidate = ordinary
candidate.operations.append(refund)
let prepared = try FinamiMutationPreparation.prepare(before: ordinary, candidate: candidate)
check(prepared.0.operations[1].category == "Food" && ordinary.operations == [purchase], "ordinary mutation normalizes refund without mutating live source")
var invalidCandidate = candidate; invalidCandidate.operations[1].amount = 12346
check((try? FinamiMutationPreparation.prepare(before: ordinary, candidate: invalidCandidate)) == nil, "ordinary mutation rejects excess refund")
var linkedCandidate = before; linkedCandidate.operations[0].amount += 1
check((try? FinamiMutationPreparation.prepare(before: before, candidate: linkedCandidate)) == nil, "ordinary mutation rejects linked amount edit")
var groupedCandidate = fx; groupedCandidate.operations = []
check((try? FinamiMutationPreparation.prepare(before: fx, candidate: groupedCandidate)) == nil, "ordinary mutation rejects grouped deletion")
var fresh = ordinary; fresh.capturePreferences = .init(notifySaved: true)
var captured = purchase; captured.id = "capture-demo"; captured.captureSource = "Apple Pay"
fresh.operations.append(captured)
let firstCapture = try FinamiMutationPreparation.prepare(before: ordinary, candidate: fresh)
check(firstCapture.1 == 1, "ordinary mutation counts new captures only")
let repeatCapture = try FinamiMutationPreparation.prepare(before: fresh, candidate: fresh)
check(repeatCapture.1 == 0, "repeat does not notify again")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiImportPreparation.swift "$tmp/main.swift" Finora/FinamiRecurrence.swift -o "$tmp/test"
"$tmp/test"
