#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself.
if grep -rn 'cashWork(' Finora --include='*.swift' | grep -v '^Finora/FinamiCashFlow.swift:'; then
  echo "FAIL: a forecast is calculated only by calculateCash, outside the main thread"; exit 1
fi
if grep -n 'ownFunds\|reserve ?? 0' Finora/FinamiPlanningViews.swift; then
  echo "FAIL: the assistant must not have its own estimate of free money"; exit 1
fi
echo "PASS: one way to a forecast and no second estimate"

source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every payment, shop, account and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))! }
let today = day(12, 1, hour: 0), fifth = day(12, 5)
let card = Account(id: "card", name: "Card", opening: 10_000_000)

// Ordinary spending. A payment at a shop must not hide everything else that is bought there.
func regular(_ name: String, _ amount: Int64, _ date: Date = fifth, component: Calendar.Component = .month, step: Int = 1, day: Int? = nil, purpose: FinamiCashRecord.Purpose = .purchase) -> FinamiCashRegular {
    .init(id: "regular", name: name, date: date, amount: amount, currency: "UAH", component: component, step: step, day: day, purpose: purpose)
}
func base(_ operations: [Operation], _ payments: [FinamiCashRegular], linked: Set<String> = [], schedule: Bool = true) -> FinamiCashBase {
    finamiCashBase(.init(accounts: [card], operations: operations, ledger: FinamiLedgerIndex(operations: operations, accounts: [card]), linked: linked,
                         regular: payments, rate: nil, schedule: schedule, now: day(12, 1)), calendar: cal)!
}
func expense(_ id: String, _ amount: Int64, _ date: Date, _ note: String) -> Operation { Operation(id: id, kind: .expense, amount: amount, date: date, category: "Food", note: note, account: "card") }
let shopping = (1...70).flatMap { offset -> [Operation] in
    let date = cal.date(byAdding: .day, value: -offset, to: day(12, 1))!
    return [expense("food\(offset)", 10_000, date, "Silpo"), expense("coffee\(offset)", 1_000, date, "Coffee")]
}
let alone = base(shopping, []), sameShop = base(shopping, [regular("Silpo", 50_000)])
check(alone.ordinary?.workday == 11_000 && alone.ordinary?.weekend == 11_000, "110 a day without payments")
check(sameShop.ordinary == alone.ordinary && sameShop.careful == alone.ordinary, "a payment at the same shop does not turn 110 a day into 10")
let samePrice = base(shopping, [regular("Silpo", 10_000)])
check(samePrice.ordinary!.workday > 10_000 && samePrice.ordinary!.fullWorkday > 10_000 && samePrice.careful == alone.ordinary, "with the same price, at most one purchase for every scheduled date, and none in the cautious forecast")
let food = shopping.filter { $0.note == "Silpo" }
func films(_ dates: [Date], _ amount: Int64 = 20_000) -> [Operation] { dates.enumerated().map { expense("film\($0.offset)", amount, $0.element, "Netflix.com") } }
let netflix = regular("Netflix", 20_000), plainFood = base(food, [])
let onTime = base(food + films([day(11, 5), day(10, 6)]), [netflix])
check(onTime.ordinary == plainFood.ordinary && onTime.careful!.fullWorkday + onTime.careful!.fullWeekend > 20_000, "a payment proved by its schedule leaves only the usual forecast")
func stays(_ operations: [Operation], _ payment: FinamiCashRegular = netflix) -> Bool {
    let result = base(food + operations, [payment])
    return result.ordinary == base(food + operations, []).ordinary && result.careful == result.ordinary
}
check(stays(films([day(11, 15)])) && stays(films([day(11, 5)], 20_100)) && stays(films([day(11, 5)]), regular("Megogo", 20_000)), "another date, amount or name proves nothing")
check(stays(films([day(11, 5)]), regular("Netflix", 20_000, purpose: .repayment)), "a name never proves a loan payment")
let known = base(food + films([day(11, 15)]), [netflix], linked: ["film0"])
check(known.ordinary == plainFood.ordinary && known.careful == plainFood.ordinary, "a linked payment leaves both forecasts")
check(base(food + films([day(11, 5)]), [netflix], schedule: false).ordinary == base(food + films([day(11, 5)]), []).ordinary, "without schedules nothing is left out")
func dates(_ payment: FinamiCashRegular, _ start: Date, _ end: Date) -> [String] {
    finamiRegularDates(payment, from: start, until: end, calendar: cal).sorted().map { "\(cal.component(.month, from: $0))-\(cal.component(.day, from: $0))" }
}
check(dates(regular("A", 1, day(11, 30), day: 31), day(8, 1), day(12, 4)) == ["8-31", "9-30", "10-31", "11-30"], "earlier months keep the agreed 31st")
check(dates(regular("A", 1, day(12, 1), component: .day, step: 7), day(11, 10), day(12, 4)) == ["11-10", "11-17", "11-24", "12-1"], "weekly dates")
check(dates(regular("A", 1, day(3, 5)), day(10, 1), day(12, 6)) == ["10-5", "11-5", "12-5"] && dates(regular("A", 1, fifth, step: 0), day(10, 1), day(12, 6)).isEmpty, "a date missed long ago, and an invalid step")

