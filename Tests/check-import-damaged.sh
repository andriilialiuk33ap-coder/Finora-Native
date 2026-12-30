#!/usr/bin/env bash
# A bank table: the direction by the action and not by the word «cash», a status by whole words, a damaged amount is never
# read as another number, and a sign counts only in an amount that was read. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
func table(_ rows: [[String]], format: String = "CSV") -> BankBatch? { try? bankTableBatch(rows, format: format) }
let typedHeader = ["Дата", "Тип операції", "Сума", "Опис"], plainHeader = ["Дата", "Сума", "Опис"]
func plain(_ amounts: [String], format: String = "CSV") -> BankBatch? { table([plainHeader] + amounts.map { ["10.12.2026", $0, "Рядок"] }, format: format) }
func signs(_ b: BankBatch?) -> [Int64] { b?.rows.map(\.signed) ?? [] }
func asked(_ b: BankBatch?) -> [Bool] { b?.rows.map { $0.directionUnknown == true } ?? [] }

// 1. Direction.
func direction(_ type: String) -> String {
    guard let row = table([typedHeader, ["10.12.2026", type, "100,00", "Рядок"]])?.rows.first else { return "none" }
    return row.directionUnknown == true ? "ask" : row.signed < 0 ? "out" : "in"
}
for t in ["Поповнення готівкою", "Внесення готівки", "Поповнення рахунку готівкою", "Безготівкове зарахування", "Зарахування безготівкове", "Вхідний безготівковий переказ", "Безготівковий переказ вхідний", "Повернення", "Повернення товару", "Повернення на кредитну картку", "Видача кредиту", "Повернення комісії", "Повернення комісії за кредит", "Fee refund", "Зарахування без комісії", "Зарплата за листопад"] {
    check(direction(t) == "in", "«\(t)» is money in: \(direction(t))")
}
for t in ["Видача готівки", "Зняття готівки", "Отримання готівки", "Оплата готівкою", "Безготівкова оплата", "Вихідний безготівковий переказ", "Безготівковий переказ вихідний", "Поповнення мобільного", "Списання", "Комісія", "Комісія за зарахування", "Комісія за поповнення", "Комісія за переказ", "Плата за обслуговування", "Комісія за вхідний переказ", "Комісія за повернення товару", "Комісія за повернення кредиту", "Fee for incoming transfer"] {
    check(direction(t) == "out", "«\(t)» is spending: \(direction(t))")
}
for t in ["Безготівковий переказ", "Переказ готівкою", "Операція з готівкою", "Повернення кредиту", "Повернення боргу", "Повернення позики", "Списання/Зарахування", "Поповнення дебетової картки", "Комісія, зарахування", "Видача кредиту готівкою", "Отримання кредиту готівкою", "Комісія за переказ, повернено"] {
    check(direction(t) == "ask", "«\(t)» is asked about: \(direction(t))")
}

