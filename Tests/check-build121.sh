#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself.
# The Flow and Module homes were removed; their shared parts remain in FinamiHomeParts.
if grep -nE 'visibleMoney|displayed\(|currencyMoney|aggregateMoney' Finora/FinamiHomeParts.swift; then
  echo "FAIL: shared home parts never show a total that ignores hidden amounts"; exit 1
fi
if grep -nE '(let|var) tab: Int$' Finora/FinamiTabStacks.swift | grep -v '^[0-9]*:    let tab: Int$'; then
  echo "FAIL: UIViewController already has a property with the name tab"; exit 1
fi
for design in "Horizon" "Month Route" "Month Stack" "Account Bars" "Mosaic" "Heat Map" "Levels" "Now and Later"; do
  for file in Finora/FinamiUI.swift Finora/FinamiDesignPolicy.swift Finora/FinamiQAFixtures.swift FinamiWidgets/FinamiWidgets.swift; do
    grep -q "\"$design\"" "$file" || { echo "FAIL: $design is missing in $file"; exit 1; }
  done
done
echo "PASS: hidden totals, names and all eight designs"

source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/HomeModels.swift"
mkdir "$tmp/home" "$tmp/commands"
cat > "$tmp/home/main.swift" <<'SWIFT'
import Foundation
// Every account, shop, date and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func at(_ month: Int, _ day: Int, hour: Int = 12, year: Int = 2026) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }

// The month and its days.
let now = at(11, 18), month = FinamiHomeMonth(now, calendar: cal)!
check(month.leading == 6 && month.days == 30 && month.day == 18 && month.daysLeft == 13, "November 2026 starts on Sunday, and today is one of the 13 days that are left")
check(month.ends(calendar: cal).count == 18 && month.ends(calendar: cal).last! == month.tomorrow.addingTimeInterval(-0.001), "the last moment is the end of today")
let february = FinamiHomeMonth(at(2, 28, year: 2027), calendar: cal)!
check(february.leading == 0 && february.days == 28 && february.daysLeft == 1, "a month can start on Monday and end today")
let october = FinamiHomeMonth(at(10, 31, hour: 23), calendar: cal)!
let octoberEnds = october.ends(calendar: cal)
check(octoberEnds.count == 31 && zip(octoberEnds, octoberEnds.dropFirst()).allSatisfy { $0 < $1 } && octoberEnds.last! < october.end, "a clock change does not move the days")

// One pass gives exactly the same balances as the ledger.
struct Numbers {
    var state: UInt64
    mutating func next(_ limit: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(limit))
    }
}
let kinds: [Kind] = [.expense, .income, .transfer, .refund]
var numbers = Numbers(state: 121), compared = 0
for round in 0..<60 {
    var first = Account(id: "first", name: "First", opening: Int64(numbers.next(500_000)))
    let second = Account(id: "second", name: "Second", opening: Int64(numbers.next(500_000)))
    if round % 3 > 0 {
        first.reconciliationDate = at(11, 1).addingTimeInterval(Double(numbers.next(40) - 10) * 86_400)
        first.reconciliationNet = Int64(numbers.next(400_000)) - 100_000
    }
    var operations: [Operation] = []
    for index in 0..<40 {
        let date = at(10, 20).addingTimeInterval(Double(numbers.next(50 * 1_440)) * 60), amount = Int64(1 + numbers.next(30_000))
        var operation = Operation(id: "operation\(index)", kind: kinds[numbers.next(4)], amount: amount, date: date, account: numbers.next(2) == 0 ? "first" : "second")
        if operation.kind == .transfer {
            operation.destination = operation.account == "first" ? "second" : "first"
            if index % 2 == 0 && amount > 1 {
                operation.groupedBankParts = [FinamiBankPart(key: "a\(index)", date: date, amount: 1, note: ""),
                                              FinamiBankPart(key: "b\(index)", date: date.addingTimeInterval(Double(numbers.next(8) - 3) * 86_400), amount: amount - 1, note: "")]
            }
        }
        operations.append(operation)
    }
    let ledger = FinamiLedgerIndex(operations: operations, accounts: [first, second]), moments = month.ends(calendar: cal)
    for account in [first, second] {
        let values = ledger.balances(account, at: moments)
        precondition(values.count == moments.count)
        for (index, moment) in moments.enumerated() {
            precondition(values[index] == ledger.balanceAt(account, date: moment), "round \(round), \(account.id), day \(index + 1)")
            compared += 1
        }
    }
}
check(compared == 2_160, "all 2160 daily balances are the same, with transfers, bank parts and control balances")
check(FinamiLedgerIndex(operations: []).balances(Account(id: "a", name: "A"), at: []).isEmpty, "no moments, no balances")