// The whole forecast.
func settings(_ days: Int, daily: Int64? = nil) -> ForecastPreferences {
    var value = ForecastPreferences()
    value.days = days
    value.daily = daily
    value.spendingFromHistory = daily == nil
    return value
}
func record(_ id: String, name: String = "", contract: FinamiContractIdentity = .empty, purpose: FinamiCashRecord.Purpose) -> FinamiCashRecord {
    .init(id: id, date: fifth, amount: 80_000, currency: "UAH", name: name, contract: contract, purpose: purpose)
}
func ordinary(_ workday: Int64, _ full: Int64) -> FinamiOrdinarySpending { .init(workday: workday, weekend: workday, fullWorkday: full, fullWeekend: full, basis: .weekdays, shares: ["Rent": 1]) }
func plan(careful: FinamiOrdinarySpending? = nil, matched: Bool, unknown: Int = 0, spending: FinamiOrdinarySpending? = ordinary(10_000, 10_000)) -> FinamiCashPlan {
    let name = matched ? "rent" : "shop"
    let data = FinamiCashBase(today: today, tomorrow: day(12, 2, hour: 0), opening: 1_000_000, recorded: [], expenses: [.init(date: fifth, category: "Rent", amount: 80_000, operation: "paid")],
                              debits: [record("paid", name: name, purpose: .purchase)], incomes: [], ordinary: spending, careful: careful, spentToday: 0, unknown: unknown)
    let due = [FinamiCashDue(record: record("due", name: "rent", purpose: .either), title: "due", value: 80_000)]
    return finamiCashPlan(.init(base: data, due: due, settings: settings(10)), calendar: cal)!
}
check(plan(matched: true).usual.reduce(0, +) == 100_000 && plan(matched: false).usual.reduce(0, +) == 20_000, "a recorded scheduled payment does not replace ordinary spending, another purchase does")
check(plan(careful: ordinary(10_000, 30_000), matched: true).cautious.reduce(0, +) == 300_000 && plan(matched: true).cautious.reduce(0, +) == 100_000, "the cautious forecast uses the history without only linked payments")

// The amount for a day says how well founded it is.
check(plan(matched: true).daily?.isRecommended == true && plan(matched: true).daily?.title == "Рекомендовано на день", "a complete forecast recommends")
check(plan(matched: true, spending: nil).daily?.isRecommended == false && plan(matched: true, spending: nil).daily?.title == "Теоретична межа на день", "without ordinary spending it is only a limit")
check(plan(matched: true, unknown: 1).daily == nil, "with unknown values there is not even a limit")
let both = plan(matched: true)
check(both.daily?.cautious == both.snapshot.flow?.cautious.result.safeDaily && both.daily!.cautious < both.daily!.usual, "the cautious amount comes first")

