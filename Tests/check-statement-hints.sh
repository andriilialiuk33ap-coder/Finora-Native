#!/usr/bin/env bash
# Audit 22.12: what the statement, the inbox and the money screens say when they are not sure.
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
// Every shop and amount is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
func at(_ text: String) -> Date { bankDate(text)! }
func days(_ n: Int, from date: Date) -> Date { Calendar.current.date(byAdding: .day, value: n, to: date)! }
func row(_ signed: Int64, _ date: Date, _ note: String = "Test shop", key: String = UUID().uuidString) -> BankRow { BankRow(source: "ПУМБ", date: date, signed: signed, note: note, reference: key) }

// AI3-58: a debit long before the due date.
let due = at("2026-12-30 12:00:00")
let loan = Obligation(id: "loan", kind: .installment, name: "Test phone", target: 120_000, paid: 0, monthly: 10_000, due: due)
func modes(_ o: Obligation, _ before: Int, _ amount: Int64 = 10_000, tracked: Int64 = 0) -> [FinamiInstallmentMode] { finamiInstallmentModes(o, amount: amount, date: days(-before, from: due), tracked: tracked) }
check(modes(loan, 14) == [.current] && modes(loan, 15) == [.current], "up to fifteen days before is the payment due now")
check(modes(loan, 16) == [.early] && modes(loan, 27) == [.early], "earlier in the same month a person decides")
check(modes(loan, 29).isEmpty && modes(loan, 45).isEmpty, "a month before is not the coming payment")
check(modes(loan, 16, 25_000).isEmpty, "an early debit covers at most the planned payment")
var half = loan; half.paid = 10_000
check(modes(half, 16) == [.historical] && modes(half, 16, tracked: 10_000) == [.early], "an earlier payment without a record comes first")
func near(_ before: Int, _ o: Obligation, archived: [Obligation] = [], note: String = "Test") -> FinamiInstallmentNear { finamiInstallmentNear(row: row(-10_000, days(-before, from: due), note), kind: .creditRepayment, obligations: [o], archived: archived, records: []) }
check(near(45, loan).far.map(\.id) == ["loan"] && near(16, loan).far.isEmpty, "a contract is named although its date is far away")
var other = loan; other.monthly = 77_700
check(near(45, other).far.isEmpty, "a contract with another amount is not named")
// AI3-80
check(near(45, other, archived: [loan]).archived.map(\.id) == ["loan"] && near(3, loan, archived: [half]).archived.map(\.id) == ["loan"], "a contract in the archive is named")
check(finamiInstallmentNear(row: row(10_000, due), kind: .creditRepayment, obligations: [loan], archived: [loan], records: []) == FinamiInstallmentNear(), "money that came is not a payment")

// AI3-55: two months in one statement.
let first = row(-10_000, at("2026-12-29 10:00:00"), key: "1"), second = row(-10_000, at("2027-01-29 10:00:00"), key: "2"), sameDay = row(-10_000, at("2026-12-29 18:00:00"), key: "3")
let all = [second, sameDay, first]
func left(_ target: BankRow, _ chosen: [BankRow], _ o: Obligation = loan) -> [FinamiInstallmentMode] {
    finamiInstallmentModes(o, row: target, rows: all, choices: Dictionary(uniqueKeysWithValues: chosen.map { ($0.id, FinamiInstallmentChoice(contract: o.id, mode: .current)) }), records: [])
}
check(left(second, [first]) == [.current], "the debit of the next month is the next payment")
check(left(sameDay, [first]).isEmpty, "a second debit of the same day never closes another month")
check(left(first, [second]) == [.current], "both months fit even when selected in reverse")
check(left(first, [sameDay]).isEmpty, "an earlier full payment cannot displace the later one for the same month")
let partly = row(-4_000, at("2026-12-28 10:00:00"), key: "4")
check(finamiInstallmentModes(loan, row: first, rows: [partly, first], choices: [partly.id: FinamiInstallmentChoice(contract: "loan", mode: .current)], records: []) == [.current], "an unanswered row stays a debit and does not block the next one")
let after = finamiInstallmentAfter(loan, before: second, rows: all, choices: [first.id: FinamiInstallmentChoice(contract: "loan", mode: .current)])
check(after?.paid == 10_000 && after.map { Calendar.current.component(.month, from: $0.due) } == 1, "the second row is compared with the next period")
var last = loan; last.paid = 110_000
check(left(second, [first], last) == [.historical], "nothing is left after the last payment")