// The example of the mockups.
func toPay(_ plan: FinamiHomePlan) -> Int64 { plan.rows.filter(\.isPayment).reduce(0) { $0 - $1.event.amount } }
let daily: [Int64] = [620, 410, 5200, 350, 780, 940, 1430, 1120, 460, 870, 390, 720, 1010, 1687, 1000, 640, 312, 1061]
let primary = Account(id: "main", name: "Main", opening: 3_930_000), savings = Account(id: "savings", name: "Savings", opening: 1_800_000)
let coins = Account(id: "wallet", name: "Cash", opening: 435_000), credit = Account(id: "credit", name: "Credit", opening: -360_000, accountType: "credit", creditLimit: 3_000_000)
let accounts = [primary, savings, coins, credit]
var journal = daily.enumerated().map { index, value in
    Operation(id: "day\(index + 1)", kind: .expense, amount: value * 100, date: at(11, index + 1, hour: 15), category: index % 2 == 0 ? "Food" : "Home", account: "main")
}
journal.append(Operation(id: "salary", kind: .income, amount: 4_200_000, date: at(11, 10, hour: 9), category: "Salary", account: "main"))
func base(_ operations: [Operation], _ accounts: [Account] = accounts, rate: Decimal? = nil) -> FinamiCashBase {
    finamiCashBase(.init(accounts: accounts, operations: operations, ledger: FinamiLedgerIndex(operations: operations, accounts: accounts), linked: [],
                         regular: [], rate: rate, schedule: true, now: now), calendar: cal)!
}
func due(_ id: String, _ title: String, _ amount: Int64, _ date: Date) -> FinamiCashDue {
    FinamiCashDue(record: FinamiCashRecord(id: id + "|1", date: date, amount: amount, currency: "UAH", name: title.lowercased(), purpose: .purchase), title: title, value: amount, payment: id)
}
func plan(_ base: FinamiCashBase, _ due: [FinamiCashDue]?) -> FinamiCashPlan {
    finamiCashPlan(.init(base: base, due: due, settings: finamiMonthScenario(month)), calendar: cal)!
}
func history(_ operations: [Operation], _ accounts: [Account] = accounts, rate: Decimal? = nil) -> FinamiOwnHistory {
    finamiOwnHistory(ledger: FinamiLedgerIndex(operations: operations, accounts: accounts), accounts: accounts, moments: month.ends(calendar: cal), rate: rate)!
}
let payments = [due("laptop", "Laptop", 150_000, at(11, 20)), due("music", "Netflix", 17_900, at(11, 23)), due("internet", "Internet", 30_000, at(11, 25))]
let example = plan(base(journal), payments), home = FinamiHomePlan(example, month: month)!
check(home.opening == 8_465_000 && home.closing == 8_267_100 && toPay(home) == 197_900, "84 650 today, 82 671 after payments of 1 979")
check(home.rows.map(\.balance) == [8_315_000, 8_297_100, 8_267_100] && home.rows.allSatisfy(\.isPayment), "the balance after every payment")
check(home.days.count == 13 && home.days.first! == home.opening && home.days.last! == home.closing && home.isComplete, "every day until the end of the month, without daily spending")
let past = history(journal)
check(past.values.count == 18 && past.values[9] == 9_147_000 && past.values[17] == home.opening, "91 470 at the end of the 10th, and the same money today as in the forecast")

// Later operations belong to their own days.
let december = journal + [Operation(id: "december", kind: .income, amount: 5_000_000, date: at(12, 5), account: "main")]
let afterMonth = FinamiHomePlan(plan(base(december), payments), month: month)!
check(afterMonth.closing == home.closing && history(december).values == past.values, "a salary in December is not money on the 30th of November")
let planned = journal + [Operation(id: "planned", kind: .expense, amount: 10_000, date: at(11, 24), note: "Shoes", account: "main")]
let withPlanned = FinamiHomePlan(plan(base(planned), payments), month: month)!
check(withPlanned.opening == home.opening && withPlanned.closing == home.closing - 10_000 && withPlanned.rows.count == 4, "an operation on the 24th is in the forecast and not in today")
check(withPlanned.rows.filter { !$0.isPayment }.map(\.event.operation) == ["planned"] && toPay(withPlanned) == 197_900, "and it is not a payment")
let recorded = journal + [Operation(id: "music", kind: .expense, amount: 17_900, date: at(11, 23), note: "Netflix", account: "main")]
check(FinamiHomePlan(plan(base(recorded), payments), month: month)!.closing == home.closing, "a payment that is already in the journal is counted once")
let late = FinamiHomePlan(plan(base(journal), [due("late", "Late", 20_000, at(11, 12))]), month: month)!
check(late.opening == 8_465_000 && late.days[0] == 8_445_000 && late.rows[0].event.kind == .overdue && toPay(late) == 20_000, "a missed payment is expected today")
check(FinamiHomePlan(plan(base(journal), []), month: month)!.rows.isEmpty, "without payments nothing changes")

