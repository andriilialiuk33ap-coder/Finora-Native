#!/usr/bin/env bash
# 2026-12-23 (owner, idea 2, variant 2б): several operations are chosen by a long press and changed together.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () throws -> Bool, _ label: String) rethrows { if try !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
let day = Date(timeIntervalSince1970: 1_796_000_000)
func op(_ id: String, _ kind: Kind = .expense, _ amount: Int64 = 1_000, account: String = "card") -> Operation {
    Operation(id: id, kind: kind, amount: amount, date: day, category: kind == .transfer ? "" : "Інше", note: id, account: account, destination: kind == .transfer ? "other" : "")
}
var d = Database()
d.accounts += [Account(id: "card", name: "Card", opening: 0), Account(id: "other", name: "Other", opening: 0), Account(id: "usd", name: "USD", opening: 0, currency: "USD")]
var bank = op("bank"); bank.bankKey = "row"
var split = op("split"); split.split = [.init(category: "Кафе", amount: 400)]
var purchase = op("purchase"), refund = op("refund", .receipt); refund.refundOriginalID = "purchase"
d.operations = [op("a"), bank, op("b"), split, purchase, refund, op("paid"), op("move", .transfer), op("dollar", account: "usd"), op("salary", .income)]
d.paidRecords = [FinamiPaidRecord(paymentID: "p", scheduledDate: day, paidDate: day, amount: 1_000, currency: "UAH", accountID: "card", operationID: "paid")]
func rows(_ ids: String...) -> [Operation] { d.operations.filter { ids.contains($0.id) } }
func fails(_ c: FinamiCommand, _ d: Database) -> Bool { var x = d; do { try c.apply(to: &x); return false } catch { return error is FinamiEditConflict } }
func after(_ c: FinamiCommand, _ d: Database) throws -> Database { var x = d; try c.apply(to: &x); return x }

let all = d.operations
let cafe = FinamiBulkChange.category("Кафе", kind: .expense, all, in: d)
check(cafe.after.map(\.id) == ["a", "bank", "b", "dollar"] && cafe.skipped == 6, "a category skips other types, split purchases and linked records")
check(cafe.after.allSatisfy { $0.category == "Кафе" } && zip(cafe.before, cafe.after).allSatisfy { var x = $0; x.category = "Кафе"; return x == $1 }, "nothing except the category changes")
let changed = try after(.changeOperations(before: cafe.before, after: cafe.after), d)
check(changed.operations.map(\.id) == all.map(\.id) && changed.operations.filter { $0.category == "Кафе" }.count == 4, "the order of the journal stays")
check(try after(.changeOperations(before: cafe.after, after: cafe.before), changed).operations == all, "«Повернути» gives the old records")
let same = FinamiBulkChange.category("Інше", kind: .expense, rows("a", "b"), in: d)
check(same.after.isEmpty && same.skipped == 0 && fails(.changeOperations(before: same.before, after: same.after), d), "the same category changes nothing")

let moved = FinamiBulkChange.account(d.accounts.first { $0.id == "other" }!, all, in: d)
check(moved.after.map(\.id) == ["a", "bank", "b", "split", "salary"] && moved.after.allSatisfy { $0.account == "other" }, "an account of the same currency only, and no transfers")
check(moved.after.map(\.amount) == moved.before.map(\.amount) && moved.skipped == 5, "sums stay")
var gone = d; gone.accounts.removeAll { $0.id == "other" }
check(fails(.changeOperations(before: moved.before, after: moved.after), gone), "a deleted account is refused")

var edited = d; edited.operations[2].amount = 5
check(fails(.changeOperations(before: cafe.before, after: cafe.after), edited) && fails(.removeOperations(rows("a", "b")), edited), "one changed record stops the whole action")
var linked = d; linked.paidRecords!.append(FinamiPaidRecord(paymentID: "q", scheduledDate: day, paidDate: day, amount: 1_000, currency: "UAH", accountID: "card", operationID: "a"))
check(fails(.changeOperations(before: cafe.before, after: cafe.after), linked) && fails(.removeOperations(rows("a", "b")), linked), "a record that became a payment stops it too")

check(finamiRemovable(all, in: d).map(\.id) == all.map(\.id).filter { $0 != "paid" }, "only the paid one stays when everything is chosen")
check(finamiRemovable(rows("a", "purchase"), in: d).map(\.id) == ["a"], "a purchase stays while its refund stays")
check(fails(.removeOperations(rows("a", "paid")), d) && fails(.removeOperations([]), d), "a payment or an empty choice is refused")
let chosen = rows("a", "bank", "b", "move", "salary")
let less = try after(.removeOperations(chosen), d)
check(less.operations.map(\.id) == ["split", "purchase", "refund", "paid", "dollar"] && less.removedBankKeys == ["card": ["row"]], "all chosen are deleted, a bank row is remembered")
let places = chosen.map { o in FinamiRemovedOperation(operation: o, place: all.firstIndex { $0.id == o.id }!) }
let back = try after(.restoreOperations(places.reversed()), less)
check(back.operations == all && back.removedBankKeys == nil, "they return to their places without a mark")
check(fails(.restoreOperations(places), back), "but not twice")

struct Line: FinamiChosenIDs { let chosenIDs: [String] }
var choice = FinamiChosenOperations(); let pair = Line(chosenIDs: ["a", "b"])
choice.toggle(pair); choice.toggle(Line(chosenIDs: ["move"]))
check(choice.contains(pair) && choice.rows(all).map(\.id) == ["a", "b", "move"], "a line of two records is chosen with both")
check(choice.rows(rows("a", "split")).map(\.id) == ["a"], "records that are not on the screen are not changed")
choice.toggle(pair); check(choice.ids == ["move"], "a second tap takes the choice back")
check([1, 2, 5, 11, 12, 21, 22, 111].map(finamiOperationCount) == ["1 операція", "2 операції", "5 операцій", "11 операцій", "12 операцій", "21 операція", "22 операції", "111 операцій"], "the words fit the numbers")
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiEditConflict.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/MoneyCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
