#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; sed -n '/^struct FinamiCaptureLesson:/,/^struct Database:/p' Finora/Domain/Database.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Only the message structure matters here. Every amount, shop, card and balance is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
func read(_ text: String, _ account: String = "card") -> CapturedPayment? { try? captureMessage(text, account: account) }
func refusal(_ text: String) -> FinamiNotificationStatus? {
    do { _ = try captureMessage(text, account: "card"); return nil } catch { return FinamiNotificationStatus(error: error) }
}
let shop = "; Магазин: Test"

// None of these is a finished purchase, so none may be posted automatically.
let unfinished = [
    "Оплата буде проведена 100 грн", "Оплата не здійснена 100 грн", "Очікується оплата 100 грн", "Оплата не пройшла 100 грн", "Оплата не відбулась 100 грн",
    "Оплату не здійснено 100 грн", "Оплата не була здійснена 100 грн", "Оплата не завершена 100 грн", "Оплата не підтверджена 100 грн", "Оплата неможлива 100 грн",
    "Помилка оплата 100 грн", "Оплата: помилка 100 грн", "Оплата в обробці 100 грн", "Оплата обробляється 100 грн", "Оплата очікує підтвердження 100 грн",
    "Запланована оплата 100 грн", "Оплата запланована 100 грн", "Оплата відбудеться завтра 100 грн", "Завтра оплата 100 грн", "Нагадування: оплата 100 грн",
    "Підтвердіть оплата 100 грн", "Оплата анульована 100 грн", "Оплата заблокована 100 грн", "Оплата призупинена 100 грн", "До сплати: оплата 100 грн",
    "Потрібна оплата 100 грн", "Рахунок на оплата 100 грн", "Рахунок за послуги: оплата 100 грн", "Рахунок: оплата 100 грн", "Покупка буде списана 100 грн",
    "Оплата на перевірці 100 грн", "Оплата під питанням 100 грн", "Кошик: покупка 100 грн",
    "Payment not completed, purchase 100 UAH", "Purchase pending 100 UAH", "Purchase will be charged 100 UAH", "Purchase unsuccessful 100 UAH", "Not paid 100 UAH",
    "Unpaid purchase 100 UAH", "Purchase scheduled 100 UAH", "Upcoming purchase 100 UAH", "Purchase expired 100 UAH", "Purchase reversed 100 UAH", "Purchase voided 100 UAH",
    "Purchase wasn't completed 100 UAH", "Purchase in dispute 100 UAH", "Oplata ne zdiisnena 100 UAH", "Oplata bude provedena 100 UAH", "Ochikuietsia oplata 100 UAH"
]
check(unfinished.allSatisfy { read($0 + shop)?.clearPurchase != true }, "\(unfinished.count) unfinished payments are never automatic")
for text in ["Оплата 100 грн; Магазин: Test, очікує підтвердження", "Оплата 100 грн; Магазин: Test. Операція не завершена", "Купівля 20.00UAH Test Shop pending 26-11-2026 16:20"] {
    check(read(text)?.clearPurchase != true, "status inside the shop name: " + text)
}
for text in ["Оплата не здійснена 100 грн", "Оплата не пройшла 100 грн", "Покупка не відбулася 100 грн", "Purchase unsuccessful 100 UAH"] {
    check(refusal(text + shop) == .ignored, "failed payment is dropped: " + text)
}
// A cancelled payment is not dropped (СС3): it asks about its debit and is never a payment itself.
do {
    let cancelled = read("Оплата анульована 100 грн" + shop)
    check(cancelled?.cancelled == true && cancelled?.clearPurchase == false && cancelled?.plainDebit == nil, "a cancelled payment only asks")
}
// A hold may be real spending, so it waits for a person instead of disappearing.
for text in ["Оплата очікує підтвердження 100 грн", "Purchase pending 100 UAH", "Оплата в обробці 100 грн", "Оплата під питанням 100 грн"] {
    check(read(text + shop)?.minor == 10000, "uncertain payment is kept for review: " + text)
}
for text in ["Оплата 100 грн; Магазин: Test", "Оплата успішна 100 грн; Магазин: Test", "Покупка 100 грн о 12:30; Магазин: Test", "ПУМБ: оплата товарів та послуг 100 грн; Магазин: Test",
             "Списано з рахунку *1234 100 грн. Оплата; Магазин: Test", "Purchase with card *1234 at 12:30, 100 UAH; Merchant: Cafe", "Google Pay: покупка 100 грн; Магазин: Test"] {
    check(read(text).map { $0.clearPurchase && $0.minor == 10000 } ?? false, "finished purchase stays automatic: " + text)
}

