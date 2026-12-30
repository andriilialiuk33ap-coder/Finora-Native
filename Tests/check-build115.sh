#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself. A second way around a protection is how several earlier errors appeared.
# A restart can carry the unchanged forecast forward, never edit it.
if grep -rnE '\.forecast *= ' Finora --include='*.swift' | grep -v '^Finora/FinamiCashFlow.swift:' | grep -Ev '^Finora/FinamiRestartCore\.swift:[0-9]+:[[:space:]]*result\.forecast = old\.forecast[[:space:]]*$'; then
  echo "FAIL: the scenario may change only in FinamiCashFlow.swift, where every change is checked first"; exit 1
fi
grep -q 'if !assigningAppearanceOnly { financialRevision &+= 1 }' Finora/FinamiStore.swift
if grep -n 'databaseVersion' Finora/FinamiCashFlowView.swift Finora/FinamiNextViews.swift; then
  echo "FAIL: results of calculations must not depend on appearance"; exit 1
fi
grep -q 'withTaskCancellationHandler' Finora/FinamiCashFlow.swift
grep -q 'withTaskCancellationHandler' Finora/FinamiHealthView.swift
echo "PASS: one protected place for the scenario, separate revisions and real cancellation"

source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every payment, account and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))! }
let today = day(12, 1, hour: 0), fifth = day(12, 5)

// A contract is its bank and its digits together.
func contract(_ bank: String?, _ digits: String? = "1234") -> FinamiContractIdentity { .init(bank: bank, suffix: digits) }
check(contract("ПУМБ").relation(to: contract("pumb")) == .same && contract("А-БАНК").relation(to: contract("abank")) == .same, "bank names are normalized")
check(contract("ПУМБ").relation(to: contract("ПриватБанк")) == .different, "the same digits in another bank are another contract")
check(contract(nil).relation(to: contract("ПУМБ")) == .unknown && contract("Some bank").relation(to: contract("ПУМБ")) == .unknown, "an unknown bank proves nothing")
check(contract("other").relation(to: contract("other")) == .unknown && contract("other").relation(to: contract("pumb")) == .different, "two other banks cannot be compared")
check(contract("pumb").relation(to: contract("pumb", "9999")) == .different && contract("pumb").relation(to: .empty) == .unknown, "digits")
check(contract("pumb", "12") == .empty && contract("pumb", "12a4") == .empty && contract("pumb", nil) == .empty, "without four digits there is no contract")
func distinct(_ values: [(String, FinamiContractIdentity)]) -> [String: FinamiContractIdentity] { finamiDistinctContracts(values.map { (id: $0.0, identity: $0.1) }) }
check(distinct([("a", contract("pumb")), ("b", contract("privat")), ("c", contract("pumb", "9999"))])["a"] == contract("pumb"), "other banks and other digits are not rivals")
let twins = distinct([("a", contract("pumb")), ("b", contract("pumb"))])
check(twins["a"] == contract(nil) && twins["b"] == contract(nil), "equal contracts of one bank confirm nothing")
check(distinct([("a", contract("pumb")), ("b", contract(nil))])["a"] == contract(nil), "a contract of an unknown bank can be any of them")

// Every combination of types. Only two kinds of proof exist.
func record(_ id: String, name: String = "", contract: FinamiContractIdentity = .empty, purpose: FinamiCashRecord.Purpose) -> FinamiCashRecord {
    .init(id: id, date: fifth, amount: 80_000, currency: "UAH", name: name, contract: contract, purpose: purpose)
}
func confirmed(_ item: FinamiCashRecord, _ other: FinamiCashRecord) -> Bool { finamiCashMatches([item], in: [other], days: 3, calendar: cal).confirmed == [item.id] }
let purposes: [FinamiCashRecord.Purpose] = [.purchase, .repayment, .either, .unknown]
var rules = true
for item in purposes {
    for other in purposes {
        let byContract = confirmed(record("p", contract: contract("pumb"), purpose: item), record("o", contract: contract("pumb"), purpose: other))
        let byName = confirmed(record("p", name: "netflix", purpose: item), record("o", name: "netflix", purpose: other))
        rules = rules && byContract == (other == .repayment && (item == .repayment || item == .either))
        rules = rules && byName == (other == .purchase && (item == .purchase || item == .either))
    }
}
check(rules, "a contract proves only a repayment, a name proves only a purchase, and an unknown type proves nothing")
let exact: [Kind: FinamiCashRecord.Purpose] = [.expense: .purchase, .creditRepayment: .repayment]
check(Kind.allCases.allSatisfy { finamiCashPurpose($0) == exact[$0] ?? .unknown }, "only two operation types are exact")
let netflix = record("n", name: "netflix", purpose: .purchase)
check(confirmed(netflix, record("1", name: "netflix com", purpose: .purchase)) && !confirmed(netflix, record("1", name: "netflix shop", purpose: .purchase)), "one name inside another proves nothing")

