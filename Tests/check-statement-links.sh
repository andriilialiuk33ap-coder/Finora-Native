#!/usr/bin/env bash
# Step B (2026-12-09, owner-approved mockup): a transfer between own accounts found across two statements, and an
# installment payment found for a known contract. All data is invented. Nothing is joined or linked without a tap;
# these checks cover the pure suggestions and the operation the owner's tap produces.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; echo 'struct PersonalReminder: Codable {}'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift Finora/Domain/PaymentModels.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition:@autoclosure ()->Bool,_ label:String){precondition(condition(),label);print("PASS: "+label)}

check(finamiCardMasks(in: "Переказ коштів на картку ***4821") == ["4821"], "a card number after asterisks")
check(["5168****1234", "516812******1234", "••1234", "•• 1234", "5168 •••• 1234"].allSatisfy { finamiCardMasks(in: $0) == ["1234"] }, "a mask next to the first digits, and dots")
check(finamiCardMasks(in: "2*1234") == [] && finamiCardMasks(in: "5168****12345") == [], "a product of numbers or a longer number is no card")
check(finamiCardMasks(in: "TEST SHOP 123456") == [] && finamiCardMasks(in: "a*12345") == [], "no card in ordinary digits")

let first = Account(id: "first", name: "Перша", accountType: "debit", bankName: "ПУМБ", lastFour: "1111")
let second = Account(id: "second", name: "Друга", accountType: "debit", bankName: "ПриватБанк", lastFour: "4821")
let third = Account(id: "third", name: "Третя", accountType: "debit", bankName: "ОТП", lastFour: "7777")
let accounts = [first, second, third]
let t0 = bankDate("2026-11-16 10:12:00")!
func row(_ signed: Int64, _ note: String, at date: Date = t0, fee: Int64 = 0, source: String = "ПУМБ") -> BankRow {
    BankRow(source: source, date: date, signed: signed, note: note, original: abs(signed), currency: "UAH", fee: fee)
}
// The other statement was imported earlier: an unclassified credit on the second account, a minute later.
var credit = Operation(kind: .unclassifiedCredit, amount: 60000, date: t0.addingTimeInterval(60), note: "Зарахування з картки ПУМБ", account: "second")
credit.bankKey = "ПриватБанк|credit"; credit.sourceBank = "ПриватБанк"; credit.importBatch = "old"
let outgoing = row(-60000, "Переказ коштів на картку ***4821")
let kinds: [String: Kind] = [outgoing.id: .unclassifiedDebit]
let found = finamiTransferSuggestions(rows: [outgoing], kinds: kinds, account: "first", accounts: accounts, operations: [credit], records: [])
check(found[outgoing.id] == FinamiTransferSuggestion(otherAccount: "second", counterpart: credit.id, cardMatched: true), "the recorded credit on the named card is the pair")

var base = Operation(kind: .unclassifiedDebit, amount: 60000, date: outgoing.date, note: outgoing.note, account: "first")
base.bankKey = outgoing.key; base.importBatch = "new"; base.sourceBank = "ПУМБ"
let joined = finamiStatementTransfer(base: base, row: outgoing, account: "first", otherAccount: "second", counterpart: credit)!
check(joined.id == credit.id && joined.kind == .transfer && joined.account == "first" && joined.destination == "second", "one transfer from the first to the second account, keeping the recorded id")
check(joined.bankKey == outgoing.key && joined.destinationBankKey == credit.bankKey, "both bank keys are kept, so neither statement imports it again")
check(joined.amount == 60000 && joined.sourceMinor == 60000 && joined.destinationMinor == 60000 && joined.mergedImportBatches == ["new", "old"], "amounts and both import batches")
let before = FinamiLedgerIndex(operations: [credit, base], accounts: accounts)
let after = FinamiLedgerIndex(operations: [joined], accounts: accounts)
check(before.balance(first) == after.balance(first) && before.balance(second) == after.balance(second), "balances do not change")
check(joined.expenseValue == 0 && joined.incomeValue == 0, "the transfer is neither spending nor income")

