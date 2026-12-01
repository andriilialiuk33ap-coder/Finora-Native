#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every payment, account and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))! }
let today = day(12, 1, hour: 0), tomorrow = day(12, 2, hour: 0)

// What confirms a payment, and what is only a hint.
func record(_ id: String, _ date: Date, _ amount: Int64 = 80_000, _ currency: String = "UAH", name: String = "", contract: String = "", bank: String = "pumb", purpose: FinamiCashRecord.Purpose = .unknown) -> FinamiCashRecord {
    .init(id: id, date: date, amount: amount, currency: currency, name: name, contract: FinamiContractIdentity(bank: bank, suffix: contract), purpose: purpose)
}
func matches(_ items: [FinamiCashRecord], _ records: [FinamiCashRecord], days: Int = 3, percent: Int64 = 0) -> FinamiCashMatches { finamiCashMatches(items, in: records, days: days, percent: percent, calendar: cal) }
enum Outcome { case confirmed, similar, different }
func outcome(_ item: FinamiCashRecord, _ other: FinamiCashRecord) -> Outcome {
    let found = matches([item], [other])
    return found.confirmed == [item.id] ? .confirmed : found.similar == [item.id] ? .similar : .different
}
let fifth = day(12, 5)
let loan = record("loan", fifth, name: "phone", contract: "1234", purpose: .repayment)
check(outcome(loan, record("1", fifth, name: "silpo", purpose: .purchase)) == .similar, "an independent purchase of the same amount is only a hint")
check(outcome(loan, record("1", fifth, contract: "1234", purpose: .repayment)) == .confirmed, "the same bank and contract confirm a repayment")
check(outcome(loan, record("1", fifth, name: "phone", contract: "9999", purpose: .repayment)) == .different, "another contract is another payment, also with the same name")
check(outcome(loan, record("1", fifth, contract: "1234", purpose: .purchase)) == .similar, "a purchase never confirms a loan payment")
check(outcome(loan, record("1", fifth, name: "phone", purpose: .repayment)) == .similar && outcome(loan, record("1", fifth, name: "phone", purpose: .purchase)) == .similar, "a name alone never confirms a loan payment")
check(outcome(loan, record("1", fifth, purpose: .repayment)) == .similar && outcome(loan, record("1", fifth)) == .similar, "the type alone confirms nothing")
let taxi = record("taxi", fifth, name: "bolt", purpose: .purchase)
check(outcome(taxi, record("1", fifth, name: "bolt com", purpose: .purchase)) == .confirmed && outcome(taxi, record("1", fifth, name: "boltshop", purpose: .purchase)) == .similar && outcome(taxi, record("1", fifth, name: "bolt food", purpose: .purchase)) == .similar, "the whole name has to agree")
check(outcome(taxi, record("1", fifth, name: "bolt")) == .similar && outcome(taxi, record("1", fifth, name: "bolt", purpose: .repayment)) == .similar, "a subscription needs a known purchase")
check(outcome(record("rent", fifth, name: "rent", purpose: .either), record("1", fifth, name: "rent", purpose: .purchase)) == .confirmed && outcome(record("rent", fifth, name: "rent", purpose: .either), record("1", fifth, name: "rent", purpose: .repayment)) == .similar, "a regular payment follows the rule of the operation type")
check(outcome(record("x", fifth, name: "ab", purpose: .purchase), record("1", fifth, name: "ab", purpose: .purchase)) == .similar && outcome(record("x", fifth, contract: "12", purpose: .repayment), record("1", fifth, contract: "12", purpose: .repayment)) == .similar, "short names and contracts prove nothing")
check(matches([loan], [record("shop", fifth, purpose: .purchase), record("bank", day(12, 8), contract: "1234", purpose: .repayment)]).confirmed == ["loan"], "better evidence wins over a nearer date")
let pair = matches([record("other", fifth, purpose: .repayment), loan], [record("bank", fifth, contract: "1234", purpose: .repayment)])
check(pair == FinamiCashMatches(confirmed: ["loan"], similar: []), "one operation covers one payment, and the confirmed one gets it")

