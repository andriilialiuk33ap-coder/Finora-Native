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

// 1. A total with a date is shown with a warning and is not chosen.
let head = ["Дата", "Опис", "Сума", "Статус", "Тип", "Комісія", "MCC"]
func sheet(_ rows: [[String]]) -> BankBatch { try! bankTableBatch([head] + rows, format: "CSV", name: "t.csv") }
func row(_ note: String, _ amount: String, status: String = "Проведено", type: String = "", fee: String = "", mcc: String = "", date: String = "31.12.2026") -> [String] { [date, note, amount, status, type, fee, mcc] }
func warned(_ r: BankRow?) -> Bool { r?.warning?.hasPrefix("Схоже на підсумок виписки") == true }
func both(_ a: [String], _ b: [String]) -> [BankBatch] { [sheet([a, b]), sheet([b, a])] }
func shop(_ b: BankBatch) -> BankRow { b.rows.first { $0.note == "Крамниця" }! }
func other(_ b: BankBatch) -> BankRow { b.rows.first { $0.note != "Крамниця" }! }
let purchase = row("Крамниця", "-500", date: "01.12.2026")
for note in ["Разом", "РАЗОМ:", "  разом   за  період ", "Усього", "Всього за грудень", "Разом за 1–31 грудня 2026", "Всього операцій: 15", "Підсумок дня", "Підсумки за місяць", "Залишок на кінець", "Залишок на 31.12.2026", "Залишок на початок періоду", "Вхідний залишок", "Вихідний залишок", "Баланс на початок", "Баланс", "Оборот за дебетом", "Загальна сума: разом", "Итого", "Total", "TOTAL:", "Total for the period", "Grand total", "Closing balance", "Opening balance"] {
    let files = both(purchase, row(note, "-500"))
    check(files.allSatisfy { $0.rows.count == 2 && warned(other($0)) && shop($0).warning == nil }, "«\(note)» is asked about, in both orders")
    check(files.allSatisfy { var d = book(); return load($0, &d) == Result(added: 1, asked: 1) && balance(d) == -50_000 }, "«\(note)» is not added by itself")
}
for note in ["Разом Маркет", "Магазин Разом", "Total Energies", "TOTAL 4521", "Баланс Кафе", "Фітнес Баланс", "Всього потроху", "Поповнення балансу", "Списання залишку", "Усмішка", "Сума", "За період", "Підсумкова робота", "Totally Shop", "Крамниця · Разом"] {
    let b = both(purchase, row(note, "-500")); check(b.allSatisfy { $0.rows.allSatisfy { $0.warning == nil } && $0.rows.map(\.signed) == [-50_000, -50_000] }, "«\(note)» is an ordinary operation")
}
check(sheet([row("Total", "-500", mcc: "5541")]).rows[0].warning == nil, "a card purchase with an MCC is not a total")
check(warned(sheet([row("", "-500", type: "Залишок на кінець")]).rows[0]), "the total is named in the column of the type")
check(warned(sheet([row("-", "-500", type: "Разом")]).rows[0]), "a dash is not a description")
let parts = try! bankTableBatch([["Дата", "Контрагент", "Опис", "Сума"], ["31.12.2026", "Total", "Паливо", "-500"], ["31.12.2026", "Разом", "Разом за період", "-500"]], format: "CSV")
check(parts.rows.map(warned) == [false, true], "every description of the row must say total")
let columns = try! bankTableBatch([["Дата", "Опис", "Дебет", "Кредит"], ["01.12.2026", "Крамниця", "500", ""], ["31.12.2026", "Разом", "500", "700"]], format: "CSV")
check(columns.rows.map(warned) == [false, true] && columns.rows.map(\.signed) == [-50_000, 20_000], "debit and credit")

// A date can be part of a summary heading. Zero-filled merchant codes do not prove a purchase.
for (label, code) in [("Разом: 31.12.2026", ""), ("TOTAL: 2026-12-31", ""), ("Разом: 29.02.2028", "0"), ("Разом", "0000"), ("Разом", "0"), ("Разом за період", "0000")] {
    let totalLine = row(label, "-500", mcc: code)
    for batch in both(purchase, totalLine) {
        check(warned(other(batch)) && !warned(shop(batch)), "only the summary waits: \(label) MCC \(code)")
        var ledger = book()
        check(load(batch, &ledger) == Result(added: 1, asked: 1) && balance(ledger) == -50_000, "the summary does not double spending")
        ledger = reopened(ledger)
        check(load(batch, &ledger) == Result(asked: 1, known: 1) && balance(ledger) == -50_000, "reopen and import again: no extra charge")
    }
    check(both(row("Крамниця", "100"), totalLine).allSatisfy { shop($0).directionUnknown == true }, "the summary cannot set another sign")
}
for (label, code) in [("TOTAL 4521", "0000"), ("Разом Маркет", "0"), ("Разом: 31.02.2026", ""), ("TOTAL 2026-12-31 4521", ""), ("Total", "5541")] {
    check(!warned(sheet([row(label, "-500", mcc: code)]).rows.first), "keep real or numbered stores: \(label)")
}

