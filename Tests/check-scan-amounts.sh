#!/usr/bin/env bash
# Review 25.12, No. 14-18: one record is always chosen, sums with any separators, digits of a shop, one index of the journal.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every shop and amount is invented.
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
func sum(_ text: String) -> ScanMoney? { FinamiScanParser.money(text) }
func uah(_ minor: Int64, _ signed: Bool = false) -> ScanMoney { ScanMoney(minor: minor, currency: "UAH", signed: signed) }
func usd(_ minor: Int64, _ signed: Bool = false) -> ScanMoney { ScanMoney(minor: minor, currency: "USD", signed: signed) }

// No. 15: thousands.
for text in ["1 234,50 ₴", "1\u{00A0}234,50 ₴", "1\u{202F}234.50 грн", "1'234,50 ₴", "1’234.50 ₴", "1.234,50 ₴", "1,234.50 ₴", "₴1,234.50", "1234,5 ₴", "1234,50UAH"] {
    check(sum(text) == uah(123_450), "one sum in every way of writing it: " + text)
}
check(sum("$1,234.56") == usd(123_456) && sum("1,234.56 $") == usd(123_456) && sum("USD 1.234,56") == usd(123_456), "dollars with thousands")
check(sum("1,234,567.89 $") == usd(123_456_789) && sum("1.234.567,89 ₴") == uah(123_456_789) && sum("1,234,567 ₴") == uah(123_456_700), "millions")
check(["1.234 ₴", "$1,234", "1,234 ₴", "12.34.56 ₴", "1,23,456 ₴", "1'23 ₴", "$1,234,5"].allSatisfy { sum($0) == nil }, "a sum with two meanings is not read")
check(FinamiScanParser.transactionScan(["20.12.2026", "Test Shop", "$1,234"]).unread == 1, "and the person is told about it")
check(sum("1 234,56 €") == nil && sum("120,00 ₴ 130,00 ₴") == nil && sum("1O0,50 ₴") == nil && sum("250,08 USDT") == nil, "other refusals stay")
check(FinamiScanParser.money("Списано 1,234.56", allowBare: true) == ScanMoney(minor: 123_456, currency: nil, signed: false) && FinamiScanParser.money("Списано 1.234", allowBare: true) == nil, "a sum without a currency")

// No. 18: a sign before the currency.
check(sum("−$12.50") == usd(-1_250, true) && sum("-₴250,00") == uah(-25_000, true) && sum("+ UAH 1 000") == uah(100_000, true) && sum("-$1,234.56") == usd(-123_456, true), "a sign before the currency")
check(sum("$-12.50") == usd(-1_250, true) && sum("−250,00 ₴") == uah(-25_000, true) && sum("10-$20") == usd(2_000), "a sign after it, and a dash between numbers")

// No. 16: a time and a number of a shop.
func rows(_ lines: [String]) -> [ScanLineDraft] { FinamiScanParser.transactions(["20.12.2026"] + lines) }
let timed = rows(["АТБ 14:35 250,00 ₴"])
check(timed.first?.money == uah(25_000) && timed.first?.note == "АТБ" && timed.first?.doubtful == false, "a time is not a part of the sum or of the name")
check(rows(["АТБ 5 14:35 250,00 ₴"]).first?.money == uah(25_000), "a number of a shop before the time")
check(FinamiScanParser.joined(["АТБ 5", "250,00 ₴"]) == "АТБ 5  250,00 ₴" && FinamiScanParser.joined(["28.11.2026", "12:16"]) == "28.11.2026 12:16" && FinamiScanParser.joined(["АТБ", "−5,00 ₴"]) == "АТБ −5,00 ₴" && FinamiScanParser.joined([]) == "", "the border between two pieces of text is kept")
let apart = rows([FinamiScanParser.joined(["АТБ 5", "250,00 ₴"])])
check(apart.first?.money == uah(25_000) && apart.first?.note == "АТБ 5" && apart.first?.doubtful == false, "a number of a shop in its own piece")
let salary = rows([FinamiScanParser.joined(["Зарплата", "25 000,00 ₴"])])
check(salary.first?.money == uah(2_500_000) && salary.first?.doubtful == false, "a big sum in its own piece needs no question")
check(rows(["АТБ 5 250,00 ₴"]).first?.doubtful == true, "one piece with a shop and digits: the person is asked")
check(["Сума операції 5 250,00 ₴", "Списано 5 250,00 ₴", "5 250,00 ₴", "АТБ −5 250,00 ₴", "АТБ 250,00 ₴", "АТБ ₴5 250,00"].allSatisfy { rows([$0]).first?.doubtful == false }, "a label, a sign or a currency before the sum leave no doubt")

