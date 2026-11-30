#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat Finora/Domain/Ledger/LedgerModels.swift > "$tmp/Models.swift"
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
SWIFT
swiftc -swift-version 5 -warnings-as-errors "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiStatementMatch.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