// Contracts. A link made by the user decides before typed digits.
func contract(_ bank: String?, _ digits: String? = "1234") -> FinamiContractIdentity { .init(bank: bank, suffix: digits) }
typealias Pair = (id: String, identity: FinamiContractIdentity)
let pumb = contract("pumb"), other = contract("pumb", "9999"), unsure = contract(nil)
check(finamiDistinctContracts([("a", .empty)], links: [("a", pumb)]) == ["a": pumb], "a linked contract needs no typed digits")
check(finamiDistinctContracts([("a", pumb), ("b", pumb)], links: [("a", pumb)]) == ["a": pumb, "b": unsure], "the link tells equal digits apart")
check(finamiDistinctContracts([("a", pumb), ("b", .empty)], links: [("b", pumb)]) == ["a": unsure, "b": pumb], "digits linked to another payment prove nothing here")
check(finamiDistinctContracts([("a", pumb), ("b", .empty)], links: [("a", pumb), ("b", pumb)]) == ["a": unsure], "a contract linked to two payments proves neither")
check(finamiDistinctContracts([("a", other)], links: [("a", pumb)]) == ["a": contract(nil, "9999")], "typed digits against the link prove nothing")
check(finamiDistinctContracts([("a", pumb)], links: [("a", pumb), ("a", other)]) == ["a": unsure], "two linked contracts prove nothing")
check(finamiDistinctContracts([("a", pumb)], links: [("a", contract("other")), ("a", unsure)]) == ["a": pumb], "an incomplete link is ignored")
func plainContracts(_ contracts: [Pair], _ links: [Pair]) -> [String: FinamiContractIdentity] {
    let complete = links.filter { !$0.identity.suffix.isEmpty && FinamiContractIdentity.banks.contains($0.identity.bank) }
    func trusted(_ contract: Pair) -> FinamiContractIdentity? {
        let mine = Set(complete.filter { $0.id == contract.id }.map { $0.identity })
        guard mine.count == 1, let linked = mine.first, !complete.contains(where: { $0.identity == linked && $0.id != contract.id }) else { return nil }
        return contract.identity.relation(to: linked) == .different ? nil : linked
    }
    var result: [String: FinamiContractIdentity] = [:]
    for contract in contracts {
        if let linked = trusted(contract) { result[contract.id] = linked; continue }
        let identity = contract.identity
        guard !identity.suffix.isEmpty else { continue }
        let disputed = complete.contains { $0.id == contract.id || $0.identity == identity }
        let rival = contracts.contains { rival in
            rival.id != contract.id && trusted(rival) == nil && rival.identity.suffix == identity.suffix && (rival.identity.bank.isEmpty || rival.identity.bank == identity.bank)
        }
        result[contract.id] = disputed || rival ? FinamiContractIdentity(bank: nil, suffix: identity.suffix) : identity
    }
    return result
}
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
}
var lottery = Seeded(state: 116), same = true
func anyIdentity() -> FinamiContractIdentity { contract(["", "pumb", "privat", "other"].randomElement(using: &lottery)!, ["", "1234", "9999"].randomElement(using: &lottery)!) }
for _ in 0..<2_000 {
    let contracts: [Pair] = (0..<Int.random(in: 1...6, using: &lottery)).map { (id: "\($0)", identity: anyIdentity()) }
    let links: [Pair] = (0..<Int.random(in: 0...4, using: &lottery)).map { _ in (id: "\(Int.random(in: 0...6, using: &lottery))", identity: anyIdentity()) }
    same = same && finamiDistinctContracts(contracts, links: links) == plainContracts(contracts, links)
}
check(same, "the index equals comparing every contract with every other one")
func payment(_ id: String, _ date: Date) -> Operation {
    var value = Operation(id: id, kind: .creditRepayment, amount: 80_000, date: date, note: "Loan", account: "card")
    value.sourceBank = "ПУМБ"
    value.creditContractSuffix = "1234"
    return value
}
func closing(linkedTo owner: String) -> [Int64] {
    let operations = [payment("old", day(11, 5)), payment("new", fifth)]
    let source = FinamiCashSource(accounts: [card], operations: operations, ledger: FinamiLedgerIndex(operations: operations, accounts: [card]), linked: ["old"], regular: [], rate: nil, schedule: true, now: day(12, 1))
    let due = [FinamiCashDue(record: record("loan", purpose: .repayment), title: "loan", value: 80_000, payment: "loan")]
    let contracts = FinamiCashContracts(typed: [("loan", .empty), ("second", .empty)], payments: ["old": owner], operations: operations)
    let flow = FinamiCashWork(start: .source(source), due: due, settings: settings(10, daily: 0), contracts: contracts).run(calendar: cal)!.plan.snapshot.flow!
    return [flow.usual.result.closing, flow.cautious.result.closing].map { $0 - 9_920_000 }
}
check(closing(linkedTo: "loan") == [-80_000, -160_000], "an earlier link lets the usual forecast recognize the next payment")
check(closing(linkedTo: "second") == [-160_000, -160_000], "a link to another contract keeps them separate")

// Long steps can stop inside, too.
let crowd = (0..<6_000).map { FinamiCashRecord(id: "r\($0)", date: fifth.addingTimeInterval(Double($0 % 600)), amount: 80_000, currency: "UAH", purpose: .unknown) }
var asked = 0
check(finamiCashPairs([record("p", purpose: .either)], in: crowd, days: 3, calendar: cal, isCancelled: { asked += 1; return false })?.count == 1 && asked > 100, "sorting and comparing thousands of equal payments ask again and again")
let places = asked
var stopped = true
for place in stride(from: 1, through: places, by: 7) {
    var count = 0
    stopped = stopped && finamiCashPairs([record("p", purpose: .either)], in: crowd, days: 3, calendar: cal, isCancelled: { count += 1; return count >= place }) == nil
}
check(stopped, "a stop during sorting or comparing gives no result")
SWIFT
swiftc -O -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
