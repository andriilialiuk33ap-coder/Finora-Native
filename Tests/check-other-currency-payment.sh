#!/usr/bin/env bash
# Audit 22.12, AI3-43 and AI3-44: a subscription in dollars paid from a hryvnia card, and a subscription whose price has changed.
# Both amounts are kept in the record. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
grep -q 'qa.payment.charged' Finora/FinamiPayments.swift && grep -q 'qa.payment.price' Finora/FinamiPayments.swift || { echo "FAIL: the payment sheet does not ask about the amount or the price"; exit 1; }
grep -q 'qa.statement.price' Finora/BankImport.swift || { echo "FAIL: a statement does not ask about the new price"; exit 1; }
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
func refused(_ label: String, saying text: String = "", _ action: () throws -> Void) {
    do { try action(); check(false, label) } catch { check(text.isEmpty || error.localizedDescription.contains(text), label + (text.isEmpty ? "" : " (\(error.localizedDescription))")) }
}
let calendar = Calendar.current
let today = calendar.startOfDay(for: Date()).addingTimeInterval(60)
func days(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today)! }
let card = Account(id: "card", name: "Test card", opening: 1_000_000)
var usd = Account(id: "usd", name: "Dollars", opening: 100_000); usd.currency = "USD"
func debit(_ id: String, _ amount: Int64, original: Int64? = nil, currency: String? = nil, note: String = "TEST CLOUD", date: Date = today, account: String = "card") -> Operation {
    var o = Operation(id: id, kind: .expense, amount: amount, date: date, note: note, account: account)
    o.originalAmount = original; o.originalCurrency = currency
    return o
}
func start(_ operations: [Operation], amount: Int64 = 2_000, currency: String = "USD") -> Database {
    var d = Database()
    d.accounts = [card, usd]; d.operations = operations
    d.currencyPreferences = CurrencyPreferences(usdRate: "42", display: "UAH")
    d.subscriptions = [SubscriptionRecord(id: "sub", name: "Test cloud", amount: amount, currency: currency, period: .month, next: today)]
    return d
}
func upcoming(_ d: Database) -> FinamiPayment { finamiUpcomingPayments(d).first { $0.id == "sub" }! }
func link(_ op: Operation, _ d: Database, charged: Int64? = nil, amount: Int64? = nil, price: FinamiPriceAnswer? = nil, unlinked: FinamiUnlinkedAnswer? = nil) -> FinamiCommand {
    .confirmPayment(FinamiPaymentRequest(payment: upcoming(d), mode: .existing, paidDate: op.date, accountID: op.account, existing: op, kind: .expense, amount: amount, unlinked: unlinked, charged: charged, price: price))
}
func applied(_ command: FinamiCommand, _ d: Database) throws -> Database {
    var copy = d; try command.apply(to: &copy)
    try FinamiDatabaseSafety.validate(copy)
    guard finamiPaymentIntegrityPreserved(beforeOperations: d.operations, beforeAccounts: d.accounts, beforeRecords: d.paidRecords ?? [], afterOperations: copy.operations, afterAccounts: copy.accounts, afterRecords: copy.paidRecords ?? []) else { throw FinamiEditConflict.related("integrity") }
    return copy
}
func offered(_ d: Database, account: Account = card, amount: Int64 = 2_000) -> [String] {
    finamiPaymentCandidates(d.operations, records: d.paidRecords ?? [], account: account, currency: upcoming(d).currency, amount: amount, date: today, name: "Test cloud", rate: 42).map(\.id)
}

// AI3-43: the bank named the dollars.
let known = debit("known", 84_321, original: -2_000, currency: "USD")
let d1 = start([known, debit("other", 84_000, original: 2_100, currency: "USD"), debit("euro", 84_000, original: 2_000, currency: "EUR"), debit("food", 9_900, note: "FOOD")])
check(offered(d1) == ["known"], "a debit whose dollars the bank named is found on a hryvnia card, other dollars and euros are not")
do {
    let paid = try applied(link(known, d1), d1), r = paid.paidRecords![0]
    check(r.amount == 2_000 && r.currency == "USD" && r.chargedAmount == 84_321 && r.chargedCurrency == "UAH" && r.operationID == "known" && r.accountID == "card", "the record keeps both amounts")
    check(paid.subscriptions![0].next > days(25) && paid.subscriptions![0].payments.map(\.amount) == [2_000] && paid.operations == d1.operations, "the date moves, the debit stays")
    check(finamiPaymentIntegrityIssues(operations: paid.operations, accounts: paid.accounts, records: paid.paidRecords!).isEmpty, "the link is whole")
    let reopened = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(paid))
    check(reopened.paidRecords![0].chargedAmount == 84_321, "the amounts survive reopening")
    var changed = paid; changed.operations[0].amount = 90_000
    check(finamiPaymentIntegrityIssues(operations: changed.operations, accounts: changed.accounts, records: changed.paidRecords!).map(\.kind) == [.wrongAmount], "another debited amount is still noticed")
    var back = paid; try finamiUndoPayment(r.id, in: &back)
    check(back.subscriptions == d1.subscriptions && back.paidRecords!.isEmpty, "the payment can be cancelled")
    var free = paid; try finamiUnlinkPayment(r.id, in: &free)
    check(free.paidRecords![0].chargedAmount == nil && free.paidRecords![0].chargedCurrency == nil && free.paidRecords![0].operationID == nil, "without its debit it is only marked as paid")
    check(offered(paid).isEmpty, "a used debit is not offered again")
} catch { check(false, "a debit with known dollars: \(error.localizedDescription)") }