// The same pair from the other side: the incoming row joins the recorded debit.
var debit = Operation(kind: .unclassifiedDebit, amount: 60000, date: t0, note: "Переказ коштів на картку ***4821", account: "first")
debit.bankKey = "ПУМБ|debit"; debit.importBatch = "old"
let incoming = row(60000, "Зарахування з картки ПУМБ", at: t0.addingTimeInterval(60), source: "ПриватБанк")
let back = finamiTransferSuggestions(rows: [incoming], kinds: [incoming.id: .unclassifiedCredit], account: "second", accounts: accounts, operations: [debit], records: [])
check(back[incoming.id]?.counterpart == debit.id && back[incoming.id]?.cardMatched == true, "the card in the recorded debit names this account")
var creditBase = Operation(kind: .unclassifiedCredit, amount: 60000, date: incoming.date, note: incoming.note, account: "second"); creditBase.bankKey = incoming.key
let reverse = finamiStatementTransfer(base: creditBase, row: incoming, account: "second", otherAccount: "first", counterpart: debit)!
check(reverse.id == debit.id && reverse.account == "first" && reverse.destination == "second" && reverse.bankKey == debit.bankKey && reverse.destinationBankKey == incoming.key, "incoming side: the recorded debit becomes the transfer")

// Not offered: a fee, a different amount, too far apart, a linked payment, the same direction.
check(finamiTransferSuggestions(rows: [row(-60000, "на картку ***4821", fee: 1836)], kinds: [:], account: "first", accounts: accounts, operations: [credit], records: []).isEmpty, "rows without a kind are left alone")
let feeRow = row(-60000, "на картку ***4821", fee: 1836)
check(finamiTransferSuggestions(rows: [feeRow], kinds: [feeRow.id: .unclassifiedDebit], account: "first", accounts: accounts, operations: [credit], records: []).isEmpty, "a fee is never guessed")
let otherAmount = row(-59900, "на картку ***4821")
check(finamiTransferSuggestions(rows: [otherAmount], kinds: [otherAmount.id: .unclassifiedDebit], account: "first", accounts: accounts, operations: [credit], records: [])[otherAmount.id]?.counterpart == nil, "another amount is not the pair")
let late = row(-60000, "на картку ***4821", at: t0.addingTimeInterval(3 * 86400))
check(finamiTransferSuggestions(rows: [late], kinds: [late.id: .unclassifiedDebit], account: "first", accounts: accounts, operations: [credit], records: [])[late.id]?.counterpart == nil, "three days apart is not the pair")
let record = FinamiPaidRecord(paymentID: "x", scheduledDate: t0, paidDate: t0, amount: 60000, currency: "UAH", accountID: "second", operationID: credit.id)
check(finamiTransferSuggestions(rows: [outgoing], kinds: kinds, account: "first", accounts: accounts, operations: [credit], records: [record])[outgoing.id]?.counterpart == nil, "an operation linked to a payment is never changed")
check(finamiStatementTransfer(base: base, row: outgoing, account: "first", otherAccount: "second", counterpart: debit) == nil, "two debits never become a transfer")

// The card names an own account whose statement is missing: a transfer with one bank key for now.
let pending = finamiTransferSuggestions(rows: [outgoing], kinds: kinds, account: "first", accounts: accounts, operations: [], records: [])
check(pending[outgoing.id] == FinamiTransferSuggestion(otherAccount: "second", counterpart: nil, cardMatched: true), "pending transfer to the named card")
let half = finamiStatementTransfer(base: base, row: outgoing, account: "first", otherAccount: "second", counterpart: nil)!
check(half.id == base.id && half.kind == .transfer && half.destination == "second" && half.bankKey == outgoing.key && half.destinationBankKey == nil, "the other key comes with the other statement")
let laterIndex = FinamiStatementMatchIndex(operations: [half], account: "second")
check(laterIndex.candidates(row(60000, "Зарахування", at: t0.addingTimeInterval(120), source: "ПриватБанк")).map(\.id) == [half.id], "the second statement offers to link its row to this transfer")
let halfIn = finamiStatementTransfer(base: creditBase, row: incoming, account: "second", otherAccount: "first", counterpart: nil)!
check(halfIn.account == "first" && halfIn.destination == "second" && halfIn.bankKey == nil && halfIn.destinationBankKey == incoming.key, "incoming pending: the leg of this statement is the destination")
// Without a card number, only a single candidate is offered.
let plain = row(-60000, "Переказ між рахунками")
var credit2 = credit; credit2.id = "credit2"; credit2.account = "third"; credit2.bankKey = "ОТП|credit2"
check(finamiTransferSuggestions(rows: [plain], kinds: [plain.id: .unclassifiedDebit], account: "first", accounts: accounts, operations: [credit], records: [])[plain.id]?.cardMatched == false, "a single candidate without a card")
check(finamiTransferSuggestions(rows: [plain], kinds: [plain.id: .unclassifiedDebit], account: "first", accounts: accounts, operations: [credit, credit2], records: []).isEmpty, "two candidates without a card: nothing is offered")