// Nothing incomplete or old is shown as a forecast.
check(FinamiHomePlan(plan(base(journal), nil), month: month) == nil, "a schedule that cannot be calculated gives no balance")
check(FinamiHomePlan(example, month: FinamiHomeMonth(at(11, 19), calendar: cal)!) == nil, "neither does the plan of another day")
let dollars = Account(id: "usd", name: "Dollars", opening: 10_000, currency: "USD")
let unknown = history(journal, accounts + [dollars]), known = history(journal, accounts + [dollars], rate: 40)
check(unknown.unknown == 1 && unknown.values == past.values && base(journal, accounts + [dollars]).unknown == 1, "an unknown value is named and left out on every day")
check(known.unknown == 0 && known.values[17] == base(journal, accounts + [dollars], rate: 40).opening && known.values[17] == past.values[17] + 400_000, "with a rate, both calculations include it")
check(history(journal, [credit]).values.allSatisfy { $0 == 0 }, "credit is never own money")

// Spending.
let refund = Operation(id: "refund", kind: .refund, amount: 100_000, date: at(11, 17, hour: 20), category: "Food", account: "main")
let days = finamiDaySpending(journal + [refund], month: month, calendar: cal)
check(days.count == 18 && days[16] == 31_200 - 100_000 && days.reduce(0, +) == 1_900_000 - 100_000, "a refund lowers its own day")
check(finamiDaySpending(december + [planned.last!], month: month, calendar: cal).reduce(0, +) == 1_900_000, "later operations are not spent yet")
let limits = finamiHeatLimits(daily.map { $0 * 100 })
check(limits == [40_000, 80_000, 130_000, 210_000], "the limits follow the usual day and are rounded")
let samples: [Int64] = [0, -5, 39_999, 40_000, 80_000, 130_000, 210_000]
check(samples.map { finamiHeatLevel($0, limits: limits) } == [0, 0, 1, 2, 3, 4, 5], "every limit belongs to the next colour")
check(finamiHeatLimits([]).isEmpty && finamiHeatLimits([0, -10]).isEmpty && finamiHeatLevel(100, limits: []) == 0, "without spending there are no colours")
for value: Int64 in [1, 2, 7, 10, 99, 100, 12_345, 999_999, 1_000_000_000_000] {
    let found = finamiHeatLimits([value, value])
    precondition(found.count == 4 && found[0] > 0 && zip(found, found.dropFirst()).allSatisfy { $0 < $1 }, "limits for \(value)")
}
print("PASS: the limits always grow, from 1 kopiyka to 10 billion hryvnias")

// The parts of the month.
func spent(_ id: String, _ category: String, _ amount: Int64) -> Operation { Operation(id: id, kind: .expense, amount: amount, date: now, category: category, account: "main") }
let income = Operation(id: "income", kind: .income, amount: 4_200_000, date: now, category: "Salary", account: "main")
let categories = [spent("1", "Food", 684_000), spent("2", "Home", 490_000), spent("3", "Transport", 215_000), spent("4", "Cafe", 196_000), spent("5", "Subscriptions", 75_000), spent("6", "Other", 240_000)]
let parts = FinamiMonthParts([income] + categories)
check(parts.remainder == 2_300_000 && parts.isExact && parts.parts.map(\.amount) == [684_000, 490_000, 726_000] && parts.parts.last!.categories == 4, "23 000 left, two categories and four together")
check(FinamiMonthParts(Array(categories.prefix(3))).parts.map(\.title) == ["Food", "Home", "Transport"], "one category is never called the rest")
check(FinamiMonthParts(categories).remainder == -1_900_000 && !FinamiMonthParts([income]).isExact && FinamiMonthParts([]).parts.isEmpty, "spending without income, income without spending and nothing at all")
let returned = Operation(id: "old", kind: .refund, amount: 50_000, date: now, category: "Clothes", account: "main")
check(!FinamiMonthParts([income, returned] + categories).isExact, "parts that do not add up are not drawn")
SWIFT
swiftc -O -swift-version 5 "$tmp/HomeModels.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiQualityCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift Finora/FinamiHomeCore.swift "$tmp/home/main.swift" -o "$tmp/home/test"
"$tmp/home/test"

