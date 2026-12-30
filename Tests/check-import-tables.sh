#!/usr/bin/env bash
# 2026-12-22: tables of any bank never lose or turn a row in silence. The direction, the currency, the date and the amount
# are read only when they are clear; otherwise the person is asked or sees which row was left out and why. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
func table(_ rows: [[String]], format: String = "CSV", date1904: Bool = false) -> BankBatch? { try? bankTableBatch(rows, format: format, date1904: date1904) }
func csv(_ text: String) -> BankBatch? { (try? bankCSVTable(Data(text.utf8))).flatMap { try? bankTableBatch($0, format: "CSV") } }
func failure(_ work: () throws -> Void) -> String { do { try work(); return "" } catch { return error.localizedDescription } }

// 1. The status of the bank (№33, CW-33).
let statuses = ["Не виконано", "Неуспішно", "Failed", "Помилка", "Відхилено", "Скасовано", "Відмовлено", "Error", "Операцію не проведено", "Unsuccessful", "В обробці", "Pending", "Processing", "Анульовано"]
let refused = table([["Дата", "Сума", "Опис", "Статус"], ["01.12.2026", "-1,00", "Кава", "Виконано"]] + statuses.map { ["02.12.2026", "-5,00", "Кава", $0] })
check(refused?.rows.count == 1 && refused?.rejected == statuses.count, "an operation that was not carried out is never recorded")
check(refused?.skipped.count == statuses.count && refused?.skipped.first?.line == 3 && refused?.skipped.first?.date == "02.12.2026" && refused?.skipped.first?.reason.contains("Не виконано") == true, "each of them is named with its line, date and reason")
let done = table([["Дата", "Сума", "Опис", "Статус"]] + ["Виконано", "Проведено", "Успішно", "Completed", "Success", "Підтверджено", "Оброблено", ""].map { ["02.12.2026", "-5,00", "Кава", $0] })
check(done?.rows.count == 8 && done?.rows.allSatisfy { $0.warning == nil } == true, "a completed operation needs no question")
let strange = table([["Дата", "Сума", "Опис", "Статус"], ["02.12.2026", "-5,00", "Кава", "Код 7"]])
check(strange?.rows.count == 1 && strange?.rows[0].warning?.contains("Код 7") == true, "an unknown status waits for the person")

// 2. The currency of the account and of the purchase (№34, AI3-37).
let monoHeader = ["Дата i час операції", "Деталі операції", "MCC", "Сума в валюті картки (UAH)", "Сума в валюті операції", "Валюта", "Курс", "Сума комісій (UAH)", "Сума кешбеку (UAH)", "Залишок після операції"]
let abroad = table([monoHeader, ["05.12.2026 10:00:00", "Shop", "5411", "-415.00", "-10.00", "USD", "41.5", "—", "—", "1000.00"], ["06.12.2026 10:00:00", "Кава", "5814", "-60.00", "-60.00", "UAH", "—", "—", "—", "940.00"]])
check(abroad?.rows.map(\.signed) == [-41_500, -6_000] && abroad?.rejected == 0, "a purchase abroad from a hryvnia card is recorded in hryvnias")
check(abroad?.rows.first?.original == 1_000 && abroad?.rows.first?.currency == "USD", "with its original amount and currency")
let dollarHeader = monoHeader.map { $0.replacingOccurrences(of: "(UAH)", with: "(USD)") }
let dollars = failure { _ = try bankTableBatch([dollarHeader, ["05.12.2026 10:00:00", "Shop", "5411", "-10.00", "-415.00", "UAH", "41.5", "—", "—", "100.00"]], format: "CSV") }
check(dollars.contains("USD"), "a statement of a dollar card is refused by name, ten dollars never become ten hryvnias")
let plainCurrency = table([["Дата", "Сума", "Валюта", "Опис"], ["01.12.2026", "-5,00", "EUR", "Кава"], ["01.12.2026", "-7,00", "грн", "Чай"]])
check(plainCurrency?.rows.map(\.signed) == [-700] && plainCurrency?.skipped.first?.reason.contains("EUR") == true, "a row of another account currency is left out and named")
let unclearCurrency = table([["Дата", "Сума", "Сума в валюті операції", "Валюта", "Опис"], ["01.12.2026", "-10,00", "-415,00", "USD", "Кава"], ["02.12.2026", "-7,00", "-7,00", "UAH", "Чай"]])
check(unclearCurrency?.rows.map(\.signed) == [-700] && unclearCurrency?.rejected == 1, "a currency that can belong to the account is not guessed")
check(failure { _ = try bankTableBatch([["Дата", "Сума", "Валюта", "Опис"], ["01.12.2026", "-5,00", "USD", "Кава"]], format: "CSV") }.contains("USD"), "a table only in another currency says so")
let signs = table([["Дата", "Сума", "Валюта операції", "Опис"], ["01.12.2026", "-5,00", "$", "Кава"], ["01.12.2026", "-5,00", "840", "Кава"]])
check(signs?.rows.map(\.currency) == ["USD", "USD"] && signs?.rows.first?.original == nil, "a sign or a number of a currency; the unknown original amount stays unknown")

