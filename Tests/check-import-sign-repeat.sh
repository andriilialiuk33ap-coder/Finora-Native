#!/usr/bin/env bash
# A row that an earlier version recorded with the wrong sign is asked about when the same file comes again. A real purchase and
# its return stay two operations. Nothing is changed, joined or thrown away without a person. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func check(_ ok: Bool, _ label: String) { if ok { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let header = ["Дата", "Опис", "Сума", "Комісія", "Тип операції"], when = "05.12.2026 10:00"
func line(_ note: String, _ sum: String, _ type: String, fee: String = "", date: String = when) -> [String] { [date, note, sum, fee, type] }
func read(_ lines: [[String]], name: String = "bank.csv") -> BankBatch { try! bankTableBatch([header] + lines, format: "CSV", name: name) }
/// The same row as the earlier version read it: only the sign (and the fee) is different.
func before(_ row: BankRow, fee: Int64? = nil) -> BankRow { var r = row; r.signed = 0 - row.signed; r.signDoubt = nil; r.directionUnknown = nil; r.warning = nil; if let fee { r.fee = fee }; return r }
func book() -> Database { var d = Database(); d.accounts = [Account(id: "card", name: "Card"), Account(id: "other", name: "Other")]; return d }
func record(_ row: BankRow, _ d: inout Database, account: String = "card") {
    var o = Operation(kind: row.signed < 0 ? .expense : .income, amount: abs(row.signed), date: row.date, note: row.note, account: account)
    o.bankKey = row.key; o.sourceBank = row.source; d.operations.append(o)
}
func balance(_ d: Database) -> Int64 { d.operations.filter { $0.account == "card" }.reduce(0) { $0 + $1.signedNative } }
struct Result: Equatable { var added = 0, asked = 0, known = 0 }
/// The default import of BankReview: a row with any question waits. turnedOn: the person turns every waiting row on.
func load(_ batch: BankBatch, _ d: inout Database, turnedOn: Bool = false) -> Result {
    let facts = FinamiStatementFacts(batch, account: "card", history: d.operations, in: d)
    func unclear(_ r: BankRow) -> Bool { r.warning != nil || r.directionUnknown == true }
    let free = facts.rows.filter { facts.similar($0).isEmpty && facts.otherKeys.check($0) == .none && !unclear($0) && !facts.removed.contains($0.id) }
    let review = FinamiStatementReview(facts, answered: Set(free.map(\.id)), moving: [], unclear: unclear)
    let chosen = turnedOn ? facts.rows : free
    for row in chosen { record(row, &d) }
    return Result(added: chosen.count, asked: review.waiting.count, known: batch.rows.count - facts.rows.count)
}
func reopened(_ d: Database) -> Database { try! JSONDecoder().decode(Database.self, from: JSONEncoder().encode(d)) }

// 1. The deposit that was recorded as spending.
let deposit = read([line("Каса", "1000,00", "Поповнення готівкою")])
check(deposit.rows.map(\.signed) == [100_000] && deposit.rows[0].directionAnswered == nil && deposit.rows[0].signDoubt == true, "the direction comes from the type and is not an answer of a person")
var d = book(); record(before(deposit.rows[0]), &d)
check(load(deposit, &d) == Result(asked: 1) && balance(d) == -100_000, "the same file with the right sign asks and adds nothing")
let old = d.operations[0].id
check(FinamiStatementFacts(deposit, account: "card", history: d.operations, in: d).earlier[deposit.rows[0].id]?.map(\.id) == [old], "the question shows the old record")
d = reopened(d); check(load(deposit, &d) == Result(asked: 1) && d.operations.count == 1, "a skipped row is asked about again, also after the app is opened again")
var on = d; check(load(deposit, &on, turnedOn: true).added == 1 && balance(on) == 0, "only a person can record it as one more operation")
var fixed = d; fixed.operations[0].kind = .income
check(load(deposit, &fixed) == Result(asked: 1) && balance(fixed) == 100_000, "after the old record is corrected by hand nothing is added")
var deleted = d; deleted.removedBankKeys = ["card": [d.operations[0].bankKey!]]; deleted.operations = []
check(load(deposit, &deleted) == Result(added: 1) && balance(deleted) == 100_000 && load(deposit, &deleted) == Result(known: 1), "after the old record is deleted the right one is recorded once")