// No. 14: the only record of a screenshot.
let plain = rows(["Test Shop", "250,00 ₴"])
check(plain.count == 1 && !FinamiScanParser.startsChosen(plain[0], alone: false) && FinamiScanParser.startsChosen(plain[0], alone: true), "the only record is chosen, a doubtful one of a list is not")
check(FinamiScanParser.startsChosen(rows(["Test Shop", "−250,00 ₴"])[0], alone: false), "a payment with a sign and a date is chosen in a list")
check(FinamiScanParser.startsChosen(ScanLineDraft(id: "m", note: "", money: nil, date: nil), alone: true), "a record filled in by hand is chosen")

// No. 17: the index answers exactly like the search through the whole journal.
let day = Date(timeIntervalSince1970: 1_796_500_000)
var seed: UInt64 = 7
func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
let kinds: [Kind] = [.expense, .income, .transfer, .receipt, .unclassifiedCredit]
var journal: [Operation] = (0..<3_000).map { i in
    var o = Operation(id: "o\(i)", kind: kinds[next(5)], amount: Int64(1 + next(40)) * 100, date: day.addingTimeInterval(Double(next(40 * 86_400))), category: "", note: "", account: "a\(next(3))")
    if o.kind == .transfer { o.destination = "a\(next(3))"; if next(2) == 0 { o.destinationMinor = Int64(1 + next(40)) * 100 } }
    if next(50) == 0 { o.scanFingerprint = "p:\(i)" }
    return o
}
func slowSame(_ account: String, _ signed: Int64, _ date: Date) -> Bool {
    journal.contains { o in
        let native = o.account == account ? o.signedNative : (o.kind == .transfer && o.destination == account ? o.destinationMinor ?? o.amount : 0)
        let other = o.account == account || (o.kind == .transfer && o.destination == account) ? account : o.account
        return FinamiScanParser.samePayment(account: account, signed: signed, date: date, otherAccount: other, otherSigned: native, otherDate: o.date)
    }
}
let index = FinamiScanJournal(journal)
var equal = true, found = 0
for _ in 0..<1_500 {
    let account = "a\(next(4))", signed = Int64(next(81) - 40) * 100, date = day.addingTimeInterval(Double(next(40 * 86_400)))
    let same = slowSame(account, signed, date)
    if same { found += 1 }
    if index.hasSame(account: account, signed: signed, date: date) != same { equal = false }
    if index.parts(of: signed, account: account, date: date).map(\.id) != finamiOrderParts(of: signed, account: account, date: date, in: journal).map(\.id) { equal = false }
}
check(equal && found > 50 && found < 1_450, "the same answers for 1500 questions, transfers included (\(found) matches)")
check(journal.allSatisfy { o in o.scanFingerprint.map(index.saved) ?? true } && !index.saved("p:none"), "saved lines of screenshots")
check(!FinamiScanJournal([]).hasSame(account: "a0", signed: 0, date: day) && FinamiScanJournal([]).parts(of: 1, account: "a0", date: day).isEmpty, "an empty journal")
print(failures == 0 ? "SCAN AMOUNTS: OK" : "FAIL: \(failures) checks"); if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/MoneyCore.swift Finora/BankCore.swift Finora/AutomationCore.swift Finora/FinamiScanCore.swift Finora/FinamiIncomingChoice.swift Finora/FinamiScanJournal.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
python3 - <<'PY'
from pathlib import Path
r = lambda n: Path('Finora/' + n + '.swift').read_text(encoding='utf-8')
scan = r('FinamiScan')
review = scan.split('private struct ScanTransactionsReview')[1].split('private struct ScanInstallmentReview')[0]
assert 's.db.operations.contains' not in review and 'finamiOrderParts(' not in review and 's.scanJournal' in review
assert 'startsChosen(' in scan and 'rows[0].chosen = true' in review.split('private func prepare()')[1]
assert 'FinamiScanParser.joined(' in r('FinamiVisionService')
print('PASS: the review uses the index, the pieces of text and the choice of one record (source checks)')
PY
