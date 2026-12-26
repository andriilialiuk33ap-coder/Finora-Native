#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let date = Date(timeIntervalSince1970: 1_800_000_000)
let close = Operation(id:"near",kind:.expense,amount:12550,date:date,note:"Other",account:cash)
let same = Operation(id:"same",kind:.expense,amount:12550,date:date.addingTimeInterval(-120),note:"Demo SHOP",account:cash)
let remote = Operation(id:"remote",kind:.expense,amount:12550,date:date.addingTimeInterval(-37*3600),note:"Demo Shop",account:cash)
let row = BankRow(source:"synthetic",date:date,signed:-12550,note:"Demo   Shop")
let index = FinamiStatementMatchIndex(operations:[close,same,remote],account:cash)
precondition(index.candidates(row).map(\.id) == ["same","near"])
print("PASS: merchant priority, same amount, bounded time window; no candidate discarded inside window")
precondition(index.newRows([row,row]).count == 2)
print("PASS: similar rows remain distinct without exact existing keys")
var attached = same
precondition(finamiAttachStatement(row,to:&attached,account:cash))
precondition(attached.amount == same.amount && attached.date == same.date && attached.category == same.category && attached.bankKey == row.key)
print("PASS: explicit attach preserves amount, date and category")
// A certain repeat needs no tap (owner, 2026-12-26).
func op(_ id: String, _ minutes: Double, _ note: String = "Demo Shop") -> Operation { Operation(id: id, kind: .expense, amount: 12550, date: date.addingTimeInterval(minutes * 60), note: note, account: cash) }
func line(_ minutes: Double, _ signed: Int64 = -12550) -> BankRow { BankRow(source: "synthetic", date: date.addingTimeInterval(minutes * 60), signed: signed, note: "Demo Shop") }
func certain(_ rows: [BankRow], _ operations: [Operation]) -> [String?] {
    let index = FinamiStatementMatchIndex(operations: operations, account: cash)
    let found = finamiCertainRepeats(rows, account: cash, matches: Dictionary(uniqueKeysWithValues: rows.map { ($0.id, index.candidates($0)) }))
    return rows.map { found[$0.id] }
}
precondition(certain([line(0)], [op("a", 3)]) == ["a"] && certain([line(0)], [op("a", 10)]) == ["a"] && certain([line(0)], [op("a", 11)]) == [nil])
precondition(certain([line(0), line(600)], [op("a", 1), op("b", 601)]) == ["a", "b"])
print("PASS: the same shop and sum within ten minutes is the same payment")
precondition(certain([line(0)], [op("a", 0, "Bank message")]) == [nil] && certain([line(0)], [op("a", 0, "Apple Pay")]) == [nil] && certain([line(0)], [op("a", 1.5, "Other Place")]) == [nil])
precondition(certain([line(0)], [op("a", 5, "DEMO SHOP Kyiv 12")]) == ["a"] && certain([line(0)], [op("a", 5, "Demo")]) == ["a"] && certain([line(0)], [op("a", 5, "Demoshops")]) == [nil])
precondition(!finamiSameShop("SHOP", "SHOP ALPHA") && !finamiSameShop("CAFE", "CAFE BETA") && !finamiSameShop("Кафе", "Кафе Ромашка") && finamiSameShop("ALPHA", "SHOP ALPHA"))
precondition(certain([line(0)], [op("a", 1, "Shop")]) == [nil])
precondition(!finamiSameShop("SHOP", "SHOP") && !finamiSameShop("Кафе", "Кафе") && finamiSameShop("ALPHA", "ALPHA") && !finamiShopsDiffer("SHOP", "SHOP") && finamiShopsDiffer("SHOP", "SHOP ALPHA"))
for name in ["Кафе Київ", "кафе KYIV", "Їжа", "Львів", "Україна", "Мінімаркет", "Магазин Одеса 12", "Готель", "Онлайн сервіс", "Shop"] {
    precondition(!finamiSameShop(name, name) && !finamiShopsDiffer(name, name), "a general name: " + name)
}
for name in ["Сільпо", "Їжачок", "Кафе Ромашка", "Київстар", "ALPHA SHOP"] { precondition(finamiSameShop(name, name), "a real name: " + name) }
let general = BankRow(source: line(0).source, date: line(0).date, signed: line(0).signed, note: "Shop", original: line(0).original, currency: line(0).currency)
precondition(certain([general], [op("a", 1, "Shop")]) == [nil])
let pairKey = FinamiShopAliases.key("Other Place", "Demo Shop")!
precondition(FinamiShopAliases.key("Shop", "Demo Shop") == nil && FinamiShopAliases.key("Bank message", "Demo Shop") == nil && FinamiShopAliases.key("Demo", "Demo Shop") == nil)
var first1 = op("one", -5000, "Other Place"), second1 = op("two", -9000, "Other Place"); first1.bankKey = "a"; second1.bankKey = "b"
let own = op("a", 1, "Other Place"), one = line(0)
func joins(_ pairs: [String: [String]]?, _ journal: [Operation]) -> Bool {
    !finamiCertainRepeats([one], account: cash, matches: [one.id: [own]], aliases: FinamiShopAliases(pairs, operations: journal)).isEmpty
}
precondition(joins([pairKey: ["one", "two"]], [first1, second1]))
// Two pairs that nobody answered about, one answer, the same payment twice, or an answer about a deleted record teach nothing.
precondition(!joins(nil, [first1, second1]) && !joins([pairKey: ["one"]], [first1, second1]) && !joins([pairKey: ["one", "one"]], [first1, second1]) && !joins([pairKey: ["one", "two"]], [first1]))
print("PASS: another name or none waits for a person, and a pair of names joined twice is known from then on")
precondition(certain([line(0), line(5)], [op("a", 1)]) == [nil, nil] && certain([line(0)], [op("a", 1), op("b", 4)]) == [nil])
print("PASS: two equal payments close to each other stay a question")
precondition(certain([line(0, -12551)], [op("a", 0)]) == [nil] && certain([line(0, 12550)], [op("a", 0)]) == [nil])
var warned = line(0); warned.warning = "fee"
var unclear = line(0); unclear.directionUnknown = true
precondition(certain([warned], [op("a", 0)]) == [nil] && certain([unclear], [op("a", 0)]) == [nil])
print("PASS: another sum, another direction or a warning is never joined")
let dayOnly = BankRow(source: "synthetic", date: bankDate("2027-01-15")!, signed: -12550, note: "Demo Shop")
var early = op("a", 0); early.date = dayOnly.date.addingTimeInterval(60)
precondition(certain([dayOnly], [early]) == [nil])
print("PASS: a row without a time of day waits for a person")
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementRepeats.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