// Apple Pay: only the exact format is money.
for text in ["1 2 UAH", "12 34 UAH", "1'2 UAH", "not paid 125 UAH", "125 UAH (estimated)", "(125 UAH)", "125 UAH pending", "~125 UAH", "125 UAH?", "125.00 UAH x2", "declined 125 UAH", "+125 UAH", "paid 125", "Сума: 125,50 ₴"] {
    let event = finamiWalletPayment(amount: text, merchant: "Shop", account: "card", currency: "UAH")
    check(event.amountMissing == true && event.minor == 0 && !event.clearPurchase, "Wallet text needs a person: " + text)
}
let exact = finamiWalletPayment(amount: "125,50 ₴", merchant: "Shop", account: "card", currency: nil)
check(exact.minor == 12550 && exact.clearPurchase, "exact Wallet amount stays automatic")
check(finamiWalletPayment(amount: "(125 UAH)", merchant: "", account: "card", currency: "UAH").amountHint == "125.00 UAH", "hint is rebuilt from the amount and currency")
for text in ["PIN 1234", "1234 PIN", "code 4821", "Іван 25", "4149 4999 1234 5678", "+380501234567"] {
    check(finamiWalletPayment(amount: text, merchant: "", account: "card", currency: nil).amountHint == nil, "other text is never stored: " + text)
}

