#!/usr/bin/env bash
# 2026-12-22 (AI3-30, 31, 51, CW-1, 4, 22, AI3-75, NEW-102): a second file of the same period never adds the same money
# twice, and deleting one statement never takes away what another statement confirms. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ label: String) { precondition(condition(), label); print("PASS: " + label) }
var kyiv = Calendar(identifier: .gregorian); kyiv.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date { kyiv.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
func row(_ signed: Int64, _ date: Date, note: String = "Нова виписка", reference: String? = nil) -> BankRow {
    var r = BankRow(source: "Банк", date: date, signed: signed, note: note); r.reference = reference; return r
}
func purchase(_ amount: Int64, _ date: Date, key: String, account: String = "a") -> Operation {
    var o = Operation(kind: .expense, amount: amount, date: date, note: "Стара виписка", account: account); o.bankKey = key; o.importBatch = "old"; return o
}
func asked(_ operations: [Operation], _ rows: [BankRow], account: String = "a") -> Int {
    let index = FinamiEarlierImportIndex(operations: operations, account: account, batch: BankBatch(rows: rows))
    return rows.filter { !index.matches($0).isEmpty }.count
}

// MARK: The first and the last operation of another file
let evening = at(2026, 12, 10, 18, 40)
check(asked([purchase(6000, evening, key: "k1")], [row(-6000, at(2026, 12, 10))]) == 1, "a file without times finds the purchase of its last day")
check(asked([purchase(6000, at(2026, 12, 10), key: "k1")], [row(-6000, evening)]) == 1, "a file with times finds the purchase of its first day")
let three = [row(-100, at(2026, 12, 8, 9)), row(-200, at(2026, 12, 9, 9)), row(-300, at(2026, 12, 10, 9))]
let threeOld = [purchase(100, at(2026, 12, 8, 8, 59), key: "1"), purchase(200, at(2026, 12, 9, 9, 1), key: "2"), purchase(300, at(2026, 12, 10, 9, 2), key: "3")]
check(asked(threeOld, three) == 3, "the first, middle and last rows are found")
check(asked([purchase(6000, at(2026, 10, 25, 23, 30), key: "k1")], [row(-6000, at(2026, 10, 25, 23, 15))]) == 1, "a day of 25 hours")
check(asked([purchase(6000, at(2026, 3, 29, 23, 30), key: "k1")], [row(-6000, at(2026, 3, 29, 23, 15))]) == 1, "a day of 23 hours")
check(asked([purchase(6000, at(2026, 10, 11, 0, 5), key: "k1")], [row(-6000, at(2026, 10, 10, 23, 55))]) == 1, "ten minutes over midnight, later")
check(asked([purchase(6000, at(2026, 10, 10, 23, 55), key: "k1")], [row(-6000, at(2026, 10, 11, 0, 5))]) == 1, "ten minutes over midnight, earlier")
// These two depend on the length of the day only: more than an hour apart, at its very end.
check(asked([purchase(6000, at(2026, 10, 25, 23, 30), key: "k1")], [row(-6000, at(2026, 10, 25))]) == 1, "the last hour of a day of 25 hours")
check(asked([purchase(6000, at(2026, 3, 30, 0, 30), key: "k1")], [row(-6000, at(2026, 3, 29))]) == 0, "the first hour after a day of 23 hours")
// Real purchases of the neighbouring days are not questioned.
let coffeeOld = (24...30).map { purchase(6000, at(2026, 11, $0, 8, 30), key: "c\($0)") }
check(asked(coffeeOld, (1...9).map { row(-6000, at(2026, 12, $0, 8, 30)) }) == 0, "the same coffee every day over the end of a month")
check(asked([purchase(6000, at(2026, 3, 30, 0, 30), key: "k1")], [row(-6000, at(2026, 3, 29, 20))]) == 0, "a purchase of the next day after a short day")
check(asked([purchase(6000, evening, key: "k1")], [row(-6100, at(2026, 12, 10))]) == 0, "another amount")
check(asked([], [row(-6000, evening)]) == 0 && FinamiEarlierImportIndex(operations: coffeeOld, account: "a", batch: BankBatch()).matches(row(-6000, evening)).isEmpty, "empty lists")

// MARK: The receiving side of a transfer between own accounts
func transfer(_ from: String, _ to: String, date: Date = evening) -> Operation {
    var o = Operation(kind: .transfer, amount: 60000, date: date, note: "Переказ", account: from)
    o.destination = to; o.destinationMinor = 60000; o.sourceMinor = 60000
    o.bankKey = "out"; o.destinationBankKey = "in"; o.importBatch = "A"; o.mergedImportBatches = ["A", "B"]
    return o
}
check(asked([transfer("a", "b")], [row(60000, evening.addingTimeInterval(60))], account: "b") == 1, "another file of the receiving account asks about the recorded credit")
check(asked([transfer("a", "b")], [row(-60000, evening.addingTimeInterval(60))], account: "a") == 1, "another file of the sending account asks too")
check(asked([transfer("a", "b")], [row(-60000, evening)], account: "b") == 0, "a debit of the receiving account is not that credit")
// A joined transfer keeps one date, and the other side can be hours away from it.
let late = transfer("a", "b", date: at(2026, 11, 30, 22, 30))
check(asked([late], [row(60000, at(2026, 12, 1, 0, 20)), row(-100, at(2026, 12, 20))], account: "b") == 1, "the credit came after midnight, in the next statement")
let early = transfer("a", "b", date: at(2026, 12, 1, 0, 20))
check(asked([early], [row(-60000, at(2026, 11, 30, 22, 30)), row(-100, at(2026, 11, 2))], account: "a") == 1, "the debit was before midnight, in the statement before")
check(asked([late], [row(60000, at(2026, 12, 3, 9))], account: "b") == 0, "days apart is another transfer")
let sameKey = row(60000, evening, note: "Зарахування")
var known = transfer("a", "b"); known.destinationBankKey = sameKey.key
check(asked([known], [sameKey, row(60000, evening.addingTimeInterval(600))], account: "b") == 0, "a key that this file repeats belongs to its own row")
var dollars = transfer("usd", "b"); dollars.amount = 41_000; dollars.sourceMinor = 1000; dollars.destinationMinor = 41_000
check(asked([dollars], [row(41_000, evening)], account: "b") == 1, "the received hryvnias are compared, not the sent dollars")
var grouped = transfer("usd", "b"); grouped.destinationBankKey = nil
grouped.groupedBankParts = [("p1", 20000, at(2026, 12, 9, 12)), ("p2", 40000, at(2026, 12, 10, 12))].map { FinamiBankPart(key: $0.0, date: $0.2, amount: $0.1, note: "Частина") }
check(asked([grouped], [row(20000, at(2026, 12, 9)), row(40000, at(2026, 12, 10))], account: "b") == 2, "each part of a grouped transfer")
check(asked([grouped], [row(60000, evening)], account: "b") == 0, "the whole grouped sum is not one bank row")

// MARK: The same row on two cards of one bank
let here = row(-6000, evening, note: "Метро")
let onOther = purchase(6000, evening, key: here.key, account: "b")
let elsewhere = FinamiOtherAccountKeys(operations: [onOther], account: "a")
check(elsewhere.check(here) == .similar, "the same time, sum and text on another card is a question, not a refusal")
let numbered = row(-6000, evening, reference: "777")
check(FinamiOtherAccountKeys(operations: [purchase(6000, evening, key: numbered.key, account: "b")], account: "a").check(numbered) == .recorded, "the same bank number is the same operation")
check(FinamiOtherAccountKeys(operations: [purchase(6000, evening, key: here.key)], account: "a").check(here) == .none, "this account itself")
check(FinamiOtherAccountKeys(operations: [known], account: "a").check(sameKey) == .similar && FinamiOtherAccountKeys(operations: [known], account: "b").check(sameKey) == .none, "the key of the receiving side belongs to the receiving account")

var turned = known; turned.kind = .expense; turned.destination = ""
let numberedIn = row(60000, evening, reference: "888"); var turnedNumbered = turned; turnedNumbered.destinationBankKey = numberedIn.key
check(FinamiOtherAccountKeys(operations: [turned], account: "b").check(sameKey) == .similar && FinamiOtherAccountKeys(operations: [turnedNumbered], account: "b").check(numberedIn) == .similar, "a transfer that became an expense does not block the credit forever, but it is a question")

// MARK: Deleting a statement
func removal(_ id: String, _ operations: [Operation], linked: Set<String> = []) -> FinamiBatchRemoval { FinamiBatchRemoval(id, operations: operations, linked: linked) }
let plain = purchase(6000, evening, key: "k1")
let first = removal("A", [transfer("a", "b"), plain])
check(first.operations.count == 2 && first.removed.isEmpty && first.kept.count == 1, "deleting the first statement keeps the transfer that the second one confirms")
let left = first.operations[0]
check(left.bankKey == nil && left.destinationBankKey == "in" && left.importBatch == "B" && left.mergedImportBatches == nil, "only its own side is released")
check(left.amount == 60000 && left.account == "a" && left.destination == "b" && left.date == evening, "the money of the transfer does not change")
check(removal("B", first.operations).operations.map(\.id) == [plain.id], "after both statements the transfer is gone")
let second = removal("B", [transfer("a", "b")])
check(second.operations.count == 1 && second.operations[0].bankKey == "out" && second.operations[0].destinationBankKey == nil && second.operations[0].importBatch == "A", "the other order keeps the first side")
check(removal("A", second.operations).operations.isEmpty, "and then nothing is left")
check(removal("old", [transfer("a", "b"), plain]).operations.map(\.kind) == [.transfer] && removal("old", [plain]).removed.map(\.id) == [plain.id], "ordinary operations of the statement are deleted")
var pending = transfer("a", "b"); pending.destinationBankKey = nil; pending.mergedImportBatches = nil
check(removal("A", [pending]).operations.isEmpty, "a transfer that only this statement knows is deleted")
// Older data: the second statement was linked without its number.
var older = transfer("a", "b"); older.mergedImportBatches = nil
let oldResult = removal("A", [older])
check(oldResult.kept.count == 1 && oldResult.operations[0].importBatch == nil && oldResult.operations[0].bankKey == "out" && oldResult.operations[0].destinationBankKey == "in", "an older confirmed transfer stays with both keys")
// The person changed a confirmed transfer into an ordinary expense: it belongs to its own statement only.
var changedKind = transfer("a", "b"); changedKind.kind = .expense; changedKind.destination = ""
check(removal("B", [changedKind]).operations.map(\.id) == [changedKind.id] && removal("B", [changedKind]).removed.isEmpty, "the other statement does not delete it")
check(removal("B", [changedKind]).operations.first?.destinationBankKey == nil, "and the released side can be imported again")
var madeByReceiver = changedKind; madeByReceiver.importBatch = "B"
check(removal("B", [madeByReceiver]).operations.first?.importBatch == "A" && removal("A", [madeByReceiver]).operations.isEmpty, "the receiving statement made it, but the expense is in the sending one")
check(removal("B", [changedKind]).operations.first?.importBatch == "A" && removal("A", [changedKind]).operations.isEmpty, "its own statement does")
// A grouped transfer is protected as a whole.
grouped.importBatch = nil; grouped.mergedImportBatches = ["A", "C"]
let groupedResult = removal("A", [grouped, pending])
check(groupedResult.operations == [grouped] && groupedResult.kept.count == 1 && groupedResult.removed.count == 1, "a grouped transfer does not change and does not stop the rest")
// Screenshots: a photo operation that a statement confirmed later.
var photo = Operation(kind: .expense, amount: 6000, date: evening, note: "Магазин", account: "a"); photo.captureSource = "Finami Scan"; photo.importBatch = "scan"
var confirmed = photo; confirmed.id = "confirmed"
check(finamiAttachStatement(row(-6000, evening), to: &confirmed, account: "a", batch: "A"), "the statement confirms the photo operation")
let scans = removal("scan", [photo, confirmed])
check(scans.removed.map(\.id) == [photo.id] && scans.operations.map(\.id) == ["confirmed"] && scans.operations[0].importBatch == nil && scans.operations[0].bankKey != nil, "deleting the screenshots keeps what the statement confirmed")
// A payment link is named before anything is deleted.
let blocked = removal("old", [plain], linked: [plain.id])
check(blocked.blocked.map(\.id) == [plain.id], "a linked payment is reported")
check(blocked.blockedMessage?.contains("«Стара виписка»") == true && blocked.blockedMessage?.contains("10 грудня 2026") == true && removal("old", [plain]).blockedMessage == nil, "and the message names it")
let paid = transfer("a", "b")
check(removal("A", [paid], linked: [paid.id]).blocked.isEmpty && removal("A", [paid], linked: [paid.id]).kept.map(\.id) == [paid.id], "an operation that stays does not block")
check(removal("none", [plain]).operations == [plain] && removal("", []).operations.isEmpty, "an unknown statement changes nothing")

// Linking the second statement remembers both, in the order sending, receiving.
var waiting = pending
check(finamiAttachStatement(row(60000, evening), to: &waiting, account: "b", batch: "B") && waiting.mergedImportBatches == ["A", "B"], "a link of the receiving side remembers both statements")
var incoming = transfer("a", "b"); incoming.bankKey = nil; incoming.importBatch = "B"; incoming.mergedImportBatches = nil
check(finamiAttachStatement(row(-60000, evening), to: &incoming, account: "a", batch: "A") && incoming.mergedImportBatches == ["A", "B"], "and of the sending side")
check(removal("B", [incoming]).operations.first?.bankKey != nil && removal("B", [incoming]).operations.first?.importBatch == "A", "deleting the statement that made it keeps the confirmed side")
var manual = transfer("a", "b"); manual.bankKey = nil; manual.destinationBankKey = nil; manual.importBatch = nil; manual.mergedImportBatches = nil
check(finamiAttachStatement(row(-60000, evening), to: &manual, account: "a", batch: "A") && finamiAttachStatement(row(60000, evening), to: &manual, account: "b", batch: "B") && manual.importBatch == nil && manual.mergedImportBatches == nil, "an operation written by hand stays the person's own")
check(removal("A", [manual]).operations == [manual], "and no statement deletes it")
// After the first statement is deleted, a new import of it finds the transfer instead of adding it.
check(FinamiStatementMatchIndex(operations: first.operations, account: "a").candidates(row(-60000, evening)).map(\.id) == [left.id], "a new import of the deleted statement offers the kept transfer")

// MARK: A purchase with a refund
var bought = Operation(kind: .expense, amount: 9000, date: at(2026, 11, 20, 12), category: "Одяг", note: "Крамниця", account: "a")
bought.importBatch = "old"
var back = Operation(kind: .refund, amount: 5000, date: at(2026, 12, 2, 12), category: "Одяг", note: "Крамниця повернення", account: "a"); back.refundOriginalID = bought.id
check(finamiRefundConflict([bought, back]) == nil && finamiRefundConflict([]) == nil, "a correct link is no conflict")
let gone = finamiRefundConflict([back]) ?? ""
check(gone.contains("«Крамниця повернення»") && gone.contains("2 грудня 2026") && gone.contains("відв’яжи"), "the message names the refund, its date and what to do")
var small = bought; small.amount = 4000
check(finamiRefundConflict([small, back])?.contains("«Крамниця повернення»") == true, "a purchase that became smaller than its refund")
check(!gone.contains("50"), "no amount in the message")
print("PASS: repeats and deletion of statements")
SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiBalanceCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