// The indexed search must give exactly the same result as comparing everything with everything.
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
}
func plain(_ items: [FinamiCashRecord], _ records: [FinamiCashRecord], days: Int, percent: Int64) -> FinamiCashMatches {
    func evidence(_ a: FinamiCashRecord, _ b: FinamiCashRecord) -> Int? {
        let x = a.contract, y = b.contract
        let digits = !x.suffix.isEmpty && !y.suffix.isEmpty, banks = !x.bank.isEmpty && !y.bank.isEmpty
        if digits && (x.suffix != y.suffix || (banks && x.bank != y.bank)) { return nil }
        if b.purpose == .repayment && (a.purpose == .repayment || a.purpose == .either) { return digits && banks && x.bank != "other" ? 0 : 1 }
        if b.purpose == .purchase && (a.purpose == .purchase || a.purpose == .either) { return a.name.count >= 3 && a.name == b.name ? 0 : 1 }
        return 1
    }
    var pairs: [[Int]] = []
    for (i, item) in items.enumerated() {
        for (r, other) in records.enumerated() where item.currency == other.currency {
            let gap = item.amount > other.amount ? item.amount - other.amount : other.amount - item.amount
            let distance = abs(cal.dateComponents([.day], from: cal.startOfDay(for: item.date), to: cal.startOfDay(for: other.date)).day!)
            guard item.amount > 0, gap * 100 <= item.amount * percent, distance <= days, let level = evidence(item, other) else { continue }
            pairs.append([level, distance, i, r])
        }
    }
    var usedItems = Set<Int>(), usedRecords = Set<Int>(), result = FinamiCashMatches()
    for pair in pairs.sorted(by: { $0.lexicographicallyPrecedes($1) }) where !usedItems.contains(pair[2]) && !usedRecords.contains(pair[3]) {
        usedItems.insert(pair[2]); usedRecords.insert(pair[3])
        if pair[0] == 0 { result.confirmed.insert(items[pair[2]].id) } else { result.similar.insert(items[pair[2]].id) }
    }
    return result
}
var lottery = Seeded(state: 114)
func anyRecord(_ id: String) -> FinamiCashRecord {
    // Includes the change to winter time on 25 October 2026.
    let date = day(10, 20).addingTimeInterval(Double(Int.random(in: 0...(14 * 24 * 60), using: &lottery)) * 60)
    return record(id, date, Int64.random(in: 0...6, using: &lottery) * 1_000, Bool.random(using: &lottery) ? "UAH" : "USD",
                  name: ["", "ab", "silpo", "netflix"].randomElement(using: &lottery)!, contract: ["", "", "1234", "9999"].randomElement(using: &lottery)!,
                  bank: ["", "pumb", "privat", "other"].randomElement(using: &lottery)!,
                  purpose: ([.purchase, .repayment, .either, .unknown] as [FinamiCashRecord.Purpose]).randomElement(using: &lottery)!)
}
var same = true
for _ in 0..<600 {
    let items = (0..<Int.random(in: 0...10, using: &lottery)).map { anyRecord("i\($0)") }
    let records = (0..<Int.random(in: 0...25, using: &lottery)).map { anyRecord("r\($0)") }
    same = same && matches(items, records) == plain(items, records, days: 3, percent: 0)
    same = same && matches(items, records, days: 5, percent: 10) == plain(items, records, days: 5, percent: 10)
}
check(same, "the indexed search equals the plain one for 1200 random sets")
check(outcome(record("a", day(10, 24, hour: 0)), record("1", day(10, 27, hour: 23, minute: 30))) == .similar && outcome(record("a", day(10, 24, hour: 0)), record("1", day(10, 28, hour: 0))) == .different, "three calendar days, also with the 25-hour day")

// The whole forecast, by the same function as in the app.
func event(_ id: String, _ date: Date, _ amount: Int64) -> FinamiCashEvent { .init(id: id, kind: .recorded, title: id, date: date, amount: amount, operation: id) }
func base(_ opening: Int64, recorded: [FinamiCashEvent] = [], debits: [FinamiCashRecord] = [], incomes: [FinamiCashRecord] = [], ordinary: FinamiOrdinarySpending? = nil, unknown: Int = 0, unknownDays: [Date] = []) -> FinamiCashBase {
    FinamiCashBase(today: today, tomorrow: tomorrow, opening: opening, recorded: recorded, expenses: [], debits: debits, incomes: incomes, ordinary: ordinary, spentToday: 0, unknown: unknown, unknownDays: unknownDays)
}
func settings(_ days: Int, history: Bool = false) -> ForecastPreferences {
    var value = ForecastPreferences()
    value.days = days
    value.spendingFromHistory = history
    return value
}
func due(_ record: FinamiCashRecord, known: Bool = true) -> FinamiCashDue { .init(record: record, title: record.id, value: known ? record.amount : nil) }
func plan(_ base: FinamiCashBase, _ due: [FinamiCashDue]?, _ settings: ForecastPreferences) -> FinamiCashPlan { finamiCashPlan(.init(base: base, due: due, settings: settings), calendar: cal)! }
func closing(_ plan: FinamiCashPlan) -> [Int64] { plan.snapshot.flow.map { [$0.usual.result.closing, $0.cautious.result.closing] } ?? [] }