// From saved operations to the result, by the same functions as in the app.
let card = Account(id: "card", name: "Card", opening: 100_000)
func source(_ operations: [Operation], accounts: [Account] = [card], linked: Set<String> = [], rate: Decimal? = nil) -> FinamiCashSource {
    FinamiCashSource(accounts: accounts, operations: operations, ledger: FinamiLedgerIndex(operations: operations, accounts: accounts),
                     linked: linked, regular: [], rate: rate, schedule: true, now: day(12, 1))
}
func settings(_ days: Int) -> ForecastPreferences {
    var value = ForecastPreferences()
    value.days = days
    value.spendingFromHistory = false
    return value
}
func result(_ operation: Operation, _ payment: FinamiCashRecord) -> FinamiCashPlan {
    let due = [FinamiCashDue(record: payment, title: payment.id, value: payment.amount)]
    return FinamiCashWork(start: .source(source([operation])), due: due, settings: settings(10)).run(calendar: cal)!.plan
}
func closing(_ plan: FinamiCashPlan) -> [Int64] { plan.snapshot.flow.map { [$0.usual.result.closing, $0.cautious.result.closing] } ?? [] }
func paid(_ kind: Kind, note: String = "Phone", bank: String? = nil, digits: String? = nil) -> Operation {
    var value = Operation(id: "paid", kind: kind, amount: 80_000, date: fifth, note: note, account: "card")
    value.sourceBank = bank
    value.creditContractSuffix = digits
    return value
}
func loan(_ bank: String?) -> FinamiCashRecord { record("loan", name: finamiMerchantKey("Phone"), contract: contract(bank), purpose: .repayment) }
let separate: [Int64] = [-60_000, -60_000], bankPayment = paid(.creditRepayment, bank: "ПУМБ", digits: "1234")
check(closing(result(bankPayment, loan("pumb"))) == [20_000, -60_000], "the same bank and contract")
check(closing(result(bankPayment, loan("privat"))) == separate && result(bankPayment, loan("privat")).snapshot.similar.isEmpty, "1234 of another bank: -600 in both forecasts")
check(closing(result(bankPayment, loan(nil))) == separate && result(bankPayment, loan(nil)).snapshot.similar == ["loan"], "1234 of an unknown bank is only a hint")
check(closing(result(paid(.unclassifiedDebit, bank: "ПУМБ", digits: "1234"), loan("pumb"))) == separate, "an unclassified debit never confirms a loan payment")
check(closing(result(paid(.creditRepayment), loan("pumb"))) == separate && closing(result(paid(.expense, note: "Silpo"), loan("pumb"))) == separate, "neither a name nor the same amount confirms it")

