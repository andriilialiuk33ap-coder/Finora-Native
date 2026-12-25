#!/usr/bin/env bash
# 2026-12-22, owner's decisions. №82 (AI3-82): a minus on an ordinary card is shown on its own, not as a debt of credit cards.
# №14: an operation that was being typed when iOS closed the app is offered again. NEW-106: a refund of a purchase of an
# earlier month gives this month's budget more room.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
let credit = Account(id: "credit", name: "Credit", accountType: "credit"), card = Account(id: "card", name: "Card", accountType: "debit"), dollars = Account(id: "usd", name: "USD", currency: "USD", accountType: "debit")
let balances: [String: Int64] = ["credit": -70_000, "card": -1_500, "usd": -100]
let totals = FinamiDebtTotals([credit, card, dollars], balance: { balances[$0.id]! }, uah: { $1.code == "USD" ? $0 * 40 : $0 })
check(totals.credit == 70_000 && totals.other == 5_500, "a credit card and a minus on other cards are counted apart")
let none = FinamiDebtTotals([credit, card], balance: { _ in 300 }, uah: { n, _ in n })
check(none.credit == 0 && none.other == 0, "own money is no debt")
check(totals.otherText(masked: true, needsRate: false, money: { "\($0)" }) == nil && totals.otherText(masked: false, needsRate: true, money: { "\($0)" }) == nil
    && none.otherText(masked: false, needsRate: false, money: { "\($0)" }) == nil, "a hidden, unknown or zero minus has no line")
check(totals.otherText(masked: false, needsRate: false, money: { "\($0)" }) == "Мінус на інших рахунках: 5500", "the line names the other accounts")

let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let file = folder.appendingPathComponent("draft.json")
var typed = Operation(id: "typed", kind: .expense, amount: 0, date: Date(timeIntervalSince1970: 1_796_000_000), note: "Lunch", account: "card")
let draft = FinamiOperationDraft(operation: typed, amount: "12,", currency: "USD", rate: "41", received: "5", tags: "a, b", payment: "loan", saved: Date(timeIntervalSince1970: 1_796_000_100))
var ledger = Database(); ledger.accounts = [credit, card]
check(FinamiDraftFile.load(file, ledger: ledger) == nil, "no draft at first")
try FinamiDraftFile.save(draft, to: file)
check(FinamiDraftFile.load(file, ledger: ledger) == draft, "unfinished text comes back as it was typed")
FinamiDraftFile.clear(file, id: "another")
check(FinamiDraftFile.load(file, ledger: ledger) == draft, "another editor does not remove it")
FinamiDraftFile.clear(file, id: "typed")
check(!FileManager.default.fileExists(atPath: file.path), "its own editor does")
try FinamiDraftFile.save(draft, to: file)
var saved = ledger; saved.operations = [typed]
check(FinamiDraftFile.load(file, ledger: saved) == nil && !FileManager.default.fileExists(atPath: file.path), "an operation that is already saved is never offered twice")
try FinamiDraftFile.save(draft, to: file)
var gone = ledger; gone.accounts = [credit]
check(FinamiDraftFile.load(file, ledger: gone) == nil, "a draft for a removed account is not offered")
try Data("{".utf8).write(to: file)
check(FinamiDraftFile.load(file, ledger: ledger) == nil && !FileManager.default.fileExists(atPath: file.path), "a damaged file is dropped")
// Review 25.12, No. 19: the resets of the editor know by the values, not by time, that they were caused by the draft itself.
let back = draft.fields
var shown = back
check(shown.stays(back), "the values of the draft themselves reset nothing")
for (name, edit) in [("account", { $0.account = "credit" }), ("other account", { $0.destination = "credit" }), ("kind", { $0.kind = .income }), ("currency", { $0.currency = "UAH" }),
                     ("payment", { $0.payment = "" }), ("note", { $0.note = "Dinner" })] as [(String, (inout FinamiOperationDraft.Fields) -> Void)] {
    shown = back; edit(&shown)
    check(!shown.stays(back), "a change by hand works as before: " + name)
}
check(!back.stays(nil), "without a restored draft every change works as before")
check(FinamiOperationDraft.kept(typed), "an operation typed by hand is kept")
typed.scanImageID = "photo"
check(!FinamiOperationDraft.kept(typed), "a scanned one is not: its photo is not stored yet")
try? FileManager.default.removeItem(at: folder)
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiDebtTotals.swift Finora/FinamiOperationDraft.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
need() { grep -qF -- "$2" "$1" || { echo "FAIL: $3"; exit 1; }; }
if grep -rn 'totalAccountDebt' Finora; then echo "FAIL: a minus is still called a credit debt"; exit 1; fi
for f in FinamiLookHome FinamiLookMoney FinamiCustomDashboardViews FinamiNavigation FinamiStudioHomes FinamiConceptViews; do need Finora/$f.swift 'otherMinusText(' "$f does not show the minus"; done
need Finora/FinamiOperations.swift '.modifier(FinamiDraftKeeper(' "the editor keeps no draft"
need Finora/FinamiOperations.swift 's.dropDraft(o.id)' "a saved or cancelled operation leaves its draft"
need Finora/FinamiQAFixtures.swift 'FinamiOperationDraft.json' "a draft of one UI test opens in the next one"
for name in 'struct Home:' 'struct FinamiApprovedDesignStudio:'; do if grep -rnF "$name" Finora; then echo "FAIL: a screen that nothing opens"; exit 1; fi; done
need Finora/FinamiOperations.swift 'if keepsRestored() { return }' "a restored draft is reset by its own values"
if sed -n '/func restoreDraft/,/^  }/p' Finora/FinamiOperations.swift | grep -n 'sleep'; then echo "FAIL: a draft comes back by a timer"; exit 1; fi
[ "$(grep -c 'if keepsRestored() { return }' Finora/FinamiOperations.swift)" = 5 ] || { echo "FAIL: a reset does not know a restored draft"; exit 1; }
echo "PASS: every home shows the minus, the editor keeps its draft, unused screens are gone"
