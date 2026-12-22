#!/usr/bin/env bash
# One purchase in several categories (owner, 2026-12-22). The operation stays one ledger record: balance, bank identity,
# payments and duplicates do not see the parts; only sums by category do.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
finami_safety_models | sed 's/^struct AppearancePreferences: Codable { /&var designEditorFavorites: [String]? = nil; /; s/^struct DashboardItem: Codable {}/struct DashboardItem: Codable { var categorySelection: [String]? = nil }/' > "$tmp/Models.swift"
{ echo 'import Foundation'; sed -n '/^enum OperationSort:/,/^}/p' Finora/IzanamiFeatures.swift; } > "$tmp/Sort.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
FinamiKyivTime.start()
let cal = Calendar.current
func day(_ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: 12))! }
let december = cal.dateInterval(of: .month, for: day(12, 10))!, november = cal.dateInterval(of: .month, for: day(11, 10))!, today = day(12, 20)
var shop = Operation(id: "shop", kind: .expense, amount: 50_000, date: day(12, 4), category: "Food", note: "Market", account: "a")
let whole = shop
shop.split = [.init(category: "Home", amount: 12_000), .init(category: "Pets", amount: 8_000)]

// The operation itself
check(shop.shares == [.init(category: "Food", amount: 30_000), .init(category: "Home", amount: 12_000), .init(category: "Pets", amount: 8_000)], "the main category keeps the rest")
check(shop.expenseValue == 50_000 && shop.amount == 50_000 && shop.signedNative == whole.signedNative, "the sum of the operation does not change")
check(shop.share(of: "Food") == 30_000 && shop.share(of: "Home") == 12_000 && shop.share(of: "Other") == 0, "the share of one category")
check(whole.shares == [.init(category: "Food", amount: 50_000)] && whole.share(of: "Food") == 50_000, "an ordinary purchase is whole")
func broken(_ parts: [FinamiSplitPart], kind: Kind = .expense) -> Bool { var o = shop; o.kind = kind; o.split = parts; return o.splitParts.isEmpty && o.share(of: o.expenseGroup) == o.expenseValue }
check(broken([.init(category: "Home", amount: 50_000)]) && broken([.init(category: "Home", amount: 60_000)]), "parts that leave nothing are not used: the purchase is whole again")
check(broken([.init(category: "Home", amount: 0)]) && broken([.init(category: "Home", amount: -5)]) && broken([.init(category: "", amount: 5)]) && broken([]), "a wrong part is not used")
check(broken([.init(category: "Home", amount: .max), .init(category: "Pets", amount: .max)]), "an overflow is not used")
check(broken([.init(category: "Home", amount: 5)], kind: .refund) && broken([.init(category: "Home", amount: 5)], kind: .transfer), "only an expense has parts")
check(shop.shares(upTo: 35_000).map(\.amount) == [30_000, 5_000] && shop.shares(upTo: 90_000).map(\.amount).reduce(0, +) == 50_000 && shop.shares(upTo: 0).isEmpty, "no more than was paid from own money")
let old = try! JSONDecoder().decode(Operation.self, from: JSONEncoder().encode(whole))
check(old == whole && old.split == nil && !String(decoding: try! JSONEncoder().encode(whole), as: UTF8.self).contains("split"), "older records are read and written without a change")
check(try! JSONDecoder().decode(Operation.self, from: JSONEncoder().encode(shop)) == shop, "the parts survive saving")
var settled = shop; settled.category = "Pets"
check(settled.splitSettled == [.init(category: "Home", amount: 12_000)] && settled.share(of: "Pets") == 38_000, "a part of the new main category joins it")
settled = shop; settled.amount = 20_000; check(settled.splitSettled == nil, "saving a sum below the parts makes the purchase whole")
settled = shop; settled.kind = .income; check(settled.splitSettled == nil && shop.splitSettled == shop.split, "another type has no parts")
check(shop.categoryLabel == "Food + ще 2" && whole.categoryLabel == "Food", "the short name of the categories")
check(shop.categoryText(nil) == "Food + Home + Pets" && shop.categoryText { String($0) } == "Food 30000 + Home 12000 + Pets 8000" && whole.categoryText { String($0) } == "Food", "the text of an export, with sums only when they are shown")