// D: the second statement keeps the person's tags.
var there = Operation(id: "there", kind: .unclassifiedDebit, amount: 5_000, date: due, note: "To card", account: "b"); there.bankKey = "b-key"; there.tags = ["Test tag"]
var came = Operation(id: "came", kind: .unclassifiedCredit, amount: 5_000, date: due, note: "From card", account: "a"); came.bankKey = "a-key"
var went = Operation(id: "went", kind: .unclassifiedDebit, amount: 5_000, date: due, note: "To card", account: "a"); went.bankKey = "a-key"
var arrived = Operation(id: "arrived", kind: .unclassifiedCredit, amount: 5_000, date: due, note: "From card", account: "b"); arrived.bankKey = "b-key"; arrived.tags = ["Test tag"]
check(finamiStatementTransfer(base: went, row: row(-5_000, due, key: "a-key"), account: "a", otherAccount: "b", counterpart: arrived)?.tags == ["Test tag"], "tags of the recorded side stay when the money left")
check(finamiStatementTransfer(base: came, row: row(5_000, due, key: "a-key"), account: "a", otherAccount: "b", counterpart: there)?.tags == ["Test tag"], "and when it came")

// No. 39: a possible repeat within four days.
func written(_ id: String, _ note: String, _ date: Date, _ amount: Int64 = 42_000) -> Operation { Operation(id: id, kind: .expense, amount: amount, date: date, note: note, account: "a") }
let bought = at("2026-12-10 12:00:00")
func found(_ rows: [Operation], _ r: BankRow) -> [String] { FinamiStatementMatchIndex(operations: rows, account: "a").candidates(r).map(\.id) }
check(found([written("x", "Test Market", days(-2, from: bought))], row(-42_000, bought, "TEST MARKET")) == ["x"], "the same shop two days before")
check(found([written("x", "Test Market", days(-5, from: bought))], row(-42_000, bought, "TEST MARKET")).isEmpty, "five days are another purchase")
check(found([written("x", "Other", days(-2, from: bought))], row(-42_000, bought, "TEST MARKET")).isEmpty, "another shop two days before is not a repeat")
check(found([written("x", "Test Market", days(-2, from: bought)), written("y", "Test Market", bought)], row(-42_000, bought, "TEST MARKET")) == ["y"], "a purchase every day finds only its own record")
var late = written("x", "Test Market", days(-3, from: bought))
check(finamiAttachStatement(row(-42_000, bought, "TEST MARKET", key: "k"), to: &late, account: "a") && late.bankKey?.hasSuffix(":k") == true, "the found record can be linked")
var old = written("x", "Test Market", days(-6, from: bought))
check(!finamiAttachStatement(row(-42_000, bought, "TEST MARKET"), to: &old, account: "a"), "a record of another week cannot")
var abroad = written("usd", "Test Books", bought, 42_000); abroad.originalAmount = 1_000; abroad.originalCurrency = "USD"
var charged = row(-42_350, bought, "TEST BOOKS"); charged.original = 1_000; charged.currency = "USD"
let rates = FinamiStatementMatchIndex(operations: [abroad], account: "a")
check(rates.candidates(charged).isEmpty && rates.otherRate(charged).map(\.id) == ["usd"], "the same dollars at another rate")
charged.original = 1_100
check(rates.otherRate(charged).isEmpty && rates.otherRate(row(-42_350, bought)).isEmpty, "other dollars or plain hryvnias are not")

// NEW-107: a refund under another name.
let purchase = written("p", "Test Shop LLC", days(-3, from: bought)), small = written("s", "Test Shop LLC", days(-3, from: bought), 100)
var refund = Operation(id: "r", kind: .refund, amount: 40_000, date: bought, note: "Refund 123", account: "a")
check(finamiRefundChoices(refund, operations: [purchase, small, refund], merchantKey: finamiMerchantKey).isEmpty, "another name is not guessed")
check(finamiRefundChoices(refund, operations: [purchase, small, refund], merchantKey: finamiMerchantKey, anyName: true).map(\.id) == ["p"], "all purchases that are large enough can be shown")
refund.note = ""
check(finamiRefundChoices(refund, operations: [purchase, refund], merchantKey: finamiMerchantKey, anyName: true).map(\.id) == ["p"], "also without any name")

