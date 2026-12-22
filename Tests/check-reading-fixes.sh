#!/usr/bin/env bash
# Audit 22.12: screenshots, receipts, voice, names of shops and learned answers.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every shop and amount is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
var kyiv = Calendar(identifier: .gregorian); kyiv.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func at(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, year: Int = 2026) -> Date { kyiv.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))! }
let now = at(12, 22, 15)
func rows(_ lines: [String]) -> [ScanLineDraft] { FinamiScanParser.transactions(lines, now: now) }

// AI3-62: a list of a bank groups operations by days in words.
let list = rows(["Сьогодні", "Test Shop", "−120,00 ₴", "Вчора", "Test Cafe", "−45,50 ₴", "20 грудня", "Test Market", "−300,00 ₴", "Неділя, 28 грудня", "Test Books", "−80,00 ₴"])
check(list.map(\.date) == [at(12, 22), at(12, 21), at(12, 20), at(12, 28, year: 2025)], "days in words: today, yesterday, this year, the last year")
check(list.map(\.note) == ["Test Shop", "Test Cafe", "Test Market", "Test Books"], "names stay beside their amounts")
check(rows(["3 січня 2026 р.", "Test Shop", "−10,00 ₴"]).first?.date == at(1, 3), "a written year")
check(rows(["Вчора, 14:35", "Test Shop", "−10,00 ₴"]).first?.date == at(12, 21, 14, 35), "a day in words with a time")
check(rows(["Платіж до 5 січня", "Test Shop", "−10,00 ₴"]).first?.date == nil, "a date inside a sentence is not a day of the list")
check(rows(["31 лютого", "Test Shop", "−10,00 ₴"]).first?.date == nil, "a date that does not exist")
check(rows(["20.12.2026", "Test Shop", "−10,00 ₴"]).first?.date == at(12, 20), "a date in digits as before")

// H: a shop whose name has a word of a balance.
check(rows(["20.12.2026", "New Balance", "−2 000,00 ₴"]).map(\.note) == ["New Balance"], "New Balance is a shop")
check(rows(["20.12.2026", "Безлімітний фітнес −500,00 ₴"]).count == 1, "a word inside another word is not a limit")
check(rows(["20.12.2026", "Баланс", "2 000,00 ₴", "Кредитний ліміт 5 000,00 ₴", "Залишок: 100,00 ₴", "Total balance", "900,00 ₴"]).isEmpty, "a balance and a limit are still skipped")

// No. 42: an amount that could not be read is named.
let lost = FinamiScanParser.transactionScan(["20.12.2026", "Test Shop", "−120,00 ₴", "Test Hotel", "−35,00 €", "Test Cafe", "−45,00 ₴ −50,00 ₴", "Баланс 12,00 €"], now: now)
check(lost.rows.count == 1 && lost.unread == 2, "two amounts were not read, a balance is not one of them")
check(FinamiScanParser.transactionScan(["20.12.2026", "Test Shop", "−120,00 ₴", "14:35", "Картка *1234"], now: now).unread == 0, "a time and a card are not amounts")
check(FinamiScanParser.transactionScan(["20.12.2026"] + (0..<105).flatMap { ["Shop \($0)", "−1,00 ₴"] }, now: now).unread == 5, "what is above one hundred is counted too")

// AI3-61: midnight and the time zone.
func same(_ a: Date, _ b: Date) -> Bool { FinamiScanParser.samePayment(account: "a", signed: -100, date: a, otherAccount: "a", otherSigned: -100, otherDate: b) }
check(same(at(12, 20, 23, 58), at(12, 21, 0, 3)), "five minutes over midnight is one payment")
check(same(at(12, 20), at(12, 20, 23, 50)), "a date without a time covers its whole day in Kyiv")
check(!same(at(12, 20, 12), at(12, 21, 12)), "the next day is another payment")

// AI3-60: the total of a receipt.
check(finamiReceiptTotal(["TEST SHOP", "Сума 1 234,56", "ПДВ 20% 205,76", "До сплати 1 234,56 ГРН"]) == 123_456, "thousands with a space")
check(finamiReceiptTotal(["Разом 500,00", "Знижка 50,00", "До сплати", "450,00"]) == 45_000, "to pay comes before the sum, also on the next line")
check(finamiReceiptTotal(["Сума 300,00", "Сума ПДВ 50,00", "Готівка 500,00", "Решта 200,00"]) == 30_000, "VAT, cash and change are not the total")
check(finamiReceiptTotal(["Сума знижки 20,00", "Всього 180,00"]) == 18_000, "a discount is not the total")
check(finamiReceiptTotal(["Сума 300,00", "Разом 320,00"]) == nil, "two different sums: no guess")
check(finamiReceiptTotal(["Сума", "2 x 10,00", "Хліб"]) == nil && finamiReceiptTotal([]) == nil, "nothing readable: no guess")
check(finamiReceiptTotal(["TOTAL 99.90"]) == 9_990, "English total")
check(finamiReceiptTotal(["Сума 1.234,56 ₴", "Усього 1.234,56 ₴"]) == 123_456, "thousands with a point")