// 1 000 of own money, 800 for groceries and an independent installment of 800.
let groceries = record("shop", fifth, name: "silpo", purpose: .purchase)
let independent = plan(base(100_000, recorded: [event("shop", fifth, -80_000)], debits: [groceries]), [due(loan)], settings(10))
check(closing(independent) == [-60_000, -60_000], "an independent purchase never replaces an installment: -600 in both forecasts")
check(independent.snapshot.similar == ["loan"] && independent.snapshot.matched.isEmpty && independent.snapshot.payments == 80_000, "it is only named as something to check")
let repayment = record("bank", fifth, contract: "1234", purpose: .repayment)
let paid = plan(base(100_000, recorded: [event("bank", fifth, -80_000)], debits: [repayment]), [due(loan)], settings(10))
check(closing(paid) == [20_000, -60_000] && paid.snapshot.matched == ["loan"] && paid.snapshot.similar.isEmpty && paid.snapshot.payments == 0, "a confirmed payment is counted once, and twice only in the cautious forecast")

// Matching and calculation use the same period.
func edge(_ days: Int, _ date: Date) -> FinamiCashPlan {
    plan(base(100_000, recorded: [event("bank", date, -80_000)], debits: [record("bank", date, contract: "1234", purpose: .repayment)]), [due(loan)], settings(days))
}
check(closing(edge(5, day(12, 7))) == [20_000, 20_000] && edge(5, day(12, 7)).snapshot.matched.isEmpty, "an operation after the period does not remove a payment inside it")
check(closing(edge(10, day(12, 7))) == [20_000, -60_000], "a longer period includes both")
check(edge(5, day(12, 6, hour: 0)).snapshot.matched.isEmpty && edge(5, day(12, 5, hour: 23, minute: 59)).snapshot.matched == ["loan"], "the end of the period is exact")
let outside = record("later", day(12, 6), name: "silpo", purpose: .purchase)
let shared = plan(base(100_000, recorded: [event("shop", fifth, -80_000)], debits: [groceries]), [due(outside), due(loan)], settings(5))
check(shared.snapshot.similar == ["loan"] && shared.snapshot.matched.isEmpty && shared.snapshot.payments == 80_000, "a payment after the period neither counts nor takes an operation")
var withIncome = settings(5)
withIncome.incomes = [FinamiExpectedIncome(id: "salary", amount: 100_000, date: day(12, 4))]
let later = plan(base(0, incomes: [record("in", day(12, 8), 95_000)]), [], withIncome)
check(later.snapshot.arrived == 1 && closing(later) == [0, 0] && closing(plan(base(0), [], withIncome)) == [100_000, 100_000], "a similar income recorded later is still not added twice")

// An unknown exchange rate makes the forecast incomplete. It is never replaced with zero.
let incomplete = plan(base(0, unknown: 1, unknownDays: [day(12, 3, hour: 0), day(12, 6, hour: 0)]), [due(record("usd", fifth, 100, "USD"), known: false)], settings(5))
check(incomplete.snapshot.unknown == 3 && incomplete.snapshot.payments == 0, "unknown balances, changes inside the period and payments are all counted")
let card = Account(id: "card", name: "Card"), dollars = Account(id: "usd", name: "Dollars", currency: "USD"), cutoff = tomorrow.addingTimeInterval(-0.001)
func recorded(_ operations: [Operation], _ balances: [String: Int64]) -> (events: [FinamiCashEvent], unknown: [Date]) {
    finamiRecordedEvents(accounts: [card, dollars], balances: balances, operations: operations, after: cutoff, calendar: cal, title: { $0.id },
                         own: { amount, account in amount == 0 || account.code == "UAH" ? amount : nil })
}
let salary = Operation(id: "salary", kind: .income, amount: 5_000, date: day(12, 10), account: "usd")
check(recorded([salary], ["card": 0, "usd": 0]).events.isEmpty && recorded([salary], ["card": 0, "usd": 0]).unknown == [day(12, 10, hour: 0)], "an income without a rate is reported, not lost")
let buy = recorded([Operation(id: "buy", kind: .transfer, amount: 30_000, date: day(12, 11), account: "card", destination: "usd")], ["card": 100_000, "usd": 0])
check(buy.events.map(\.amount) == [-30_000] && buy.unknown.count == 1, "the known loss stays in the forecast")
let sell = recorded([Operation(id: "sell", kind: .transfer, amount: 30_000, date: day(12, 11), account: "usd", destination: "card")], ["card": 0, "usd": 30_000])
check(sell.events.isEmpty && sell.unknown.count == 1, "an uncertain gain is never added")
check(recorded([Operation(id: "food", kind: .expense, amount: 500, date: day(12, 11), account: "card")], ["card": 1_000, "usd": 0]).unknown.isEmpty, "an empty account without a rate hides nothing")

