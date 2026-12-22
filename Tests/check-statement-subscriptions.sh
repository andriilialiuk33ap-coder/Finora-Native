#!/usr/bin/env bash
# Step V (2026-12-09): subscriptions found in a statement. All data is invented. A payment is linked or a subscription is
# created only after the owner's tap; these checks cover the pure suggestions and the new subscription.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; echo 'struct PersonalReminder: Codable {}'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift Finora/Domain/PaymentModels.swift; sed -n '/^enum SubscriptionPeriod:/,/^func currencyMoney/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition:@autoclosure ()->Bool,_ label:String){precondition(condition(),label);print("PASS: "+label)}
func row(_ signed: Int64, _ note: String, _ date: String, original: Int64? = nil, currency: String = "UAH") -> BankRow {
    BankRow(source: "ПУМБ", date: bankDate(date)!, signed: signed, note: note, original: original ?? abs(signed), currency: currency)
}

// An existing subscription: the same name words, the same price, close to its next date.
let video = SubscriptionRecord(id: "video", name: "YouTube Premium", amount: 17900, currency: "UAH", next: bankDate("2026-12-10")!)
let charge = row(-17900, "GOOGLE *YouTubePremium", "2026-12-09 08:00:00")
check(finamiSubscriptionMatch(row: charge, subscriptions: [video], records: [])?.id == "video", "the charge is the payment of the subscription")
check(finamiSubscriptionMatch(row: row(-19900, "GOOGLE *YouTubePremium", "2026-12-09 08:00:00"), subscriptions: [video], records: []) == nil, "another price is not guessed")
check(finamiSubscriptionMatch(row: row(-17900, "GOOGLE *YouTubePremium", "2026-10-01 08:00:00"), subscriptions: [video], records: []) == nil, "far from the next date")
check(finamiSubscriptionMatch(row: row(-17900, "Інший магазин", "2026-12-09 08:00:00"), subscriptions: [video], records: []) == nil, "another merchant")
let recorded = FinamiPaidRecord(paymentID: "video", scheduledDate: video.next, paidDate: bankDate("2026-12-08 08:00:00")!, amount: 17900, currency: "UAH", accountID: "card", operationID: "x")
check(finamiSubscriptionMatch(row: charge, subscriptions: [video], records: [recorded]) == nil, "a payment already recorded nearby is not offered again")
var paused = video; paused.active = false
check(finamiSubscriptionMatch(row: charge, subscriptions: [paused], records: []) == nil, "a paused subscription")
check(finamiSubscriptionLinkable(video, accountCode: "UAH", row: charge) && !finamiSubscriptionLinkable(SubscriptionRecord(name: "Apple", amount: 119, currency: "USD"), accountCode: "UAH", row: charge), "a USD subscription is not linked to a UAH account")

// A foreign charge keeps its original amount.
let apple = row(-5459, "APPLE.COM/BILL", "2026-12-02 03:00:00", original: 119, currency: "USD")
let applePrice = finamiSubscriptionCharge(apple)!
check(applePrice.amount == 119 && applePrice.currency == "USD", "the USD price of a foreign charge")
check(finamiSubscriptionCharge(row(-5459, "SHOP", "2026-12-02 03:00:00", original: 100, currency: "EUR")) == nil, "only UAH and USD subscriptions")

// Proposals: a known service on its first charge, or the same amount about a month apart.
let none: [String: [FinamiCharge]] = [:]
let appleOffer = finamiSubscriptionProposal(row: apple, history: none, subscriptions: [])
check(appleOffer?.name == "Apple" && appleOffer?.known == true && appleOffer?.amount == 119 && appleOffer?.currency == "USD", "a known service on the first charge")
let shop = row(-5000, "TEST SHOP CLUB", "2026-12-05 12:00:00")
check(finamiSubscriptionProposal(row: shop, history: none, subscriptions: []) == nil, "an unknown single charge is an ordinary expense")
var earlier = Operation(kind: .expense, amount: 5000, date: bankDate("2026-11-05 11:00:00")!, note: "TEST SHOP CLUB", account: "card")
earlier.bankKey = "k"
let history = finamiChargeHistory(operations: [earlier], rows: [shop])
let monthly = finamiSubscriptionProposal(row: shop, history: history, subscriptions: [])
check(monthly?.repeats == 1 && monthly?.known == false && monthly?.name == "TEST SHOP CLUB", "the same amount a month earlier")
let lastMonthRow = row(-5000, "TEST SHOP CLUB", "2026-11-05 11:00:00")
let twice = finamiSubscriptionProposal(row: shop, history: finamiChargeHistory(operations: [earlier], rows: [lastMonthRow, shop]), subscriptions: [])
check(twice?.repeats == 1, "a charge both recorded and in the statement counts once")
var differentAmount = earlier; differentAmount.amount = 5100
check(finamiSubscriptionProposal(row: shop, history: finamiChargeHistory(operations: [differentAmount], rows: []), subscriptions: []) == nil, "another amount is not a subscription")
var nextDay = earlier; nextDay.date = bankDate("2026-12-04 11:00:00")!
check(finamiSubscriptionProposal(row: shop, history: finamiChargeHistory(operations: [nextDay], rows: []), subscriptions: []) == nil, "a day apart is not monthly")
check(finamiSubscriptionProposal(row: charge, history: none, subscriptions: [SubscriptionRecord(name: "YouTube Premium", amount: 9900)]) == nil, "an existing subscription with this name is not created again")

// The new subscription: this charge is its first payment.
var kyiv = Calendar(identifier: .gregorian); kyiv.timeZone = TimeZone(identifier: "Europe/Kyiv")!
let made = finamiSubscriptionFromCharge(name: " Apple ", amount: 119, currency: "USD", period: .month, date: apple.date, calendar: kyiv)!
check(made.name == "Apple" && made.amount == 119 && made.currency == "USD" && made.period == .month && made.active, "fields of the new subscription")
check(made.payments.count == 1 && made.payments[0].amount == 119 && made.payments[0].through == made.next, "the charge is its first payment")
let next = kyiv.dateComponents([.month, .day], from: made.next)
check(next.month == 1 && next.day == 2, "the next payment a month later")
check(finamiSubscriptionFromCharge(name: "", amount: 119, currency: "USD", period: .month, date: apple.date) == nil, "a name is required")
check(finamiSubscriptionFromCharge(name: "X", amount: 119, currency: "EUR", period: .month, date: apple.date) == nil, "UAH or USD only")

// The line about a link is written after its own save: refused at once, failed later and saved.
@MainActor func links() async {
    var running = 0
    let items = ["full", "disk", "good"].map { FinamiStatementLink(request: $0, success: $0 + " saved", failure: $0 + " refused") }
    let notes = await finamiStatementLinkNotes(items) { request, done in
        precondition(running == 0, "one link at a time")
        if request == "full" { return false }
        running += 1
        Task { @MainActor in await Task.yield(); running -= 1; done(request == "good") }
        return true
    }
    check(notes == ["full refused", "disk refused", "good saved"], "a refused or failed link is never reported as done")
    let nothing = await finamiStatementLinkNotes([FinamiStatementLink<String>]()) { _, _ in true }
    check(nothing.isEmpty, "no links, no lines")
}
await links()
print("PASS: statement subscriptions")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiStatementSubscriptions.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
