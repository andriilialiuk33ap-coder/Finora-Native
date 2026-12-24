#!/usr/bin/env bash
# 2026-12-23 (owner): an answer given once, in any window, is offered for the same words everywhere.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
// Every sum and name is invented.
let start = Date(timeIntervalSince1970: 1_796_000_000)
var number = 0
func op(_ note: String, _ kind: Kind, _ category: String = "Без категорії", day: Double = 0) -> Operation {
    number += 1
    var o = Operation(id: "o\(number)", kind: kind, amount: 1_000, date: start.addingTimeInterval(day * 86_400), category: category, note: note, account: "card")
    if kind == .receipt { o.receiptTreatment = .income }
    return o
}
func asked(_ note: String, _ incoming: Bool, _ rows: [Operation]) -> FinamiAnswerMemory.Answer? { FinamiAnswerMemory(rows).answer(for: note, incoming: incoming) }
let pay = op("ТОВ Ромашка", .income, "Зарплата")
check(asked("тов ромашка!", true, [pay]).map { $0.kind == .income && $0.category == "Зарплата" && $0.times == 1 } == true, "one answer is enough for a name, however it is written")
check(asked("ТОВ Ромашка", false, [pay]) == nil, "money in teaches nothing about money out")
check(asked("ТОВ Волошка", true, [pay]) == nil && asked("", true, [pay]) == nil, "another name and an empty one stay a question")
check(asked("ТОВ Ромашка", true, [pay, op("ТОВ Ромашка", .receipt, "👪 Допомога", day: 1)]) == nil, "answers that differ are asked again")
let changed = [op("ТОВ Ромашка", .receipt, "👪 Допомога")] + (1...3).map { op("ТОВ Ромашка", .income, "Зарплата", day: Double($0)) }
check(asked("ТОВ Ромашка", true, changed.reversed())?.times == 3, "three newest equal answers outweigh an old one")
check(asked("Переказ", true, [op("Переказ", .income, "Зарплата"), op("Переказ", .income, "Зарплата", day: 1)]) == nil, "a general word needs more")
check(asked("Переказ", true, (0..<3).map { op("Переказ", .movementIn, day: Double($0)) })?.kind == .movementIn, "three equal answers settle it")
check(asked("ТОВ Ромашка", true, [op("ТОВ Ромашка", .unclassifiedCredit), op("ТОВ Ромашка", .income)]) == nil, "an open record and an income without a category are not answers")
check(asked("ТОВ Ромашка", true, [op("ТОВ Ромашка", .refund, "Кафе"), op("ТОВ Ромашка", .transfer)]) == nil, "a refund and a transfer have their own links")
var half = op("ФОП Тест", .receipt, "👤 Переказ від іншої людини"); half.receiptTreatment = .pending
check(asked("ФОП Тест", true, [half]) == nil, "a receipt that was not decided is not an answer")
half.receiptTreatment = .neutral
check(asked("ФОП Тест", true, [half]).map { $0.kind == .receipt && $0.treatment == .neutral } == true, "a decided one keeps its decision")
check(asked("Магазин Тест", false, [op("Магазин Тест", .expense, "Дім")]).map { $0.kind == .expense && $0.category == "Дім" } == true, "spending is remembered too")
print("ANSWER MEMORY: OK")
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiEditConflict.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/MoneyCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
