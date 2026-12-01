#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/home" "$tmp/commands"
views="Finora/FinamiHomeParts.swift Finora/FinamiFlowHomes.swift Finora/FinamiModuleHomes.swift"

# Rules for the source itself. Hidden amounts must not choose a title, an order or a colour.
if grep -nE 'FinamiBudgetFigure\(' $views | grep -v 'return FinamiBudgetFigure(dailyLimit(today))'; then
  echo "FAIL: screens get the budget only from homeBudget, which knows about hidden amounts"; exit 1
fi
if grep -nE 'FinamiMonthParts\(s\.|finamiDaySpending\(s\.' $views | grep -vE 'aggregatesMasked|homeGraphics'; then
  echo "FAIL: nothing is calculated only to be hidden"; exit 1
fi
if grep -n 'metrics\.categories\.filter' Finora/FinamiConceptViews.swift Finora/FinamiCustomDashboardViews.swift | grep -vE '(hidden|masked) \? \[\]'; then
  echo "FAIL: the order of categories reveals something about hidden amounts"; exit 1
fi
if grep -nE 'upcomingPayments' Finora/FinamiFlowHomes.swift Finora/FinamiModuleHomes.swift; then
  echo "FAIL: upcomingPayments has only the nearest date of every payment. Use homeSchedule"; exit 1
fi
# SwiftUI updates a view only for the state that its body has read. A closure that another view runs later is too late.
loader=$(sed -n '/^struct FinamiTimelineLoader</,/^}/p' Finora/FinamiHomeParts.swift)
if ! grep -q 'let history = current.active && shown?.request == current ? shown?.history : nil' <<< "$loader" \
   || sed -n '/private func timeline(/,/^    }/p' <<< "$loader" | grep 'shown'; then
  echo "FAIL: FinamiTimelineLoader has to read its history in body"; exit 1
fi
echo "PASS: hidden titles and orders, all payment dates, and the history is read in body"

source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/HomeModels.swift"
cat > "$tmp/home/main.swift" <<'SWIFT'
import Foundation
// Every account, payment, date and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func at(_ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))! }
let now = at(11, 18), month = FinamiHomeMonth(now, calendar: cal)!
let card = Account(id: "card", name: "Card", opening: 1_000_000), dollars = Account(id: "usd", name: "Dollars", currency: "USD")

func makeBase(_ operations: [Operation], _ accounts: [Account] = [card, dollars], rate: Decimal? = nil) -> FinamiCashBase {
    finamiCashBase(.init(accounts: accounts, operations: operations, ledger: FinamiLedgerIndex(operations: operations, accounts: accounts), linked: [],
                         regular: [], rate: rate, schedule: true, now: now), calendar: cal)!
}
func cashDue(_ due: FinamiHomeDue, rate: Decimal? = nil) -> FinamiCashDue {
    let record = FinamiCashRecord(id: due.id, date: due.date, amount: due.amount, currency: due.currency, name: due.title.lowercased(), purpose: .purchase)
    return FinamiCashDue(record: record, title: due.title, value: finamiCashValue(due.amount, due.currency, rate: rate), payment: due.id)
}
func makePlan(_ due: [FinamiHomeDue], _ operations: [Operation] = [], _ accounts: [Account] = [card, dollars], rate: Decimal? = nil) -> FinamiCashPlan {
    let input = FinamiCashInput(base: makeBase(operations, accounts, rate: rate), due: due.map { cashDue($0, rate: rate) }, settings: finamiMonthScenario(month))
    return finamiCashPlan(input, calendar: cal)!
}
func home(_ plan: FinamiCashPlan) -> FinamiHomePlan { FinamiHomePlan(plan, month: month)! }
func items(_ plan: FinamiHomePlan?, _ due: [FinamiHomeDue]) -> [FinamiHomeItem] { finamiHomeItems(plan, due: due, today: month.today, calendar: cal) }
func text(_ items: [FinamiHomeItem]) -> String { finamiTotalsText(finamiPaymentTotals(items)!) { "\($0) \($1)" } }

