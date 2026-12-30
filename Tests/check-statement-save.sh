#!/usr/bin/env bash
# Review 25.12, No. 5 and 7: a statement and everything chosen for its rows is one write. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let day: TimeInterval = 86_400
let now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded(.down))
func row(_ amount: Int64, _ note: String, _ date: Date) -> BankRow { BankRow(source: "ПУМБ", date: date, signed: -amount, note: note, original: amount, currency: "UAH") }
func operation(_ row: BankRow, _ kind: Kind, _ category: String = "Без категорії") -> Operation {
    var o = Operation(id: "op-" + row.note, kind: kind, amount: abs(row.signed), date: row.date, category: category, note: row.note, account: "card")
    o.bankKey = row.key; o.importBatch = "new"; o.sourceBank = row.source
    return o
}
var base = Database()
base.accounts = [Account(id: "card", name: "Card", opening: 1_000_000)]
base.obligations = [Obligation(id: "phone", kind: .installment, name: "Phone", target: 60_000, paid: 10_000, monthly: 10_000, due: now.addingTimeInterval(-32 * day))]
base.subscriptions = [SubscriptionRecord(id: "video", name: "Video", amount: 17_900, currency: "UAH", next: now.addingTimeInterval(-day))]
let first = row(10_000, "Phone 1", now.addingTimeInterval(-32 * day)), second = row(10_000, "Phone 2", now.addingTimeInterval(-day))
let video = row(17_900, "VIDEO", now.addingTimeInterval(-day)), laptop = row(20_000, "Laptop", now.addingTimeInterval(-2 * day)), music = row(9_900, "Music", now.addingTimeInterval(-2 * day))
let coffee = row(5_000, "TEST COFFEE", now.addingTimeInterval(-3 * day))
let rows = [second, first, video, laptop, music, coffee]
let operations = [operation(second, .creditRepayment), operation(first, .creditRepayment), operation(video, .expense, "Дім"), operation(laptop, .creditRepayment), operation(music, .expense), operation(coffee, .expense, "Кава")]
var choices = FinamiStatementChoices(account: "card", rows: rows)
choices.installments = [first.id: .init(contract: "phone", mode: .current), second.id: .init(contract: "phone", mode: .current)]
choices.subscriptions = [video.id: "video"]
choices.newInstallments = [laptop.id: .init(name: "Laptop", total: 5, paidCount: 1)]
choices.newSubscriptions = [music.id: .init(name: "Music", period: .month)]
choices.categories = [coffee.id: .init(kind: .expense, category: "Кава")]
choices.waiting = [(key: coffee.key, name: "Club")]

let done = try FinamiImportPreparation.prepare(before: base, operations: operations, recordUndo: false, choices: choices)
let d = done.database, records = d.paidRecords ?? []
check(d.operations.count == 6 && records.count == 5, "every row has its operation, five of them their payment (\(records.count))")
let phone = d.obligations.first { $0.id == "phone" }!
check(phone.paid == 30_000 && phone.due > now && records.filter { $0.paymentID == "phone" }.count == 2, "two months of one contract, in the order of their dates")
check(d.obligations.contains { $0.name == "Laptop" && $0.paid == 20_000 && $0.remaining == 80_000 } && d.subscriptions?.count == 2, "a new contract and a new subscription")
check((d.subscriptions?.first { $0.id == "video" }?.next ?? now) > now, "the next date of the subscription")
check(finamiIntelligentCategory("TEST COFFEE", kind: .expense, allowed: ["Кава"], learned: d.merchantRules ?? [:]) == "Кава", "the category is remembered in the same write")
let bytes = try JSONDecoder().decode(Database.self, from: done.bytes)
check(bytes.operations == d.operations && bytes.paidRecords?.count == 5 && bytes.obligations == d.obligations && bytes.subscriptions?.count == 2 && bytes.merchantRules == d.merchantRules, "the bytes of one file have all of it")
check(done.notes == ["Створено розстрочку «Laptop».", "Створено підписку «Music».", "Оплата «Club» чекає на твоє рішення: витрату записано, підписку не змінено. Відкрий її деталі й прив’яжи списання.", "Платіж зараховано до «Phone».", "Платіж зараховано до «Phone».", "Оплату зараховано до «Video»."], "one honest line for each: \(done.notes)")

