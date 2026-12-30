#!/usr/bin/env bash
# I1/I3 (2026-12-09): Excel/CSV tables of any bank are read by their column names; an operation already imported
# from another file of the statement is offered as a possible duplicate, never removed.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition:@autoclosure ()->Bool,_ label:String){precondition(condition(),label);print("PASS: "+label)}

// A Privat-like CSV: BOM, «;», a title above the header, quotes, an account in EUR and a totals line.
let csv = "\u{FEFF}Виписка ПриватБанк\nДата;Категорія;Картка;Опис операції;Сума в валюті картки;Валюта картки;Сума в валюті транзакції;Валюта транзакції\n02.01.2026 10:11:12;Продукти;5168 **** **** 1234;\"Сільпо; Київ \"\"центр\"\"\";-1 234,56;UAH;-1 234,56;UAH\n03.01.2026 09:00:00;Перекази;5168 **** **** 1234;Зарахування;500,00;UAH;500,00;UAH\n04.01.2026 08:00:00;Інше;5168 **** **** 1234;Amazon;-410,00;UAH;-10,00;USD\n05.01.2026 08:00:00;Інше;;EUR row;-5,00;EUR;-5,00;EUR\nРазом;;;;-1 144,56;;;\n"
let rows = bankCSVRows(Data(csv.utf8))!
check(rows[2][3] == "Сільпо; Київ \"центр\"", "CSV quotes keep separators and quotes")
let batch = try! bankTableBatch(rows, format: "CSV", name: "statement")
check(batch.rows.count == 3 && batch.rejected == 1, "three UAH rows; the EUR account row is skipped; totals are ignored")
check(batch.rows[0].source == "ПриватБанк" && batch.rows[0].signed == -123456 && batch.rows[0].note.contains("Сільпо"), "bank from the title, signed kopecks, description")
check(batch.rows[1].signed == 50000, "an incoming row is positive")
check(batch.rows[2].original == 1000 && batch.rows[2].currency == "USD", "the original amount and currency are kept")
check(batch.rows[0].categoryHint == "Продукти", "the bank category is only a hint")
check(bankNewRows(batch.rows, existing: batch.rows.map(\.key)).isEmpty, "a repeated import of the same file adds nothing")

// Debit and credit columns, Windows-1251, «,» separator, a pending row.
let table = "Дата операції,Призначення платежу,Дебет,Кредит,Статус\n2026-01-06,Оплата послуг,\"1,234.50\",,Проведено\n2026-01-07,Зарплата,,\"10 000.00\",Проведено\n2026-01-08,Очікує,100.00,,В обробці\n"
let cp = bankCSVRows(table.data(using: .windowsCP1251)!)!
let debitCredit = try! bankTableBatch(cp, format: "CSV")
check(debitCredit.rows.map(\.signed) == [-123450, 1000000] && debitCredit.rejected == 1, "debit/credit columns and a pending row")

// Positive amounts with a type column; an Excel serial date with a time fraction.
let typed = try! bankTableBatch([["Дата", "Тип операції", "Сума", "Опис"], ["10.01.2026 12:00", "Списання", "250,00", "Кава"], ["10.01.2026 13:00", "Поповнення", "100,00", "Повернення"]], format: "Excel")
check(typed.rows.map(\.signed) == [-25000, 10000], "positive amounts with a debit type become spending")
let serial = try! bankTableBatch([["Дата", "Час", "Сума", "Опис"], ["46023", "0.5", "-10.00", "Метро"]], format: "Excel")
check(serial.rows.first?.date == bankDate("01.01.2026 12:00:00"), "an Excel date with a separate time")
check(bankLooseMinor("(12.50)") == -1250 && bankLooseMinor("1,234.56 UAH") == 123456 && bankLooseMinor("1 234,56") == 123456, "amount cells")
check((try? bankTableBatch([["Назва", "Значення"], ["a", "b"]], format: "Excel")) == nil, "a table without date and amount is not guessed")

// I3: the same purchase imported earlier from another file of the bank.
let earlier = Operation(id: "pdf", kind: .expense, amount: 123456, date: batch.rows[0].date.addingTimeInterval(60), account: "card", bankKey: "ПриватБанк:pdf-key", sourceBank: "ПриватБанк")
let same = Operation(id: "same", kind: .expense, amount: 123456, date: batch.rows[0].date, account: "card", bankKey: batch.rows[0].key, sourceBank: "ПриватБанк")
let other = Operation(id: "other", kind: .expense, amount: 123456, date: batch.rows[0].date, account: "another", bankKey: "x", sourceBank: "ПриватБанк")
let index = FinamiEarlierImportIndex(operations: [earlier, same, other], account: "card", batch: batch)
check(index.matches(batch.rows[0]).map(\.id) == ["pdf"], "an earlier import with another key is a possible duplicate")
check(index.matches(batch.rows[1]).isEmpty, "other amounts are not paired")
print("PASS: generic statement tables")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiBalanceCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