var excluded = Account(id: "outside", name: "Outside")
excluded.excludedFromTotals = true
let accounts = [card, excluded, Account(id: "credit", name: "Credit", accountType: "credit", creditLimit: 500_000), Account(id: "usd", name: "Dollars", opening: 1_000, currency: "USD")]
let journal = [
    Operation(id: "inner", kind: .transfer, amount: 1_000, date: day(11, 28), account: "card", destination: "outside"),
    Operation(id: "debt", kind: .transfer, amount: 2_000, date: day(11, 28), account: "card", destination: "credit"),
    Operation(id: "linked", kind: .expense, amount: 3_000, date: day(11, 29), account: "card"),
    Operation(id: "shop", kind: .expense, amount: 4_000, date: day(11, 29), note: "Silpo", account: "card"),
    Operation(id: "old", kind: .expense, amount: 5_000, date: day(8, 1), account: "card"),
    Operation(id: "salary", kind: .income, amount: 6_000, date: day(11, 30), account: "card"),
    Operation(id: "later", kind: .income, amount: 7_000, date: day(12, 10), account: "card")
]
let collected = finamiCashBase(source(journal, accounts: accounts, linked: ["linked"]), calendar: cal)!
check(collected.opening == 93_000 && collected.unknown == 1, "opening money without later operations, excluded accounts and unknown dollars")
check(collected.debits.map(\.id) == ["debt", "shop"] && collected.debits.map(\.purpose) == [.unknown, .purchase], "linked payments, old operations and own transfers are not candidates")
check(collected.incomes.map(\.id) == ["salary", "later"] && collected.recorded.map(\.operation) == ["later"] && collected.recorded.map(\.amount) == [7_000], "recent and later income")
let converted = finamiCashBase(source(journal, accounts: accounts, linked: ["linked"], rate: Decimal(40)), calendar: cal)!
check(converted.opening == 133_000 && converted.unknown == 0, "dollars with a rate")
let whole = FinamiCashWork(start: .source(source(journal)), due: [], settings: settings(10)).run(calendar: cal)!
check(FinamiCashWork(start: .base(whole.base), due: [], settings: settings(10)).run(calendar: cal)?.plan == whole.plan, "prepared data gives the same forecast")

// Stopping at any moment gives nothing at all, never a part of the result.
let many = (0..<3_000).map { Operation(id: "m\($0)", kind: .expense, amount: 100, date: day(11, 1).addingTimeInterval(Double($0) * 600), note: "Shop \($0 % 50)", account: "card") }
var regular = settings(365)
regular.incomes = [FinamiExpectedIncome(id: "income", amount: 1_000, date: day(12, 10), monthly: true)]
let long = FinamiCashWork(start: .source(source(many)), due: [FinamiCashDue(record: loan("pumb"), title: "loan", value: 80_000)], settings: regular)
var asked = 0
check(long.run(calendar: cal, isCancelled: { asked += 1; return false }) != nil && asked > 20, "a long calculation can be stopped in many places")
let places = asked
var stopped = true
for place in 1...places {
    var count = 0
    stopped = stopped && long.run(calendar: cal, isCancelled: { count += 1; return count >= place }) == nil
}
check(stopped, "a stop in any of these places gives no result")

// Clearing the scenario.
let first = FinamiExpectedIncome(id: "a", amount: 1, date: today), second = FinamiExpectedIncome(id: "b", amount: 2, date: today), third = FinamiExpectedIncome(id: "c", amount: 3, date: today)
func after(_ list: [FinamiExpectedIncome], _ value: FinamiExpectedIncome) -> [FinamiExpectedIncome] {
    let original = list.first { $0.id == value.id }
    if case .saved(let result) = finamiChangedIncomes(list, id: value.id, original: original, value: value) { return result }
    return list
}
var scenario = ForecastPreferences()
scenario.reserve = 5_000
scenario.incomes = [first]
let opened = finamiCashScenario(scenario), incomes = finamiExpectedIncomes(scenario)
func canClear(_ incomes: [FinamiExpectedIncome], _ update: (inout ForecastPreferences) -> Void = { _ in }) -> Bool {
    var current = scenario
    update(&current)
    return finamiCanClearScenario(current, original: opened, incomes: incomes)
}
check(canClear(incomes), "an unchanged scenario can be cleared")
check(!canClear(incomes) { $0.incomes = [first, second] } && !canClear(incomes) { $0.incomes = [] } && !canClear(incomes) { $0.incomes?[0].amount = 9 }, "an income added, deleted or changed elsewhere stops it")
check(!canClear(incomes) { $0.reserve = 1 } && !canClear(incomes) { $0.days = 90 } && !finamiCanClearScenario(nil, original: opened, incomes: incomes), "so does any other change")
let mine = after(incomes, second)
check(canClear(mine) { $0.incomes = mine } && !canClear(mine) { $0.incomes = after(mine, third) }, "its own change does not stop it, and another one still does")
var legacy = ForecastPreferences()
legacy.expected = 500
legacy.incomeDate = today
check(finamiCanClearScenario(legacy, original: finamiCashScenario(legacy), incomes: finamiExpectedIncomes(legacy)) && !finamiCanClearScenario(legacy, original: finamiCashScenario(legacy), incomes: []), "the single income of an older build counts too")