# The audit of Build 120: the real bank of a similar operation and the name of a payment.
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/CommandModels.swift"
cat > "$tmp/commands/main.swift" <<'SWIFT'
import Foundation
// Every name, date and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
func result(_ command: FinamiCommand, _ d: Database) -> Database? {
    var copy = d
    do { try command.apply(to: &copy); return copy } catch { return nil }
}
let now = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded())
let paid = now.addingTimeInterval(-3_600)
var base = Database()
base.accounts.append(Account(id: "card", name: "Card", opening: 100_000))
base.obligations = [Obligation(id: "loan", kind: .installment, name: "Phone", target: 30_000, monthly: 10_000, due: paid)]
base.subscriptions = [SubscriptionRecord(id: "music", name: "Music", amount: 5_000, next: paid)]
func payment(_ id: String) -> FinamiPayment { finamiUpcomingPayments(base).first(where: { $0.id == id })! }

// Two banks have the same common label.
var similar = Operation(id: "similar", kind: .expense, amount: 10_000, date: paid, note: "Coffee Kyiv", account: "card")
similar.sourceBank = "First bank"
similar.bankKey = "key"
let seen = FinamiSimilarRecord(similar)
let request = FinamiPaymentRequest(payment: payment("loan"), mode: .newOperation, paidDate: paid, accountID: "card", kind: .creditRepayment, separate: [seen])
let event = CapturedPayment(id: UUID().uuidString, date: paid, account: "card", currency: "UAH", minor: 10_000, merchant: "Shop", source: "Apple Pay", incoming: false, clearPurchase: true)
let purchase = FinamiCaptureBatch.operation(event, kind: .expense, in: base, rate: nil, category: { _, _ in "Без категорії" })!
let answer = FinamiCommand.answerCapture(FinamiCaptureAnswer(event: event, operation: purchase, separate: [seen]))
func with(_ operation: Operation) -> Database {
    var d = base
    d.operations = [operation]
    return d
}
check(result(.confirmPayment(request), with(similar)) != nil && result(answer, with(similar)) != nil, "an unchanged operation stops nothing")
var changes: [(String, Operation)] = []
func change(_ name: String, _ update: (inout Operation) -> Void) {
    var copy = similar
    update(&copy)
    changes.append((name, copy))
}
change("bank") { $0.sourceBank = "Second bank" }
change("bank identifier") { $0.bankKey = "another" }
change("second bank identifier") { $0.destinationBankKey = "another" }
change("fee") { $0.bankFee = 100 }
change("statement account") { $0.statementIBAN = "UA00" }
change("contract") { $0.creditContractSuffix = "1234" }
change("source of the capture") { $0.captureSource = "Another source" }
change("part") { $0.groupedBankParts = [FinamiBankPart(key: "part", date: paid, amount: 10_000, note: "")] }
check(changes[0].1.sourceLabel == similar.sourceLabel, "the common label of two banks is the same")
for (name, operation) in changes {
    check(FinamiSimilarRecord(operation) != seen, "a changed \(name) is another record")
}
for (name, operation) in changes.prefix(2) {
    check(result(.confirmPayment(request), with(operation)) == nil, "a changed \(name) needs a new answer for a payment")
    check(result(answer, with(operation)) == nil, "a changed \(name) needs a new answer in the inbox")
}
var tagged = similar
tagged.tags = ["Trip"]
check(FinamiSimilarRecord(tagged) == seen, "a new tag does not need a new answer")

// A new operation gets the name of its payment, so the name must be the one on the screen.
for id in ["loan", "music"] {
    let mark = FinamiCommand.confirmPayment(FinamiPaymentRequest(payment: payment(id), mode: .markOnly, paidDate: paid))
    check(result(mark, base) != nil, "\(id): the same name can be confirmed")
    var renamed = base
    if id == "loan" { renamed.obligations[0].name = "Laptop" } else { renamed.subscriptions![0].name = "Films" }
    check(result(mark, renamed) == nil, "\(id): a renamed payment has to be opened again")
}
SWIFT
swiftc -swift-version 5 "$tmp/CommandModels.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/commands/main.swift" -o "$tmp/commands/test"
"$tmp/commands/test"