// 2. Status.
func status(_ text: String) -> String {
    let b = table([["Дата", "Сума", "Опис", "Статус"], ["10.12.2026", "-1,00", "Контроль", "Проведено"], ["10.12.2026", "-5,00", "Рядок", text]])
    guard let b, b.rows.first?.signed == -100, b.rows.first?.warning == nil else { return "the control row is lost" }
    guard let row = b.rows.first(where: { $0.signed == -500 }) else {
        return b.rows.count == 1 && b.rejected == 1 && b.skipped.map(\.line) == [3] && b.skipped[0].reason == "операцію не проведено: статус «\(text)»" ? "refused" : "skipped otherwise"
    }
    return row.warning == nil ? "done" : "unknown"
}
for t in ["Незавершена", "Непідтверджена", "Неоплачено", "Непроведено", "Невиконано", "unconfirmed", "incomplete", "unsettled", "unapproved", "unposted", "unprocessed", "undone", "Uncompleted", "non-approved", "Виконується", "В процесі виконання", "Awaiting approval", "Списання заплановано", "Scheduled", "Завершується", "Ще не проведено", "Not yet completed", "Платіж не пройшов", "Операцію не проведено", "Не проведено через помилку", "Не виконано", "Не вдалося провести", "Платіж не прийнято, помилка"] {
    check(status(t) == "refused", "status «\(t)» is not carried out: \(status(t))")
}
for t in ["Частково виконано", "Виконано частково", "Виконано не повністю", "Неповністю виконано", "Не повністю виконано, очікує", "Partially completed", "Виконано 50%", "Частково скасовано", "Не скасовано", "Не потребує підтвердження, виконано", "Виконано. Не потребує підтвердження", "Потребує підтвердження", "Не потребує підтвердження", "Виконання", "Завершення", "Проведення", "Списання", "Виконати", "На виконанні", "Виконано, без резерву", "Виконано, не підтверджено", "Успішно скасовано", "Проведено з помилкою", "Completion", "Approval", "Informed", "Universal", "Нова", "Інше"] { check(status(t) == "unknown", "status «\(t)» waits for the person: \(status(t))") }
for t in ["Проведено", "Виконана", "Успішна", "Завершено", "Підтверджено", "Completed", "APPROVED", "Settled", "Posted", "Processed", "OK", "ОК", "Операцію виконано", "Оплачено", "Проведена", "Завершений", "Успішний платіж", "Списано", "Successful", "Complete"] {
    check(status(t) == "done", "status «\(t)» is carried out: \(status(t))")
}

// 3. Amount cells.
for t in ["—100,00", "–100,00", "−100,00", "‒100,00", "‑100,00", "-100,00", "(100,00)", "— 100,00 грн", "UAH -100.00", "-100,00 грн."] { check(bankLooseMinor(t) == -10_000, "«\(t)» is minus one hundred: \(String(describing: bankLooseMinor(t)))") }
for t in ["100,00", "+100,00", "100,00 ₴", "₴100.00", "UAH 100,00", "100,00 грн.", "100 грн.", "100,00 гривень", "100.00 PLN", "$100.00", "€ 100,00", "0100,00", "100,00  ₴", "USD 100,00 $"] { check(bankLooseMinor(t) == 10_000, "«\(t)» is one hundred: \(String(describing: bankLooseMinor(t)))") }
check(bankLooseMinor("1 234,56") == 123_456 && bankLooseMinor("1\u{00A0}234,56") == 123_456 && bankLooseMinor("1\u{202F}234,56") == 123_456 && bankLooseMinor("1'234.56") == 123_456 && bankLooseMinor("1’234,56") == 123_456, "groups of thousands")
check(bankLooseMinor("1.234,56") == 123_456 && bankLooseMinor("1,234.56") == 123_456 && bankLooseMinor("12.345.678,90") == 1_234_567_890 && bankLooseMinor("1 234 567") == 123_456_700 && bankLooseMinor("1234,56") == 123_456 && bankLooseMinor("(12.50)") == -1_250, "both separators in their places")
for t in ["100/50", "1e5", "1E5", "12a34", "100-50", "10:50", "--5", "5-", "100,00 / 50,00", "#REF!", "+", "—", "", "грн", "xx100", "100abc", "1,2.34", "1.23,45", "12 34", "1 23,45", "1 2345", "100 шт", "(100,00", "100,00*", "(+100)", "(-100)", "+(100)", "-(100,00)", "1 234,5 6", "1,234.5 6", "1 234, 56", "1.234,5 6", "100, 50", "USD 100 UAH", "$100 €", "1,234.567,89"] { check(bankLooseMinor(t) == nil, "«\(t)» is not an amount: \(String(describing: bankLooseMinor(t)))") }
check(bankLooseMinor("1E3", exactDot: true) == 100_000 && bankLooseMinor("-1.5E-1", exactDot: true) == -15 && bankLooseMinor("1.234E1", exactDot: true) == 1_234 && bankLooseMinor("1e400", exactDot: true) == nil, "a number of an Excel cell can have an exponent")
check(signs(plain(["1E3", "-5"], format: "Excel")) == [100_000, -500], "the exponent in an Excel table")

