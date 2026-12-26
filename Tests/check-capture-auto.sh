#!/usr/bin/env bash
# A + Б (owner, 2026-12-26): a debit is an expense at once; transfers, loans, cash, fees and duplicates still wait for a person.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
# The real reminder and capture settings instead of the short ones of the fixture.
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () throws -> Bool, _ label: String) rethrows { if try !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
let day = Date(timeIntervalSince1970: 1_796_000_000)
var db = Database()
db.accounts = [Account(id: "card", name: "Card", opening: 0), Account(id: "other", name: "Other", opening: 0), Account(id: "usd", name: "USD", opening: 0, currency: "USD")]
db.accounts[0].lastFour = "1234"; db.accounts[1].lastFour = "5678"
db.operations = []; db.expenseCategories = ["Їжа", "Інше", "Без категорії"]
db.capturePreferences = CapturePreferences(walletAuto: true, messageAuto: true)
func message(_ text: String, _ account: String = "card", after: TimeInterval = 0) throws -> CapturedPayment {
    var e = try captureMessage(text, account: account); e.date = day.addingTimeInterval(after); return e
}
func batch(_ events: [CapturedPayment], _ d: Database = db) -> FinamiCaptureBatch {
    var scan = CaptureInbox.Scan(); scan.events = events
    return FinamiCaptureBatch(scan, database: d, auto: true, rate: 40, category: { _, _ in "Без категорії" })
}
func written(_ text: String, _ d: Database = db) throws -> Operation? { try batch([message(text)], d).staged.operations.last }

for text in ["Списання 120.00 грн Картка *1234 Баланс 500.00 грн", "Списано 120,00 UAH TEST SHOP картка *1234", "Оплата 120.00 грн TEST SHOP *1234 Баланс 500.00 грн",
             "TEST SHOP -120.00 грн Картка *1234 Баланс 500.00 грн", "Списання 120.00 грн Магазин: TEST SHOP; Картка *1234"] {
    let o = try written(text)
    check(o?.kind == .expense && o?.amount == 12_000 && o?.category == "Без категорії" && o?.needsCaptureAttention == true, "written at once, and asks for a category: " + text)
}
for text in ["Списання переказ 120.00 грн Картка *1234", "Списання 120.00 грн погашення кредиту Картка *1234", "Зняття готівки 120.00 грн Картка *1234 Баланс 500.00 грн",
             "Списано комісію 5.00 грн Картка *1234", "Списання 120.00 грн буде завтра Картка *1234", "Списання 120.00 грн не виконано Картка *1234", "Зарахування 120.00 грн Картка *1234",
             "Списання +120.00 грн Картка *1234", "Операція 120.00 грн Картка *1234 Баланс 500.00 грн", "Списання 120.00 грн (3.00 EUR) Картка *1234", "Авторизація списання 120.00 грн Картка *1234"] {
    let result = try? message(text)
    check(result.map { batch([$0]).staged.operations.isEmpty } ?? true, "waits for a person: " + text)
}
var off = db; off.capturePreferences = .init()
try check(try written("Списання 120.00 грн Картка *1234", off) == nil, "nothing is written while the switch is off")
var older = try message("Списання 120.00 грн Картка *1234"); older.plainDebit = nil
check(batch([older]).pending.count == 1, "an event queued by an older build waits")
let dollars = try message("Списання 120.00 USD Картка *1234", "usd")
check(batch([dollars]).pending.count == 1, "another currency waits")
let twice = try [message("Списання 120.00 грн TEST SHOP Картка *1234"), message("Списання 120.00 грн TEST SHOP Картка *1234 Баланс 300.00 грн", after: 60)]
check(batch(twice).accepted.count == 1 && batch(twice).pending.count == 1, "a possible duplicate waits")

// The name of a shop between the sum and the card.
try check(try message("Списання 120.00 грн TEST SHOP Картка *1234").merchant == "TEST SHOP", "a short name after the sum is the shop")
try check(try message("Списання 120.00 грн Картка *1234 Баланс 500.00 грн").shopUnknown == true, "a text without a shop says so")
try check(try message("Списання 120.00 грн 4111 1111 1111 1111 TEST").merchant.contains("4111") == false, "a long number is never kept as a name")

try check(message("Купівля 120.00 UAH Кешбек: 1.20UAH TEST SHOP 01-12-2026 18:50 Картка *1234").merchant == "TEST SHOP", "the cashback is not a part of the name")
try check(message("Купівля 120.00 UAH TEST SHOP 01-12-2026 18:50 Картка *1234").merchant == "TEST SHOP", "the usual text is read as before")

// Two equal answers.
func answered(_ times: Int, _ text: String, kind: Kind = .expense, category: String = "Їжа") throws -> Database {
    var d = db
    for n in 0..<times {
        var e = try message(text, after: TimeInterval(-90_000 * (n + 1))); e.messageFingerprint = nil
        guard var o = FinamiCaptureBatch.operation(e, kind: kind, in: d, rate: nil, category: { _, _ in category }) else { exit(1) }
        o.date = e.date
        try FinamiCaptureAnswer(event: e, operation: o, remember: true).apply(to: &d)
    }
    return d
}
let shop = "Списання 120.00 грн TEST SHOP Картка *1234", plain = "Списання 120.00 грн Картка *1234 Баланс 500.00 грн"
try check(try written(shop, answered(1, shop))?.category == "Без категорії", "one answer is only a suggestion")
try check(try written(shop, answered(2, shop))?.category == "Їжа", "after two equal answers the category is written by itself")
try check(try written(plain, answered(3, plain))?.category == "Без категорії", "a text without a shop never carries a category to the next one")
let moved = try answered(2, shop, kind: .movementOut, category: "Без категорії")
try check(try batch([message(shop)], moved).pending.count == 1, "words answered as a transfer are not an expense")

// The same sum on another own account.
let debit = try message(plain), credit = try message("Зарахування 120.00 грн Картка *5678", "other", after: 120)
let first = batch([debit, credit])
check(first.accepted.map(\.id) == [debit.id] && first.pending.map(\.id) == [credit.id], "the debit is written and the credit waits")
let leg = first.staged.operations[0]
check(FinamiCaptureBatch.ownTransferLegs(credit, in: first.staged) == [leg], "the credit finds the debit")
var joined = first.staged
try FinamiCaptureAnswer(event: credit, operation: nil, ownTransfer: leg).apply(to: &joined)
let one = joined.operations[0]
check(joined.operations.count == 1 && one.id == leg.id && one.kind == .transfer && one.account == "card" && one.destination == "other" && one.amount == 12_000 && one.expenseValue == 0, "two records become one transfer without an expense")
check(batch([debit, credit], joined).finished.count == 2 && batch([debit, credit], joined).staged.operations.count == 1, "neither message returns")
do { var again = joined; try FinamiCaptureAnswer(event: credit, operation: nil, ownTransfer: leg).apply(to: &again); print("FAIL: twice"); exit(1) } catch { print("PASS: the answer cannot be given twice") }
var received = db
guard let income = FinamiCaptureBatch.operation(credit, kind: .unclassifiedCredit, in: db, rate: nil, category: { _, _ in "" }) else { exit(1) }
try FinamiCaptureAnswer(event: credit, operation: income).apply(to: &received)
check(batch([debit], received).pending.count == 1, "a debit after the recorded credit is a question, not an expense")
try FinamiCaptureAnswer(event: debit, operation: nil, ownTransfer: received.operations[0]).apply(to: &received)
check(received.operations.count == 1 && received.operations[0].account == "card" && received.operations[0].destination == "other" && received.operations[0].date == debit.date, "the direction is right the other way round too")
func legs(_ change: (inout Database) -> Void) -> Int { var d = first.staged; change(&d); return FinamiCaptureBatch.ownTransferLegs(credit, in: d).count }
check(legs { $0.operations[0].date = day.addingTimeInterval(-3_600) } == 0 && legs { $0.operations[0].amount = 12_001 } == 0 && legs { $0.operations[0].account = "other" } == 0 && legs { $0.operations[0].bankKey = "row" } == 0, "another time, sum, account or a statement row does not match")
check(legs { $0.paidRecords = [FinamiPaidRecord(paymentID: "p", scheduledDate: day, paidDate: day, amount: 12_000, currency: "UAH", accountID: "card", operationID: leg.id)] } == 0, "a linked payment is never turned into a transfer")

// «Перевірка платежу»: the same operation may have any type, not only an expense.
func canLink(_ kind: Kind, _ e: CapturedPayment, _ change: (inout Operation) -> Void = { _ in }) -> Bool {
    var o = Operation(id: "saved", kind: kind, amount: 12_000, date: day, note: "x", account: "card"); change(&o); return FinamiCaptureAnswer.canMatch(e, to: o)
}
check(canLink(.unclassifiedDebit, debit) && canLink(.movementOut, debit) && canLink(.expense, debit) && !canLink(.income, debit), "a debit is linked to any recorded debit")
check(canLink(.unclassifiedCredit, credit) { $0.account = "other" } && canLink(.transfer, credit) { $0.destination = "other" } && !canLink(.transfer, credit) { $0.destination = "card" }, "a credit is linked to a credit or to the other side of a transfer")
var known = db; known.operations = [Operation(id: "saved", kind: .unclassifiedDebit, amount: 12_000, date: day, note: "Bank message", account: "card")]
known.operations[0].captureSource = "Bank message"
try FinamiCaptureAnswer(event: debit, operation: nil, matched: known.operations[0]).apply(to: &known)
check(known.operations.count == 1 && known.operations[0].amount == 12_000 && known.operations[0].matchedCaptureSources?[debit.id] != nil, "the repeat adds no second debit")

// A taxi blocks the money, takes it for the ride once more and gives the first sum back.
let ride = try message("Списання 193.00 грн TEST TAXI Картка *1234")
let taxi = batch([ride]).staged
func charges(_ e: CapturedPayment, _ change: (inout Database) -> Void = { _ in }) -> Int { var d = taxi; change(&d); return FinamiCaptureBatch.cancelledCharges(e, in: d).count }
for text in ["Оплату 193.00 грн TEST TAXI скасовано Картка *1234", "Скасування 193.00 грн Картка *1234 Баланс 500.00 грн", "Оплату 193.00 грн скасовано. Якщо це не ви, зателефонуйте Картка *1234"] {
    let back = try message(text, after: 1_200)
    let result = batch([back], taxi)
    check(back.cancelled == true && result.pending.count == 1 && result.staged.operations == taxi.operations && FinamiCaptureBatch.cancelledCharges(back, in: taxi) == taxi.operations, "a question, nothing is removed by itself: " + text)
    var d = taxi
    try FinamiCaptureAnswer(event: back, operation: nil, cancelledCharge: taxi.operations[0]).apply(to: &d)
    check(d.operations.isEmpty && batch([ride, back], d).finished.count == 2, "the debit is gone and neither message returns")
    try FinamiCommand.returnInbox(FinamiReturnedInbox(events: [back], saved: [FinamiRemovedOperation(operation: taxi.operations[0], place: 0)], in: taxi)).apply(to: &d)
    check(d.operations == taxi.operations && batch([back], d).pending.count == 1 && charges(back) == 1, "«Повернути» gives back the debit and the message")
}
let cancel = try message("Оплату 193.00 грн TEST TAXI скасовано Картка *1234", after: 1_200)
check(finamiCaptureReasons(cancel, state: .init(), now: cancel.date) == ["Скасовано. Чекає на списання"] && finamiCaptureReasons(cancel, state: .init(), now: cancel.date.addingTimeInterval(8 * 86_400)) == ["Без збігу: списання не знайдено"], "an early cancellation waits a week, then says so and stays")
check(batch([cancel]).pending.count == 1 && batch([cancel]).staged.operations.isEmpty, "a cancellation is never a payment")
check([Kind.income, .refund, .unclassifiedCredit].allSatisfy { FinamiCaptureBatch.operation(cancel, kind: $0, in: db, rate: nil, category: { _, _ in "" }) == nil }, "and can never be written as one")
var away = taxi; var other = taxi.operations[0]; other.id = "away"; other.account = "other"; away.operations.append(other)
check(FinamiCaptureBatch.ownTransferLegs(cancel, in: away).isEmpty && !FinamiCaptureAnswer.canMatch(cancel, to: other), "nor become a transfer or a repeat of another record")
for answer in [FinamiCaptureAnswer(event: cancel, operation: nil, ownTransfer: other), FinamiCaptureAnswer(event: cancel, operation: other)] {
    var d = away; check((try? answer.apply(to: &d)) == nil && d.operations == away.operations, "the command refuses it too")
}
let earlyCancel = try message("Оплату 193.00 грн TEST TAXI скасовано Картка *1234", after: -300)
check(charges(earlyCancel) == 1 && charges(cancel) { $0.operations[0].date = day.addingTimeInterval(-6 * 86_400) } == 1 && charges(cancel) { $0.operations[0].date = day.addingTimeInterval(-8 * 86_400) } == 0 && charges(cancel) { $0.operations[0].date = day.addingTimeInterval(2 * 86_400) } == 0, "a debit that came later is found, a distant one is not")
check(charges(cancel) { $0.operations[0].bankKey = "row" } == 0 && charges(cancel) { $0.operations[0].amount = 1 } == 0 && charges(cancel) { $0.operations[0].account = "other" } == 0 && charges(cancel) { $0.operations[0].captureSource = nil } == 0, "a debit of a statement, another sum, another account or a typed record is never offered")
check(finamiShopsDiffer("FIRST SHOP", "OTHER SHOP") && !finamiShopsDiffer("TEST TAXI", "TEST TAXI KYIV") && !finamiShopsDiffer("", "TEST TAXI"), "another shop is compared by a person")
try check(message("Оплату 193.00 грн FIRST SHOP скасовано Картка *1234").merchant == "FIRST SHOP" && cancel.merchant == "TEST TAXI", "the shop of a cancellation is known")
for text in ["Зарплата 193.00 грн Картка *1234", "Зарахування переказ від Іван Тестовий 193.00 грн Картка *1234", "Зарахування 193.00 грн Картка *1234"] {
    let e = try message(text, after: 900)
    check(charges(e) == 0 && FinamiCaptureBatch.returnedPurchases(e, in: taxi).isEmpty, "money received is not a cancellation: " + text)
}
for text in ["Оплату 193.00 грн не скасовано Картка *1234", "Скасування 193.00 грн неможливе Картка *1234", "Оплату 193.00 грн буде скасовано Картка *1234", "Запит на скасування 193.00 грн Картка *1234"] {
    check((try? message(text))?.cancelled != true, "not cancelled: " + text)
}
// The return of a real purchase keeps both records.
let fullReturn = try message("Повернення 193.00 грн TEST TAXI Картка *1234", after: 900)
check(FinamiCaptureBatch.returnedPurchases(fullReturn, in: taxi) == taxi.operations && charges(fullReturn) == 0 && FinamiCaptureBatch.ownTransferLegs(fullReturn, in: away).isEmpty, "a return offers its purchase and removes nothing")
var returned = taxi
try FinamiCommand.refundPurchase(fullReturn, taxi.operations[0]).apply(to: &returned)
check(returned.operations.count == 2 && returned.operations[1].kind == .refund && returned.operations[1].refundOriginalID == taxi.operations[0].id && returned.operations.reduce(0) { $0 + $1.expenseValue } == 0 && returned.operations.reduce(0) { $0 + $1.signedNative } == 0, "the purchase costs nothing and there is no income")
let secondReturn = try message("Повернення 193.00 грн TEST TAXI Картка *1234", after: 1_800)
check(FinamiCaptureBatch.returnedPurchases(secondReturn, in: returned).isEmpty && (try? FinamiCommand.refundPurchase(secondReturn, taxi.operations[0]).apply(to: &returned)) == nil && returned.operations.count == 2, "a second full return is refused")
let partReturn = try message("Повернення 40.00 грн TEST TAXI Картка *1234", after: 900)
var partly = taxi; try FinamiCommand.refundPurchase(partReturn, taxi.operations[0]).apply(to: &partly)
check(partly.operations.reduce(0) { $0 + $1.expenseValue } == 15_300, "a partial return lowers the purchase by its sum")
// Holds and later debits wait.
for word in ["холд", "у холді", "резервування", "тимчасове блокування", "зарезервовано", "тимчасово заблоковано", "попередня авторизація", "преавторизація", "через 2 дні", "планується", "на опрацюванні", "hold", "preauth", "reserved"] {
    for start in ["Списання", "Оплата"] { try check(try written("\(start) 120.00 грн \(word) Картка *1234") == nil, "waits: \(start) \(word)") }
}
// A later debit, a request and a frozen sum are not finished payments (ChatGPT, 2026-12-26).
for text in ["Наступного місяця списання 193.00 грн Картка *1234", "Списання 193.00 грн наступного місяця Картка *1234", "Списання 193.00 грн. наступного місяця Картка *1234", "Майбутнє списання 193.00 грн Картка *1234",
             "Майбутня оплата 193.00 грн TEST SHOP Картка *1234", "Запит на списання 193.00 грн Картка *1234", "Списання 193.00 грн заморожено Картка *1234", "Списання 193.00 грн скасується автоматично Картка *1234",
             "Майбутня оплата 193.00 грн; Магазин: TEST SHOP", "Запит на оплату 193.00 грн; Магазин: TEST SHOP"] {
    check((try? written(text)) ?? nil == nil, "waits: " + text)
}
for text in ["Списання 193.00 грн TEST SHOP Картка *1234. Наступний платіж 05.01.2027", "Оплата 193.00 грн TEST SHOP Картка *1234. Майбутні платежі дивись у застосунку"] {
    try check(try written(text)?.amount == 19_300, "a sentence about the next payment does not stop this one: " + text)
}
// What was cancelled: the operation, or only a subscription or the way to do it.
for text in ["Оплата 193.00 грн TEST SHOP Картка *1234. Скасовано підписку", "Списання 193.00 грн Картка *1234. Підписку скасовано", "Списання 193.00 грн Картка *1234. Вашу підписку TEST було скасовано",
             "Списання 193.00 грн Картка *1234. Для скасування зверніться до банку", "Списання 193.00 грн Картка *1234. Щоб скасувати, зателефонуйте"] {
    let e = try message(text)
    check(e.cancelled != true && !e.incoming && e.minor == 19_300, "a real payment, not a cancellation: " + text)
}
try check(try written("Списання 193.00 грн Картка *1234. Для скасування зверніться до банку")?.amount == 19_300, "advice of the bank does not stop the payment")
try check(try written("Списання 193.00 грн Картка *1234. Підписку скасовано") == nil, "a cancelled subscription beside a payment is left to a person")
for text in ["Оплату підписки 193.00 грн скасовано Картка *1234", "Оплату підписки скасовано 193.00 грн Картка *1234", "Скасовано оплату підписки 193.00 грн Картка *1234", "Оплату 193.00 грн TEST SHOP скасовано Картка *1234. Для повторної оплати відкрийте застосунок"] {
    try check(try message(text).cancelled == true, "the operation itself is cancelled: " + text)
}
// The card is bound to the account that received the money, not to the other side of the transfer.
var wallet = db
var walletMove = Operation(id: "moved", kind: .transfer, amount: 19_300, date: day, category: "Переказ", note: "TEST", account: "card"); walletMove.destination = "other"
wallet.operations = [walletMove]
var receipt = try message("Зарахування 193.00 грн", "other"); receipt.walletKey = "wallet:test"
try FinamiCaptureAnswer(event: receipt, operation: nil, bindCard: true, matched: walletMove).apply(to: &wallet)
check(wallet.capturePreferences?.walletBindings?["wallet:test"] == "other" && wallet.operations.count == 1, "the card belongs to the account of the event")
// A name that may be a person teaches nothing.
var people = db
people.operations = [1.0, 2].map { n in var o = Operation(id: "p\(n)", kind: .expense, amount: 100, date: day.addingTimeInterval(-n * 86_400), category: "Їжа", note: "Іван Тестовий", account: "card"); o.captureSource = "Bank message"; return o }
let person = try message("Списання 120.00 грн Іван Тестовий Картка *1234")
check(person.shopGuessed == true && batch([person], people).staged.operations.last?.category == "Без категорії", "a person's name never sets a category by itself")
try check(message("Списання 120.00 грн TEST SHOP Картка *1234").shopGuessed == nil && message("Списання 120.00 грн Ромашка Картка *1234").shopGuessed == nil, "a shop is still a shop")
for text in ["Оплату 193.00 грн відхилено, скасовано Картка *1234", "Код 1234 для скасування 193.00 грн", "Недостатньо коштів, оплату 193.00 грн скасовано"] {
    check((try? message(text)) == nil, "still refused: " + text)
}

// К3: the button «Обрати категорію».
var list = db; list.operations = [Operation(id: "open", kind: .expense, amount: 100, date: day, category: "Без категорії", note: "TEST", account: "card"), Operation(id: "typed", kind: .expense, amount: 100, date: day, category: "Без категорії", note: "TEST", account: "card")]
list.operations[0].captureSource = "Bank message"
check(finamiOpenCategories(list.operations, in: list) == ["open"], "only a record written by the app asks for a category")
let choice = FinamiBulkChange.category("Їжа", kind: .expense, [list.operations[0]], in: list)
try FinamiCommand.changeOperations(before: choice.before, after: choice.after).apply(to: &list)
check(list.operations[0].category == "Їжа" && list.operations[0].amount == 100 && finamiOpenCategories(list.operations, in: list).isEmpty, "the button leaves after the choice")
list.operations[0].category = "Без категорії"
list.paidRecords = [FinamiPaidRecord(paymentID: "p", scheduledDate: day, paidDate: day, amount: 100, currency: "UAH", accountID: "card", operationID: "open")]
check(finamiOpenCategories(list.operations, in: list).isEmpty, "a record of a payment is changed in its own window")

// «Перевірка операцій»: two records of one payment.
func shopOperation(_ id: String, _ category: String = "Без категорії") -> Operation { Operation(id: id, kind: .expense, amount: 12_000, date: day, category: category, note: "TEST SHOP", account: "card") }
var pair = db, typed = shopOperation("typed", "Їжа"), notice = shopOperation("notice")
typed.tags = ["one"]; typed.receiptID = "receipt-1"; notice.captureSource = "Bank message"
pair.operations = [shopOperation("before"), typed, notice, shopOperation("after")]
guard let plan = FinamiMergedRepeat(typed, notice, in: pair) else { print("FAIL: no plan"); exit(1) }
var merged = pair; try FinamiCommand.mergeRepeat(typed, notice).apply(to: &merged)
check(merged.operations.map(\.id) == ["before", "notice", "after"] && merged.operations[1].category == "Їжа" && merged.operations[1].tags == ["one"] && merged.operations[1].receiptID == "receipt-1" && merged.operations[1].amount == 12_000, "one record stays with the category, tags and receipt of both")
var again = merged
try FinamiCommand.splitRepeat(merged: plan.merged, kept: plan.kept, dropped: FinamiRemovedOperation(operation: plan.dropped, place: 1)).apply(to: &again)
check(again.operations == pair.operations, "«Повернути» gives both back in their places")
check(!FinamiMergedRepeat.differ(typed, notice), "nothing to choose when only one record has a category and a receipt")
var rival = notice; rival.category = "Транспорт"; rival.receiptID = "receipt-2"; rival.note = "OTHER NAME"
check(FinamiMergedRepeat.differ(typed, rival), "two categories, receipts or names are chosen by a person")
for wanted in [typed, rival] {
    var d = pair; d.operations[2] = rival
    let start = d.operations
    guard let choice = FinamiMergedRepeat(typed, rival, prefer: wanted.id, in: d) else { print("FAIL: no choice"); exit(1) }
    try FinamiCommand.mergeRepeat(typed, rival, prefer: wanted.id).apply(to: &d)
    check(d.operations.count == 3 && d.operations[1].id == "notice" && d.operations[1].category == wanted.category && d.operations[1].receiptID == wanted.receiptID && d.operations[1].note == wanted.note, "the chosen record gives its category, receipt and name: " + wanted.id)
    try FinamiCommand.splitRepeat(merged: choice.merged, kept: choice.kept, dropped: FinamiRemovedOperation(operation: choice.dropped, place: 1)).apply(to: &d)
    check(d.operations == start, "both receipts and categories return")
}
var unnamed = notice; unnamed.note = "Bank message"
var namedPair = pair; namedPair.operations[2] = unnamed
check(FinamiMergedRepeat(typed, unnamed, in: namedPair)?.merged.note == "TEST SHOP", "a real name replaces the general one")
var twoLegs = db, leg1 = Operation(id: "leg1", kind: .movementOut, amount: 5_000, date: day, category: "", note: "Переказ", account: "other"), leg2 = Operation(id: "leg2", kind: .movementOut, amount: 5_000, date: day.addingTimeInterval(60), category: "", note: "TEST SHOP", account: "other")
leg1.captureSource = "Bank message"; leg2.captureSource = "Bank message"; twoLegs.operations = [leg1, leg2]
let incomingLeg = try message("Зарахування 50.00 грн Картка *1234", after: 60)
check(Set(FinamiCaptureBatch.ownTransferLegs(incomingLeg, in: twoLegs).map(\.id)) == ["leg1", "leg2"], "every record that fits is shown")
var a = typed, b = notice; a.bankKey = "row-1"; b.bankKey = "row-2"
check(FinamiMergedRepeat(a, b, in: pair) == nil, "two rows of the bank are two operations")
b.bankKey = nil
check(FinamiMergedRepeat(a, b, in: pair)?.kept.id == "typed", "the record from a statement stays")
var paid = pair; paid.paidRecords = [FinamiPaidRecord(paymentID: "p", scheduledDate: day, paidDate: day, amount: 12_000, currency: "UAH", accountID: "card", operationID: "typed")]
check(FinamiMergedRepeat(typed, notice, in: paid)?.kept.id == "typed", "the record of a payment stays")
var stale = pair; stale.operations[1].note = "Edited"
do { try FinamiCommand.mergeRepeat(typed, notice).apply(to: &stale); print("FAIL: stale"); exit(1) } catch { print("PASS: a record changed meanwhile is not removed") }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