// The bank named only hryvnias: a person has to say it.
let unnamed = debit("unnamed", 84_321), far = debit("far", 200_000, note: "SHOP"), near = debit("near", 85_000, note: "SHOP")
let d2 = start([unnamed, far, near])
check(offered(d2) == ["unnamed", "near"] || offered(d2) == ["near", "unnamed"], "a similar name or an amount close to the rate is offered")
refused("without a confirmation nothing is linked", saying: "Підтвердь") { _ = try applied(link(unnamed, d2), d2) }
refused("a confirmation of another amount does not count", saying: "Підтвердь") { _ = try applied(link(unnamed, d2, charged: 84_000), d2) }
do {
    let paid = try applied(link(unnamed, d2, charged: 84_321), d2)
    check(paid.paidRecords![0].amount == 2_000 && paid.paidRecords![0].chargedAmount == 84_321, "a confirmed debit is linked with both amounts")
} catch { check(false, "a confirmed debit: \(error.localizedDescription)") }

// A new operation on the hryvnia card.
let d3 = start([])
func new(_ d: Database, account: String = "card", charged: Int64? = nil) -> FinamiCommand {
    .confirmPayment(FinamiPaymentRequest(payment: upcoming(d), mode: .newOperation, paidDate: today, accountID: account, kind: .expense, charged: charged))
}
refused("a new debit in another currency needs its amount", saying: "валют") { _ = try applied(new(d3), d3) }
do {
    let paid = try applied(new(d3, charged: 84_500), d3), o = paid.operations[0]
    check(o.amount == 84_500 && (o.sourceMinor ?? o.amount) == 84_500 && o.originalAmount == 2_000 && o.originalCurrency == "USD" && o.entryCurrency == "UAH", "the new operation has hryvnias and dollars")
    check(paid.paidRecords![0].chargedAmount == 84_500, "and its record too")
    let same = try applied(new(d3, account: "usd"), d3)
    check(same.paidRecords![0].chargedAmount == nil && same.operations[0].sourceMinor == 2_000, "a dollar card works as before")
    let hryvnia = start([], amount: 42_000, currency: "UAH")
    let fromDollars = try applied(new(hryvnia, account: "usd", charged: 1_000), hryvnia)
    check(fromDollars.operations[0].sourceMinor == 1_000 && fromDollars.operations[0].amount == 42_000 && fromDollars.paidRecords![0].chargedCurrency == "USD", "hryvnias from a dollar card")
} catch { check(false, "a new operation: \(error.localizedDescription)") }

// It was marked as paid first.
do {
    let marked = try applied(.confirmPayment(FinamiPaymentRequest(payment: upcoming(d1), mode: .markOnly, paidDate: today)), d1)
    let entry = marked.subscriptions![0].payments[0]
    let paid = try applied(link(known, marked, unlinked: .same(entry)), marked)
    check(paid.paidRecords!.count == 1 && paid.paidRecords![0].chargedAmount == 84_321 && paid.subscriptions![0].next == marked.subscriptions![0].next, "a marked payment gets its hryvnia debit and does not move")
} catch { check(false, "a marked payment: \(error.localizedDescription)") }