// One assessment for the screen, the home block and "А якщо?".
func forecast(_ opening: Int64, reserve: Int64 = 0, unknown: Int = 0, daily: Int64 = 100, due: Int64 = 0, matched: Bool = false) -> FinamiCashPlan {
    let payment = FinamiCashRecord(id: "p", date: fifth, amount: due, currency: "UAH", name: "rent", purpose: .either)
    let operation = FinamiCashRecord(id: "o", date: fifth, amount: due, currency: "UAH", name: "rent", purpose: .purchase)
    let base = FinamiCashBase(today: today, tomorrow: day(12, 2, hour: 0), opening: opening, recorded: [], expenses: [], debits: matched ? [operation] : [], incomes: [],
                              ordinary: nil, spentToday: 0, unknown: unknown)
    var value = settings(10)
    value.daily = daily
    value.reserve = reserve
    return finamiCashPlan(.init(base: base, due: due > 0 ? [FinamiCashDue(record: payment, title: "p", value: due)] : [], settings: value), calendar: cal)!
}
func money(_ value: Int64) -> String { "\(value / 100) ₴" }
func date(_ value: Date) -> String { "\(cal.component(.day, from: value))" }
check(forecast(5_000).assessment?.level == .enough && forecast(500).assessment?.level == .shortage, "enough and a shortage")
let risk = result(bankPayment, loan("pumb")).assessment!
check(risk.level == .possibleShortage && risk.title(money) == "За обережним прогнозом може не вистачити 600 ₴", "200 in the usual line never hides -600 in the cautious one")
check(forecast(500, due: 80_000, matched: true).assessment?.title(money) == "Може не вистачити 5 ₴, за обережним прогнозом — 805 ₴", "a shortage names both lines")
check(forecast(5_000, reserve: 4_500).assessment?.level == .reserve && forecast(90_000, reserve: 50_000, due: 80_000, matched: true).assessment?.level == .possibleReserve, "the reserve")
check(forecast(5_000, unknown: 1).assessment?.level == .incomplete && forecast(5_000, daily: 0).assessment?.level == .incomplete, "an incomplete forecast never promises that the money is enough")
check(forecast(500, unknown: 1).assessment?.level == .shortage && forecast(500, unknown: 1).assessment?.detail(money, date).contains("Прогноз неповний") == true, "a known shortage stays and says that the forecast is incomplete")

let unsure = forecast(5_000, unknown: 1), sure = forecast(5_000, due: 1_000)
func simulated(_ plan: FinamiCashPlan, _ trial: FinamiCashTrial) -> FinamiCashAssessment? { finamiCashTrial(plan, trial, calendar: cal).flatMap { plan.assessment(of: $0) } }
check(simulated(unsure, .init(purchase: 100, purchaseDate: fifth))?.title(money) == "За відомими даними нестачі не знайдено, але прогноз неповний", "a simulation of an incomplete forecast is incomplete")
check(simulated(sure, .init(purchase: 100, purchaseDate: fifth))?.level == .enough && simulated(sure, .init(payment: "payment-p", movedTo: day(12, 7)))?.level == .enough, "a complete simulation")
check(simulated(sure, .init(payment: "payment-p", movedTo: day(12, 20)))?.level == .incomplete && simulated(sure, .init(purchase: 100, purchaseDate: day(12, 20)))?.level == .incomplete, "what is after the period is still not paid")
check(simulated(sure, .init(payment: "payment-gone", movedTo: day(12, 7)))?.level == .incomplete && finamiCashTrial(sure, .init(payment: "payment-gone"), calendar: cal)?.paymentMissing == true, "a payment that is gone was not moved")
check(finamiCashTrial(forecast(90_000, due: 80_000, matched: true), .init(payment: "payment-p", movedTo: day(12, 7)), calendar: cal)?.paymentMissing == true, "a confirmed payment cannot be moved")

// B137: actual spending and a later transaction are different budget numbers.
let budgetDate = day(12, 5)
let budgetOps = [Operation(id: "budget-spent", kind: .expense, amount: 373389, date: day(12, 4), category: "Food", account: "card"),
                 Operation(id: "budget-future", kind: .expense, amount: 15150, date: day(12, 7), category: "Food", account: "card"),
                 Operation(id: "budget-income", kind: .income, amount: 500000, date: day(12, 4), category: "Salary", account: "card"),
                 Operation(id: "budget-old", kind: .expense, amount: 999, date: day(11, 30), category: "Food", account: "card")]