// 3. The direction (№37, AI3-38, CW-37).
func typed(_ type: String, _ amount: String = "250,50") -> BankBatch? { table([["Дата", "Тип операції", "Сума", "Опис"], ["10.12.2026 12:00", type, amount, "Кава"]]) }
for word in ["Дебет", "Видаток", "Дт", "Розхід", "Витрата", "Списання", "Debit", "Оплата", "Платіж", "Покупка", "Зняття готівки", "Комісія", "Вихідний платіж", "Withdrawal"] {
    check(typed(word)?.rows.map(\.signed) == [-25_050] && typed(word).map { bankUnclearTypes($0).isEmpty } == true, "«\(word)» is spending")
}
for word in ["Кредит", "Кт", "Надходження", "Поповнення", "Зарахування", "Credit", "Повернення (оплата)", "Вхідний платіж", "Дохід", "Прихід"] {
    check(typed(word)?.rows.map(\.signed) == [25_050] && typed(word).map { bankUnclearTypes($0).isEmpty } == true, "«\(word)» is money in")
}
for word in ["Переказ", "Переказ на картку", "Погашення кредиту", "Обмін", ""] {
    let batch = typed(word)
    check(batch.map { bankUnclearTypes($0) == [BankUnclearType(name: word, count: 1)] } == true, "«\(word)» without a sign is asked about")
}
let mixed = table([["Дата", "Тип", "Сума", "Опис"], ["10.12.2026", "Переказ", "100,00", "А"], ["11.12.2026", "Переказ", "200,00", "Б"], ["12.12.2026", "Обмін", "300,00", "В"], ["13.12.2026", "Списання", "400,00", "Г"]])!
check(bankUnclearTypes(mixed) == [BankUnclearType(name: "Переказ", count: 2), BankUnclearType(name: "Обмін", count: 1)], "one question for each type")
let answered = bankApplyDirections(mixed, ["Переказ": .outgoing, "Обмін": .incoming])
check(answered.rows.map(\.signed) == [-10_000, -20_000, 30_000, -40_000] && bankUnclearTypes(answered).isEmpty && answered.rejected == 0, "the answers set the direction")
let half = bankApplyDirections(mixed, ["Переказ": .outgoing])
check(half.rows.map(\.signed) == [-10_000, -20_000, -40_000] && half.rejected == 1 && half.skipped.count == 1, "a type without an answer is never recorded")
check(bankApplyDirections(mixed, ["Переказ": .skip, "Обмін": .skip]).rows.count == 1, "a type can be left out")
let bare = table([["Дата", "Сума", "Опис"], ["10.12.2026", "150,00", "Кава"], ["11.12.2026", "60,00", "Чай"]])
check(bare.map { bankUnclearTypes($0) == [BankUnclearType(name: "", count: 2)] } == true, "a table without signs and types is asked about once")
let signed = table([["Дата", "Тип", "Сума", "Опис"], ["10.12.2026", "Переказ", "-100,00", "А"], ["11.12.2026", "Переказ", "200,00", "Б"], ["12.12.2026", "Оплата", "50,00", "В"]])
check(signed?.rows.prefix(2).map(\.signed) == [-10_000, 20_000] && signed.map { bankUnclearTypes($0) == [BankUnclearType(name: "Оплата", count: 1)] } == true, "signs of the bank are trusted; a type against its sign is asked about")
let columns = table([["Дата", "Сума дебет", "Сума кредит", "Опис"], ["10.12.2026", "100,00", "", "А"], ["11.12.2026", "", "200,00", "Б"]])
check(columns?.rows.map(\.signed) == [-10_000, 20_000], "«Сума дебет» and «Сума кредит» are two columns of one movement")