// AI3-44: 199 became 219.
let raised = debit("raised", 21_900), sale = debit("sale", 9_900), strange = debit("strange", 21_900, note: "SHOP"), huge = debit("huge", 199_000)
let d4 = start([raised, strange, huge], amount: 19_900, currency: "UAH")
func repriced(_ d: Database, account: Account = card) -> [FinamiRepricedDebit] {
    finamiRepricedDebits(d.operations, records: d.paidRecords ?? [], account: account, currency: upcoming(d).currency, amount: upcoming(d).amount, date: today, name: "Test cloud")
}
check(offered(d4, amount: 19_900).isEmpty && repriced(d4).map(\.operation.id) == ["raised"] && repriced(d4).first?.amount == 21_900, "a similar name with another price is offered separately")
refused("another amount needs an answer about the price", saying: "Сума") { _ = try applied(link(raised, d4, amount: 21_900), d4) }
do {
    let always = try applied(link(raised, d4, amount: 21_900, price: .always), d4)
    check(always.subscriptions![0].amount == 21_900 && always.subscriptions![0].payments.map(\.amount) == [21_900] && always.paidRecords![0].amount == 21_900, "the new price stays")
    var back = always; try finamiUndoPayment(always.paidRecords![0].id, in: &back)
    check(back.subscriptions == d4.subscriptions, "cancelling returns the old price")
    var typed = always; typed.subscriptions![0].amount = 25_000; try finamiUndoPayment(always.paidRecords![0].id, in: &typed)
    check(typed.subscriptions![0].amount == 25_000, "a price typed since then stays")
    let d5 = start([sale], amount: 19_900, currency: "UAH")
    let once = try applied(link(sale, d5, amount: 9_900, price: .once), d5)
    check(once.subscriptions![0].amount == 19_900 && once.paidRecords![0].amount == 9_900 && once.subscriptions![0].payments.map(\.amount) == [9_900], "a discount of one month does not change the price")
    // Marked with the old price, then the bank took more.
    let marked = try applied(.confirmPayment(FinamiPaymentRequest(payment: upcoming(d4), mode: .markOnly, paidDate: today)), d4)
    refused("a mark with the old price still asks", saying: "вже є така оплата") { _ = try applied(link(raised, marked, amount: 21_900, price: .always), marked) }
    let entry = marked.subscriptions![0].payments[0]
    let same = try applied(link(raised, marked, amount: 21_900, price: .always, unlinked: .same(entry)), marked)
    check(same.subscriptions![0].next == marked.subscriptions![0].next && same.paidRecords!.count == 1 && same.paidRecords![0].amount == 21_900
          && same.subscriptions![0].payments.map(\.amount) == [21_900] && same.subscriptions![0].amount == 21_900, "the same payment gets the real amount and does not move the date")
    // A debit of the past does not set today's price.
    var later = d4; later.subscriptions![0].payments = [SubscriptionPayment(date: today, amount: 19_900, currency: "UAH", through: days(30))]; later.subscriptions![0].next = days(30)
    let old = debit("old", 17_900, date: days(-5)); later.operations.append(old)
    refused("an older debit cannot set the price", saying: "нову ціну") { _ = try applied(link(old, later, amount: 17_900, price: .always, unlinked: .different(finamiUnlinkedPayments(of: later.subscriptions![0], records: []))), later) }
    let dollars = debit("dollars", 92_000, original: 2_200, currency: "USD"), d6 = start([dollars])
    check(repriced(d6).first?.amount == 2_200, "a new price in dollars on a hryvnia card")
    let paid = try applied(link(dollars, d6, amount: 2_200, price: .always), d6)
    check(paid.subscriptions![0].amount == 2_200 && paid.paidRecords![0].chargedAmount == 92_000, "both answers together")
} catch { check(false, "a new price: \(error.localizedDescription)") }

// The same in a statement.
func row(_ signed: Int64, note: String = "TEST CLOUD", date: Date = today, currency: String = "UAH", original: Int64? = nil) -> BankRow {
    BankRow(id: "r", source: "test", date: date, signed: signed, note: note, original: original, currency: currency)
}
let r = start([], amount: 19_900, currency: "UAH").subscriptions![0], dollarsSub = start([]).subscriptions![0]
check(finamiSubscriptionReprice(row: row(-21_900), subscriptions: [r], records: [])?.id == "sub", "a statement row with a new price is noticed")
check(finamiSubscriptionReprice(row: row(-19_900), subscriptions: [r], records: []) == nil && finamiSubscriptionReprice(row: row(-21_900, note: "SHOP"), subscriptions: [r], records: []) == nil
      && finamiSubscriptionReprice(row: row(-199_000), subscriptions: [r], records: []) == nil && finamiSubscriptionReprice(row: row(21_900), subscriptions: [r], records: []) == nil, "the same price, another seller, a far amount and money back are not")
var second = r; second.id = "two"; second.amount = 21_900
check(finamiSubscriptionReprice(row: row(-21_900), subscriptions: [r, second], records: []) == nil, "another subscription of the same seller has this price")
check(finamiSubscriptionLinkable(dollarsSub, accountCode: "UAH", row: row(-84_321, currency: "USD", original: 2_000)) && !finamiSubscriptionLinkable(dollarsSub, accountCode: "UAH", row: row(-84_321)) && finamiSubscriptionLinkable(r, accountCode: "UAH", row: row(-19_900)), "a dollar subscription is linked when the bank named the dollars")

print(failures == 0 ? "All payments in another currency passed" : "FAILED: \(failures)")
exit(failures == 0 ? 0 : 1)
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiStatementSubscriptions.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