// A payment without a rate.
let internet = FinamiHomeDue(id: "internet|1", title: "Internet", date: at(11, 25), amount: 30_000, currency: "UAH")
let films = FinamiHomeDue(id: "films|1", title: "Netflix", date: at(11, 23), amount: 2_000, currency: "USD")
let early = FinamiHomeDue(id: "early|1", title: "Phone", date: at(11, 20), amount: 10_000, currency: "UAH")
let due = [internet, films, early]
let plain = makePlan(due), known = home(plain), list = items(known, due)
check(plain.snapshot.unknown == 1 && plain.snapshot.unpriced == ["films|1"] && plain.snapshot.unpricedRecorded == 0 && plain.snapshot.payments == 40_000, "Cash Flow still counts it as unknown and also names it")
check(known.unpriced == ["films|1"] && known.unknownMoney == 0 && !known.isComplete, "a payment without a rate is not unknown money")
check(list.map(\.title) == ["Phone", "Netflix", "Internet"] && list[1].currency == "USD" && list[1].amount == -2_000, "it stays in the list in its own currency")
check(list.map(\.balance) == [990_000, nil, nil], "no balance after it looks complete")
check(text(list) == "40000 UAH + 2000 USD", "and the total has both currencies")
check(known.missing == "Без курсу не враховано платежів: 1.", "the forecast says what is missing")
let alone = home(makePlan([films])), aloneList = items(alone, [films])
check(alone.rows.isEmpty && aloneList.count == 1 && text(aloneList) == "2000 USD" && alone.reason.isEmpty, "a single payment without a rate is neither no payments nor zero")
check(text(items(home(makePlan([])), [])) == "0 UAH" && home(makePlan([])).missing == nil, "without payments it really is zero")
let sameDay = FinamiHomeDue(id: "same|1", title: "Same day", date: at(11, 20, hour: 20), amount: 500, currency: "USD")
let sameList = items(home(makePlan([early, sameDay])), [early, sameDay])
check(sameList.map(\.title) == ["Same day", "Phone"] && sameList.allSatisfy { $0.balance == nil }, "a balance of the same day is not complete either")
let last = FinamiHomeDue(id: "last|1", title: "Last", date: at(11, 29), amount: 700, currency: "USD")
check(items(home(makePlan([early, last])), [early, last]).map(\.balance) == [990_000, nil], "a later one does not change earlier balances")

// With a rate.
let priced = home(makePlan(due, rate: 40)), pricedList = items(priced, due)
let pricedMarks: [Bool] = pricedList.map { $0.converted }
check(priced.isComplete && priced.missing == nil, "with a rate nothing is missing")
check(pricedMarks == [false, true, false] && pricedList[1].amount == -80_000, "the amount is in hryvnia and marked as converted")
check(text(pricedList) == "120000 UAH" && pricedList.allSatisfy { $0.balance != nil && $0.due != nil }, "one total, all balances and a payment behind every row")

// A payment that is already in the journal.
let bought = Operation(id: "bought", kind: .expense, amount: 2_000, date: at(11, 17), note: "Netflix", account: "usd", entryCurrency: "USD")
let rich = Account(id: "usd", name: "Dollars", opening: 2_000, currency: "USD")
let soon = FinamiHomeDue(id: "films|2", title: "Netflix", date: at(11, 19), amount: 2_000, currency: "USD")
let recorded = makePlan([internet, soon, early], [bought], [card, rich])
check(recorded.snapshot.unpriced.isEmpty && recorded.snapshot.unpricedRecorded == 1 && recorded.snapshot.unknown == 1, "a recorded payment without a rate is not waiting, and the cautious forecast still knows about it")
check(home(recorded).isComplete && items(home(recorded), [internet, soon, early]).map(\.title) == ["Phone", "Internet"], "it is not shown as a future payment")

