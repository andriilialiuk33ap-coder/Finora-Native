#!/usr/bin/env bash
# «Найбільше змінилось» compares categories over the same days as the totals above it.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: @autoclosure () -> Bool, _ name: String) { precondition(condition(), name); print("PASS: " + name) }
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
let december = calendar.dateInterval(of: .month, for: day(2026, 12, 10))!, november = calendar.dateInterval(of: .month, for: day(2026, 11, 10))!
let ops = [Operation(kind: .expense, amount: 5000, date: day(2026, 11, 4), category: "Кафе", account: "a"),
           Operation(kind: .expense, amount: 10000, date: day(2026, 12, 4), category: "Кафе", account: "a"),
           Operation(kind: .refund, amount: 3000, date: day(2026, 12, 5), category: "Кафе", account: "a"),
           Operation(kind: .expense, amount: 20000, date: day(2026, 12, 23), category: "Кафе", account: "a"),
           Operation(kind: .expense, amount: 700, date: day(2026, 12, 6), category: "Таксі", account: "b")]
let today = day(2026, 12, 17)
func insights(elapsed: Bool, now: Date, account: String? = nil) -> FinamiReportInsights {
    FinamiReportInsights(operations: ops, current: december, previous: november, account: account, expense: 0, now: now, elapsed: elapsed, calendar: calendar)
}
let same = insights(elapsed: true, now: today)
check(same.currentCategories["Кафе"] == 7000 && same.previousCategories["Кафе"] == 5000, "the same days: a later date of the month does not count yet, a refund does")
let totals = finamiComparableTotals(operations: ops, current: december, previous: november, account: nil, now: today, elapsed: true, calendar: calendar)
check(same.currentCategories.values.reduce(0, +) == totals.current.expense && same.previousCategories.values.reduce(0, +) == totals.previous.expense, "categories add up to the compared totals")
let whole = insights(elapsed: false, now: today)
check(whole.currentCategories["Кафе"] == 27000 && whole.previousCategories["Кафе"] == 5000, "whole periods: the whole month on both sides")
let past = insights(elapsed: true, now: day(2027, 1, 10))
check(past.currentCategories["Кафе"] == 27000, "a finished month counts whole")
check(insights(elapsed: true, now: today, account: "b").currentCategories == ["Таксі": 700], "one account")
check(FinamiReportInsights().currentCategories.isEmpty, "an empty report")
// 2026-12-21 (found by ChatGPT): «Без категорії» opens the captured purchases it counts
var applePay = Operation(kind: .expense, amount: 4200, date: day(2026, 12, 8), category: "Без категорії", account: "a"); applePay.captureSource = "Apple Pay"
let manual = Operation(kind: .expense, amount: 900, date: day(2026, 12, 9), category: "Без категорії", account: "b")
var unsure = Operation(kind: .receipt, amount: 1500, date: day(2026, 12, 10), category: "Без категорії", account: "a"); unsure.receiptTreatment = .pending
let queue = [applePay, manual, unsure]
check(applePay.needsCaptureAttention && !applePay.requiresReview && unsure.requiresReview && !manual.needsCaptureAttention, "the case: a captured purchase only lacks a category")
check(finamiReviewEntries(queue, ids: [applePay.id], inbox: false, account: nil).isEmpty, "the earlier review list leaves it out")
check(finamiReviewEntries(queue, ids: [applePay.id], inbox: false, uncategorized: true, account: nil).map(\.id) == [applePay.id], "«Без категорії» shows it")
check(finamiReviewEntries(queue, ids: [unsure.id, applePay.id], inbox: false, account: nil).map(\.id) == [unsure.id], "«Потребують уточнення» is unchanged")
check(finamiReviewEntries(queue, ids: [], inbox: true, account: nil).map(\.id) == [unsure.id, applePay.id], "the inbox: everything that needs an answer, newest first")
check(finamiReviewEntries(queue, ids: [manual.id], inbox: false, uncategorized: true, account: nil).isEmpty, "a record typed by hand is not asked about")
check(finamiReviewEntries(queue, ids: [applePay.id], inbox: false, uncategorized: true, account: "b").isEmpty, "one account")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/FinamiReportCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
