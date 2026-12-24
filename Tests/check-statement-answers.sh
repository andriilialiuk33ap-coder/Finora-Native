#!/usr/bin/env bash
# ВП2 (owner, 2026-12-23): a statement row shows the answer given earlier for the same words, and any answer can be changed.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
// Every sum and name is invented.
let day = Date(timeIntervalSince1970: 1_796_000_000), none = "Без категорії"
let salary = FinamiAnswerMemory.Answer(kind: .income, category: "Зарплата", times: 1)
let home = FinamiAnswerMemory.Answer(kind: .expense, category: "Дім", times: 1)
func allowed(_ kind: Kind) -> [String] { kind == .income ? ["Зарплата"] : kind == .expense ? ["Дім", "Кафе"] : kind == .receipt ? ["👪 Допомога"] : [] }
func answer(_ bank: Kind, _ category: String = none, chosen: FinamiIncomingChoice? = nil, _ remembered: FinamiAnswerMemory.Answer? = nil) -> FinamiStatementAnswer {
    FinamiStatementAnswer(bank: bank, bankCategory: category, chosen: chosen, remembered: remembered, allowed: allowed)
}
func answer(_ bank: Kind, _ remembered: FinamiAnswerMemory.Answer) -> FinamiStatementAnswer { answer(bank, none, remembered) }
let known = answer(.unclassifiedCredit, salary)
check(known.kind == .income && known.category == "Зарплата" && known.source == .remembered && !known.open, "an unclear credit takes the earlier answer")
check(answer(.unclassifiedCredit).open && answer(.unclassifiedCredit).source == .bank, "without one it stays a question")
check(answer(.unclassifiedDebit, salary).open, "an answer about money in is not used for money out")
check(!answer(.unclassifiedCredit, chosen: FinamiIncomingChoice(kind: .refund)).open, "a refund needs no category")
check(answer(.refund, salary).kind == .refund && answer(.creditRepayment, home).kind == .creditRepayment, "what the bank named itself is not replaced")
check(answer(.expense, "Кафе", home).category == "Кафе", "a category that is already known stays")
check(answer(.expense, home).category == "Дім" && answer(.expense, home).source == .remembered, "a missing category is filled in")
check(answer(.unclassifiedCredit, FinamiAnswerMemory.Answer(kind: .income, category: "Стара", times: 1)).open, "a hidden or deleted category is not offered")
let picked = answer(.unclassifiedCredit, chosen: FinamiIncomingChoice(kind: .movementIn), salary)
check(picked.kind == .movementIn && picked.category == none && picked.source == .chosen, "the choice on the screen wins")
check(answer(.unclassifiedCredit, chosen: FinamiIncomingChoice(kind: .unclassifiedCredit), salary).open, "also when it is «later»")
var o = Operation(id: "o", kind: .unclassifiedCredit, amount: 1_000, date: day, category: none, note: "ТОВ Ромашка", account: "card")
known.apply(to: &o)
check(o.kind == .income && o.category == "Зарплата" && o.classificationReviewed == true && !o.requiresReview && o.amount == 1_000, "the saved record is counted as income, its sum stays")
var help = o; answer(.unclassifiedCredit, FinamiAnswerMemory.Answer(kind: .receipt, category: "👪 Допомога", treatment: .neutral, times: 1)).apply(to: &help)
check(help.kind == .receipt && help.receiptTreatment == .neutral, "a remembered receipt keeps how it is counted")
var later = Operation(id: "l", kind: .unclassifiedCredit, amount: 1, date: day, category: none, note: "", account: "card")
answer(.unclassifiedCredit, chosen: FinamiIncomingChoice(kind: .unclassifiedCredit)).apply(to: &later)
check(later.requiresReview && later.classificationReviewed != true, "«later» stays open in the journal")
check(FinamiStatementAnswer.editable(.unclassifiedDebit) && FinamiStatementAnswer.editable(.income) && !FinamiStatementAnswer.editable(.creditRepayment), "a loan payment has its own questions")
// The inbox: an answer from the journal helps where no message was answered yet.
var d = Database(); d.accounts = [Account(id: "card", name: "Картка")]; d.incomeCategories = ["Зарплата"]
func message(_ name: String) -> CapturedPayment { CapturedPayment(id: "e", account: "card", currency: "UAH", minor: 5_000, merchant: name, source: "Bank message", incoming: true, clearPurchase: false) }
var event = message("ТОВ Ромашка")
func ready() -> FinamiCaptureState.Ready? { FinamiCaptureBatch.suggested(event, in: d, rate: nil, category: { _, _ in none }) }
check(ready() == nil, "an unknown name is asked")
d.operations = [o]
check(ready()?.operation.kind == .income && ready()?.operation.category == "Зарплата", "the same name in a message is offered the same answer")
event = message("")
check(ready() == nil, "a message without a name is not")
let big = (0..<5_000).map { n -> Operation in var x = o; x.id = "b\(n)"; x.note = "Магазин \(n % 1_500) Київ"; return x }
var began = Date(); _ = FinamiAnswerMemory(big); let first = Date().timeIntervalSince(began)
began = Date(); _ = FinamiAnswerMemory(big); let second = Date().timeIntervalSince(began)
print("TIME first \(first) second \(second)")
print("STATEMENT ANSWERS: OK")
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiEditConflict.swift Finora/FinamiIncomingChoice.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/FinamiStatementAnswer.swift Finora/MoneyCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
# The screen shows and saves the same answer.
python3 - <<'PY'
from pathlib import Path
s = Path('Finora/BankImport.swift').read_text(encoding='utf-8')
for need in ('statementAnswer(row).apply(to: &o)', 'finamiTransferSuggestions(rows: batch.rows', 'qa.statement.answer.', 'Підставлено як минулого разу'):
    assert need in s, need
PY