// Unknown money has nothing to do with payments.
let abroad = Account(id: "usd", name: "Dollars", opening: 5_000, currency: "USD")
let foreign = home(makePlan([early], [], [card, abroad]))
check(foreign.unknownMoney == 1 && foreign.unpriced.isEmpty && foreign.missing == "Частину рахунків або операцій не переведено в гривні.", "an account without a rate")
check(items(foreign, [early]).map(\.balance) == [nil] && text(items(foreign, [early])) == "10000 UAH", "hides the balances and leaves the total of payments")
let both = home(makePlan(due, [], [card, abroad]))
check(both.unknownMoney == 1 && both.unpriced.count == 1 && both.missing == "Без курсу не враховано платежів: 1. Частину рахунків або операцій не переведено в гривні.", "both are named separately")

// All dates, also without a plan.
let weekly = [4, 11, 18, 25].map { FinamiHomeDue(id: "weekly|\($0)", title: "Weekly", date: at(11, $0), amount: 1_000, currency: "UAH") }
let hidden = items(nil, weekly.reversed())
let hiddenDays: [Int] = hidden.map { cal.component(.day, from: $0.date) }
let hiddenLate: [Bool] = hidden.map { $0.late }
check(hiddenDays == [18, 18, 18, 25], "every date of a weekly payment: \(hiddenDays)")
check(hiddenLate == [true, true, false, false], "missed ones are expected today")
check(Set(hidden.map(\.id)).count == 4 && hidden.allSatisfy { $0.balance == nil && $0.isPayment }, "with different identifiers and without balances")
check(Set(items(home(makePlan(weekly)), weekly).map(\.id)) == Set(hidden.map(\.id)), "the same dates with a plan")
let planned = Operation(id: "planned", kind: .expense, amount: 5_000, date: at(11, 24), note: "Shoes", account: "card")
let withPlanned = items(home(makePlan(weekly, [planned])), weekly)
check(withPlanned.filter { !$0.isPayment }.map(\.operation) == ["planned"] && text(withPlanned) == "4000 UAH", "a recorded operation is in the list and not in the payments")
let huge = FinamiHomeItem(id: "a", title: "", date: now, amount: -Int64.max, currency: "UAH", converted: false, balance: nil, late: false, due: nil, operation: nil, isPayment: true)
check(finamiPaymentTotals([huge, huge]) == nil, "a sum that does not fit is not shown")
check(finamiTotalsText(["USD": 1, "UAH": 2, "EUR": 3]) { "\($0) \($1)" } == "2 UAH + 3 EUR + 1 USD", "hryvnia is first")
check([1, 2, 5, 11, 21, 111].map { finamiAfterPayments($0) } == ["після 1 платежу", "після 2 платежів", "після 5 платежів", "після 11 платежів", "після 21 платежу", "після 111 платежів"], "endings")

// An account that had dollars earlier this month.
let sold = Operation(id: "sold", kind: .expense, amount: 5_000, date: at(11, 10), account: "usd", entryCurrency: "USD")
func history(_ operations: [Operation], _ accounts: [Account], rate: Decimal? = nil) -> FinamiOwnHistory {
    finamiOwnHistory(ledger: FinamiLedgerIndex(operations: operations, accounts: accounts), accounts: accounts, moments: month.ends(calendar: cal), rate: rate)!
}
let gone = history([sold], [card, abroad]), forecast = home(makePlan([], [sold], [card, abroad]))
check(!gone.isComplete && gone.values.last == forecast.opening && forecast.isComplete, "the past can be incomplete when today and the forecast are complete")
check(gone.note == "Залишки за минулі дні не показано: немає курсу для частини коштів.", "and it says so")
let converted = history([sold], [card, abroad], rate: 40)
check(converted.isComplete && converted.converted && converted.note == "Залишки за минулі дні перераховано за поточним курсом." && converted.values.first == 1_200_000, "with a rate, earlier days use the current one")
check(history([], [card, dollars], rate: 40).note == nil && history([], [card]).note == nil, "nothing to explain without other money")