// 2. A long dash that was lost.
let dash = read([line("Крамниця", "—100,00", ""), line("Кава", "-5,00", "")])
d = book(); record(before(dash.rows[0]), &d); record(dash.rows[1], &d)
check(load(dash, &d) == Result(asked: 1, known: 1) && balance(d) == 9_500, "a dash that was read as money in is asked about")

// 2a. A total under the table once made a purchase money in.
let total = read([line("Крамниця", "100", "Покупка"), ["", "Разом", "-500", "", ""]])
check(total.rows.map(\.signed) == [-10_000], "a total does not decide the direction of a purchase")
d = book(); record(before(total.rows[0]), &d); check(load(total, &d) == Result(asked: 1) && balance(d) == 10_000, "the purchase that was recorded as money in is asked about")
let bare = read([line("Крамниця", "100", ""), ["", "Разом", "-500", "", ""]])
check(bare.rows.map(\.directionUnknown) == [true], "without a type the person says the direction")
d = book(); record(before(bankApplyDirections(bare, ["": .outgoing]).rows[0]), &d)
check(load(bankApplyDirections(bare, ["": .outgoing]), &d) == Result(asked: 1), "and after the answer the old record is still found")

// 3. A purchase and its return.
let pair = read([line("Крамниця", "100,00", "Покупка", date: "05.12.2026"), line("Крамниця", "100,00", "Повернення", date: "05.12.2026")])
func only(_ i: Int, answered: Bool = false) -> BankBatch { var b = pair; b.rows = [pair.rows[i]]; if answered { b.rows[0].directionAnswered = true; b.rows[0].signDoubt = nil }; return b }
check({ var a = pair.rows[0]; a.signed = -a.signed; return a.key == pair.rows[1].key }(), "without a time the two keys differ only by the sign")
d = book(); check(load(pair, &d) == Result(added: 2) && balance(d) == 0 && load(pair, &d) == Result(known: 2), "one file: both are recorded, again adds nothing")
d = book(); _ = load(only(0), &d); check(load(only(1), &d) == Result(asked: 1), "the return alone in another file, direction by the type: a question")
d = book(); _ = load(only(0), &d); check(load(only(1, answered: true), &d) == Result(asked: 1), "the same with the answer of a person")
d = book(); _ = load(only(0), &d); check(load(pair, &d) == Result(added: 1, known: 1) && balance(d) == 0, "the whole file after the purchase: the return is recorded")
let signed = read([line("Крамниця", "-100,00", "Покупка", date: "05.12.2026"), line("Крамниця", "100,00", "Повернення", date: "05.12.2026")])
var back = signed; back.rows = [signed.rows[1]]; var buy = signed; buy.rows = [signed.rows[0]]
d = book(); _ = load(buy, &d)
check(load(back, &d) == Result(asked: 1), "a real return alone, in a table with signs: a question, not a refusal")
check(load(back, &d, turnedOn: true).added == 1 && balance(d) == 0, "the person adds it")
d = reopened(d); check(load(back, &d) == Result(known: 1) && load(signed, &d) == Result(known: 2) && d.operations.count == 2, "after both are added on purpose no file asks or adds again")
let later = read([line("Крамниця", "-100,00", "Покупка", date: "05.12.2026"), line("Крамниця", "100,00", "Повернення", date: "06.12.2026")])
d = book(); check(load(later, &d) == Result(added: 2), "a return on another day is not asked about")

// 3a. The old file had no signs, the new one of the same bank has them.
let plusOnly = read([line("Каса", "+1000,00", "Поповнення готівкою")])
let wider = read([line("Каса", "1000,00", "Поповнення готівкою"), line("Кава", "-5,00", "Покупка")])
for (name, file, added) in [("a plus", plusOnly, 0), ("a wider statement with a real minus", wider, 1)] {
    d = book(); record(before(deposit.rows[0]), &d)
    check(load(file, &d) == Result(added: added, asked: 1) && balance(d) == -100_000 - Int64(added) * 500, "\(name): the old deposit is a question")
}
let columns = try! bankTableBatch([["Дата", "Опис", "Дебет", "Кредит"], [when, "Каса", "", "1000,00"]], format: "CSV", name: "bank.csv")
d = book(); record(before(deposit.rows[0]), &d); check(load(columns, &d) == Result(asked: 1), "debit and credit columns too")