// A hint saved by Build 107 is cleaned when the inbox is read. Older events have no rules revision.
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: dir) }
var old = finamiWalletPayment(amount: nil, merchant: nil, account: "card", currency: "UAH")
old.amountHint = "PIN 1234"
try CaptureInbox.enqueue(old, in: dir)
let cleaned = try CaptureInbox.read(in: dir)
check(cleaned.count == 1 && cleaned[0].amountHint == nil && cleaned[0].id == old.id, "raw hint of an older build is not shown")
let legacy = try JSONDecoder().decode(CapturedPayment.self, from: Data(#"{"id":"x","date":0,"account":"cash","currency":"UAH","minor":100,"merchant":"Test","source":"Apple Pay","incoming":false,"clearPurchase":true}"#.utf8))
check(legacy.rules == nil && exact.rules == CapturedPayment.currentRules, "events of an older parser are recognizable")

// The reported balance never changes its currency.
let dollars = try captureMessage("Purchase 5.00 USD; Merchant: Cafe; Available 100.00 USD", account: "card")
check(dollars.reportedAvailable == 10000, "balance in the currency of the payment")
let converted = finamiCaptureInAccountCurrency(dollars, code: "UAH")
check(converted.currency == "UAH" && converted.reportedAvailable == nil && converted.amountHint == "5.00 USD", "routing to another currency drops the balance")
var chosen = dollars
chosen.changeCurrency(to: "USD")
check(chosen == dollars, "the same currency keeps everything")
chosen.changeCurrency(to: "UAH")
check(chosen.currency == "UAH" && chosen.reportedAvailable == nil, "review in another currency drops the balance")

// The balance also remembers its account, whatever account is chosen later.
check(dollars.balanceAccount == "card", "the balance belongs to the account of the message")
var moved = dollars
moved.account = "another"
check(moved.balanceAccount == "card" && (try? captureMessage("Оплата 100 грн", account: "card"))?.balanceAccount == nil, "another account does not become its owner")

// Learned answers: the same words with other numbers, one card, no readable text.
func privat(_ amount: String, _ place: String = "TEST", _ time: String = "13:25") -> CapturedPayment { read("\(amount)UAH Продукти: \(place) 5*12 \(time) Бал. 861.52UAH", "auto")! }
let first = privat("250.00"), similar = privat("99.10", "TEST", "18:01")
check(first.templateKey != nil && first.templateKey == similar.templateKey, "numbers do not change the key")
check(privat("250.00", "OTHER").templateKey != first.templateKey, "another shop has another key")
check(read("Оплата карткою *1234 на 100 грн")?.templateKey != read("Оплата карткою *5678 на 100 грн")?.templateKey, "each card keeps its own answers")
check(read("Оплата очікує підтвердження 100 грн" + shop)?.templateKey != read("Оплата підтверджена 100 грн" + shop)?.templateKey, "another status has another key")
let named = finamiPrepareNotification(title: "Оплата", body: "100 грн" + shop, account: "auto", bank: "ПУМБ").event
let other = finamiPrepareNotification(title: "Оплата", body: "100 грн" + shop, account: "auto", bank: "ОТП").event
check(named?.templateKey != nil && named?.templateKey != other?.templateKey, "banks with the same words stay apart")

let accounts = [Account(id: "card", name: "Card"), Account(id: "dollar", name: "Dollar", currency: "USD")]
var lessons: [String: FinamiCaptureLesson] = [:]
func suggestion(_ event: CapturedPayment, _ accounts: [Account] = accounts, _ categories: [String] = ["🛒 Продукти"]) -> FinamiCaptureLearning.Suggestion? {
    FinamiCaptureLearning.suggestion(for: event, lessons: lessons, accounts: accounts, categories: { _ in categories })
}
func answer(_ kind: Kind, _ category: String = "🛒 Продукти") -> Operation { Operation(kind: kind, amount: 25000, category: category, account: "card") }
FinamiCaptureLearning.remember(first, operation: answer(.unclassifiedDebit), in: &lessons)
check(lessons.isEmpty && suggestion(similar) == nil, "an unresolved type teaches nothing")
FinamiCaptureLearning.remember(first, operation: answer(.expense), in: &lessons)
check(suggestion(similar) == FinamiCaptureLearning.Suggestion(kind: .expense, category: "🛒 Продукти", account: "card", confirmations: 1), "the earlier answer is suggested")
FinamiCaptureLearning.remember(similar, operation: answer(.expense), in: &lessons)
check(lessons.count == 1 && suggestion(similar)?.confirmations == 2, "the same answer is counted")
FinamiCaptureLearning.remember(similar, operation: answer(.income, "Без категорії"), in: &lessons)
check(suggestion(first) == FinamiCaptureLearning.Suggestion(kind: .income, category: nil, account: "card", confirmations: 1), "a different answer replaces it")
var debit = first
debit.directionUnknown = nil
debit.incoming = false
check(suggestion(debit) == nil, "the written direction wins over the answer")
check(suggestion(first, [])?.account == nil, "a deleted account is not suggested")
FinamiCaptureLearning.remember(first, operation: answer(.expense), in: &lessons)
check(suggestion(first, accounts, [])?.category == nil && first.clearPurchase == false, "a hidden category is not suggested and nothing becomes automatic")
let wallet = try captureWallet(amount: 50, merchant: "Test Market", account: "card", currency: "UAH")
FinamiCaptureLearning.remember(wallet, operation: answer(.expense), in: &lessons)
check(suggestion(wallet) == FinamiCaptureLearning.Suggestion(kind: .expense, category: "🛒 Продукти", account: nil, confirmations: 1), "an Apple Pay shop has no account")
check(FinamiCaptureLearning.key(for: finamiWalletPayment(amount: "5 ₴", merchant: " ", account: "card", currency: nil)) == nil, "no shop, no lesson")
let saved = String(decoding: try JSONEncoder().encode(lessons), as: UTF8.self)
let fields = Set((try JSONSerialization.jsonObject(with: Data(saved.utf8)) as? [String: [String: Any]] ?? [:]).values.flatMap { Array($0.keys) })
check(!saved.contains("TEST") && !saved.contains("Test Market") && fields.isSubset(of: ["kind", "category", "account", "confirmations", "updated"]), "lessons contain no message, shop or amount")
func synthetic(_ index: Int) -> String { captureSHA256(Array("synthetic-\(index)".utf8)) }
for index in 0..<(FinamiCaptureLessons.limit + 20) {
    var event = first
    event.templateKey = synthetic(index)
    FinamiCaptureLearning.remember(event, operation: answer(.expense), in: &lessons, now: Date().addingTimeInterval(Double(index)))
}
check(lessons.count == FinamiCaptureLessons.limit && lessons["message:" + synthetic(FinamiCaptureLessons.limit + 19)] != nil, "only the oldest lessons are removed")

// Damaged or foreign lessons are left out one by one. They never block the rest of a backup.
var damaged = first
damaged.templateKey = "not-a-hash"
let before = lessons
FinamiCaptureLearning.remember(damaged, operation: answer(.expense), in: &lessons)
check(FinamiCaptureLearning.key(for: damaged) == nil && lessons == before, "a damaged queue key is never saved")
let stamp = Date(timeIntervalSinceReferenceDate: 800_000_000)
func lesson(_ kind: Kind = .expense, _ confirmations: Int = 1, _ category: String? = "🛒 Продукти") -> FinamiCaptureLesson { .init(kind: kind, category: category, account: "card", confirmations: confirmations, updated: stamp) }
let goodKey = "message:" + synthetic(1)
check(lesson().isValid(key: goodKey) && lesson(.expense, 999).isValid(key: "wallet:" + synthetic(2)), "valid lessons")
check(!lesson().isValid(key: synthetic(1)) && !lesson().isValid(key: goodKey + "0") && !lesson().isValid(key: "other:" + synthetic(1)) && !lesson().isValid(key: "message:" + synthetic(1).uppercased()), "invalid keys")
check(!lesson(.expense, 0).isValid(key: goodKey) && !lesson(.expense, 1000).isValid(key: goodKey) && !lesson(.transfer).isValid(key: goodKey) && !lesson(.unclassifiedDebit).isValid(key: goodKey) && !lesson(.expense, 1, "").isValid(key: goodKey) && !lesson(.expense, 1, String(repeating: "x", count: 121)).isValid(key: goodKey), "invalid values")
var raw = try JSONSerialization.jsonObject(with: JSONEncoder().encode([goodKey: lesson(), "bad": lesson(), "message:" + synthetic(3): lesson(.expense, 0)])) as! [String: Any]
raw["message:" + synthetic(4)] = 5
raw["message:" + synthetic(5)] = ["kind": "unknown", "confirmations": 1, "updated": 0] as [String: Any]
let opened = try JSONDecoder().decode(FinamiCaptureLessons.self, from: JSONSerialization.data(withJSONObject: raw))
check(opened.items == [goodKey: lesson()] && opened.isValid, "only the valid lesson is read")
let list = try JSONDecoder().decode(FinamiCaptureLessons.self, from: Data("[1, 2]".utf8))
check(list.items.isEmpty, "a wrong type gives no lessons instead of an error")
let plainLessons = try JSONDecoder().decode([String: FinamiCaptureLesson].self, from: JSONEncoder().encode(opened))
check(plainLessons == opened.items, "the saved format is the same as in Build 108")
let many = Dictionary(uniqueKeysWithValues: (0..<(FinamiCaptureLessons.limit + 5)).map { ("message:" + synthetic($0), FinamiCaptureLesson(kind: .expense, category: nil, account: nil, confirmations: 1, updated: stamp.addingTimeInterval(Double($0)))) })
let bounded = try JSONDecoder().decode(FinamiCaptureLessons.self, from: JSONEncoder().encode(many))
check(bounded.items.count == FinamiCaptureLessons.limit && bounded.items["message:" + synthetic(0)] == nil, "a large backup keeps the newest lessons")

// The card key is available for review only while the card has no account.
let card = try captureWallet(amount: 5, merchant: "Shop", account: "wallet:abc", currency: "UAH")
check(finamiWalletAccount(card, bindings: [:]).walletKey == "wallet:abc" && finamiWalletAccount(card, bindings: ["wallet:abc": "card"]).walletKey == nil, "an unknown card can be linked during review")
check(finamiWalletAccount(finamiWalletPayment(amount: nil, merchant: nil, account: nil, currency: nil), bindings: [:]).walletKey == nil, "an event without a card cannot be linked")
SWIFT
swiftc "$tmp/Models.swift" Finora/FinamiIntelligenceCore.swift Finora/BankCore.swift Finora/FinamiScanCore.swift Finora/MoneyCore.swift Finora/AutomationCore.swift Finora/FinamiRecurrence.swift Finora/FinamiCaptureLearning.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
