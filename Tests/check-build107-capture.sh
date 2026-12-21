#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Only the message structure matters here. Every amount, shop, card and balance is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
func read(_ text: String, _ account: String = "card") -> CapturedPayment? { try? captureMessage(text, account: account) }
func refusal(_ text: String) -> FinamiNotificationStatus? {
    do { _ = try captureMessage(text, account: "card"); return nil } catch { return FinamiNotificationStatus(error: error) }
}
func clear(_ text: String, _ minor: Int64) -> Bool { read(text).map { $0.minor == minor && $0.clearPurchase && !$0.incoming } ?? false }
func review(_ text: String, _ minor: Int64) -> Bool { read(text).map { $0.minor == minor && !$0.clearPurchase } ?? false }

// Amount directly before UAH, short card mask, abbreviated balance, transliterated or missing operation word.
let cashOut = read("100.00UAH Znyattya gotivki v bankomati TEST\n4*35 12:11\nBal. 1111.52UAH", "auto")
check(cashOut?.minor == 10000 && cashOut?.incoming == false && cashOut?.directionUnknown == nil && cashOut?.clearPurchase == false, "transliterated cash withdrawal goes to review")
let untyped = read("250.00UAH Продукти: TEST 5*12 13:25 Бал. 861.52UAH Кред. лiмiт 5000.0UAH", "auto")
check(untyped?.minor == 25000 && untyped?.directionUnknown == true && untyped?.clearPurchase == false, "card operation without a type asks for its direction")
check(refusal("20.00UAH\nTEST SHOP\n26-11-2026 09:47\nКредитна картка: *1234") == .missingPaymentType, "missing type without a balance is still not guessed")

// Neighbouring digits never join the amount.
for text in ["Картка *1234 500.00 UAH Оплата; Магазин: Test", "Оплата 4*35 500.00UAH; Магазин: Test", "12:30 500 UAH оплата; Магазин: Test", "26-11-26 500 UAH оплата; Магазин: Test", "26.11.2026 500 UAH оплата"] {
    check(read(text)?.minor == 50000, "exact amount: " + text)
}
check(clear("Оплата 1 234 567,89 грн; Магазин: Test", 123456789), "space grouping")
check(clear("Purchase UAH 1,234.56; Merchant: Cafe", 123456), "currency before the number, comma grouping")
check(clear("Оплата 1.234,56 грн; Магазин: Test", 123456), "dot grouping")
check(clear("Оплата ₴125.50; Магазин: Test", 12550), "sign before the number")
check(clear("Оплата \u{200E}125,50\u{00A0}₴\u{200F}; Магазин: Test", 12550), "invisible marks and non-breaking space")
check(clear("Купiвля 20 грн; Магазин: Test", 2000), "Latin i inside a Ukrainian word")
check(refusal("Оплата 1.234 грн; Магазин: Test") == .ambiguous, "thousands or fraction is not guessed")
check(refusal("Оплата UAH 125.50 USD") == .ambiguous, "number between two currencies is not guessed")

// Whole words, not fragments of shop and bank names.
check(clear("Оплата 60 грн; Магазин: Coffee Point", 6000), "coffee is not a fee")
check(clear("Оплата 60 грн; Магазин: HOTPOINT", 6000), "HOTPOINT is not a one-time password")
check(clear("Оплата 60 грн; Магазин: АТБ 512", 6000), "shop number is kept")
check(read("Оплата 60 грн; Магазин: 1234567")?.merchant == "", "account-like merchant is not kept")
for (name, bank) in [("Альфа-Банк", nil), ("alfabank", nil), ("Приватна клініка", nil), ("Private Clinic", nil), ("ПУМБ і Приват", nil), ("А-БАНК", "abank"), ("A-Bank", "abank"), ("ПриватБанк", "privat"), ("Приват24", "privat"), ("ОТП Банк", "otp"), ("OTP", "otp"), ("monobank", "mono")] as [(String, String?)] {
    check(finamiBankHint(name) == bank, "bank name: " + name)
}
check(finamiAccountBank(bankName: "Mono", name: "Чорна") == "mono" && finamiAccountBank(bankName: nil, name: "Готівка") == nil, "short bank name of an account")

