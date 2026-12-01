#!/usr/bin/env bash
# Measures the work with 10 000, 50 000 and 100 000 invented operations. It is not part of run-regression.sh and has no
# limits: the results depend on the Mac. They say nothing about the speed of screens or of an iPhone.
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
func measure(_ name: String, _ work: () throws -> Void) rethrows {
    var times: [Double] = []
    for _ in 0..<5 {
        let start = DispatchTime.now().uptimeNanoseconds
        try work()
        times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
    }
    print("  " + name + ": " + String(format: "%.1f", times.sorted()[2]) + " ms")
}
let now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded()), paid = now.addingTimeInterval(-3_600)
for count in [10_000, 50_000, 100_000] {
    print("\(count) operations, the middle of five results:")
    let card = Account(id: "card", name: "Card", opening: 1_000_000)
    var d = Database()
    d.accounts.append(card)
    d.obligations = [Obligation(id: "loan", kind: .installment, name: "Phone", target: 30_000, monthly: 10_000, due: paid)]
    d.operations = (0..<count).map { i in
        Operation(id: "operation\(i)", kind: i % 10 == 0 ? .income : .expense, amount: Int64(100 + i % 5_000), date: paid.addingTimeInterval(Double(-i) * 600), note: "Shop \(i % 300)", account: "card")
    }
    let payment = finamiUpcomingPayments(d).first(where: { $0.id == "loan" })!
    let pay = FinamiCommand.confirmPayment(FinamiPaymentRequest(payment: payment, mode: .newOperation, paidDate: paid, accountID: "card", kind: .creditRepayment))
    let correct = FinamiCommand.correctBalance(card, net: 5_000, date: now, limit: nil)
    var edited = d
    edited.operations[count / 2].note = "Changed"
    let before = d, after = edited
    // A failed command is fast and says nothing about the speed, so the results are checked before they are measured.
    var paidCopy = before
    try pay.apply(to: &paidCopy)
    precondition(paidCopy.operations.count == count + 1 && paidCopy.paidRecords?.count == 1 && paidCopy.obligations[0].paid == 10_000, "the payment was not confirmed")
    var correctedCopy = before
    try correct.apply(to: &correctedCopy)
    let correctedCard = correctedCopy.accounts.first(where: { $0.id == "card" })!
    let correctedLedger = FinamiLedgerIndex(operations: correctedCopy.operations, accounts: correctedCopy.accounts)
    precondition(correctedLedger.balanceAt(correctedCard, date: now) == 5_000, "the balance was not corrected")
    var found = 0
    try measure("confirm a payment") { var copy = before; try pay.apply(to: &copy); found += copy.operations.count }
    try measure("correct a balance") { var copy = before; try correct.apply(to: &copy); found += copy.operations.count }
    measure("index of similar operations") { _ = FinamiCaptureBatch.index(before) }
    measure("index of payments") { _ = FinamiPaymentLookup(operations: before.operations, records: []) }
    measure("history of categories") { _ = FinamiCategoryHistory(operations: before.operations) }
    try measure("complete check and JSON of one change") { found += try FinamiMutationPreparation.encoded(before: before, candidate: after).data.count }
    precondition(found > 0)
}
SWIFT
swiftc -O -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiImportPreparation.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/benchmark"
"$tmp/benchmark"