// 4. Three digits after a separator (№35, AI3-72).
check(bankLooseMinor("1,234") == nil && bankLooseMinor("1.234") == nil && bankLooseMinor("-12,345") == nil, "thousands or a fraction: not guessed")
check(bankLooseMinor("1,234", grouping: ",") == 123_400 && bankLooseMinor("-12.345", grouping: ".") == -1_234_500, "known thousands are read")
check(bankLooseMinor("1,234,567") == 123_456_700 && bankLooseMinor("1.234.567,89") == 123_456_789 && bankLooseMinor("12,34,56") == nil, "several groups of thousands")
check(bankLooseMinor("0,123") == 12 && bankLooseMinor("1234,567") == 123_457 && bankLooseMinor("12,5") == 1_250, "a clear fraction as before")
let grouped = table([["Дата", "Сума", "Опис"], ["10.12.2026", "-1,234", "А"], ["11.12.2026", "-12.50", "Б"]])
check(grouped?.rows.map(\.signed) == [-123_400, -1_250], "the other rows show which separator means thousands")
let unclear = table([["Дата", "Сума", "Опис"], ["10.12.2026", "-1,234", "А"], ["11.12.2026", "-12,50", "Б"]])
check(unclear?.rows.map(\.signed) == [-1_250] && unclear?.skipped.map(\.line) == [2], "an unclear amount is shown, not divided by a thousand")
check(table([["Дата", "Сума", "Опис"], ["46023", "-12.345", "А"]], format: "Excel")?.rows.map(\.signed) == [-1_235], "a number of an Excel cell always has a decimal point")
let feeRow = table([["Дата", "Сума", "Комісія", "Опис"], ["10.12.2026", "-12,50", "1,234", "А"]])
check(feeRow?.rows.first?.fee == 0 && feeRow?.rows.first?.warning != nil, "a fee that was not read is not hidden")

// 5. Dates (№36, №46, AI3-72).
func dated(_ text: String, time: String? = nil) -> Date? { bankLooseDate(text, time: time) }
let day = bankDate("05.01.2026")!, clock = bankDate("05.01.2026 10:05:00")!
for text in ["5.1.2026", "05.01.26", "5/1/2026", "05-01-2026", "2026/01/05", "5 січня 2026", "5 січ. 2026 р.", "05.01.2026 р.", "5 January 2026", "5 Jan 2026"] { check(dated(text) == day, "«\(text)» is read") }
for text in ["05.01.2026, 10:05", "5.1.2026 10:05", "05.01.2026 о 10:05", "05.01.26 10:05:00", "2026-01-05 10:05", "2026-01-05T08:05:00Z", "2026-01-05T10:05:00+02:00", "2026-01-05T08:05:00.000Z", "5 січня 2026 10:05"] { check(dated(text) == clock, "«\(text)» is read with its time") }
check(dated("05.01.2026", time: "10:05") == clock && dated("5.1.2026", time: "10:05") == clock, "a separate time")
for text in ["31.02.2026", "2026", "Разом", "", "5 чогось 2026", "13.13.2026", "05.01.2026 25:00"] { check(dated(text) == nil, "«\(text)» is not a date") }
let american = table([["Date", "Amount", "Description"], ["01/05/2026", "-1.00", "A"], ["01/25/2026", "-2.00", "B"]])
check(american?.rows.map(\.date) == [day, bankDate("25.01.2026")!], "the month comes first when another row proves it")
let lost = table([["Дата", "Сума", "Опис"], ["10.12.2026", "-1,00", "А"], ["", "-2,00", "Б"], ["чотвер", "-3,00", "В"], ["Разом", "-6,00", ""], ["", "-6,00", "Усього за період"], ["", "", "Примітка банку"]])
check(lost?.rows.count == 1 && lost?.rejected == 2 && lost?.skipped.map(\.line) == [3, 4], "a row without a date is counted, totals are not")
check(table([["Дата", "Сума", "Опис"], ["44561", "-1,00", "А"]], format: "Excel", date1904: true)?.rows.first?.date == bankDate("01.01.2026"), "an Excel book that counts days from 1904")