// The fast balance is always the same as the exact one.
struct Numbers {
    var state: UInt64
    mutating func next(_ limit: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(limit))
    }
}
var numbers = Numbers(state: 122), compared = 0, fast = 0
let kinds: [Kind] = [.expense, .income, .transfer]
for round in 0..<200 {
    var first = Account(id: "first", name: "First", opening: Int64(numbers.next(500_000)))
    let second = Account(id: "second", name: "Second", opening: Int64(numbers.next(500_000)))
    if round % 2 == 0 {
        first.reconciliationDate = at(11, 1).addingTimeInterval(Double(numbers.next(40)) * 86_400)
        first.reconciliationNet = Int64(numbers.next(400_000)) - 100_000
    }
    // Every third journal has nothing later than the moments below.
    let length = round % 3 == 0 ? 10 : 45
    let operations = (0..<20).map { index -> Operation in
        let date = at(11, 1).addingTimeInterval(Double(numbers.next(length * 24)) * 3_600), amount = Int64(2 + numbers.next(30_000))
        var operation = Operation(id: "operation\(index)", kind: kinds[numbers.next(3)], amount: amount, date: date, account: numbers.next(2) == 0 ? "first" : "second")
        if operation.kind == .transfer {
            operation.destination = operation.account == "first" ? "second" : "first"
            if index % 2 == 0 {
                operation.groupedBankParts = [FinamiBankPart(key: "a", date: date, amount: 1, note: ""),
                                              FinamiBankPart(key: "b", date: date.addingTimeInterval(Double(numbers.next(9)) * 86_400), amount: amount - 1, note: "")]
            }
        }
        return operation
    }
    let ledger = FinamiLedgerIndex(operations: operations, accounts: [first, second])
    for account in [first, second] {
        for moment in [at(11, 12), at(11, 18, hour: 23), at(11, 30), at(12, 31)] {
            let exact = ledger.balanceAt(account, date: moment)
            precondition(ledger.balanceUntil(account, date: moment) == exact, "round \(round), \(account.id), \(moment)")
            compared += 1
            if exact == ledger.balance(account) { fast += 1 }
        }
    }
}
check(compared == 1_600 && fast > 0 && fast < compared, "1600 balances are the same, with and without later operations")
check(FinamiLedgerIndex(operations: []).balanceUntil(card, date: now) == 1_000_000, "an account without operations")

// Hidden amounts.
func limit(_ spent: Int64, _ planned: Int64) -> FinamiDailyLimit? { FinamiDailyLimit(budget: 100_000, spent: spent, spentToday: 0, planned: planned, now: now, calendar: cal) }
let figures = [limit(10_000, 0), limit(90_000, 20_000), limit(150_000, 0)].map { FinamiBudgetFigure($0)! }
let figureTitles: [String] = figures.map { $0.title }
let figureAmounts: [Int64] = figures.map { $0.amount }
check(figureTitles == ["Лишилося в бюджеті", "Із запланованим не вистачить", "Бюджет перевищено"], "three visible states")
check(figureAmounts == [90_000, 10_000, 50_000], "and their amounts")
let neutral = FinamiBudgetFigure.hidden
check(neutral.title == "Місячний бюджет" && neutral.amount == 0 && neutral.budget == 0 && neutral.fraction == 0 && !figures.contains(neutral), "the hidden one has no amounts and none of their titles")
check(FinamiBudgetFigure(nil) == nil, "no budget")

// Every part has its own identifier, whatever a category is called.
let names = ["rest", "rest|", "left", "remainder|", "Решта", "category|rest"]
func spent(_ name: String, _ amount: Int64) -> Operation { Operation(id: name, kind: .expense, amount: amount, date: now, category: name, account: "card") }
for first in names {
    for second in names where second != first {
        let parts = FinamiMonthParts([spent(first, 9_000), spent(second, 8_000), spent("x", 70), spent("y", 60)]).parts
        let identifiers = parts.map(\.id) + [FinamiMonthParts.remainderID]
        precondition(parts.count == 3 && Set(identifiers).count == 4, "\(first), \(second): \(identifiers)")
    }
}
print("PASS: 30 pairs of difficult names never share an identifier")