// Everything that counts by category
let refund = Operation(id: "back", kind: .refund, amount: 4_000, date: day(12, 5), category: "Home", account: "a")
let before = Operation(id: "nov", kind: .expense, amount: 9_000, date: day(11, 3), category: "Home", account: "a")
let ops = [shop, refund, before]
let snapshot = FinamiReportSnapshot(operations: ops, interval: december, previous: november, bucket: .day, account: nil, now: today)
check(snapshot.categories == ["Food": 30_000, "Home": 8_000, "Pets": 8_000] && snapshot.totals.expense == 46_000, "Reports: the categories add up to the total")
let insights = FinamiReportInsights(operations: ops, current: december, previous: november, account: nil, expense: 46_000, now: today, elapsed: false)
check(insights.currentCategories == snapshot.categories && insights.previousCategories == ["Home": 9_000] && insights.currentAccounts == ["a": 46_000], "Reports: the comparison")
check(FinamiBudgetUsage.calculate(ops, now: today, category: "Home").actual == 8_000 && FinamiBudgetUsage.calculate(ops, now: today, category: "Food").actual == 30_000 && FinamiBudgetUsage.calculate(ops, now: today).actual == 46_000, "limits of categories and the budget")
check(Dictionary(uniqueKeysWithValues: FinamiDashboardMetrics(operations: ops, now: today).categories.map { ($0.key, $0.value) }) == ["Food": 30_000, "Home": 17_000, "Pets": 8_000], "Home")
func export(_ amounts: Bool) -> FinamiExportReport { FinamiExportReport(operations: ops, account: nil, accountNames: ["a": "A"], includeAmounts: amounts, includeNotes: true, now: today) }
let sheet = export(true).sheets.first { $0.name == "Категорії" }!.rows.dropFirst().map { $0.map(\.text) }
check(sheet.map { $0[0] } == ["Food", "Home", "Pets"] && export(true).operationRows.count == ops.count + 1, "the export: one row for the purchase, every category in the table")
check(export(true).operationRows[1].contains { $0.text.contains("Home") && $0.text.contains("120") } && !export(false).operationRows.joined().contains { $0.text.contains("120") }, "the export without sums does not name the parts' sums")
func found(_ category: String, _ search: String = "") -> [String] { FinamiHistoryQuery(kind: "all", account: "all", category: category, search: search, sort: .newest, hideAmounts: false).apply(to: ops, names: [:]).map(\.id) }
check(found("Pets") == ["shop"] && Set(found("Home")) == ["shop", "back", "nov"] && found("all", "pets") == ["shop"] && found("Other").isEmpty, "the filter and the search find a part")

// Names of categories
var db = Database(); db.expenseCategories = ["Food", "Home", "Pets", "Без категорії"]; db.operations = [shop]
var renamed = db
check(FinamiCategoryCore.edit(&renamed, income: false, old: "Pets", new: "Animals") && renamed.operations[0].split?.map(\.category) == ["Home", "Animals"], "a renamed category is renamed in the parts")
var merged = db
check(FinamiCategoryCore.edit(&merged, income: false, old: "Pets", new: "Home", merge: true) && merged.operations[0].shares == [.init(category: "Food", amount: 30_000), .init(category: "Home", amount: 20_000)], "merged categories become one part")
var into = db
check(FinamiCategoryCore.edit(&into, income: false, old: "Pets", new: "Food", merge: true) && into.operations[0].share(of: "Food") == 38_000 && into.operations[0].expenseValue == 50_000, "a part merged into the main category")
var income = db; income.incomeCategories = ["Pets", "Pay"]
check(FinamiCategoryCore.edit(&income, income: true, old: "Pets", new: "Gift") && income.operations[0].split == shop.split, "an income category of the same name changes nothing here")
check(FinamiRepeatDraft.make(shop, accounts: [Account(id: "a", name: "A")], masked: false)?.split == shop.split, "a repeated purchase keeps the parts")

// The window «Розділити»
var draft = FinamiSplitDraft(shop)
check(draft.rows.map(\.category) == ["Home", "Pets"] && draft.rest(bankMinor) == 30_000 && draft.parts(bankMinor) == shop.split, "opens with the saved parts")
draft.rows[1].text = "10,50"
check(draft.rest(bankMinor) == 36_950 && draft.problem(bankMinor) == nil, "the rest follows the typed sum")
draft.rows[1].text = "400"
check(draft.parts(bankMinor) == nil && draft.problem(bankMinor) == "Частини мають бути меншими за всю суму.", "the parts cannot take the whole sum")
draft.rows[1].text = ""
check(draft.parts(bankMinor) == nil && draft.problem(bankMinor) == "Введи суму для «Pets».", "an empty sum")
draft.rows[1].text = "5"; draft.rows[1].category = "Home"
check(draft.problem(bankMinor) == "Категорія «Home» повторюється.", "one category twice")
draft.rows[1].category = "Food"
check(draft.problem(bankMinor) == "Категорія «Food» повторюється.", "the main category cannot be a part")
draft.rows = []
check(draft.parts(bankMinor) == [] && draft.rest(bankMinor) == 50_000, "without parts the purchase is whole")
check(FinamiSplitDraft(whole).rows.isEmpty && FinamiSplitDraft(whole).next(["Food", "Home", "Pets"]) == "Home" && FinamiSplitDraft(shop).next(["Food", "Home", "Pets"]) == nil, "a new part takes the next free category")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Sort.swift" Finora/FinamiSimilarRecord.swift Finora/FinamiStatementMatch.swift Finora/FinamiContractIdentity.swift Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiStatementLinks.swift Finora/FinamiHistoryQuery.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiLookOperationsCore.swift Finora/FinamiDateText.swift Finora/FinamiCategoryCore.swift Finora/FinamiReportCore.swift Finora/FinamiQualityCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiExportCore.swift Finora/FinamiExportReport.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
need() { grep -qF -- "$2" "$1" || { echo "FAIL: $3"; exit 1; }; }
if grep -rnE '\[[A-Za-z.]*expenseGroup, default|expenseGroup ==|\$0\.expenseGroup' Finora --include='*.swift' --exclude=LedgerModels.swift; then echo "FAIL: a sum by category must use the shares of the operation"; exit 1; fi
need Finora/FinamiCashBase.swift 'shares(upTo:' "the forecast counts a split purchase in one category"
need Finora/FinamiExportView.swift '$0.splitParts.contains { $0.category == category }' "the category filter of the export does not find a part"
need Finora/FinamiLookOperations.swift 'qa.look.operation.split' "the window has no «Розділити»"
need Finora/FinamiOperations.swift 'splitSettled' "a smaller sum would silently drop the parts"
echo "PASS: sums by category, the forecast, the window and the editor use the parts"