let usage = FinamiBudgetUsage.calculate(budgetOps, now: budgetDate, calendar: cal)
check(usage.actual == 373389 && usage.planned == 15150, "B137 actual and future spending separated")
check(usage.remaining(limit: 500000) == 126611 && usage.remainingAfterPlanned(limit: 500000) == 111461, "B137 budget balances use exact minor units")
check(FinamiBudgetUsage.calculate(budgetOps, now: budgetDate, category: "Food", calendar: cal) == usage, "B137 category and aggregate agree")
check(FinamiBudgetUsage.calculate(budgetOps, now: budgetDate, category: "Other", calendar: cal).actual == 0, "B137 unrelated category excluded")
let reversed = budgetOps + [Operation(id: "budget-refund", kind: .refund, amount: 1000, date: day(12, 5), category: "Food", account: "card")]
check(FinamiBudgetUsage.calculate(reversed, now: budgetDate, calendar: cal).actual == 372389, "B137 refund reduces actual expenses")
// NEW-106, owner's decision of 2026-12-22: also a refund of a purchase of an earlier month counts in the month of the refund.
let lateRefund = budgetOps + [Operation(id: "budget-late", kind: .refund, amount: 999, date: day(12, 5), category: "Food", account: "card", refundOriginalID: "budget-old")]
check(FinamiBudgetUsage.calculate(lateRefund, now: budgetDate, calendar: cal).remaining(limit: 500000) == 127610, "a refund of an earlier month gives this month more room")
// With only the visible own balance and visible upcoming payments, no ordinary spending or income.
let demoOpening = Account(id: "own", name: "Own", opening: 918276)
let demoCredit = Account(id: "credit", name: "Credit", opening: -10000, creditLimit: 8232494)
let demoAccounts = [demoOpening, demoCredit]
let demoSource = FinamiCashSource(accounts: demoAccounts, operations: [], ledger: FinamiLedgerIndex(operations: [], accounts: demoAccounts), linked: [], regular: [], rate: nil, schedule: true, now: budgetDate)
let demoAmounts: [(Int64, Date)] = [(15150, day(12, 7)), (37180, day(12, 8)), (244900, day(12, 24)), (45300, day(12, 25))]
let demoDue = demoAmounts.enumerated().map { index, value in FinamiCashDue(record: .init(id: "demo-" + String(index), date: value.1, amount: value.0, currency: "UAH"), title: "Demo", value: value.0) }
let demoPlan = FinamiCashWork(start: .source(demoSource), due: demoDue, settings: settings(27)).run(calendar: cal)!.plan
check(demoPlan.snapshot.opening == 918276 && demoPlan.snapshot.payments == 342530, "B137 credit availability excluded from own funds")
check(closing(demoPlan) == [575746, 575746], "B137 known December payment-only scenario")

struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
}
var lottery = Seeded(state: 115), honest = true
for _ in 0..<600 {
    let reserve = Int64.random(in: 0...3, using: &lottery) * 1_000, unknown = Int.random(in: 0...1, using: &lottery)
    let plan = forecast(Int64.random(in: -5_000...90_000, using: &lottery), reserve: reserve, unknown: unknown, daily: Int64.random(in: 0...2, using: &lottery) * 100,
                        due: Int64.random(in: 0...90, using: &lottery) * 1_000, matched: Bool.random(using: &lottery))
    let moved = Bool.random(using: &lottery) ? "payment-p" : "payment-gone"
    let trial = finamiCashTrial(plan, .init(purchase: Int64.random(in: 0...40, using: &lottery) * 1_000, purchaseDate: day(12, Int.random(in: 1...15, using: &lottery)),
                                            payment: Bool.random(using: &lottery) ? moved : "", movedTo: day(12, Int.random(in: 1...15, using: &lottery))), calendar: cal)!
    for (flow, state, partial) in [(plan.snapshot.flow!, plan.assessment!, false), (trial.flow, plan.assessment(of: trial)!, trial.isPartial)] {
        let low = flow.cautious.lowest!.beforeIncome
        honest = honest && (low >= 0 || state.level == .shortage || state.level == .possibleShortage)
        honest = honest && (state.level != .enough || (low >= reserve && !plan.snapshot.isIncomplete && !partial))
    }
}
check(honest, "1200 random assessments never hide a cautious shortage and never call an incomplete result enough")
SWIFT
swiftc -O -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