// 4. Signs of the table.
let dash = plain(["—100,00", "-5,00"])
check(signs(dash) == [-10_000, -500] && asked(dash) == [false, false], "a long dash beside a minus: −105, not −5 and +100")
let onlyDash = plain(["—100,00", "60,00"])
check(signs(onlyDash) == [-10_000, 6_000] && asked(onlyDash) == [false, false], "a long dash alone proves that the table writes signs")
for order in [["100,00", "+"], ["+", "100,00"]] {
    let b = plain(order)
    check(signs(b) == [10_000] && asked(b) == [true] && b?.rejected == 1, "\(order): a lone plus is no proof, the amount is asked about")
}
for bad in ["-", "—", "-100/50", "-1a2"] {
    let b = plain(["100,00", bad]); check(signs(b) == [10_000] && asked(b) == [true] && b?.rejected == 1, "«\(bad)» is no proof of signs")
}
for order in [["-1.5E-1", "100"], ["100", "-1.5E-1"]] {
    let b = plain(order, format: "Excel"); check(asked(b) == [false, false] && Set(signs(b)) == [-15, 10_000], "\(order) in Excel: the exponent has a real sign")
}
check(asked(plain(["1.5E2", "100"], format: "Excel")) == [true, true] && asked(plain(["+1.5E2", "100"], format: "Excel")) == [false, false], "an exponent without a sign and with a plus")
check(asked(plain(["1.5E-1", "100"], format: "Excel")) == [true, true], "the minus of the exponent is not the sign of the amount")
let mixedDash = plain(["—100,00", "—100,00", "200,00"]); check(signs(mixedDash) == [-10_000, -10_000, 20_000] && asked(mixedDash) == [false, false, false], "two dashes and a plain amount keep their own signs")
let plus = plain(["100,00", "+50,00"]); check(asked(plus) == [false, false], "a plus of a real amount still is")

// 4a. Only an operation of the table proves that it writes signs. One amount of 100 without a sign, and another row before or after it.
let full = ["Дата", "Опис", "Сума", "Статус", "Валюта", "Тип операції"]
func beside(_ other: [String], type: String = "") -> [BankBatch?] {
    let row = ["01.12.2026", "Крамниця", "100", "Проведено", "UAH", type]
    return [[row, other], [other, row]].map { table([full] + $0) }
}
let noProof: [(String, [String], Int)] = [
    ("a total without a date", ["", "Разом", "-500", "", "", ""], 0),
    ("a total in the date column", ["Разом", "", "-500", "", "", ""], 0),
    ("a balance", ["", "Залишок на кінець", "+500", "", "", ""], 0),
    ("a row without a date", ["", "Інша", "-500", "Проведено", "UAH", ""], 1),
    ("a date that was not read", ["32.13.2026", "Інша", "-500", "Проведено", "UAH", ""], 1),
    ("a refused operation", ["02.12.2026", "Інша", "-500", "Відхилено", "UAH", ""], 1),
    ("a pending operation", ["02.12.2026", "Інша", "+500", "В обробці", "UAH", ""], 1),
    ("an operation that is only planned", ["02.12.2026", "Інша", "—500", "Списання заплановано", "UAH", ""], 1),
    ("another currency in its column", ["02.12.2026", "Інша", "-500", "Проведено", "USD", ""], 1),
    ("another currency in the cell", ["02.12.2026", "Інша", "-500 USD", "Проведено", "UAH", ""], 1),
    ("a zero", ["02.12.2026", "Інша", "-0,00", "Проведено", "UAH", ""], 1),
    ("a sum that is too large", ["02.12.2026", "Інша", "-99999999999", "Проведено", "UAH", ""], 1),
    ("a damaged sum", ["02.12.2026", "Інша", "-5/00", "Проведено", "UAH", ""], 1)]