// AI3-85: an old copy with two equal purchases.
let twice = [written("1", "Coffee", bought, 5_000), written("2", "Coffee", bought, 5_000)]
check(finamiLegacyNew(twice, existing: []).count == 2, "two equal purchases of one file are two")
check(finamiLegacyNew(twice, existing: [written("9", "Coffee", bought, 5_000)]).count == 1, "one of them is recorded already")
check(finamiLegacyNew(twice, existing: twice).isEmpty, "the same file again adds nothing")

// AI3-87: more dollars than the account has.
check(finamiExchangeShortfall(gross: 15_000, balance: 10_000) == 5_000 && finamiExchangeShortfall(gross: 10_000, balance: 10_000) == nil && finamiExchangeShortfall(gross: 100, balance: -50) == 150, "an exchange above the balance is named")

// AI3-78: a calendar needs the coming month.
let past = finamiExportPeriod(calendar: false, now: bought), coming = finamiExportPeriod(calendar: true, now: bought)
check(past.end == bought && past.start < bought && coming.start == bought && coming.end > days(27, from: bought), "a report looks back and a calendar looks ahead")

// No. 40: a message with a sum and a currency waits for a person.
func message(_ text: String) -> CapturedPayment? { try? captureMessage(text, account: "a") }
for text in ["Платіж 200 UAH Test Service", "Продукти 250,00 грн. Баланс 1 000,00 грн", "Test Shop 75.50 UAH", "Переказ коштів. Сума: 300 грн"] {
    let event = message(text)
    check(event != nil && event?.clearPurchase == false && (event?.minor ?? 0) > 0, "kept for review: " + text)
}
check(message("Test Shop 75.50 UAH")?.directionUnknown == true, "the direction is asked")
for text in ["Кредит до 50 000 грн під 0%", "Знижка 100 грн на перше замовлення", "Ваш код 1234", "Оформіть картку й отримайте 200 грн", "Комунальний платіж виконано", "Баланс 1 000,00 грн", "Акція! Лише 99 грн", "Виграй 1000 грн"] { check(message(text) == nil, "not a payment: " + text) }
// No. 45: a short name.
func event(_ merchant: String, source: String, account: String, _ date: Date) -> CapturedPayment { var e = CapturedPayment(account: account, currency: "UAH", minor: 4_200, merchant: merchant, source: source, incoming: false, clearPurchase: true); e.date = date; return e }
check(finamiCaptureAccountConflict(event("АТБ", source: "Apple Pay", account: "a", bought), otherAccount: "b", otherCurrency: "UAH", otherAmount: 4_200, otherIncoming: false, otherDate: bought, otherSource: "Bank message", otherMerchant: "АТБ"), "ATB on another card")
var saved = written("atb", "АТБ", bought, 4_200); saved.captureSource = "Bank message"
let index = FinamiCaptureIdentityIndex(operations: [saved], accounts: [Account(id: "a", name: "A")], paid: [])
check(index.candidates(event("АТБ", source: "Bank message", account: "a", bought.addingTimeInterval(15 * 60))).map(\.id) == ["atb"], "ATB again after fifteen minutes")
check(index.candidates(event("", source: "Bank message", account: "a", bought.addingTimeInterval(15 * 60))).isEmpty, "a purchase without a name is not a repeat")
// No. 42: a letter among the digits.
check(FinamiScanParser.transactionScan(["20.12.2026", "Test", "-1O0,50 ₴"]).rows.isEmpty && FinamiScanParser.transactionScan(["20.12.2026", "Test", "-1O0,50 ₴"]).unread == 1, "a letter instead of a zero is not read as kopiykas")
print(failures == 0 ? "STATEMENT HINTS: OK" : "FAIL: \(failures) checks"); if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiExportCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
# The screens use the same rules.
need() { grep -qF "$2" "Finora/$1" || { echo "FAIL: $1 does not use: $2"; exit 1; }; }
need BankImport.swift 'finamiInstallmentNear('
need BankImport.swift 'finamiInstallmentAfter('
need FinamiStatementFacts.swift 'index.otherRate('
need BankImport.swift 'FinamiStatementFacts(batch'
need BankImport.swift 'matches:facts.similar(row)'
need FinamiRefundReview.swift 'anyName: showAll'
need FinamiStore.swift 'finamiLegacyNew('
need FinamiBalanceView.swift 'finamiExchangeShortfall('
need FinamiExportView.swift 'finamiExportPeriod('
need FinamiExportView.swift '[.installment, .owe, .owed, .recurring]'
need FinamiObligationViews.swift 'qa.obligation.endless'
need FinamiOperations.swift 'qa.editor.learned'
