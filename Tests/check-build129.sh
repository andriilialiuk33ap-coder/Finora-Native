#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ title: String) { precondition(value(), title); print("PASS: " + title) }
let first = bankDate("2026-11-01")!, last = bankDate("2026-11-30")!
let period = FinamiStatementPeriod(first:first,last:last)!
let a = Account(id:"a",name:"PUMB debit",opening:100000,bankName:"ПУМБ",lastFour:"1111",additionalCardMasks:["2222"])
let b = Account(id:"b",name:"PUMB credit",bankName:"PUMB",lastFour:"3333")
let d = bankDate("2026-11-05 12:00:00")!, d2 = bankDate("2026-11-07 13:00:00")!
let r1 = BankRow(source:"ПУМБ",date:d,signed:-20000,note:"Shop",reference:"one")
let r2 = BankRow(source:"ПУМБ",date:d2,signed:-30000,note:"Store",reference:"two")
let batch = BankBatch(rows:[r1,r2],reconciliation:"Суми рядків збігаються",statementLastFour:"1111",opening:100000,closing:50000,statementMasks:["1111"])
func operation(_ row:BankRow) -> Operation { Operation(kind:.expense,amount:abs(row.signed),date:row.date,note:row.note,account:a.id,bankKey:row.key) }
let o1=operation(r1),o2=operation(r2)
let future=Operation(kind:.expense,amount:5000,date:bankDate("2026-12-01")!,account:a.id)
func compare(_ input:BankBatch,_ before:[Operation],_ after:[Operation],_ unresolved:Int=0) -> FinamiStatementReconciliation { FinamiStatementReconciliation.compare(batch:input,account:a,before:before,proposed:after,period:period,unresolved:unresolved)! }
let result = compare(batch,[o1,future],[o1,o2,future])
check(result.before == 80000 && result.after == 50000 && result.beforeDifference == 30000 && result.afterDifference == 0,"missing debit repairs historical balance, future operation excluded")
check(result.matchesBalances && result.movementAfter == -50000,"complete statement matches only after adding missing row")
check(result.diagnosticStatus == .ready, "B138 fully matched reconciliation is ready")
check(compare(batch, [o1], [o1], 1).diagnosticStatus != .ready, "B138 unresolved bank row never reports ready")
check(period.contains(first) && period.contains(bankDate("2026-11-30 23:59:59")!) && !period.contains(bankDate("2026-12-01")!),"Kyiv inclusive calendar dates")
check(FinamiStatementPeriod(first:last,last:first)==nil,"reversed period rejected")
check(FinamiStatementMatchIndex(operations:[o1,o2],account:a.id).newRows(batch.rows).isEmpty,"repeat statement imports no rows")
check(FinamiStatementMatchIndex(operations:[o1],account:a.id).newRows(batch.rows).map(\.key)==[r2.key],"overlapping files select only missing row against live ledger")
var unkeyed=o2;unkeyed.bankKey=nil
check(!compare(batch,[o1,unkeyed],[o1,unkeyed],1).matchesBalances,"same balance with unresolved possible duplicate does not pass")
let matches=FinamiStatementMatchIndex(operations:[unkeyed],account:a.id).candidates(r2)
check(matches.count == 1 && finamiAttachStatement(r2,to:&unkeyed,account:a.id) && unkeyed.amount==o2.amount,"explicit match attaches key without changing balance")
check(compare(batch,[o1,unkeyed],[o1,unkeyed]).matchesBalances,"linked manual transaction reconciles")
var changed1=o1; changed1.amount=25000;var changed2=o2;changed2.amount=25000
check(compare(batch,[changed1,changed2],[changed1,changed2]).afterDifference==0 && !compare(batch,[changed1,changed2],[changed1,changed2]).matchesBalances,"offsetting wrong amounts do not pass")
let extra1=Operation(kind:.income,amount:100,date:d,account:a.id),extra2=Operation(kind:.expense,amount:100,date:d,account:a.id)
check(!compare(batch,[o1,o2],[o1,o2,extra1,extra2]).matchesBalances,"extra offsetting movements cannot pass")
var partial=batch;partial.rejected=1
check(!compare(partial,[o1],[o1,o2]).matchesBalances,"rejected row prevents complete status")
partial=batch;partial.closing=nil
check(!compare(partial,[o1],[o1,o2]).matchesBalances,"missing closing balance is incomplete")
var bare=batch;bare.opening=nil;bare.closing=nil;bare.reconciliation="Колонки визначено автоматично"
check(!compare(bare,[o1],[o1,o2]).matchesBalances && compare(bare,[o1],[o1,o2]).diagnosticStatus == .warning("Рухи збігаються, але залишків банку у файлі немає"),"a file without balances is not called an incomplete match")
check(compare(bare,[o1],[o1],1).diagnosticStatus != .warning("Рухи збігаються, але залишків банку у файлі немає"),"a missing row is still named")
bare.rejected=1
check(compare(bare,[o1],[o1,o2]).diagnosticStatus == .error("Неповне зіставлення виписки з рухами рахунку"),"a skipped row too")
bare.rejected=0;bare.reconciliation="Увага: суми рядків не збігаються"
check(compare(bare,[o1],[o1,o2]).diagnosticStatus == .error("Неповне зіставлення виписки з рухами рахунку"),"and totals of the bank that do not match")
partial=batch;partial.opening=99000
check(!compare(partial,[o1],[o1,o2]).matchesBalances,"inconsistent bank totals do not pass")
partial=batch;partial.rows[0].postingKnown=true;partial.rows[0].postingDate=d2
check(!compare(partial,[o1],[o1,o2]).matchesBalances,"posting date mismatch is incomplete")
partial=batch;partial.rows[0].warning="Check"
check(!compare(partial,[o1],[o1,o2]).matchesBalances,"warning prevents complete status")
partial=batch;partial.rows[0].signed=Int64.min
check(FinamiStatementReconciliation.compare(batch:partial,account:a,before:[],proposed:[],period:period,unresolved:0)==nil,"malformed amount rejected without overflow")
check(finamiStatementAccount(batch,accounts:[a,b])==a.id,"unique bank and mask auto-selects")
partial=batch;partial.statementMasks=["1111","3333"]
check(finamiStatementAccount(partial,accounts:[a,b])==nil,"two known accounts not auto-routed")
check(finamiStatementConflict(partial,account:a,accounts:[a,b]) && finamiStatementConflict(partial,account:b,accounts:[a,b]),"combined different accounts blocked")
partial=batch;partial.statementMasks=["1111","9999"]
check(finamiStatementAccount(partial,accounts:[a,b])==nil && !finamiStatementConflict(partial,account:a,accounts:[a,b]),"unknown extra mask requires manual assignment")
var shared=b;shared.additionalCardMasks=["1111"]
check(finamiStatementAccount(batch,accounts:[a,shared])==nil,"shared mask requires manual assignment")
partial=batch;partial.statementMasks=["1111","2222"]
check(finamiStatementAccount(partial,accounts:[a,b])==a.id,"two cards on same account identify correctly")
let iban="UA"+String(repeating:"1",count:27);var known=a;known.statementIBAN=iban;partial.statementIBAN=iban
check(finamiStatementAccount(partial,accounts:[known,b])==a.id,"exact IBAN remains strongest identity")
var wrongBank=known; wrongBank.bankName="ПриватБанк"
check(finamiStatementAccount(partial,accounts:[wrongBank,b])==nil && finamiStatementConflict(partial,account:b,accounts:[wrongBank,b]),"existing IBAN of a different bank prevents guessed routing")
var anchored=a; anchored.reconciliationDate=d; anchored.reconciliationNet=80000
let anchoredResult=FinamiStatementReconciliation.compare(batch:batch,account:anchored,before:[o1],proposed:[o1,o2],period:period,unresolved:0)!
check(anchoredResult.matchesBalances && anchoredResult.after==50000,"historical control balance remains unchanged and later missing operation is included")
SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiRecurrence.swift Finora/FinamiBalanceCore.swift Finora/FinamiStatementReconciliation.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
from pathlib import Path
s=Path('Finora/BankImport.swift').read_text(); grid=Path('Finora/FinamiOperationSelection.swift').read_text()
assert 'allowsMultipleSelection: true' in s and 'Result<[URL], Error>' in s
assert 'entry.wrappedValue.account' in s and 'prepareImport()' in s and 'expectedVersion: version' in s
assert 'compactGrid && !dynamicType.isAccessibilitySize' in grid and 'LazyVGrid' in grid and 'side: 28' in grid
assert 'compactGrid: true' in Path('Finora/CaptureReview.swift').read_text()
assert 'compactGrid: true' in Path('Finora/FinamiGroupedCategoryPicker.swift').read_text()
assert 'Майбутні платежі' in Path('Finora/FinamiCommitmentsView.swift').read_text()
print('PASS: multi-file routing, version gate, category grid and title source policies')
PY