for (name, other, left) in noProof {
    let plain = beside(other), typed = beside(other, type: "Покупка"), credit = beside(other, type: "Зарахування")
    check(plain.allSatisfy { signs($0) == [10_000] && asked($0) == [true] && $0?.rejected == left }, "\(name) is no proof of signs, in both orders")
    check(typed.allSatisfy { signs($0) == [-10_000] && asked($0) == [false] }, "\(name): a purchase beside it is spending")
    check(credit.allSatisfy { signs($0) == [10_000] && asked($0) == [false] }, "\(name): a deposit beside it is money in")
}
for (name, sum, status, value) in [("a minus", "-500", "Проведено", -50_000), ("a plus", "+500", "Проведено", 50_000), ("a long dash", "—500", "Проведено", -50_000)] as [(String, String, String, Int64)] {
    let real = beside(["02.12.2026", "Інша", sum, status, "UAH", ""])
    check(signs(real[0]) == [10_000, value] && signs(real[1]) == [value, 10_000] && real.allSatisfy { asked($0) == [false, false] }, "\(name) of a real operation proves the signs, in both orders")
    check(beside(["02.12.2026", "Інша", sum, status, "UAH", ""], type: "Покупка").allSatisfy { asked($0).filter { $0 }.count == 1 }, "\(name): a purchase with a plus is still asked about")
}
let alone = table([full, ["01.12.2026", "Крамниця", "100", "Проведено", "UAH", ""]]); check(signs(alone) == [10_000] && asked(alone) == [true], "one amount alone")
let totalled = plain(["100", "200"]); check(asked(totalled) == [true, true], "two amounts without signs")

// 5. Debit, credit, original amount, fee.
let two = ["Дата", "Дебет", "Кредит", "Опис"]
func pair(_ out: String, _ incoming: String) -> BankBatch? { table([two, ["09.12.2026", "1,00", "", "Контроль"], ["10.12.2026", out, incoming, "Рядок"]]) }
for blank in ["", "—", "-", "н/д", "немає", "грн"] {
    check(signs(pair("100,00", blank)) == [-100, -10_000] && signs(pair(blank, "100,00")) == [-100, 10_000], "an empty cell «\(blank)» beside an amount")
    check(signs(pair(blank, blank)) == [-100] && pair(blank, blank)?.rejected == 1, "both cells empty «\(blank)»")
}
for bad in ["100/50", "1e5", "#REF!", "xx", "xxx", "+", "?"] {
    check(signs(pair(bad, "")) == [-100] && signs(pair("", bad)) == [-100] && signs(pair("100,00", bad)) == [-100] && pair("100,00", bad)?.rejected == 1, "a damaged cell «\(bad)» leaves the row out with a reason")
}
let feeHeader = ["Дата", "Сума", "Комісія", "Опис"]
func fee(_ text: String) -> BankRow? { table([feeHeader, ["10.12.2026", "-100,00", text, "Рядок"]])?.rows.first }
for t in ["", "—", "0,00", "немає", "н/д", "UAH"] { check(fee(t)?.fee == 0 && fee(t)?.warning == nil && fee(t)?.signed == -10_000, "no fee «\(t)»") }
for t in ["100/50", "1e5", "#REF!", "xx", "?"] { check(fee(t)?.fee == 0 && fee(t)?.warning?.contains("не прочитано") == true, "a damaged fee «\(t)» is not a silent zero") }
check(fee("1,50")?.fee == 150 && fee("—1,50")?.fee == 150, "a fee with and without a sign")
let foreignHeader = ["Дата", "Сума", "Сума в валюті операції", "Валюта операції", "Опис"]
func original(_ text: String) -> BankRow? { table([foreignHeader, ["10.12.2026", "-415,00", text, "USD", "Рядок"]])?.rows.first }
check(original("—10,00")?.original == 1_000 && original("")?.original == nil && original("100/50")?.original == nil && original("100/50")?.signed == -41_500, "a damaged original amount stays unknown, not 100,50 or 10 050")

