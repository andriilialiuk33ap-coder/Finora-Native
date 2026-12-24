#!/usr/bin/env bash
# СК1 (owner, 2026-12-23): one record from one screenshot, with the fee, and an answer to «Що це за гроші?».
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every name, amount and card is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }

let split = ["Деталі ордера USDT", "Оплата за допомогою", "ПУМБ (Картка)", "Тип ордера", "Продаж USDT", "Сума фіату", "₴10 250,41", "Ціна USDT", "₴41,00", "Загальна кількість", "250,08 USDT", "Сума переказу", "250,01 USDT", "Комісія", "0,07 USDT", "№ ордера", "10000000000000000001"]
let joined = ["Деталі ордера USDT", "Тип ордера Продаж USDT", "Сума фіату ₴10 250,41", "Ціна USDT ₴41,00", "Загальна кількість 250,08 USDT", "- Сума переказу 250,01 USDT", "Комісія 0,07 USDT"]
for (name, lines) in [("each value on its own line", split), ("label and value together", joined)] {
    let scan = FinamiScanParser.transactionScan(lines)
    check(scan.rows.count == 1 && scan.unread == 0, "an order is one record: " + name)
    let row = scan.rows.first
    check(row?.money == ScanMoney(minor: 1_025_041, currency: "UAH", signed: true) && row?.incoming == true && row?.note == "Продаж USDT", "hryvnias received: " + name)
    check(row?.order == ScanOrderDraft(gross: 25_008, fee: 7, rate: "41.00", unsettled: false), "quantity, fee and price: " + name)
}
check(FinamiScanParser.transactionScan(joined + ["Цей ордер буде скасовано, якщо покупець не", "здійснить оплату протягом 02:28:40"]).rows.first?.order?.unsettled == true, "an order that still waits for the buyer says so")
check(FinamiScanParser.transactionScan(joined + ["Ордер скасовано"]).rows.first?.order?.unsettled == true, "a cancelled order says so")
let bought = FinamiScanParser.transactionScan(joined.map { $0.replacingOccurrences(of: "Продаж", with: "Купівля") }).rows.first
check(bought?.money?.minor == -1_025_041 && bought?.incoming == false, "buying is money that left")
let long = FinamiScanParser.transactionScan(joined.map { $0.replacingOccurrences(of: "250,08", with: "250,081234") }).rows.first
check(long?.money?.minor == 1_025_041 && long?.order?.gross == nil, "a quantity with more digits is not cut")
check(FinamiScanParser.money("250,08 USDT") == nil && FinamiScanParser.money("250,08 USD")?.currency == "USD", "USDT is not read as dollars with a letter left over")

let received = ["Переказ коштів", "ПЕТРЕНКО ПЕТРО", "3 000,00 ₴", "Оплачено", "Дебетна картка", "•• 1234", "Баланс після", "7 100,00 ₴", "Власні кошти", "7 100,00 ₴", "Дата транзакції", "05.12.2026 19:13"]
let income = FinamiScanParser.transactionScan(received).rows
check(income.count == 1 && income.first?.money?.minor == 300_000 && income.first?.incoming == true, "«Переказ коштів» without a sign is money received")
check(income.first?.date == FinamiScanParser.date("05.12.2026 19:13") && income.first?.date != nil, "its date at the bottom is read")
let paid = FinamiScanParser.transactionScan(received.map { $0 == "3 000,00 ₴" ? "−3 000,00 ₴" : $0 }).rows
check(paid.count == 1 && paid.first?.money?.minor == -300_000 && paid.first?.incoming == false, "with a minus it is still a payment")
check(FinamiScanParser.transactionScan(received.map { $0 == "Оплачено" ? "Відхилено" : $0 }).rows.first?.incoming != true, "a refused transfer is not money received")

check(finamiPayout(gross: 25_008, fee: 7, rate: 41) == 1_025_041 && finamiPayout(gross: 25_008, fee: 0, rate: 41) == 1_025_328, "received = (quantity − fee) × rate")
check(finamiPayout(gross: 7, fee: 7, rate: 41) == nil && finamiPayout(gross: 7, fee: -1, rate: 41) == nil && finamiPayout(gross: 0, fee: 0, rate: 41) == nil, "a fee cannot take everything or be below zero")
check(finamiPayoutRate(gross: 25_008, fee: 7, received: 1_025_041) == 41 && finamiPayoutRate(gross: 7, fee: 7, received: 5) == nil, "a corrected sum changes the rate, never divides by zero")

let list = finamiIncomingChoices(income: ["Зарплата", "Премія", "Без категорії"], hidden: ["Премія"], receipts: ["👤 Переказ від іншої людини", "Без категорії"])
check(list.income.map(\.title) == ["Зарплата"] && list.receipts.map(\.title) == ["👤 Переказ від іншої людини"], "the answers are the person's own lists, without hidden ones")
check(list.other.map(\.title) == ["Зі свого рахунку", "Повернення покупки", "Визначу пізніше"] && list.other.allSatisfy { $0.kind.incoming }, "own money, a refund and later")
let day = Date(timeIntervalSince1970: 1_796_500_000)
var salary = Operation(kind: .income, amount: 100, date: day, category: "Зарплата", note: "Продаж USDT", account: "card")
var other = Operation(kind: .unclassifiedCredit, amount: 100, date: day.addingTimeInterval(60), category: "Без категорії", note: "Продаж USDT", account: "card")
check(finamiLastIncoming("продаж usdt ", in: [salary, other])?.id == salary.id && finamiLastIncoming("", in: [salary]) == nil && finamiLastIncoming("Інше", in: [salary]) == nil, "the last answer is offered, an unanswered one is not")
salary.amount = 5_000; other.amount = 90_000; other.date = day.addingTimeInterval(200_000)
let spent = Operation(kind: .expense, amount: 10, date: day, category: "Дім", note: "", account: "card")
check(finamiOrderParts(of: 10_000, account: "card", date: day, in: [salary, other, spent]).map(\.id) == [salary.id] && finamiOrderParts(of: 10_000, account: "cash", date: day, in: [salary]).isEmpty, "money of that day that may be a part of the order")
salary.entryFee = 7
let back = try! JSONDecoder().decode(Operation.self, from: JSONEncoder().encode(salary))
check(back.entryFee == 7, "the fee is stored")
print(failures == 0 ? "SCAN REVIEW: OK" : "FAIL: \(failures) checks"); if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/MoneyCore.swift Finora/BankCore.swift Finora/AutomationCore.swift Finora/FinamiScanCore.swift Finora/FinamiIncomingChoice.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
r = lambda n: Path('Finora/' + n + '.swift').read_text(encoding='utf-8')
scan, capture, ops = r('FinamiScan'), r('CaptureReview'), r('FinamiOperations')
look = scan.split('private var lookForm: some View')[1].split('private var plainForm: some View')[0]
assert 'FinamiIncomingMenu(' in look and 'FinamiSaveBar(' in look and 'Дата перевірена' not in look and 'privacyPolicy.masksAggregates' in scan
assert 'FinamiIncomingMenu(' in capture.split('func lookForm(')[1].split('func plainForm(')[0]
menu = r('FinamiIncomingMenu')
assert 'Додати свій варіант' in menu and 'Categories(income: true)' in menu and 'FinamiReceiptCategoriesView()' in menu
assert 'o.entryFee=' in ops and 'entryFee' in r('FinamiDatabaseSafety') and 'entryFee' in r('FinamiLookOperations')
print('PASS: one card, one list of answers that can be edited, and the fee in the editor (source checks)')
PY