// AI3-63: voice.
func said(_ text: String) -> (Int64, Kind) { (finamiVoiceAmount(text) ?? 0, finamiVoiceKind(text)) }
check(said("витратив 450 гривень в АТБ") == (45_000, .expense), "a plain expense")
check(said("витратила 450 гривень 50 копійок") == (45_050, .expense), "hryvnias and kopiykas")
check(said("отримала 5 тисяч гривень") == (500_000, .income), "thousands, a woman's form")
check(said("прийшла зарплата 25 тисяч 300 гривень") == (2_530_000, .income), "thousands and hundreds")
check(said("заробив 2,5 тисячі") == (250_000, .income), "two and a half thousand")
check(said("купив 2 кави за 150 гривень") == (15_000, .expense), "the amount is beside its currency")
check(said("повернули 300 гривень за куртку") == (30_000, .refund), "money for a purchase came back")
check(said("повернула борг 300 гривень").1 == .unclassifiedDebit && said("мені повернули борг 300 гривень").1 == .unclassifiedCredit, "a debt is for a person to name")
check(said("витратив п'ять тисяч 200 гривень").0 == 0 && said("тисячу 200 гривень").0 == 0, "a number said in words is not half read")
check(said("заплатив 20 доларів").0 == 0 && said("заплатив 20 євро").0 == 0, "another currency is not hryvnias")
check(said("150 гривень хліб і 200 гривень молоко").0 == 0, "two amounts: no guess")
check(said("50 копійок") == (50, .expense), "only kopiykas")
check(said("отримала знижку і заплатила 200 гривень").1 == .expense, "a word about paying decides")
check(finamiVoiceAmount("витратив 1 234,50") == 123_450, "an amount without a currency as before")

// AI3-79, L: names of shops.
let all = expenseDefaults
func category(_ note: String) -> String { finamiIntelligentCategory(note, kind: .expense, allowed: all, learned: [:]) }
check(category("Київстар") == "📱 Зв’язок" && category("KYIVSTAR") == "📱 Зв’язок", "Kyivstar in Ukrainian")
check(category("Bolt Food") == "🍽️ Ресторани" && category("GLOVO") == "🍽️ Ресторани" && category("BOLT.EU/O/123") == "🚕 Таксі", "food delivery is not a taxi")
check(finamiMerchantKey("Київстар") == "киівстар", "saved keys of shops stay as they were")
// I: one chain in two spellings.
func buy(_ id: String, _ note: String, _ minute: Int) -> Operation { Operation(id: id, kind: .expense, amount: 100, date: at(12, 20, 12, minute), note: note, account: "a") }
check(finamiReviewPairs([buy("1", "SILPO 123", 0), buy("2", "Сільпо", 1)]).count == 1, "one chain in two spellings")
check(finamiReviewPairs([buy("1", "Test A", 0), buy("2", "Test B", 1)]).isEmpty, "two shops are not similar")

// AI3-65: no suggestion never replaces a category.
check(finamiSuggestedCategory("Без категорії", current: "🛒 Продукти") == nil && finamiSuggestedCategory("☕ Кава", current: "🛒 Продукти") == "☕ Кава", "an unknown shop keeps the category")
check(finamiSuggestedCategory("☕ Кава", current: "☕ Кава") == nil, "the same category is not news")

// AI3-46: the last four digits.
check(finamiLastFour("12345", previous: "1234") == "1234", "a fifth typed digit is not taken")
check(finamiLastFour("4111 1111 1111 9876", previous: "") == "9876" && finamiLastFour("*9876", previous: "") == "9876", "a pasted card number gives its end")
check(finamiLastFour("123", previous: "1234") == "123" && finamiLastFour("", previous: "1") == "", "digits can be removed")

// NEW-105: a renamed category in learned answers.
func lesson(_ kind: Kind) -> FinamiCaptureLesson { FinamiCaptureLesson(kind: kind, category: "Кава", account: nil, confirmations: 2, updated: now) }
func key(_ n: Int) -> String { "message:" + String(repeating: String(n), count: 64) }
var lessons = FinamiCaptureLessons([key(1): lesson(.expense), key(2): lesson(.income), key(3): lesson(.refund)])
lessons.rename("Кава", to: "Кав’ярні", kinds: [.expense, .refund])
check(lessons.items[key(1)]?.category == "Кав’ярні" && lessons.items[key(3)]?.category == "Кав’ярні" && lessons.items[key(2)]?.category == "Кава", "answers learned for this group are renamed")
check(lessons.isValid && lessons.items[key(1)]?.confirmations == 2, "and nothing else in them changes")
print(failures == 0 ? "READING FIXES: OK" : "FAIL: \(failures) checks"); if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/FinamiCore.swift Finora/FinamiNextCore.swift Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift Finora/FinamiPaymentCore.swift Finora/FinamiUserData.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
# The screens use the same rules.
grep -q 'finamiReceiptTotal(lines)' Finora/BankImport.swift || { echo "FAIL: the receipt screen reads the total by itself"; exit 1; }
grep -q 'finamiVoiceKind(note)' Finora/FinamiUI.swift || { echo "FAIL: the voice screen picks the kind by itself"; exit 1; }
[ "$(grep -c 'captureLessons?.rename' Finora/FinamiCategoryCore.swift)" = 2 ] || { echo "FAIL: a renamed category stays in learned answers"; exit 1; }
[ "$(cat Finora/FinamiAccountViews.swift Finora/FinamiObligationViews.swift | grep -c 'finamiLastFour(')" = 2 ] || { echo "FAIL: the last four digits"; exit 1; }
grep -q 'Не прочитано сум' Finora/FinamiScan.swift || { echo "FAIL: unread amounts are not named"; exit 1; }