// Security codes and operations that did not happen.
for text in ["OTP 123456 для оплати 100 грн", "Код 123456. Оплата 500 UAH TEST", "Kod: 123456 Oplata 500 UAH", "3-D Secure: оплата 500 UAH", "Списання не вдалося: 100 грн. Картка *1234", "Рахунок не сплачено: 250 грн"] {
    check(refusal(text) == .ignored, "refused: " + text)
}
check(clear("MCC код 5411 Оплата 100 грн; Магазин: Test", 10000), "MCC is not a security code")
check(clear("MCC-код 5411 Оплата 100 грн; Магазин: Test", 10000), "hyphenated MCC is not a security code")

// Reference amounts may stand anywhere, but an unreadable balance still hides everything after it.
check(review("Баланс 1000 грн. Списання 100 грн", 10000), "balance before the operation")
check(clear("Оплата 100 грн; Магазин: Test; Баланс після операції: 1 283,60 ₴", 10000), "balance after the operation")
check(clear("Purchase $5.00; Merchant: Cafe; Available UAH 1,234.56", 500), "balance in another currency")
for text in ["Оплата 100; Баланс картки *1234 500 грн", "Оплата 100; Баланс на 28.11 500 грн", "Оплата 100; Доступно 2 бонуси 500 грн", "Купівля 10.00 EUR. Курс 45.00 UAH"] {
    check(refusal(text) == .ambiguous, "never an operation amount: " + text)
}
check(clear("Оплата 100 грн. Комісія 0.00 грн; Магазин: Test", 10000), "zero fee stays automatic")
check(review("Оплата 100 грн. Комісія 5 грн; Магазин: Test", 10000), "real fee needs review")
check(review("Оплата 100 грн; Магазин: Test; Кешбек 1,25 грн; Баланс 500 грн", 10000), "cashback is not the operation")
check(review("Оплата 10.00 EUR, списано 450.00 UAH; Магазин: Test", 45000), "foreign purchase needs review")

// Direction: one clear word, then a written sign, then the user.
let cashback = read("Оплата 100 грн. Кешбек буде зараховано 1 грудня. Доступно 500 грн")
check(cashback?.minor == 10000 && cashback?.incoming == false && cashback?.directionUnknown == nil, "planned cashback does not block the payment")
check(refusal("Завтра буде списано 100 грн за підписку") == .missingPaymentType, "planned debit is not a payment")
let topUp = read("Оплата: поповнення мобільного 100 грн. Картка *1234")
check(topUp?.minor == 10000 && topUp?.directionUnknown == true, "contradictory words ask for the direction")
check(refusal("Повернення за покупка 100 грн") == .ambiguous, "contradictory words without a card operation")
let transfer = read("Переказ 500 грн на картку *1234. Комісія 5 грн. Баланс 1000 грн")
check(transfer?.minor == 50000 && transfer?.directionUnknown == true && transfer?.clearPurchase == false, "transfer asks for the direction")
check(refusal("Переказ до 5000 грн без комісії") == .missingPaymentType && refusal("-50 грн на перше замовлення") == .missingPaymentType, "adverts are skipped")
let debit = read("−125,50 ₴ TEST\nБаланс 1 234,56 ₴"), credit = read("+500 ₴ TEST\nБаланс 1 234,56 ₴")
check(debit?.minor == 12550 && debit?.incoming == false && debit?.directionUnknown == nil && debit?.clearPurchase == false, "written minus is a debit for review")
check(credit?.minor == 50000 && credit?.incoming == true && credit?.clearPurchase == false, "written plus is a credit for review")

// Cards and notification fields.
check(read("Оплата карткою *1234 на 100 грн")?.cardSuffix == "1234", "card label in another grammatical case")
check(read("Оплата 100 грн *1234", "auto")?.cardSuffix == "1234" && read("Оплата 100 грн *1234")?.cardSuffix == nil, "bare mask only without an explicit account")
let titleOnly = finamiPrepareNotification(title: "Оплата 100 грн; Магазин: Test", body: " ", account: "auto")
check(titleOnly.status == .queued && titleOnly.event?.minor == 10000, "message only in the title")
let repeated = finamiPrepareNotification(title: "Оплата 125,50 грн", body: "125,50 грн; Магазин: Test", account: "card")
check(repeated.event?.minor == 12550 && repeated.event?.clearPurchase == false, "repeated amount is one operation for review")
let decorated = try captureMessage("Оплата \u{200E}10 грн", account: "card"), plain = try captureMessage("Оплата 10 грн", account: "card")
check(plain.messageFingerprint == captureMessageFingerprint(account: "card", text: "Оплата 10 грн") && decorated.messageFingerprint != plain.messageFingerprint, "fingerprints still use the original text")