// 2. No other warning is lost.
check({ let w = sheet([row("Разом", "-500", status: "Код 7")]).rows[0]; return warned(w) && w.warning!.contains("Статус «Код 7»") }(), "with an unknown status")
check({ let w = sheet([row("Разом", "-500", fee: "5")]).rows[0]; return warned(w) && w.warning!.contains("Комісія окремо") && w.fee == 500 }(), "with a fee")
check({ let w = sheet([row("Разом", "-500", fee: "5/00")]).rows[0]; return warned(w) && w.warning!.contains("Комісію не прочитано") }(), "with a damaged fee")
check(sheet([row("Разом", "-500", status: "Відхилено"), purchase]).skipped.count == 1, "a refused one is still left out")

// 3. The person can confirm a real purchase, and a repeat adds nothing.
let totals = sheet([purchase, row("Total", "-500")])
var d = book(); check(load(totals, &d, turnedOn: true).added == 2 && balance(d) == -100_000, "the person turns the row on")
check(load(totals, &d) == Result(known: 2) && d.operations.count == 2, "then the same file adds nothing")
d = book(); _ = load(totals, &d); check(load(totals, &d) == Result(asked: 1, known: 1) && balance(d) == -50_000, "a row that was left out is asked about again")
d = book(); record(totals.rows[1], &d); check(load(sheet([row("Total", "-500")]), &d) == Result(known: 1), "a total that an earlier version recorded is known")

// 4. A sign of a doubtful row: no direction is guessed from it, in either way.
let doubtful = [("a total", row("Разом", "-500")), ("a balance with a plus", row("Залишок на кінець", "+500")), ("an unknown status", row("Інша", "-500", status: "Код 7")), ("a partial operation", row("Інша", "-500", status: "Частково виконано"))]
for (name, line) in doubtful {
    func beside(_ type: String) -> [BankRow] { both(row("Крамниця", "100", type: type, date: "01.12.2026"), line).map(shop) }
    check(beside("").allSatisfy { $0.signed == 10_000 && $0.directionUnknown == true }, "\(name): an amount without a type is asked about")
    check(beside("Покупка").allSatisfy { $0.signed == 10_000 && $0.directionUnknown == true }, "\(name): a purchase is asked about")
    check(beside("Зарахування").allSatisfy { $0.signed == 10_000 && $0.directionUnknown != true }, "\(name): a deposit is money in")
    let proved = [sheet([row("Крамниця", "100", date: "01.12.2026"), line, row("Кава", "-5")]), sheet([row("Кава", "-5"), line, row("Крамниця", "100", date: "01.12.2026")])]
    check(proved.map(shop).allSatisfy { $0.signed == 10_000 && $0.directionUnknown != true }, "\(name): a real operation with a sign decides")
}
let own = both(row("Крамниця", "+100", status: "Код 7"), row("Інша", "-500", status: "Код 7"))
check(own.map(shop).allSatisfy { $0.signed == 10_000 && $0.directionUnknown != true && $0.warning != nil }, "a written plus of the row itself is its direction")
let unsigned = both(row("Крамниця", "100", type: "Покупка"), row("Разом", "500"))
check(unsigned.map(shop).allSatisfy { $0.signed == -10_000 && $0.directionUnknown != true }, "a total without a sign changes nothing: a purchase is spending")
check(both(row("Крамниця", "100", type: "Покупка"), row("Інша", "500", status: "Код 7", type: "Покупка")).map(shop).allSatisfy { $0.signed == -10_000 }, "the same with an unknown status")

if failures > 0 { print("FAILED: \(failures)"); exit(1) }
print("ALL PASS")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiStatementSubscriptions.swift Finora/FinamiIncomingChoice.swift Finora/FinamiImportPreparation.swift Finora/FinamiStatementSave.swift Finora/FinamiStatementFacts.swift Finora/FinamiStatementRepeats.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