// 3b. The bank of the file or the fee is read differently.
let renamed = read([line("Каса", "1000,00", "Поповнення готівкою")], name: "monobank.csv")
d = book(); record(before(deposit.rows[0]), &d)
check(renamed.rows[0].source != deposit.rows[0].source && load(renamed, &d) == Result(asked: 1), "a renamed file asks")
let withFee = read([line("Каса", "1000,00", "Поповнення готівкою", fee: "0,25")])
var quiet = withFee; quiet.rows[0].warning = nil
d = book(); record(before(deposit.rows[0]), &d); check(load(quiet, &d) == Result(asked: 1), "another fee asks, also without its own warning")
var bar = deposit; bar.rows[0].note = "Каса | 5"
d = book(); record(before(bar.rows[0]), &d); check(load(bar, &d) == Result(asked: 1), "a text with the separator of the key")

// 3c. More records than rows.
let bothSigns = read([line("Каса", "-1000,00", "Зняття готівки"), line("Каса", "1000,00", "Поповнення готівкою")])
d = book(); record(bothSigns.rows[0], &d); check(load(bothSigns, &d) == Result(added: 1, known: 1), "one record for one row: nothing to ask")
d = book(); record(bothSigns.rows[0], &d); record(bothSigns.rows[0], &d)
check(FinamiStatementFacts(bothSigns, account: "card", history: d.operations, in: d).earlier[bothSigns.rows[1].id]?.count == 2, "two records for one row: both are shown, none is called the repeat")

// 4. The earlier version gave a payment and a deposit of one file the same key.
let mixed = read([line("Каса", "100,00", "Зняття готівки"), line("Каса", "100,00", "Поповнення готівкою")])
d = book(); record(mixed.rows[0], &d); record(mixed.rows[0], &d)
check(load(mixed, &d) == Result(asked: 1, known: 1) && balance(d) == -20_000, "two records with one key: the second one is the wrong sign, not a new row")

// 5. Several equal rows and another account.
let three = read([line("Каса", "100,00", "Поповнення готівкою"), line("Каса", "100,00", "Поповнення готівкою"), line("Каса", "100,00", "Поповнення готівкою")])
d = book(); for r in three.rows { record(before(r), &d) }
check(load(three, &d) == Result(asked: 3) && d.operations.count == 3, "three equal rows are three questions")
d = book(); record(before(deposit.rows[0]), &d, account: "other"); check(load(deposit, &d) == Result(added: 1), "a record of another account is not the same row")

// 6. A fee that was read wrong together with the sign.
let fee = read([line("Каса", "1000,00", "Поповнення готівкою", fee: "100/50")])
check(fee.rows[0].warning?.contains("Комісію не прочитано") == true && before(fee.rows[0], fee: 1_005_000).key != before(fee.rows[0]).key, "the key with the old fee is another key")
d = book(); record(before(fee.rows[0], fee: 1_005_000), &d)
check(load(fee, &d) == Result(asked: 1) && d.operations.count == 1, "the warning about the fee keeps the row waiting")
check(FinamiStatementFacts(fee, account: "card", history: d.operations, in: d).earlier[fee.rows[0].id]?.count == 1, "and the old record is shown beside it")

// 7. A number of the bank: the key has no sign. Tables have no such numbers.
check(deposit.rows[0].reference == nil, "a table row has no number");
var numbered = deposit; numbered.rows[0].reference = "77"
d = book(); record(before(numbered.rows[0]), &d)
check(load(numbered, &d) == Result(known: 1) && balance(d) == -100_000, "with a number the row is known; the wrong old record stays")

if failures > 0 { print("FAILED: \(failures)"); exit(1) }
print("ALL PASS")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiStatementSubscriptions.swift Finora/FinamiIncomingChoice.swift Finora/FinamiImportPreparation.swift Finora/FinamiStatementSave.swift Finora/FinamiStatementFacts.swift Finora/FinamiStatementRepeats.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
