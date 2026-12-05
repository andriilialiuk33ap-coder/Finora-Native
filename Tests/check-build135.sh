#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
# The real reminder and capture settings instead of the short ones of the fixture.
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
let a = Account(id: "test-credit", name: "PUMB credit", bankName: "ПУМБ", lastFour: "1234")
let b = Account(id: "test-debit", name: "PUMB debit", bankName: "ПУМБ", lastFour: "5678")
var db = Database(); db.accounts = [a,b]; db.operations = []
db.capturePreferences = CapturePreferences(walletAuto: true, messageAuto: true)
func wallet(_ text: String?, _ currency: String? = "UAH") -> CapturedPayment {
    finamiWalletPayment(amount: finamiWalletTextField(text), merchant: "IPAY *TESTTRAVEL", account: a.id, currency: currency)
}
for (text, minor) in [("25.00UAH",Int64(2500)),("772.20UAH",77220),("25,00 ₴",2500),("UAH 25.00",2500),("25.00",2500),("Сума: 25,00 ₴",2500),("Amount: 772.20",77220),("1\u{202F}234,56 UAH",123456)] {
    let e = wallet(text); check(e.minor == minor && e.clearPurchase && e.amountMissing != true, "text action parses " + text)
}
for text in ["Amount: 1 2 UAH", "Сума: 25 UAH pending", "Amount: -25 UAH", "Сума: 25 UAH; 10 USD", "Amount: 0.00", "Amount: 4149 4999 1234 5678", "1.234"] {
    check(wallet(text).amountMissing == true && !wallet(text).clearPurchase, "unsafe amount stays pending: " + text)
}
check(wallet("25.00", nil).currencyAssumed == true && !wallet("25.00", nil).clearPurchase, "no currency remains review-only")
check(wallet("25 EUR").amountMissing == true && wallet("25 EUR").amountHint == "25.00 EUR", "foreign amount not treated as UAH")
check(FinamiWalletAttemptStatus.queuedStatus(event: wallet(nil), amount: nil, currency: "UAH") == .queuedEmptyAmount, "empty amount diagnostic")
check(FinamiWalletAttemptStatus.queuedStatus(event: wallet("0.0"), amount: "0.0", currency: "UAH") == .queuedZeroAmount, "zero amount diagnostic")
check(FinamiWalletAttemptStatus.queuedStatus(event: wallet("not a number"), amount: "not a number", currency: "UAH") == .queuedUnreadableAmount, "unreadable amount diagnostic")
check(FinamiWalletAttemptStatus.queuedStatus(event: wallet("25 EUR"), amount: "25 EUR", currency: "UAH") == .queuedUnsupportedCurrency, "foreign amount diagnostic")
let body = "25.00UAH\nIPAY *TESTTRAVEL VINNYTSYA UA\n05-12-2026 19:57\nКредитна картка: *1234..."
let result = finamiPrepareNotification(title: "Купівля", body: body, account: "Auto", bank: "ПУМБ")
check(result.status == .queued && result.event?.minor == 2500 && result.event?.clearPurchase == true, "split PUMB body recognizes purchase")
let second = finamiPrepareNotification(title: "Купівля", body: "772.20UAH\nTEST SHOP VINNITSA UA\n05-12-2026 19:42\nКредитна картка: *1234...", account: "Auto", bank: "ПУМБ")
check(second.event?.minor == 77220 && second.event?.clearPurchase == true && second.event?.cardSuffix == "1234", "second PUMB format keeps exact cents")
let bank = result.event!
check(bank.cardSuffix == "1234" && bank.bankHint == "pumb" && bank.date == bankDate("05.12.2026 19:57"), "bank mask and time")
check(finamiCaptureRoute(bank, accounts: FinamiCaptureBatch.accounts(db)) == a.id, "bank and mask route only to credit account")
let unscoped = finamiPrepareNotification(title: "Купівля", body: body, account: "Auto")
check(unscoped.status == .queuedNeedsBank && unscoped.status.accepted, "unscoped bank reports setup problem")
check(finamiCaptureRoute(unscoped.event!, accounts: FinamiCaptureBatch.accounts(db)) == nil, "unscoped bank does not guess account")
check(finamiPrepareNotification(title: nil, body: body, account: "Auto", bank: "ПУМБ").status == .missingPaymentType, "missing purchase heading not invented")
check(finamiPrepareNotification(title: "Код підтвердження", body: body, account: "Auto", bank: "ПУМБ").status == .ignored, "security event not posted")
var missing = wallet(nil); missing.date = bank.date.addingTimeInterval(15)
var valid = wallet("25.00"); valid.date = missing.date
func batch(_ events: [CapturedPayment], _ database: Database = db) -> FinamiCaptureBatch {
    var scan = CaptureInbox.Scan(); scan.events = events
    return FinamiCaptureBatch(scan, database: database, auto: true, rate: nil, category: { _,_ in "Без категорії" })
}
let bankFirst = batch([bank, missing]); check(bankFirst.staged.operations.count == 1 && bankFirst.pending.map(\.id) == [missing.id], "bank books once; missing Wallet remains reviewable")
check(FinamiCaptureBatch.possibleBankMatch(missing, in: bankFirst.staged)?.sourceMinor == 2500, "missing Wallet sees confirmed bank candidate")
check(FinamiCaptureBatch.possibleBankMatch(missing, in: db) == nil, "no suggestion without bank operation")
let both = batch([bank, valid]); check(both.staged.operations.count == 1 && both.pending.count == 1, "bank and Wallet known amount not posted twice")
let reverse = batch([valid, bank]); check(reverse.staged.operations.count == 1 && reverse.pending.count == 1, "Wallet and bank reverse order not posted twice")
var wrong = missing; wrong.account = b.id; check(FinamiCaptureBatch.possibleBankMatch(wrong, in: bankFirst.staged) == nil, "different account never suggests")
wrong = missing; wrong.date = missing.date.addingTimeInterval(600); check(FinamiCaptureBatch.possibleBankMatch(wrong, in: bankFirst.staged) == nil, "distant date never suggests")
var ambiguous = bankFirst.staged; var duplicate = ambiguous.operations[0]; duplicate.id = UUID().uuidString; ambiguous.operations.append(duplicate)
check(FinamiCaptureBatch.possibleBankMatch(missing, in: ambiguous) == nil, "two possible bank records never choose one")
check(batch([bank], bankFirst.staged).finished.count == 1, "same event cannot be posted again")
var disabled = db; disabled.capturePreferences = .init(); check(batch([bank,valid], disabled).staged.operations.isEmpty, "auto settings remain opt-in")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/commands"
"$tmp/commands"