// Apple Pay: localized text, missing values and other currencies.
func wallet(_ text: String, _ minor: Int64?, _ currency: String?) -> Bool { let value = finamiWalletAmount(text); return value.minor == minor && value.currency == currency }
check(wallet("125,50 ₴", 12550, "UAH") && wallet("1\u{00A0}234,56\u{00A0}₴", 123456, "UAH") && wallet("UAH\u{00A0}1,234.56", 123456, "UAH") && wallet("125,50 грн.", 12550, "UAH"), "hryvnia in several region formats")
check(wallet("$12.34", 1234, "USD") && wallet("€10.00", 1000, "EUR") && wallet("ARS 23,400.00", 2340000, "ARS") && wallet("₺100,00", 10000, "₺"), "other currencies are never read as hryvnia")
check(wallet("125.5", 12550, nil) && wallet("0.0", nil, nil) && wallet("", nil, nil) && wallet("-5.00", nil, nil) && wallet("1.234", nil, nil), "bare, missing, negative and unclear amounts")
let existing = finamiWalletPayment(amount: "125.5", merchant: "Shop", account: "card", currency: "UAH")
check(existing.minor == 12550 && existing.clearPurchase && existing.amountMissing == nil && existing.currencyAssumed == nil, "existing shortcut keeps automatic posting")
let blank = finamiWalletPayment(amount: "0.0", merchant: " ", account: "card", currency: "UAH")
check(blank.amountMissing == true && blank.minor == 0 && !blank.clearPurchase && blank.amountHint == nil && blank.merchant.isEmpty, "blank payment is kept for review")
check(finamiWalletPayment(amount: nil, merchant: nil, account: nil, currency: nil).account == "wallet:unresolved", "nothing received is still kept")
let euro = finamiWalletPayment(amount: "€10.00", merchant: "Shop", account: "card", currency: "UAH")
check(euro.amountMissing == true && euro.amountHint == "10.00 EUR" && euro.minor == 0, "currency of the amount wins over the fixed field")
check(finamiWalletPayment(amount: "10.0", merchant: "Shop", account: "card", currency: "EUR").amountHint == "10.00 EUR", "unsupported currency asks for the debited amount")
check(finamiWalletPayment(amount: "4149 4999 1234 5678", merchant: "", account: "card", currency: "UAH").amountHint == nil, "card number never becomes a hint")
let bare = finamiWalletPayment(amount: "125,50", merchant: "Shop", account: "card", currency: nil)
check(bare.minor == 12550 && bare.currencyAssumed == true && !bare.clearPurchase, "bare number needs review")
check(finamiCaptureInAccountCurrency(bare, code: "USD").currency == "USD" && finamiCaptureInAccountCurrency(bare, code: "USD").minor == 12550, "bare number takes the card currency")
let abroad = finamiCaptureInAccountCurrency(finamiWalletPayment(amount: "$12.05", merchant: "Shop", account: "card", currency: nil), code: "UAH")
check(abroad.amountMissing == true && abroad.amountHint == "12.05 USD" && abroad.currency == "UAH" && abroad.minor == 0 && !abroad.clearPurchase, "dollar purchase on a hryvnia card asks for the debit")
check(finamiCaptureInAccountCurrency(existing, code: "UAH") == existing, "same currency is unchanged")

// The inbox accepts a missing amount only when the event says so.
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: dir) }
try CaptureInbox.enqueue(blank, in: dir)
let stored = try CaptureInbox.read(in: dir)
check(stored == [blank], "incomplete payment survives the inbox")
var invalid = blank; invalid.amountMissing = nil
check((try? CaptureInbox.enqueue(invalid, in: dir)) == nil, "zero amount without the mark is rejected")
invalid = blank; invalid.clearPurchase = true
check((try? CaptureInbox.enqueue(invalid, in: dir)) == nil, "incomplete payment can never be posted automatically")