// Recorded operations without an index for each of them still follow the ledger, also with separate bank parts.
func part(_ key: String, _ date: Date, _ amount: Int64) -> FinamiBankPart { .init(key: key, date: date, amount: amount, note: "Part") }
let savings = Account(id: "savings", name: "Savings", opening: 4_000), wallet = Account(id: "card", name: "Card", opening: 20_000)
var ledgerAgrees = true
for number in 0..<300 {
    var operations: [Operation] = []
    for index in 0..<Int.random(in: 1...8, using: &lottery) {
        let date = day(11, 25).addingTimeInterval(Double(Int.random(in: 0...(20 * 24 * 60), using: &lottery)) * 60), amount = Int64.random(in: 2...15_000, using: &lottery)
        switch Int.random(in: 0...3, using: &lottery) {
        case 0: operations.append(Operation(id: "\(number)-\(index)", kind: .income, amount: amount, date: date, account: "savings"))
        case 1: operations.append(Operation(id: "\(number)-\(index)", kind: .expense, amount: amount, date: date, account: "card"))
        case 2: operations.append(Operation(id: "\(number)-\(index)", kind: .transfer, amount: amount, date: date, account: "savings", destination: "card"))
        default:
            var move = Operation(id: "\(number)-\(index)", kind: .transfer, amount: amount, date: date, account: "card", destination: "savings")
            move.groupedBankParts = [part("a", date, 1), part("b", date.addingTimeInterval(2 * 86_400), amount - 1)]
            operations.append(move)
        }
    }
    let accounts = [wallet, savings], index = FinamiLedgerIndex(operations: operations, accounts: accounts)
    let balances = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, index.balanceAt($0, date: cutoff)) })
    let result = finamiRecordedEvents(accounts: accounts, balances: balances, operations: operations, after: cutoff, calendar: cal, title: { $0.id }, own: { amount, _ in amount })
    let start = balances.values.reduce(Int64(0)) { $0 + max(0, $1) }, end = accounts.reduce(Int64(0)) { $0 + max(0, index.balanceAt($1, date: day(12, 31))) }
    ledgerAgrees = ledgerAgrees && result.unknown.isEmpty && start + result.events.reduce(Int64(0)) { $0 + $1.amount } == end
}
check(ledgerAgrees, "300 random journals lead exactly to the later balance")

// Both daily amounts. Ordinary spending is not part of them, so only a possible repeat makes them differ.
let daily = plan(base(300_000, recorded: [event("bank", fifth, -80_000)], debits: [repayment]), [due(loan)], settings(10)).snapshot.flow!
check(daily.usual.result.safeDaily == 22_000 && daily.cautious.result.safeDaily == 14_000, "the cautious daily amount leaves room for the second payment")
let ordinary = FinamiOrdinarySpending(workday: 1_000, weekend: 1_000, fullWorkday: 5_000, fullWeekend: 5_000, basis: .weekdays, shares: [:])
let range = plan(base(300_000, ordinary: ordinary), [], settings(10, history: true)).snapshot
check(range.flow!.isRange && range.flow!.usual.result.safeDaily == range.flow!.cautious.result.safeDaily && range.spending == .history(ordinary), "ordinary spending changes the lines, not the daily amount")
check(plan(base(100), [], settings(5)).snapshot.spending == .zero && plan(base(100), [], settings(5, history: true)).snapshot.spending == .missing, "a forecast without ordinary spending is still incomplete")

// "А якщо?" reuses the prepared forecast and never changes it.
let before = plan(base(100_000), [due(loan)], settings(10)), copy = before
check(finamiCashTrial(before, .init(), calendar: cal)?.flow == before.snapshot.flow, "an empty check equals the forecast")
check(finamiCashTrial(before, .init(purchase: 5_000, purchaseDate: day(12, 3)), calendar: cal)?.flow.usual.result.closing == 15_000, "a purchase")
let moved = finamiCashTrial(before, .init(payment: "payment-loan", movedTo: day(12, 8)), calendar: cal)!.flow
check(moved.usual.result.closing == 20_000 && moved.usual.steps.first?.date == day(12, 8, hour: 0) && moved.cautious.result.closing == 20_000, "a moved payment")
check(finamiCashTrial(before, .init(payment: "payment-loan", movedTo: day(12, 20)), calendar: cal)?.flow.usual.result.closing == 100_000, "a payment moved beyond the period")
check(before == copy && before.snapshot.movable.map(\.id) == ["payment-loan"] && paid.snapshot.movable.isEmpty, "the forecast itself does not change")
let broken = plan(base(100_000), nil, settings(10))
check(!broken.snapshot.complete && broken.snapshot.flow == nil && finamiCashTrial(broken, .init(purchase: 1), calendar: cal) == nil, "an incomplete schedule gives no forecast and no check")
var withoutSchedule = settings(10)
withoutSchedule.includeSchedule = false
check(closing(plan(base(100_000), nil, withoutSchedule)) == [100_000, 100_000], "schedules can be turned off")