// «Одна покупка» by a person is remembered with the import; a pair the import joined itself, or a similar name, is not.
var shops = base, noted = operation(first, .expense)
noted.id = "noted"; noted.note = "OTHER PLACE"; noted.captureSource = "Bank message"; shops.operations = [noted]
let shopKey = FinamiShopAliases.key("OTHER PLACE", first.note)
for (answer, saved) in [([first.id: "noted"], shopKey.map { [$0: ["noted"]] }), ([:], nil)] {
    let result = try FinamiImportPreparation.prepare(before: shops, operations: shops.operations, recordUndo: false, choices: FinamiStatementChoices(account: "card", rows: [first], joined: answer))
    check(shopKey != nil && result.database.shopPairs == saved, "only an answer of a person teaches a pair of names")
    let kept = try JSONDecoder().decode(Database.self, from: result.bytes)
    check(kept.shopPairs == saved, "it is kept in the file")
}
// What cannot be linked stays an ordinary operation, and the import is not lost.
var changed = base; changed.obligations[0].paid = 60_000
let late = try FinamiImportPreparation.prepare(before: changed, operations: operations, recordUndo: false, choices: choices)
check(late.database.operations.count == 6 && !(late.database.paidRecords ?? []).contains { $0.paymentID == "phone" } && late.database.obligations[0].paid == 60_000, "a contract paid in the meantime is not changed")
check(late.notes.filter { $0.hasPrefix("Платіж не прив’язано до «Phone»") }.count == 2 && late.notes.contains("Оплату зараховано до «Video»."), "it is said, and the other links are done")
// The second debit is never applied to the month of the first one.
var torn = operations; torn[1].date = now.addingTimeInterval(3 * day)
let gap = try FinamiImportPreparation.prepare(before: base, operations: torn, recordUndo: false, choices: choices)
check(!(gap.database.paidRecords ?? []).contains { $0.paymentID == "phone" } && gap.database.obligations[0] == base.obligations[0], "after a refused payment the next one is refused too")
// A rule is learned only from a recorded row.
var other = operations; other[5].category = "Інше"
let unlearned = try FinamiImportPreparation.prepare(before: base, operations: other, recordUndo: false, choices: choices)
check(unlearned.database.merchantRules == nil, "a category that was not recorded is not learned")
let plain = try FinamiImportPreparation.prepare(before: base, operations: operations, recordUndo: false, choices: FinamiStatementChoices(account: "card", rows: rows))
check(plain.notes.isEmpty && plain.database.paidRecords == nil && plain.database.obligations == base.obligations, "without choices only the operations")
var linked = base; linked.operations = [operation(first, .creditRepayment)]
linked.paidRecords = [FinamiPaidRecord(paymentID: "phone", scheduledDate: first.date, paidDate: first.date, amount: 10_000, currency: "UAH", accountID: "card", operationID: linked.operations[0].id)]
check((try? FinamiImportPreparation.prepare(before: linked, operations: [], recordUndo: false, choices: choices)) == nil, "the protection of linked operations stays")
// No. 20: the review calculates its facts once for a version of the database, and they are the same as without the memo.
let memo = FinamiMemo<UInt64, Int>(); var made = 0
func count(_ key: UInt64) -> Int { memo.value(for: key) { made += 1; return made } }
check(count(1) == 1 && count(1) == 1 && made == 1, "redraws of one version calculate once")
check(count(2) == 2 && count(1) == 3, "another version calculates again")
var known = base; known.operations = [operation(coffee, .expense, "Кава")]; known.removedBankKeys = ["card": [music.key]]
var file = BankBatch(); file.rows = rows
let facts = FinamiStatementFacts(file, account: "card", history: known.operations, in: known)
check(facts.rows.map(\.id) == rows.filter { $0.id != coffee.id }.map(\.id) && facts.removed == [music.id], "the recorded row is left out, the deleted one is known")
let manual = Operation(id: "manual", kind: .expense, amount: 20_000, date: laptop.date, category: "Інше", note: "Laptop", account: "card")
let after = FinamiStatementFacts(file, account: "card", history: known.operations + [manual], in: known)
check(facts.similar(laptop).isEmpty && after.similar(laptop).map(\.id) == ["manual"], "a record added in the meantime is seen by the next facts")
// A rounded first debit cannot determine the total of an uneven contract.
do {
    func amounts(_ t: Int64?, _ p: Int64?, _ count: Int = 1) -> FinamiInstallmentAmounts? {
        FinamiInstallmentAmounts(amount: 33_333, total: 3, paidCount: count, exactTarget: t, exactPaid: p)
    }
    check(amounts(nil,nil)?.remaining == 66_666, "equal estimate is explicit")
    check(amounts(100_000,33_333)?.remaining == 66_667, "contract keeps its last cent")
    check(amounts(100_000,66_667,2)?.remaining == 33_333, "previous payments can differ")
    check(amounts(100_000,100_000,3)?.remaining == 0, "last payment can close exactly")
    check(amounts(100_000,nil) == nil && amounts(nil,33_333) == nil, "missing half must not fall back to an estimate")
    check(amounts(100_000,33_334) == nil && amounts(100_000,33_333,2) == nil, "first and subsequent amounts are consistent")
    check(amounts(100_000,100_001,2) == nil && amounts(100_000,100_000,2) == nil && amounts(100_000,99_999,3) == nil, "invalid settlement rejected")
    check(amounts(Int64.max,33_333) == nil && FinamiInstallmentAmounts(amount: Int64.max, total: 600, paidCount: 1) == nil, "no overflow")
    let entry = row(33_333, "Uneven", now.addingTimeInterval(-day))
    var plan = FinamiStatementChoices(account: "card", rows: [entry])
    plan.newInstallments = [entry.id: .init(name: "Uneven", total: 3, paidCount: 2, exactTarget: 100_000, exactPaid: 66_667)]
    let saved = try FinamiImportPreparation.prepare(before: base, operations: [operation(entry, .creditRepayment)], recordUndo: false, choices: plan)
    let opened = try JSONDecoder().decode(Database.self, from: saved.bytes)
    let contract = opened.obligations.first { $0.name == "Uneven" }
    check(contract?.paid == 66_667 && contract?.remaining == 33_333, "exact totals survive import and reopening")
    let history = (opened.paidRecords ?? []).filter { $0.paymentID == contract?.id }
    check(history.count == 1 && history.first?.amount == 33_333 && opened.operations.count == 1, "no invented old debit or duplicate history")
}
print(failures == 0 ? "STATEMENT SAVE: OK" : "FAIL: \(failures) checks"); if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiStatementSubscriptions.swift Finora/FinamiIncomingChoice.swift Finora/FinamiImportPreparation.swift Finora/FinamiStatementSave.swift Finora/FinamiStatementFacts.swift Finora/FinamiStatementRepeats.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
s = Path('Finora/BankImport.swift').read_text(encoding='utf-8')
save = s.split('struct BankReview: View')[1].split('    func save() {')[1].split('private struct SubscriptionDraftForm')[0]
assert 's.saveStatement(' in save and 's.change' not in save and 's.perform' not in save
print('PASS: the import screen writes once (source check)')
# No. 2 and 10: a refused token never replaces the working one, and requests share one session.
load = s.split('    func loadAccounts() {')[1].split('    func fetchMono() {')[0]
assert 0 < load.index('MonoAPI.get(') < load.index('MonoKeychain.save(value)')
assert s.count('URLSession(') == 1 and 'private static let session = URLSession(' in s
# No. 9: the size is known before a file is read or unpacked.
pick = s.split('private func importFiles(')[1].split('    func loadAccounts() {')[0]
assert pick.index('.fileSizeKey') < pick.index('30_000_000') < pick.index('StatementPDF.read(url)')
book = s.split('private func readXLSX(')[1].split('private func readCSV(')[0]
assert book.index('60_000_000') < book.index('sheet.parse(entry(')
print('PASS: the token, the session and the sizes (source check)')
PY
