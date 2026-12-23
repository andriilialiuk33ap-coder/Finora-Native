#!/usr/bin/env bash
# «Операції» of the new look (note 12, mock-up 16, decisions 9 and 17): totals, one line for a move between own accounts,
# names instead of «Bank message», the filter «Перекази». Only the view changes: no operation is merged or rewritten.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models > "$tmp/Models.swift"
{ echo 'import Foundation'; sed -n '/^enum OperationSort:/,/^}/p' Finora/IzanamiFeatures.swift; } > "$tmp/Sort.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date(timeIntervalSince1970: 1_796_040_000))!, at = noon.addingTimeInterval(3_723)
func op(_ id: String, _ kind: Kind, _ amount: Int64, _ account: String, _ date: Date = at, note: String = "", category: String = "Без категорії", destination: String = "") -> Operation {
    var o = Operation(id: id, kind: kind, amount: amount, date: date, category: category, note: note, account: account); o.destination = destination; return o
}
// Totals
let totals = FinamiOperationTotals([op("a", .expense, 300, "m"), op("b", .income, 1_000, "m"), op("c", .transfer, 900, "m", destination: "p"), op("d", .refund, 100, "m")])
check(totals == .init(expense: 200, income: 1_000), "a transfer is in neither total and a refund lowers the expenses")
check(FinamiOperationTotals([]) == .init(expense: 0, income: 0), "an empty list")
check(FinamiOperationTotals([op("a", .expense, .max, "m"), op("b", .expense, 1, "m")]) == nil, "an overflow is not a number")
let show: (Int64) -> String = { String($0) }
check(FinamiOperationTotals(expense: 200, income: 0).dayText(show) == "витрати −200", "the title of a day")
check(FinamiOperationTotals(expense: 0, income: 500).dayText(show) == "надходження +500" && FinamiOperationTotals(expense: 0, income: 0).dayText(show) == "витрат немає", "a day of income says how much, a day of transfers does not say 0,00")
check(FinamiOperationTotals(expense: -50, income: 0).dayText(show) == "повернення +50", "more returned than spent")

// One line for two bank legs of a move between own accounts
let mono = Account(id: "m", name: "Mono", accountType: "debit", lastFour: "1111"), privat = Account(id: "p", name: "Privat", accountType: "debit", lastFour: "2222"), credit = Account(id: "c", name: "Credit", accountType: "credit")
let accounts = [mono, privat, credit]
func lines(_ rows: [Operation], masked: Set<String> = []) -> [FinamiOperationLine] { finamiOperationLines(rows, accounts: accounts) { masked.contains($0.id) } }
let out = op("out", .movementOut, 5_000, "m"), into = op("in", .movementIn, 5_000, "p", at.addingTimeInterval(90)), shop = op("shop", .expense, 70, "m")
let merged = lines([into, shop, out])
check(merged.map(\.id) == ["out", "shop"] && merged[0].other?.id == "in" && merged[1].other == nil, "both legs become one line in the place of the first one")
check(lines([out, op("in", .movementIn, 4_999, "p")]).count == 2 && lines([out, op("in", .movementIn, 5_000, "m")]).count == 2, "another sum or the same account is not a pair")
check(lines([out, op("in", .movementIn, 5_000, "p", at.addingTimeInterval(3_600))]).count == 2, "an hour apart without a card number is not a pair")
check(lines([op("out", .movementOut, 5_000, "m", note: "На картку ****2222"), op("in", .movementIn, 5_000, "p", at.addingTimeInterval(3_600))]).count == 1, "the card number of the other account names the pair")
check(lines([op("out", .movementOut, 5_000, "m", noon), op("in", .movementIn, 5_000, "p", noon)]).count == 2, "a statement without times proves nothing")
check(lines([out, into, op("in2", .movementIn, 5_000, "p")]).count == 3, "two possible partners are left as they are")
check(lines([out, op("in", .unclassifiedCredit, 5_000, "p")]).count == 2, "a record that waits for an answer is never folded")
check(lines([out, into], masked: ["in"]).count == 2 && lines([out, into], masked: ["in", "out"]).count == 1, "a hidden sum is not given away by its visible half")
check(lines([op("out", .movementOut, 5_000, "gone"), into]).count == 2, "an unknown account is not an own one")
var dollars = into; dollars.sourceMinor = 100
check(lines([out, dollars]).count == 2, "another currency is not a pair")
check(lines([op("r", .creditRepayment, 800, "m"), op("i", .creditRepaymentIncoming, 800, "c")]).count == 1, "a repayment of an own credit card")

