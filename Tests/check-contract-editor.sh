#!/usr/bin/env bash
# The editor of a contract: a new installment is not paid off by an untouched field, and a part of the monthly payment
# is remembered. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# The screen uses the shared rules instead of its own arithmetic.
grep -q 'finamiInstallmentPaid(target:' Finora/FinamiObligationViews.swift
grep -q 'finamiApplyEditorPayment(&o, amount: extra, closesRounding: closesRounding, wholeMonth: wholeMonth)' Finora/FinamiObligationViews.swift
grep -q 'original.target == 0 ? "" : amountText(original.remaining)' Finora/FinamiObligationViews.swift
echo "PASS: the editor uses the shared rules"

{
  echo 'import Foundation'; echo 'struct PersonalReminder: Codable {}'; cat Finora/Domain/PaymentModels.swift
  sed -n '/^func finamiTermCount(/,/^}/p;/^func finamiTermMonthly(/,/^}/p;/^extension Obligation {/,/^}/p;/^func finamiAdvanceObligation(/,/^}/p' Finora/FinamiPaymentCore.swift
  sed -n '/^\/\/ The first occurrence can be partially paid/,/^func finamiSafeProgressFraction(/p' Finora/FinamiPaymentCore.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
func date(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

// 1. The paid part of an installment comes from the debt that is left.
check(finamiInstallmentPaid(target: 1_200_000, remaining: nil, isEmpty: true, isNew: true) == 0, "a new installment without a typed rest is not paid at all")
check(finamiInstallmentPaid(target: 1_200_000, remaining: 900_000, isEmpty: false, isNew: true) == 300_000, "a typed rest gives the paid part")
check(finamiInstallmentPaid(target: 1_200_000, remaining: 0, isEmpty: false, isNew: true) == 1_200_000, "a typed zero still means a settled installment")
check(finamiInstallmentPaid(target: 1_200_000, remaining: nil, isEmpty: true, isNew: false) == nil, "a cleared rest of a saved installment changes nothing silently")
check(finamiInstallmentPaid(target: 1_200_000, remaining: nil, isEmpty: false, isNew: true) == nil, "a rest that is not an amount is refused")
check(finamiInstallmentPaid(target: 1_200_000, remaining: 1_300_000, isEmpty: false, isNew: true) == nil, "a rest above the whole sum is refused")
check(finamiInstallmentPaid(target: 1_200_000, remaining: -1, isEmpty: false, isNew: true) == nil, "a negative rest is refused")
check(finamiInstallmentPaid(target: nil, remaining: nil, isEmpty: true, isNew: true) == nil, "nothing is known without the whole sum")

// 2. A part of the monthly payment.
let start = date(2026, 12, 10), next = date(2027, 1, 10)
func contract(_ kind: ObligationKind, progress: Int64? = nil) -> Obligation {
    Obligation(id: "c", kind: kind, target: 600_000, paid: 100_000, monthly: 100_000, due: start, currentDuePaid: progress)
}
func pay(_ o: Obligation, _ amount: Int64) -> Obligation { var o = o; check(finamiApplyEditorPayment(&o, amount: amount, calendar: cal), "accepted \(o.kind) \(amount)"); return o }
for kind in [ObligationKind.owe, .recurring, .installment] {
    let part = pay(contract(kind), 30_000)
    check(part.paid == 130_000 && part.due == start && part.nextCharge == 70_000, "\(kind): the rest of this month stays due")
    let full = pay(part, 70_000)
    check(full.paid == 200_000 && full.due == next && full.currentDuePaid == nil && full.nextCharge == 100_000, "\(kind): the rest closes one month")
    let more = pay(part, 80_000)
    check(more.paid == 210_000 && more.due == next && more.nextCharge == 100_000, "\(kind): a bigger payment also moves one month")
    check(pay(contract(kind), 100_000).due == next, "\(kind): the whole payment closes one month")
    let last = pay(contract(kind), 500_000)
    check(last.remaining == 0 && last.due == start && last.currentDuePaid == nil, "\(kind): a settled contract has no next month")
}
// The payment sheet accepts exactly the rest that it shows.
var sheet = contract(.owe, progress: 30_000)
check(finamiAdvanceObligation(&sheet, scheduled: start, amount: sheet.nextCharge, calendar: cal), "the payment sheet takes the rest of a month")
check(sheet.paid == 170_000 && sheet.due == next && sheet.currentDuePaid == nil, "and closes that month")
var wrong = contract(.owe, progress: 30_000)
check(!finamiAdvanceObligation(&wrong, scheduled: start, amount: 100_000, calendar: cal) && wrong == contract(.owe, progress: 30_000), "another amount is refused there")
// The agreed day survives a short month.
var end = contract(.owe); end.due = date(2027, 1, 31)
end = pay(end, 100_000); check(end.due == date(2027, 2, 28) && end.dueDay == 31, "the 31st is remembered in February")
check(pay(end, 100_000).due == date(2027, 3, 31), "and returns in March")
// Without a monthly amount.
var free = contract(.owe); free.monthly = 0
free = pay(free, 30_000); check(free.paid == 130_000 && free.due == start && free.currentDuePaid == nil, "a debt without a monthly amount keeps its date")
// Someone else's debt and a goal have no schedule.
for kind in [ObligationKind.owed, .goal] { let o = pay(contract(kind), 100_000); check(o.paid == 200_000 && o.due == start && o.currentDuePaid == nil, "\(kind): only the sum changes") }
for bad: Int64 in [0, -1, 500_001] { var o = contract(.owe); check(!finamiApplyEditorPayment(&o, amount: bad, calendar: cal) && o == contract(.owe), "refused amount \(bad) changes nothing") }
SWIFT
swiftc -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift "$tmp/main.swift" Finora/FinamiRecurrence.swift -o "$tmp/test"
"$tmp/test"