// Saving. A newer change is never overwritten.
var saved = ForecastPreferences(), edited = ForecastPreferences()
saved.reserve = 5
saved.incomes = [FinamiExpectedIncome(id: "new", amount: 7, date: today)]
edited.reserve = 9; edited.days = 90; edited.incomes = []; edited.expected = 1
let merged = finamiCashScenario(edited, incomesOf: saved)
check(merged.reserve == 9 && merged.days == 90 && merged.incomes == saved.incomes && merged.expected == 0, "saving a scenario keeps the current incomes")
var old = ForecastPreferences()
old.expected = 500; old.incomeDate = today
check(finamiCashScenario(edited, incomesOf: old).expected == 500 && finamiCashScenario(edited, incomesOf: old).incomeDate == today && finamiCashScenario(edited, incomesOf: old).incomes == nil, "also the single income of an older build")
check(finamiCashScenario(nil) == ForecastPreferences() && finamiCashScenario(old) == ForecastPreferences() && finamiCashScenario(saved) != ForecastPreferences(), "incomes are not part of the comparison, and other fields are")
let first = FinamiExpectedIncome(id: "a", amount: 1, date: today), newer = FinamiExpectedIncome(id: "a", amount: 2, date: today), another = FinamiExpectedIncome(id: "b", amount: 3, date: today)
check(finamiChangedIncomes([first], id: "a", original: first, value: newer) == .saved([newer]) && finamiChangedIncomes([first], id: "a", original: first, value: nil) == .saved([]), "an income is changed or deleted")
check(finamiChangedIncomes([newer], id: "a", original: first, value: another) == .stale && finamiChangedIncomes([newer], id: "a", original: first, value: nil) == .stale, "a newer income is neither overwritten nor deleted")
check(finamiChangedIncomes([], id: "a", original: first, value: newer) == .stale && finamiChangedIncomes([first], id: "a", original: nil, value: newer) == .stale, "a deleted income does not come back")
let many = (0..<100).map { FinamiExpectedIncome(id: "m\($0)", amount: 1, date: today) }
check(finamiChangedIncomes([first], id: "b", original: nil, value: another) == .saved([first, another]) && finamiChangedIncomes(many, id: "b", original: nil, value: another) == .full, "a new income, up to the limit")

// A backup protects everything, not only the journal.
func hasData(_ update: (inout Database) -> Void) -> Bool { var value = Database(); update(&value); return finamiHasUserData(value) }
check(!finamiHasUserData(Database()) && !hasData { $0.appearanceRevision = "revision"; $0.preferences = AppearancePreferences() }, "a new database and its technical fields are empty")
check(hasData { $0.accounts.append(Account(id: "card", name: "Card")) } && hasData { $0.accounts[0].opening = 1 } && hasData { $0.accounts[0].name = "Renamed" }, "accounts and opening balances")
check(hasData { $0.budget = 1 } && hasData { $0.limits = ["Food": 1] } && hasData { $0.forecast = ForecastPreferences() } && hasData { $0.currencyPreferences = CurrencyPreferences(usdRate: "41") }, "budgets and settings")
check(hasData { $0.merchantRules = ["expense:shop": "Food"] } && hasData { $0.expenseCategories.append("Own") } && hasData { $0.categoryParents = ["A": "B"] }, "rules and categories")
check(hasData { $0.partnerGroups = [FinamiPartnerGroup()] } && hasData { $0.removedInstallments = [Obligation()] } && hasData { $0.preferences = AppearancePreferences(theme: "other") }, "partners, removed contracts and appearance")
check(hasData { $0.operations = [Operation()] } && hasData { $0.obligations = [Obligation()] } && hasData { $0.subscriptions = [SubscriptionRecord()] }, "the journal and schedules")
check(hasData { $0.accounts[0].reconciliationDate = Date(timeIntervalSinceReferenceDate: .infinity) }, "data that cannot be compared is protected")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiUserData.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