// 5a. The currency that is written beside the amount. The control row is 5 hryvnias of spending.
func money(_ amount: String, type: String = "Покупка", currency: String? = nil, format: String = "CSV") -> BankBatch? {
    let extra = currency.map { [$0] } ?? []
    return table([typedHeader + (currency == nil ? [] : ["Валюта"]), ["10.12.2026", type, amount, "Рядок"] + extra, ["11.12.2026", "Покупка", "5,00", "Контроль"] + (currency == nil ? [] : ["UAH"])], format: format)
}
for a in ["100 USD", "100 €", "$100", "PLN 100,00", "-100 USD", "+100 USD", "(100 USD)", "(100) USD"] {
    for column in [nil, "UAH"] as [String?] {
        let b = money(a, currency: column)
        check(signs(b) == [-500] && asked(b) == [false] && b?.rejected == 1 && b?.skipped.first?.reason.hasPrefix("валюта рядка") == true, "«\(a)», column \(column ?? "none"): not hryvnias, and its sign says nothing about the others")
    }
}
check(signs(money("-100", currency: "USD")) == [-500] && asked(money("-100", currency: "USD")) == [false], "the sign of a row of another currency neither")
check(signs(money("USD 100 UAH")) == [-500] && money("USD 100 UAH")?.skipped.first?.reason == "незрозуміла сума", "two currencies in one cell")
for a in ["100 грн.", "100 UAH", "₴100", "100"] { check(signs(money(a)) == [-10_000, -500] && money(a)?.rejected == 0, "«\(a)» is hryvnias") }
check(signs(money("(+100)")) == [-500] && asked(money("(+100)")) == [false], "a plus in brackets is left out and proves nothing")
check(signs(money("(100)")) == [-10_000, 500] && asked(money("(100)")) == [false, true], "brackets are a minus, so the type against it is asked about")
do { _ = try bankTableBatch([plainHeader, ["10.12.2026", "-100 USD", "Рядок"]], format: "CSV"); check(false, "a table only in dollars") } catch { check(error.localizedDescription.contains("USD"), "a table only in dollars says so") }
for bad in ["100 USD", "$100"] {
    check(signs(pair(bad, "")) == [-100] && signs(pair("", bad)) == [-100] && pair(bad, "")?.skipped.first?.reason.contains("USD") == true, "«\(bad)» as a debit or a credit")
    check(fee(bad)?.fee == 0 && fee(bad)?.warning?.contains("не прочитано") == true && fee(bad)?.signed == -10_000, "a fee «\(bad)» is not hryvnias")
}
check(fee("1,50 грн")?.fee == 150, "a fee in hryvnias")
let abroad = table([foreignHeader, ["10.12.2026", "-4150 UAH", "100 USD", "USD", "Рядок"]])?.rows.first
check(abroad?.signed == -415_000 && abroad?.original == 10_000 && abroad?.currency == "USD" && abroad?.warning == nil, "4150 hryvnias for 100 dollars are two fields of one row")
let unnamed = table([["Дата", "Сума", "Сума в валюті операції", "Опис"], ["10.12.2026", "-4150,00", "100 USD", "Рядок"]])?.rows.first
check(unnamed?.signed == -415_000 && unnamed?.original == 10_000 && unnamed?.currency == "USD", "the currency of the original amount from its own cell")
let disputed = table([foreignHeader, ["10.12.2026", "-4150 UAH", "100 USD", "EUR", "Рядок"]])?.rows.first
check(disputed?.signed == -415_000 && disputed?.original == nil && disputed?.warning?.contains("суперечлива") == true, "two currencies of the original amount wait for the person")
check(table([foreignHeader, ["10.12.2026", "-4150 UAH", "USD 100 EUR", "USD", "Рядок"]])?.rows.first?.original == nil, "an original amount with two currencies stays unknown")

// 6. Reasons.
func reason(_ text: String) -> String { plain(["-1,00", text])?.skipped.first?.reason ?? "" }
check(reason("100/50").contains("незрозуміла") && !reason("100/50").contains("три цифри") && !reason("+").contains("три цифри"), "a damaged amount is not explained by three digits: \(reason("100/50"))")
check(plain(["-1,234", "-12,50"])?.skipped.first?.reason.contains("три цифри") == true, "three digits are still explained")

// 7. A return and a purchase of the same sum on the same day are two operations.
let both = table([typedHeader, ["10.12.2026", "Покупка", "100,00", "Крамниця"], ["10.12.2026", "Повернення", "100,00", "Крамниця"]])
check(signs(both) == [-10_000, 10_000] && asked(both) == [false, false] && Set(both?.rows.map(\.key) ?? []).count == 2, "both are kept")
if failures > 0 { print("FAILED: \(failures)"); exit(1) }
print("ALL PASS")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiBalanceCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