// MARK: installments
let due = bankDate("2026-12-05")!
var laptop = Obligation(kind: .installment, name: "Ноутбук", target: 400000, paid: 120000, monthly: 40000, due: due)
let payment = row(-40000, "Оплата частинами · Щомісячний платіж", at: bankDate("2026-12-05 09:00:00")!, source: "ПриватБанк")
check(finamiInstallmentCandidates(row: payment, kind: .creditRepayment, obligations: [laptop], records: []).map(\.id) == [laptop.id], "the planned amount finds the contract")
check(finamiInstallmentMode(laptop, amount: 40000, date: payment.date, tracked: 0) == .current, "a payment near the due date moves the schedule")
check(finamiInstallmentMode(laptop, amount: 40000, date: bankDate("2026-09-05 09:00:00")!, tracked: 0) == .historical, "an old payment is history only")
check(finamiInstallmentMode(laptop, amount: 40000, date: bankDate("2026-09-05 09:00:00")!, tracked: 120000) == nil, "history cannot exceed what was paid")
check(finamiInstallmentCandidates(row: payment, kind: .expense, obligations: [laptop], records: []).isEmpty, "only credit repayments")
check(finamiInstallmentCandidates(row: row(-41000, "Оплата частинами", at: payment.date), kind: .creditRepayment, obligations: [laptop], records: []).isEmpty, "another amount without contract digits is not guessed")
laptop.creditContractSuffix = "1234"; laptop.creditBank = "privat"
var contractRow = row(-41000, "Оплата частинами", at: payment.date, source: "ПриватБанк"); contractRow.creditContractSuffix = "1234"
check(finamiInstallmentCandidates(row: contractRow, kind: .creditRepayment, obligations: [laptop], records: []).map(\.id) == [laptop.id], "the same contract digits find it with another amount")
contractRow.creditContractSuffix = "9999"
check(finamiInstallmentCandidates(row: contractRow, kind: .creditRepayment, obligations: [laptop], records: []).isEmpty, "other contract digits never match")
var scheduled = laptop; scheduled.confirmedSchedule = [FinamiScheduleRow(date: due, amount: 40000)]
check(finamiInstallmentMode(scheduled, amount: 50000, date: payment.date, tracked: 0) == nil, "a confirmed bank schedule takes no unplanned part payment")

// A new contract from one payment: the payment is its history.
let otp = row(-30000, "Розстрочка (регулярний платіж)", at: bankDate("2026-12-03 10:00:00")!, source: "ОТП")
let made = finamiInstallmentFromPayment(name: " Техніка ", amount: 30000, date: otp.date, total: 10, paidCount: 4, row: otp)!
check(made.kind == .installment && made.name == "Техніка" && made.target == 300000 && made.paid == 120000 && made.monthly == 30000, "amounts of the new contract")
let next = Calendar.current.dateComponents([.month, .day], from: made.due)
check(next.month == 1 && next.day == 3, "next payment a month later, the same day")
check(finamiInstallmentFromPayment(name: "", amount: 30000, date: otp.date, total: 10, paidCount: 1, row: otp) == nil, "a name is required")
check(finamiInstallmentFromPayment(name: "X", amount: 30000, date: otp.date, total: 2, paidCount: 3, row: otp) == nil, "paid cannot exceed the count")
check(finamiInstallmentFromPayment(name: "X", amount: 900_000_000_000, date: otp.date, total: 600, paidCount: 1, row: otp) == nil, "no overflow")
print("PASS: statement transfers and installment payments")
SWIFT
# The rule that moves a contract to its next payment; the rest of that file needs the whole database.
{ echo 'import Foundation'; sed -n '/^func finamiTermCount(/,/^}/p;/^func finamiTermMonthly(/,/^}/p;/^extension Obligation {/,/^}/p;/^func finamiAdvanceObligation(/,/^}/p;/^func finamiApplyInstallment(/,/^}/p' Finora/FinamiPaymentCore.swift | tr -d '\r'; } > "$tmp/Apply.swift"
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/FinamiRecurrence.swift Finora/FinamiContractIdentity.swift Finora/FinamiStatementMatch.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiStatementLinks.swift Finora/FinamiSimilarRecord.swift "$tmp/Apply.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