// 6. The file itself (№49, №68, №72).
let open = "Дата;Сума;Опис\n10.12.2026;-1,00;А\n11.12.2026;-2,00;\"Б\n12.12.2026;-3,00;В\n13.12.2026;-4,00;Г\n"
check(failure { _ = try bankCSVTable(Data(open.utf8)) }.contains("3"), "a quote that is never closed names its line instead of swallowing the rest")
let swallowed = "Дата;Сума;Опис\n10.12.2026;-1,00;\"А\n11.12.2026;-2,00;Б\n12.12.2026;-3,00;В\"центр\"\n"
check(!failure { _ = try bankCSVTable(Data(swallowed.utf8)) }.isEmpty, "also when a later quote closes it by chance")
check(csv("Дата;Сума;Опис\n10.12.2026;-1,00;\"А\nдругий рядок\"\n11.12.2026;-2,00;\"\"\"Б\"\"\"\n")?.rows.map(\.note) == ["А другий рядок", "\"Б\""], "a line break inside correct quotes works")
check(csv("Дата|Сума|Опис\n10.12.2026|-1,00|А\n")?.rows.count == 1, "the separator «|»")
check(csv("Дата;Сума;Опис\n10.12.2026;-1,00;А, Б, В, Г\n11.12.2026;-2,50;Д, Е, Є\n")?.rows.map(\.signed) == [-100, -250], "commas in the text do not decide the separator")
let wide = "Дата;Сума;Опис\n10.12.2026;-1,00;А\n"
for (name, data) in [("little endian", Data([0xFF, 0xFE]) + wide.data(using: .utf16LittleEndian)!), ("big endian", Data([0xFE, 0xFF]) + wide.data(using: .utf16BigEndian)!), ("without a mark", wide.data(using: .utf16LittleEndian)!)] {
    check((try? bankCSVTable(data))?.first == ["Дата", "Сума", "Опис"], "UTF-16, \(name)")
}
check(failure { _ = try bankCSVTable(Data(count: 5_000_001)) }.contains("5 МБ"), "a file that is too large names the limit")
let books = [[["Зміст"]], [["Дата", "Сума", "Опис"], ["10.12.2026", "-1,00", "А"]], [["Дата", "Сума", "Опис"], ["10.12.2026", "-9,00", "Підсумок"]]]
let workbook = try? bankWorkbookBatch(books, name: "")
check(workbook?.rows.map(\.signed) == [-100] && workbook?.notices.contains { $0.contains("3") && $0.contains("2") } == true, "one sheet of a workbook is read and it is said which one")
check((try? bankWorkbookBatch([books[1]], name: ""))?.notices.isEmpty == true, "a workbook with one sheet needs no note")
let gaps = BankXML(shared: false)
try! gaps.parse(Data("<worksheet><sheetData><row r=\"1\"><c r=\"A1\"><v>1</v></c></row><row r=\"4\"><c r=\"A4\"><v>2</v></c></row></sheetData></worksheet>".utf8))
check(gaps.rows.count == 4 && gaps.rows[3] == ["2"], "the number of a line is the one that Excel shows")