// Names
func title(_ o: Operation) -> String { finamiOperationTitle(o, accounts: accounts) }
var bank = op("x", .movementOut, 1, "m", note: "Bank message"); bank.sourceBank = "ПУМБ"
check(title(bank) == "ПУМБ · переказ", "the bank and the type instead of «Bank message»")
check(title(op("x", .movementOut, 1, "m", note: " bank message ")) == "Переказ коштів (вихідний)", "without a known bank only the type")
check(title(op("x", .expense, 1, "m", category: "Продукти")) == "Продукти" && title(op("x", .expense, 1, "m", note: "Bolt")) == "Bolt", "a category or the shop")
check(title(op("x", .transfer, 1, "m", destination: "p")) == "Між своїми рахунками" && title(op("x", .transfer, 1, "m", destination: "c")) == "Погашення кредитки", "a transfer and a repayment")
check(title(op("x", .transfer, 1, "c", destination: "c")) == "Між своїми рахунками", "a transfer inside credit money is not called a repayment")
check(title(op("x", .transfer, 1, "m", note: "На відпустку", destination: "p")) == "На відпустку", "the person's own words stay")

// The editor. The app sets the Kyiv time before it reads any date.
FinamiKyivTime.start()
let all = ["A", "B", "C", "D", "E", "F", "G", "Без категорії"]
check(finamiQuickCategories(selected: "A", favorites: ["G", "gone"], recent: ["C", "G"], all: all) == ["G", "C", "A", "B", "D", "E"], "favourites, recent, then the rest, each once; a removed category is skipped")
check(finamiQuickCategories(selected: "F", favorites: ["G"], recent: ["C"], all: all) == ["G", "C", "A", "B", "D", "F"], "the chosen category takes the last tile")
check(finamiQuickCategories(selected: "Без категорії", favorites: [], recent: [], all: ["A", "Без категорії"]) == ["A"] && finamiQuickCategories(selected: "A", favorites: [], recent: [], all: []).isEmpty, "«Без категорії» is not a tile; no categories, no tiles")
var cashBox = Account(id: "k", name: "Cash", accountType: "cash"), closed = Account(id: "h", name: "Hidden"); closed.hiddenInAccounts = true; cashBox.hideAmounts = true
let used = (0..<3).map { op("u\($0)", .expense, 1, "p") } + [op("v", .expense, 1, "k"), op("w", .transfer, 1, "m", destination: "k"), op("h1", .expense, 1, "h"), op("h2", .expense, 1, "h"), op("x", .expense, 1, "m"), op("gone", .expense, 1, "gone")]
check(finamiFrequentAccounts(selected: "m", operations: used, accounts: accounts + [cashBox, closed]).map(\.id) == ["p", "k"], "«Часто»: the two other accounts used most, without hidden ones")
check(finamiFrequentAccounts(selected: "p", operations: used, accounts: accounts + [cashBox, closed]).map(\.id) == ["m", "k"], "equal use keeps the order of the accounts")
check(finamiFrequentAccounts(selected: "m", operations: [], accounts: accounts).isEmpty && finamiFrequentAccounts(selected: "m", operations: used, accounts: [mono]).isEmpty, "nothing is called frequent without a record")
func moment(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 9, minute: 5))! }
let now = moment(2026, 12, 22).addingTimeInterval(3_600)
check(finamiEditorDate(moment(2026, 12, 22), now: now) == "Сьогодні, 09:05" && finamiEditorDate(moment(2026, 12, 21), now: now) == "Вчора, 09:05", "today and yesterday")
check(!finamiEditorDate(moment(2026, 12, 2), now: now).contains("2026") && finamiEditorDate(moment(2025, 12, 22), now: now).contains("2025"), "the year only when it is another one")

// The filter of the row
func query(_ kind: String) -> [String] {
    FinamiHistoryQuery(kind: kind, account: "all", category: "all", search: "", sort: .newest, hideAmounts: false)
        .apply(to: [out, into, shop, op("t", .transfer, 5, "m", destination: "p"), op("r", .creditRepayment, 5, "m")], names: [:]).map(\.id).sorted()
}
check(query(FinamiHistoryQuery.movements) == ["in", "out", "r", "t"] && query("transfer") == ["t"], "«Перекази» also finds the transfers of a statement; the old filter is unchanged")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Sort.swift" Finora/FinamiSimilarRecord.swift Finora/FinamiStatementMatch.swift Finora/FinamiContractIdentity.swift Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiStatementLinks.swift Finora/FinamiHistoryQuery.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiLookOperationsCore.swift Finora/FinamiDateText.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
need() { grep -qF -- "$2" "$1" || { echo "FAIL: $3"; exit 1; }; }
need Finora/FinamiOperations.swift 'if newLook { FinamiLookOperationWindow(line: line, edit: presentEditor) }' "a tap does not open the window of the operation"
need Finora/FinamiOperations.swift 'lookHidden(rows) ? "••••"' "the sum of a day shows hidden amounts"
need Finora/FinamiOperations.swift 'hidden = lookHidden(period.rows)' "the sum of the period shows hidden amounts"
need Finora/FinamiLookOperations.swift 'mask || s.operationAmountsMasked(o)' "a row shows a hidden amount"
need Finora/FinamiLookOperations.swift '.confirmationDialog("Видалити запис?"' "the window removes without a question"
need Finora/FinamiLookOperations.swift '.disabled(locked || removing)' "a paid operation can be removed from its window"
need Finora/FinamiOperations.swift 'qa.editor.frequent' "the editor has no «Часто» row"
echo "PASS: the window, the hidden sums and the removal are wired"
