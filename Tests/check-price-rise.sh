#!/usr/bin/env bash
# 2026-12-23 (owner, idea 1): a debit that is larger than the price of its subscription is offered on Home. All data is invented.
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
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
let now = Date()
func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: now.addingTimeInterval(-60))! }
func start(_ price: Int64 = 19_900, debit: Int64 = 22_900, note: String = "MUSIC BOX 77", on: Int = -1, period: SubscriptionPeriod = .month) -> Database {
    var d = Database()
    d.accounts = [Account(id: cash, name: "Cash"), Account(id: "card", name: "Card", opening: 900_000)]
    d.subscriptions = [SubscriptionRecord(id: "music", name: "Music Box", amount: price, period: period, next: day(-1))]
    d.operations = [Operation(id: "debit", kind: .expense, amount: debit, date: day(on), category: "Інше", note: note, account: "card")]
    return d
}
func rises(_ d: Database) -> [FinamiPriceRise] { finamiPriceRises(d, payments: finamiUpcomingPayments(d), now: now) }
var d = start()
let rise = rises(d)
check(rise.count == 1 && rise[0].old == 19_900 && rise[0].new == 22_900 && rise[0].yearly == 36_000 && !rise[0].needsSheet, "a larger debit is a rise, with its cost for a year")
check(rises(start(period: .week))[0].yearly == 156_000 && rises(start(period: .year))[0].yearly == 3_000, "a week and a year count their own payments")
check(rises(start(debit: 19_900)).isEmpty, "the usual price is no rise")
check(rises(start(debit: 15_000)).isEmpty, "a lower price is no rise")
check(rises(start(debit: 90_000)).isEmpty, "another purchase of the same seller is no rise")
check(rises(start(note: "Bread House")).isEmpty, "another seller is no rise")
check(rises(start(on: -20)).isEmpty, "a debit far from the payment is no rise")
check(rises(Database()).isEmpty, "nothing to compare")
do { var x = start(); x.operations[0].date = day(2); check(rises(x).isEmpty, "a planned operation is no debit yet") }
do { var x = start(); x.subscriptions![0].active = false; check(rises(x).isEmpty, "a stopped subscription says nothing") }
do { var x = start(); x.operations.append(Operation(id: "usual", kind: .expense, amount: 19_900, date: day(-1), category: "Інше", note: "Music Box", account: "card")); check(rises(x).isEmpty, "the usual debit beside it is the payment") }
do { var x = start(); x.subscriptions!.append(SubscriptionRecord(id: "two", name: "Music", amount: 9_900, next: day(-1))); check(rises(x).isEmpty, "two subscriptions of one seller: nobody can tell which") }
do { var x = start(); x.subscriptions![0].amount = 1; x.operations[0].amount = 2; x.operations[0].note = ""; check(rises(x).isEmpty, "a debit without a name says nothing") }

// «Це нова ціна» and «Лише цього разу» go through the usual payment.
func answer(_ d: Database, _ price: FinamiPriceAnswer) throws -> Database {
    var copy = d; let payment = finamiUpcomingPayments(d).first { $0.id == "music" }!
    try finamiConfirmPayment(rises(d)[0].request(payment, price: price), in: &copy); return copy
}
let always = try answer(d, .always), once = try answer(d, .once)
check(always.subscriptions![0].amount == 22_900 && once.subscriptions![0].amount == 19_900, "the price changes only when the person says so")
for x in [always, once] {
    check(x.operations == d.operations && x.paidRecords?.count == 1 && x.paidRecords![0].operationID == "debit" && x.paidRecords![0].amount == 22_900 && x.subscriptions![0].next > now, "the debit is the payment and nothing is recorded twice")
    check(rises(x).isEmpty, "the answer closes the card")
}
// An entry written by hand can be this payment, so the sheet asks.
d.subscriptions![0].payments = [SubscriptionPayment(id: "hand", date: day(-1), amount: 19_900, currency: "UAH", through: day(29))]
d.subscriptions![0].next = day(5)
check(rises(d).first?.needsSheet == true, "an entry written by hand needs the payment sheet")
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiEditConflict.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/MoneyCore.swift  Finora/FinamiPriceRise.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