// 7. monobank gives at most 500 operations (№32, CW-32).
func item(_ i: Int, _ time: Int64) -> MonoItem { MonoItem(id: "i\(i)", time: time, description: "А", mcc: 5411, amount: -100, operationAmount: -100, currencyCode: 980, commissionRate: 0, hold: false) }
let full = (0..<500).map { item($0, 10_000 - Int64($0)) }
check(monoOlderEnd(full, start: 1_000, end: 10_000) == 9_501, "a full answer asks for the older part")
check(monoOlderEnd(Array(full.dropLast()), start: 1_000, end: 10_000) == nil && monoOlderEnd(full, start: 9_501, end: 10_000) == nil, "a shorter answer or the first second of the period is the end")
check(monoOlderEnd((0..<500).map { item($0, 5_000) }, start: 1_000, end: 5_000) == 4_999, "five hundred operations of one second do not repeat the request forever")
check(monoJoined([full, [item(499, 9_501), item(500, 9_501), item(501, 9_000)]]).map(\.id) == (0...501).map { "i\($0)" }, "the operation on the border is counted once")

// 8. Messages say what to do (№70).
check(BankFailure.network(403).localizedDescription.contains("Токен") && BankFailure.network(401).localizedDescription.contains("Токен") && BankFailure.network(500).localizedDescription.contains("пізніше"), "a wrong token and a fault of the bank")

// 9. An unknown bank of a file (AI3-36).
var card = Account(id: "card", name: "Card"); card.bankName = "ПУМБ"
var other = Account(id: "other", name: "Other"); other.bankName = "ПУМБ"; other.lastFour = "9999"
let nameless = table([["Дата", "Сума", "Опис"], ["10.12.2026", "-1,00", "А"]])!
check(nameless.rows[0].source == "CSV" && !finamiStatementConflict(nameless, account: card, accounts: [card, other]), "a file that names no bank can be imported into an account with a bank")
var foreign = nameless; foreign.rows[0].source = "ПриватБанк"
check(finamiStatementConflict(foreign, account: card, accounts: [card, other]), "a statement of another bank is still refused")
var masked = nameless; masked.statementMasks = ["9999"]
check(finamiStatementConflict(masked, account: card, accounts: [card, other]) && finamiStatementAccount(masked, accounts: [card, other]) == "other", "a card number still decides")

// 10. What the words of the bank mean (№21, №53, №57, №86).
func kind(_ signed: Int64, _ note: String, mcc: Int? = nil, type: String? = nil, merchant: Bool = false) -> String { bankKind(signed: signed, note: note, mcc: mcc, operationType: type, creditAccount: false, knownMerchant: merchant) }
check(kind(100, "Зарахування заробітної плати") == "income" && kind(100, "Стипендія") == "income", "salary and scholarship in any form")
check(kind(100, "Аванс") == "unclassifiedCredit" && kind(100, "Переказ заробітної плати від Олени") == "unclassifiedCredit", "an advance or a transfer is still asked about")
check(kind(-100, "Комісія за переказ") == "expense" && kind(-100, "Переказ коштів, комісія 0 грн") == "unclassifiedDebit", "a fee for a transfer is spending, the transfer itself is not")
check(kind(-100, "Поповнення мобільного", mcc: 4814) == "expense" && kind(-100, "Поповнення картки") == "unclassifiedDebit", "a mobile top-up is spending")
check(kind(-100, "Сільпо") == "unclassifiedDebit" && kind(-100, "Сільпо", merchant: true) == "expense" && kind(-100, "Переказ Сільпо", merchant: true) == "unclassifiedDebit", "a shop that is already known")

if failures > 0 { print("FAILED: \(failures)"); exit(1) }
print("PASS: tables of any bank")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiBalanceCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