// Two currencies are presented together for review without storing the message or choosing a debit.
for (text, expected) in [
    ("Оплата 412,30 UAH (10,00 USD) NETFLIX.COM *1234", "412.30 UAH (10.00 USD)"),
    ("Покупка 10 USD (412,30 грн); картка *1234; Баланс 800 грн", "10.00 USD (412.30 UAH)"),
    ("Оплата UAH 412.30 (10 USD); Магазин: TEST", "412.30 UAH (10.00 USD)")
] {
    let e = try captureMessage(text, account: "card")
    check(e.amountMissing == true && e.minor == 0 && !e.clearPurchase && e.amountHint == expected, "two-currency purchase needs manual debit: " + expected)
    try CaptureInbox.enqueue(e, in: dir)
    let saved = try CaptureInbox.read(in: dir).first { $0.id == e.id }
    check(saved?.amountHint == expected && saved?.amountMissing == true, "only the two normalized values survive reopening")
}
check(refusal("Оплата 100 грн (20 грн)") == .ambiguous, "two different amounts in one currency remain ambiguous")
check(refusal("Оплата 100 грн (2 USD) 80 грн") == .ambiguous, "a third amount cannot be silently ignored")
check(refusal("Оплата 100 грн (2 USD) відхилена") == .ignored, "declined payments are not queued")
// Both journals keep only time and status.
let journal = dir.appendingPathComponent("journal")
try FinamiNotificationJournal.append(.ambiguous, in: journal)
let entries = try FinamiNotificationJournal.read(in: journal)
let keys = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entries[0])) as? [String: Any]
check(entries.map(\.status) == [.ambiguous] && Set(keys.map { Array($0.keys) } ?? []) == ["id", "date", "status"], "notification journal has no message content")
check(FinamiWalletAttemptStatus.display("invalidAmount") == FinamiWalletAttemptStatus.invalidAmount.label && FinamiWalletAttemptStatus.queuedWithoutAmount.accepted, "Wallet diagnostics show the real status")