// Grouped parts of a similar transfer.
func part(_ key: String, _ amount: Int64, _ date: Date = now) -> FinamiBankPart { FinamiBankPart(key: key, date: date, amount: amount, note: "Part") }
var transfer = Operation(id: "transfer", kind: .transfer, amount: 10_000, date: now, account: "card", destination: "usd")
transfer.groupedBankParts = [part("a", 4_000), part("b", 6_000)]
let seen = FinamiSimilarRecord(transfer)
func changed(_ update: (inout Operation) -> Void) -> Bool {
    var copy = transfer
    update(&copy)
    return FinamiSimilarRecord(copy) != seen
}
check(changed { $0.groupedBankParts = [part("a", 5_000), part("b", 5_000)] }, "40 and 60 are not 50 and 50")
check(changed { $0.groupedBankParts = [part("a", 6_000), part("b", 4_000)] }, "nor 60 and 40")
check(changed { $0.groupedBankParts = [part("a", 4_000, now.addingTimeInterval(60)), part("b", 6_000)] }, "the date of a part matters")
check(changed { $0.groupedBankParts![0].note = "Other" } && changed { $0.groupedBankParts![0].sourceBank = "Bank" }, "so do its note and bank")
check(changed { $0.groupedBankParts![1].originalAmount = 1 } && changed { $0.groupedBankParts![1].originalCurrency = "USD" }, "its original amount and currency")
check(changed { $0.groupedBankParts![1].postingDate = now } && changed { $0.bankPostingDate = now }, "and both posting dates")
check(changed { $0.groupedBankParts!.removeLast() } && changed { $0.groupedBankParts = nil }, "a removed part is a change")
check(!changed { $0.groupedBankParts!.reverse() } && !changed { $0.groupedBankParts![0].importBatch = "batch" }, "their order and import are not")
SWIFT
core="Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift"
swiftc -O -swift-version 5 "$tmp/HomeModels.swift" $core Finora/FinamiQualityCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiPlanningCore.swift Finora/FinamiContractIdentity.swift Finora/FinamiCashFlowCore.swift Finora/FinamiCashPlan.swift Finora/FinamiCashBase.swift Finora/FinamiHomeCore.swift Finora/FinamiSimilarRecord.swift "$tmp/home/main.swift" -o "$tmp/home/test"
"$tmp/home/test"

# The same change stops a real command.
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/CommandModels.swift"
cat > "$tmp/commands/main.swift" <<'SWIFT'
import Foundation
// Every name, date and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
let paid = Date(timeIntervalSinceReferenceDate: Date().timeIntervalSinceReferenceDate.rounded()).addingTimeInterval(-3_600)
var base = Database()
base.accounts += [Account(id: "card", name: "Card", opening: 100_000), Account(id: "box", name: "Box")]
base.obligations = [Obligation(id: "loan", kind: .installment, name: "Phone", target: 30_000, monthly: 10_000, due: paid)]
var transfer = Operation(id: "transfer", kind: .transfer, amount: 10_000, date: paid, account: "card", destination: "box")
func parts(_ first: Int64) -> [FinamiBankPart] {
    [FinamiBankPart(key: "a", date: paid, amount: first, note: ""), FinamiBankPart(key: "b", date: paid, amount: 10_000 - first, note: "")]
}
transfer.groupedBankParts = parts(4_000)
let payment = finamiUpcomingPayments(base).first(where: { $0.id == "loan" })!
let command = FinamiCommand.confirmPayment(FinamiPaymentRequest(payment: payment, mode: .newOperation, paidDate: paid, accountID: "card", kind: .creditRepayment, separate: [FinamiSimilarRecord(transfer)]))
func works(_ operation: Operation) -> Bool {
    var copy = base
    copy.operations = [operation]
    do { try command.apply(to: &copy); return true } catch { return false }
}
check(works(transfer), "an answer about an unchanged grouped transfer is valid")
transfer.groupedBankParts = parts(5_000)
check(!works(transfer), "after its parts change, a new answer is needed")
SWIFT
swiftc -swift-version 5 "$tmp/CommandModels.swift" $core Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/commands/main.swift" -o "$tmp/commands/test"
"$tmp/commands/test"
