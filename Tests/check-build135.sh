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
for text in ["Оплата картка 4* 35 500.00 UAH", "Оплата картка … 123 100 грн", "Оплата картка 4… 12 100 грн", "Оплата + ₴100", "Оплата+ 100 грн"] {
    let message = try captureMessage(text + "; Магазин: TEST", account: a.id)
    let result = batch([message])
    check(result.staged.operations.isEmpty && result.pending.map(\.id) == [message.id], "uncertain purchase waits without a debit: " + text)
}
let twoCurrencies = try captureMessage("Оплата 412,30 UAH (10,00 USD) NETFLIX.COM *1234", account: a.id)
let fxReview = batch([twoCurrencies])
check(fxReview.staged.operations.isEmpty && fxReview.pending.first?.amountMissing == true && fxReview.accepted.isEmpty, "no automatic entry from either value or a currency conversion")
var previousParser = try captureMessage("Оплата 35 500 грн; Магазин: TEST", account: a.id)
previousParser.rules = 109
let priorBatch = batch([previousParser])
check(previousParser.clearPurchase && priorBatch.staged.operations.isEmpty && priorBatch.pending.map(\.id) == [previousParser.id], "pre-fix queue cannot post a misread amount after upgrade")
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

// One physical purchase may be reported by a person, Wallet and the bank, in any order.
check(finamiAmountMinor("1,234,567") == 123456700 && wallet("1.234").amountMissing == true, "grouping and ambiguous decimals stay distinct")
check(wallet("25.0099").amountMissing == true, "never round fractional cents to a debit")
check(bankRedact("TEST 1111 2222 3333 4444") == "TEST [картка]", "grouped PAN is redacted")
check(bankRedact("1111-2222-3333-4444-555") == "[картка]", "long grouped PAN is redacted")
let single = batch([valid, valid])
check(single.accepted.count == 1 && single.pending.isEmpty && single.staged.operations.count == 1, "one queue id is handled once per scan")
var oldRules = wallet("25.00"); oldRules.rules = CapturedPayment.currentRules - 1
check(batch([oldRules]).pending.count == 1, "older queued events still need review")
let manual = Operation(id: "test-manual", kind: .expense, amount: 2500, date: valid.date.addingTimeInterval(-900), note: "Other label", account: a.id)
var beforeWallet = db; beforeWallet.operations = [manual]
let delayed = batch([valid], beforeWallet)
check(delayed.staged.operations == [manual] && delayed.pending.count == 1, "manual before delayed Wallet is reviewed")
let link = FinamiCaptureAnswer(event: valid, operation: nil, matched: manual)
var linked = beforeWallet
try link.apply(to: &linked)
check(linked.operations.count == 1 && linked.operations[0].amount == manual.amount && linked.operations[0].id == manual.id && linked.operations[0].matchedCaptureSources?[valid.id] == "Apple Pay", "link without inserting or changing money")
check(batch([valid], linked).finished.count == 1, "linked event is not requeued")
// Linking keeps the person's card choice, never over an existing binding (ChatGPT A6).
var keyed = valid; keyed.walletKey = "wallet:test-card"
var bound = beforeWallet
try FinamiCaptureAnswer(event: keyed, operation: nil, bindCard: true, matched: manual).apply(to: &bound)
check(bound.capturePreferences?.walletBindings?["wallet:test-card"] == a.id && bound.operations[0].matchedCaptureSources?[keyed.id] == "Apple Pay", "linking binds the chosen Apple Pay card")
var taken = beforeWallet; taken.capturePreferences?.walletBindings = ["wallet:test-card": b.id]
try FinamiCaptureAnswer(event: keyed, operation: nil, bindCard: true, matched: manual).apply(to: &taken)
check(taken.capturePreferences?.walletBindings?["wallet:test-card"] == b.id, "linking never replaces an existing binding")
var unbound = beforeWallet
try FinamiCaptureAnswer(event: keyed, operation: nil, matched: manual).apply(to: &unbound)
check(unbound.capturePreferences?.walletBindings?["wallet:test-card"] == nil, "no binding without the switch")
let encodedLinked = try JSONEncoder().encode(linked.operations)
let decodedLinked = try JSONDecoder().decode([Operation].self, from: encodedLinked)
check(decodedLinked == linked.operations, "linked sources survive reopening")
func refusesLink(_ input: Database) -> Bool {
    var copy = input
    do { try link.apply(to: &copy); return false }
    catch { return copy.operations == input.operations && copy.captureHandled == input.captureHandled }
}
var changed = beforeWallet; changed.operations[0].note = "Edited"
check(refusesLink(changed) && refusesLink(linked) && refusesLink(db), "changed, replayed and removed records are protected")
var anotherCard = valid; anotherCard.account = b.id
check(!FinamiCaptureAnswer.canMatch(anotherCard, to: manual) && batch([anotherCard], beforeWallet).accepted.count == 1, "same sum on another card stays independent")
var afterWallet = single.staged
let collision = FinamiCommand.saveManualExpense(manual, currency: "UAH", learn: false, separate: [])
var stopped = false
do { try collision.apply(to: &afterWallet) } catch { stopped = true }
check(stopped && afterWallet.operations.count == 1, "Wallet before a manual purchase requires review at commit")
let acceptedExpense = FinamiSimilarRecord(afterWallet.operations[0])
let separately = FinamiCommand.saveManualExpense(manual, currency: "UAH", learn: false, separate: [acceptedExpense])
var stale = afterWallet; stale.operations[0].note = "Different merchant"
do { try separately.apply(to: &stale); preconditionFailure("stale approval") } catch {}
try separately.apply(to: &afterWallet)
check(afterWallet.operations.count == 2, "an explicitly different purchase remains allowed")
var replay = wallet("25.00"); replay.date = valid.date.addingTimeInterval(3600)
check(batch([replay], single.staged).pending.count == 1, "same seller delayed replay waits for review")
var clock = Calendar(identifier: .gregorian)
clock.timeZone = TimeZone(identifier: "America/New_York")!
func local(_ month: Int, _ day: Int, _ hour: Int) -> Date {
    clock.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
}
check(finamiRenewedReminder(local(3, 7, 9), from: local(3, 8, 12), to: local(4, 8, 12), calendar: clock) == local(4, 7, 9), "keep local reminder hour across spring clock change")
check(finamiRenewedReminder(local(10, 31, 9), from: local(11, 1, 12), to: local(12, 1, 12), calendar: clock) == local(11, 30, 9), "keep local reminder hour across autumn clock change")
let monthlyPlan = SubscriptionRecord(id: "test-plan", name: "Plan", amount: 2500, next: local(3, 8, 12))
var subscriptionDB = db
subscriptionDB.subscriptions = [monthlyPlan]
subscriptionDB.reminders = [PersonalReminder(title: "Plan", date: monthlyPlan.next, linkedID: monthlyPlan.id), PersonalReminder(title: "Unrelated", date: monthlyPlan.next)]
var nextPlan = monthlyPlan
nextPlan.next = local(4, 8, 12)
nextPlan.payments.append(SubscriptionPayment(date: monthlyPlan.next, amount: 2500, currency: "UAH", through: nextPlan.next))
let manualHistory = FinamiCommand.saveSubscription(nextPlan, FinamiEditConflictGuard(saved: monthlyPlan))
try manualHistory.apply(to: &subscriptionDB)
check(subscriptionDB.operations.isEmpty && subscriptionDB.subscriptions == [nextPlan], "manual history never creates a debit")
let movedNotice = finamiRenewedReminder(monthlyPlan.next, from: monthlyPlan.next, to: nextPlan.next)
check(subscriptionDB.reminders?[0].date == movedNotice && subscriptionDB.reminders?[1].date == monthlyPlan.next, "only linked subscription reminder moves")
do { try manualHistory.apply(to: &subscriptionDB); preconditionFailure("stale plan replay") } catch {}
check(subscriptionDB.subscriptions?[0].payments.count == 1, "stale save cannot advance two periods")
var bankAfterWallet = single.staged
let bankNotice = FinamiCaptureBatch.routed(bank, in: bankAfterWallet, accounts: FinamiCaptureBatch.accounts(bankAfterWallet))
let pair = FinamiCaptureAnswer(event: bankNotice, operation: nil, matched: bankAfterWallet.operations[0])
try pair.apply(to: &bankAfterWallet)
check(bankAfterWallet.operations.count == 1 && bankAfterWallet.operations[0].matchedCaptureSources?[bank.id] == "Bank message", "bank notice linked to Wallet without another debit")
let snapshot = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("test-db.json")
try JSONEncoder().encode(bankAfterWallet).write(to: snapshot, options: .atomic)
let reopened = try JSONDecoder().decode(Database.self, from: Data(contentsOf: snapshot))
let rerun = batch([valid, bank], reopened)
check(rerun.finished.count == 2 && rerun.pending.isEmpty && rerun.accepted.isEmpty, "both sources remain handled after reopening")
check(rerun.staged.operations.count == 1 && rerun.staged.operations[0].matchedCaptureSources?[bank.id] == "Bank message", "the persisted link prevents a second debit")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/commands"
"$tmp/commands" "$tmp"