// ChatGPT's check of the automation (A1–A4, A7). Every message is invented.
// A1. The bank is never read from the shop's name.
let shopLikeBank = read("Оплата 100 грн; Магазин: Приват Маркет; картка *1234")
check(shopLikeBank?.bankHint == nil && shopLikeBank?.merchant == "Приват Маркет", "a shop named like a bank is not the bank")
check(read("ПриватБанк: Оплата 100 грн; Магазин: TEST; картка *1234")?.bankHint == "privat", "the bank's own name still counts")
let pumbShop = finamiPrepareNotification(title: "Купівля", body: "20.00UAH EASYPAY*PRIVAT MARKET KYIV UA 26-11-2026 09:47 Кредитна картка: *1234", account: "auto", bank: "ПУМБ")
check(pumbShop.status == .queued && pumbShop.event?.bankHint == "pumb" && pumbShop.event?.ambiguousCard == nil, "a PUMB shop line named Privat stays PUMB's")
let twoBanks = finamiPrepareNotification(title: nil, body: "ПриватБанк: Оплата 100 грн; Магазин: TEST; картка *1234", account: "auto", bank: "ПУМБ")
check(twoBanks.status == .queued && twoBanks.event?.ambiguousCard == true && twoBanks.event?.minor == 10000, "two banks: a person picks the account instead of losing the payment")
// A2. A fee, cashback or bonus is never the purchase.
let cashbackOnly = read("Оплата 100 Магазин: TEST Кешбек 5 грн")
check(cashbackOnly?.amountMissing == true && cashbackOnly?.minor == 0 && cashbackOnly?.merchant == "TEST" && cashbackOnly?.clearPurchase == false, "only a cashback amount: the inbox asks for the purchase")
let feeOnly = read("Оплата 10 EUR; Комісія 5 грн; Магазин: Test")
check(feeOnly?.amountMissing == true && feeOnly?.amountHint == "10.00 EUR", "only a fee in hryvnias: the euro purchase is a hint, not 5 грн")
check(read("Оплата 10 EUR; Кешбек 2 грн; Магазин: Test")?.amountMissing == true, "cashback beside a euro purchase is not the purchase")
check(read("Оплата комісії 5 грн; картка *1234")?.minor == 500, "a paid fee is still the operation")
check(review("Оплата 100 грн; Магазин: TEST; Кешбек 5 грн", 10000), "the purchase amount wins over cashback")
// A3. A card mask never joins the amount, and two or three digits pick no account.
for mask in ["x123", "x12", "ХХХХ123", "**123", "х1234"] {
    check(read("Оплата картка " + mask + " 100 грн; Магазин: TEST")?.minor == 10000, "card mask " + mask + " stays out of the amount")
}
check(read("Оплата картка x123 100 грн; Магазин: TEST")?.cardSuffix == nil, "a short mask picks no account")
check(read("Оплата 1 234,56 грн; Магазин: TEST")?.minor == 123456, "thousands with spaces still read")
// A4. A written sign on a Wallet amount: a person picks the direction.
for raw in ["+125,50 ₴", "-125,50 ₴"] {
    let e = finamiWalletPayment(amount: raw, merchant: "TEST", account: nil, currency: nil)
    check(e.amountMissing == true && e.directionUnknown == true && e.amountHint == String(raw.prefix(1)) + "125.50 UAH" && !e.clearPurchase, "signed Wallet amount " + raw + " keeps its sign and asks for the direction")
}
check(finamiWalletPayment(amount: "125,50 ₴", merchant: "TEST", account: nil, currency: nil).directionUnknown == nil, "an unsigned Wallet amount stays a purchase")
let signed = finamiWalletPayment(amount: "+125,50 ₴", merchant: "TEST", account: nil, currency: nil)
try CaptureInbox.enqueue(signed, in: dir)
let reread = try CaptureInbox.read(in: dir)
check(reread.first(where: { $0.id == signed.id })?.amountHint == "+125.50 UAH", "the sign survives the inbox")
// ChatGPT's check of 3b30830. A mask with a space never joins the amount, and such a message waits for a person.
for text in ["Оплата картка * 123 100 грн; Магазин: TEST", "Оплата картка •••• 12 100 грн; Магазин: TEST", "Оплата картка x 123 100 грн; Магазин: TEST"] {
    check(review(text, 10000), "spaced card mask stays out of the amount and is not posted: " + text)
}
check(clear("Оплата картка *1234 100 грн; Магазин: TEST", 10000) && clear("Оплата 123 100 грн; Магазин: TEST", 12310000), "a full mask and a plain 123 100 грн stay as they were")
check(clear("Картка •••• 1234. Оплата 100 грн; Магазин: TEST", 10000) && clear("Оплата… 100 грн; Магазин: TEST", 10000), "a spaced mask away from the amount and an ellipsis change nothing")
// A sign that contradicts the words asks for the direction.
for text in ["Оплата + 100 грн; Магазин: TEST", "Оплата +100 грн; Магазин: TEST"] {
    let e = read(text)
    check(e?.minor == 10000 && e?.directionUnknown == true && e?.clearPurchase == false, "a plus beside a purchase asks for the direction: " + text)
}
check(read("Зарахування - 100 грн; картка *1234")?.directionUnknown == true, "a loose minus beside a credit asks for the direction")
check(clear("Оплата - 100 грн; Магазин: TEST", 10000), "a minus beside a purchase agrees with it")
// Wallet: «Сума:» and «Amount:» keep the choice of direction; a loose plus stays in the hint.
for (raw, hint) in [("Сума: +125,50 ₴", "+125.50 UAH"), ("Amount: -125.50 UAH", "-125.50 UAH"), ("+ 125 ₴", "+125.00 UAH")] {
    let e = finamiWalletPayment(amount: finamiWalletTextField(raw), merchant: "TEST", account: nil, currency: "UAH")
    check(e.amountMissing == true && e.directionUnknown == true && e.amountHint == hint && !e.clearPurchase, "Wallet " + raw + " asks for the direction with hint " + hint)
}
// ChatGPT's check of e36d59a: a leading-digit mask and labelled dots, a sign beside a currency, the Wallet hint.
for text in ["Оплата картка 4* 35 500.00 UAH; Магазин: TEST", "Оплата картка … 123 100 грн; Магазин: TEST", "Оплата картка .. 123 100 грн; Магазин: TEST"] {
    let e = read(text)
    check(e.map { $0.minor == (text.contains("500") ? 50000 : 10000) && !$0.clearPurchase } ?? false, "mask digits stay out of the amount and wait for a person: " + text)
}
check(clear("Оплата картка 4*35 500.00 UAH; Магазин: TEST", 50000) && clear("Картка … 1234. Оплата 100 грн; Магазин: TEST", 10000), "an attached short mask and a labelled mask away from the amount stay automatic")
for text in ["Оплата + ₴100; Магазин: TEST", "Оплата + UAH 100; Магазин: TEST", "Оплата UAH + 100; Магазин: TEST"] {
    let e = read(text)
    check(e?.minor == 10000 && e?.directionUnknown == true && e?.clearPurchase == false, "a plus beside a currency asks for the direction: " + text)
}
check(clear("Оплата ₴100; Магазин: TEST", 10000) && clear("Оплата UAH 100; Магазин: TEST", 10000), "a currency before the amount without a sign stays automatic")
check(read("Оплата 100 грн; Кешбек + 5 грн; Магазин: TEST").map { $0.minor == 10000 && $0.directionUnknown == nil && !$0.clearPurchase } ?? false, "a plus beside cashback does not question the purchase")
for (raw, hint) in [("Сума: + 125 ₴", "+125.00 UAH"), ("Amount: - 125.50 UAH", "-125.50 UAH")] {
    let e = finamiWalletPayment(amount: finamiWalletTextField(raw), merchant: "TEST", account: nil, currency: "UAH")
    check(e.directionUnknown == true && e.amountHint == hint, "Wallet " + raw + " keeps the sign in the hint")
}
// The mask boundary must be identical for amount extraction and automatic posting.
var maskCases = 0
for prefix in ["*", "••••", "x", "XXXX", "х", "…", "..", "4*", "4**", "4x", "4••", "4…", "4***", "4149****", "••", "***"] {
    for suffix in ["12", "123", "1234"] {
        for gap in ["", " "] {
            for (value, expected) in [("100", Int64(10000)), ("1 200,50", 120050), ("500.00", 50000)] {
                let text = "Оплата картка \(prefix)\(gap)\(suffix) \(value) грн; Магазин: TEST"
                let event = read(text)
                precondition(event?.minor == expected && (gap.isEmpty || event?.clearPurchase == false), text)
                maskCases += 1
            }
        }
    }
}
check(maskCases == 288, "card-mask matrix, adjacent and separated suffixes")
for text in ["Поповнення -100 грн", "Поповнення - 100 грн", "Зарахування -100 грн"] {
    check(refusal(text) == .ambiguous, "negative credit without bank details rejected: " + text)
}
for text in ["Оплата+ 100 грн; Магазин: TEST", "Зарахування -100 грн; картка *1234",
             "Поповнення -100 грн; Баланс 500 грн", "Поповнення - 100 грн; 12:45"] {
    let e = read(text)
    check(e?.minor == 10000 && e?.directionUnknown == true && e?.clearPurchase == false, "contradictory sign: " + text)
}
let signedEuro = finamiWalletPayment(amount: finamiWalletTextField("Сума: + 125,50 EUR"), merchant: "TEST", account: "card", currency: "UAH")
try CaptureInbox.enqueue(signedEuro, in: dir)
let reopenedEuro = try CaptureInbox.read(in: dir).first { $0.id == signedEuro.id }
check(reopenedEuro?.amountHint == "+125.50 EUR" && reopenedEuro?.amountMissing == true && reopenedEuro?.directionUnknown == true && reopenedEuro?.clearPurchase == false, "a signed original currency remains a hint after reopening")
// A7. A typed amount is never rounded; statements keep their reader.
for bad in ["123,456", "0,009", "12 34", "12,", "-5", "1,234.56", "1 2345", "", "0"] { check(finamiTypedMinor(bad) == nil, "typed «" + bad + "» is refused") }
check(finamiTypedMinor("1 234,5") == 123450 && finamiTypedMinor("100") == 10000 && finamiTypedMinor("0,5") == 50 && finamiTypedMinor("1\u{00A0}234.56") == 123456, "typed amounts with cents and thousands")
check(bankMinor("123,456") == 12346, "statement amounts keep their reader")
SWIFT
swiftc -warnings-as-errors Finora/BankCore.swift Finora/AutomationCore.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
# A5–A7 in the forms: a new account currency asks for the amount again, linking keeps the card choice, one typed-amount rule.
grep -qF 'typed != selectedEvent.currency { enteredAmount = ""; enteredCurrency = nil }' Finora/CaptureReview.swift
grep -qF 'operation: nil, bindCard: bindCard && event.walletKey != nil, matched: saved' Finora/CaptureReview.swift
grep -qF 'guard let value = finamiTypedMinor(enteredAmount)' Finora/CaptureReview.swift
grep -qF '(finamiTypedMinor(enteredAmount) ?? 0)' Finora/FinamiPayments.swift
grep -qF 'private var padValid: Bool { finamiTypedMinor(padDraft) != nil }' Finora/FinamiOperations.swift
grep -qF 'if bindCard { FinamiCaptureBatch.bindWallet(event, to: matched.account, in: &d) }' Finora/FinamiCaptureCore.swift
grep -qF '(incoming ? "Сума зарахування, " : "Сума списання, ")' Finora/CaptureReview.swift
grep -qF 'if !incoming, let match = FinamiCaptureBatch.possibleBankMatch(event, in: s.db)' Finora/CaptureReview.swift
grep -qF 'Введи суму, яку банк зарахував на рахунок.' Finora/CaptureReview.swift
echo "PASS: the inbox and installment forms share the typed-amount rule, ask again after a currency change and keep the card choice"
