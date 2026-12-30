#!/usr/bin/env bash
# Restart plans and snapshot eligibility with synthetic data only.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
{ echo 'import Foundation'; sed -n '/^enum OperationSort:/,/^}/p' Finora/IzanamiFeatures.swift; sed -n '/^func finamiPaymentCount/,/^}/p' Finora/FinamiRedesignParts.swift; sed -n '/^func finamiWeekdayName(/,/^func finamiRealMinus(/p' Finora/FinamiDesignSystem.swift; } > "$tmp/Sort.swift"
sed 's/struct AppearancePreferences: Codable {/struct AppearancePreferences: Codable { var designHiddenSubscriptions:[String]?; var reportsAccount:String?; var reportsAccountFields:[String:[String]]?; var designEditorLastAccount:String?;/' "$tmp/Models.swift" > "$tmp/full.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func check(_ ok: @autoclosure () throws -> Bool, _ label: String) { if (try? ok()) == true { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
var old = Database()
old.accounts = [Account(id:"card",name:"Test")]
old.operations = [Operation(id:"p",kind:.expense,amount:2000,date:Date(),account:"card")]
old.obligations = [Obligation(id:"o",kind:.installment,name:"Test",target:6000,paid:2000,monthly:2000)]
old.paidRecords = [FinamiPaidRecord(paymentID:"o",scheduledDate:Date(),paidDate:Date(),amount:2000,currency:"UAH",accountID:"card",operationID:"p")]
old.subscriptions = [SubscriptionRecord()]
old.budget = 15000
old.limits = ["Test":300]
old.expenseCategories.append("Test")
old.scanImages = ["expense":Data([1]),"loan":Data([2])]
old.obligations[0].scanImageID = "loan"
let closed = Obligation(id:"closed",kind:.installment,name:"Archive",target:3000,paid:3000,monthly:1000,scanFingerprint:"prior",scanImageID:"cover",scanSourceIDs:["page","loan"])
old.removedInstallments = [closed]
old.scanImages?["cover"] = Data([3])
old.scanImages?["prior"] = Data([4])
old.scanFileHashes = ["page":String(repeating:"a",count:64),"expense":String(repeating:"b",count:64)]
old.paidRecords?.append(FinamiPaidRecord(paymentID:closed.id,scheduledDate:closed.due,paidDate:closed.due,amount:1000,currency:"UAH",accountID:"card",operationID:nil))
old.forecast = ForecastPreferences(planned:1200,reserve:4000,days:20)
old.dismissedRecurringSuggestions = ["demo"]
let lessonKey = "message:" + String(repeating:"a",count:64)
let walletKey = "wallet:" + String(repeating:"b",count:64)
let lesson = FinamiCaptureLesson(kind:.expense,category:"Test",account:"card",confirmations:2,updated:Date())
var wallet = lesson
wallet.account = nil
old.captureLessons = FinamiCaptureLessons([lessonKey:lesson,walletKey:wallet])
old.shopPairs = ["demo|market":["p","q"]]
old.capturePreferences = CapturePreferences(walletAuto:true,messageAuto:true)
old.removedBankKeys = ["card":["k"]]
old.preferences = AppearancePreferences()
old.preferences?.reportsAccount = "card"
old.preferences?.designEditorLastAccount = "card"
do {
    var db = old
    db.accounts[0].hideAmounts = true
    db.accounts.append(Account(id:"open",name:"Open"))
    let sub = db.subscriptions![0].id
    let now = Date()
    db.paidRecords?.append(FinamiPaidRecord(paymentID:sub,scheduledDate:now,paidDate:now,amount:500,currency:"UAH",accountID:"card"))
    db.paidRecords?.append(FinamiPaidRecord(paymentID:"shown",scheduledDate:now,paidDate:now,amount:500,currency:"UAH",accountID:"open"))
    db.preferences = nil
    let reset = FinamiRestartMode.ledger.make(from:db)
    let hidden = Set(reset.preferences?.designHiddenSubscriptions ?? [])
    check(hidden.contains("o") && hidden.contains(sub),"hidden account protects both installment and subscription")
    check(hidden.contains("closed"),"archive remains private")
    check(!hidden.contains("shown"),"visible payment stays visible")
    check(Set(FinamiRestartMode.ledger.make(from:reset).preferences?.designHiddenSubscriptions ?? []) == Set(["o",sub,"closed"]),"second restart preserves masks")
    check(FinamiRestartMode.full.make(from:db).preferences == nil,"full reset clears masks")
    db.paidRecords?[0].accountID = nil
    db.preferences = AppearancePreferences()
    db.preferences?.designHiddenSubscriptions = ["existing"]
    let linked = FinamiRestartMode.ledger.make(from:db)
    check(Set(linked.preferences?.designHiddenSubscriptions ?? []) == Set(["existing","o",sub,"closed"]),"operation alone masks the record and existing choices survive")
    check((FinamiRestartMode.ledger.make(from:old).preferences?.designHiddenSubscriptions ?? []).isEmpty,"ordinary account adds no masks")
}
// Valid legacy JSON may link the same debit twice. Only the original selection
// masks its operations: A -> B must not transitively hide C via another debit.
for hiddenAccount in [false,true] {
    var d = Database()
    d.accounts = [Account(id:"a",name:"A"),Account(id:"b",name:"B")]
    d.accounts[1].hideAmounts = hiddenAccount
    d.operations = ["p","q","r"].map { Operation(id:$0,kind:.expense,amount:1000,date:Date(),account:"a") }
    d.subscriptions = ["A","B","C","D"].map { SubscriptionRecord(id:$0,name:$0,amount:1000) }
    d.preferences = AppearancePreferences()
    d.preferences?.designHiddenSubscriptions = ["A"]
    d.paidRecords = [("A","p"),("B","p"),("B","q"),("C","q"),("D","r")].map { pair in
        FinamiPaidRecord(paymentID:pair.0,scheduledDate:Date(),paidDate:Date(),amount:1000,currency:"UAH",accountID:"a",operationID:pair.1)
    }
    let loaded = try JSONDecoder().decode(Database.self, from:JSONEncoder().encode(d))
    try FinamiDatabaseSafety.validate(loaded)
    let cleared = FinamiRestartMode.ledger.make(from:loaded)
    try FinamiDatabaseSafety.validate(cleared)
    check(Set(cleared.preferences?.designHiddenSubscriptions ?? []) == Set(["A","B"]), "only direct shared link protected, hidden account: " + String(hiddenAccount))
    check(cleared.paidRecords?.count == 5 && cleared.paidRecords?.allSatisfy { $0.operationID == nil } == true, "keep every payment, clear links")
    check(FinamiRestartMode.ledger.make(from:cleared).preferences?.designHiddenSubscriptions == cleared.preferences?.designHiddenSubscriptions,"shared mask survives second restart")
    d.preferences?.designHiddenSubscriptions = nil
    check((FinamiRestartMode.ledger.make(from:d).preferences?.designHiddenSubscriptions ?? []).isEmpty,"visible shared link stays visible")
}
for mode in FinamiRestartMode.allCases {
 let d = mode.make(from:old)
 try FinamiDatabaseSafety.validate(d)
 let decoded = try JSONDecoder().decode(Database.self, from:JSONEncoder().encode(d))
 check(decoded.accounts.count==1 && decoded.accounts[0].id == cash && decoded.accounts[0].opening==0,"only empty cash")
 check(decoded.operations.isEmpty && decoded.removedBankKeys == nil && decoded.capturePreferences == nil, "empty journal and no auto capture")
 check(decoded.preferences?.reportsAccount == nil && decoded.preferences?.designEditorLastAccount == nil,"no stale settings")
 if mode == .ledger {
   check(decoded.obligations == old.obligations && decoded.subscriptions == old.subscriptions,"contracts and subscriptions preserved")
   check(decoded.paidRecords?.first?.amount == 2000 && decoded.paidRecords?.first?.operationID == nil && decoded.paidRecords?.first?.accountID == nil,"payment retained and detached")
   check(decoded.budget == 15000 && decoded.expenseCategories.last == "Test","categories and budget retained")
   check(decoded.scanImages?["loan"] != nil && decoded.scanImages?["expense"] == nil, "only contract images")
   check(decoded.removedInstallments == [closed] && decoded.paidRecords?.last?.paymentID == closed.id, "archived contract and payment stay together")
   check(decoded.scanImages?["cover"] == Data([3]) && decoded.scanImages?["prior"] == Data([4]), "archived cover and prior image")
   check(decoded.scanFileHashes == ["page":String(repeating:"a",count:64)], "archived external image kept, old ledger attachment gone")
   check(decoded.forecast == old.forecast && decoded.dismissedRecurringSuggestions == ["demo"], "forecast and dismissed suggestions")
   check(decoded.captureLessons?.items[walletKey] == wallet && decoded.captureLessons?.items[lessonKey] == wallet, "preserve learning without previous account")
   check(decoded.shopPairs == nil && decoded.paidRecords?.allSatisfy { $0.accountID == nil && $0.operationID == nil } == true, "no stale ids")
   let second = mode.make(from:decoded)
   check(second.removedInstallments == decoded.removedInstallments && second.scanFileHashes == decoded.scanFileHashes && second.paidRecords?.count == 2, "second restart keeps archive and payment count")
   var imported = decoded
   imported.accounts.append(Account(id:"new",name:"New"))
   let debit = Operation(id:"new-debit",kind:.expense,amount:2000,date:Date(timeIntervalSince1970:1700000000),account:"new",bankKey:"synthetic")
   imported.operations.append(debit)
   let match = FinamiSimilarRecord(decoded.paidRecords![0])
   try finamiAttachMarkedPayment(match,to:debit,in:&imported)
   try FinamiDatabaseSafety.validate(imported)
   check(imported.obligations[0].paid == 2000 && imported.paidRecords?.first?.operationID == debit.id && imported.paidRecords?.count == 2,"link imported debit without paying twice")
   do { try finamiAttachMarkedPayment(match,to:debit,in:&imported); check(false,"duplicate link") }
   catch { check(imported.obligations[0].paid == 2000 && imported.operations.count == 1,"repeated link rejected") }
 } else {
   check(decoded.removedInstallments == nil && decoded.scanImages == nil && decoded.scanFileHashes == nil, "full clears archive and scans")
   check(decoded.forecast == nil && decoded.captureLessons == nil && decoded.dismissedRecurringSuggestions == nil, "full clears learned preferences")
   check(decoded.subscriptions == nil && decoded.obligations.isEmpty && decoded.paidRecords == nil, "full clears contracts")
   check(decoded.preferences == nil && decoded.budget == 0 && !decoded.expenseCategories.contains("Test"),"full clears preferences")
 }
}
check(old.operations.count==1 && old.paidRecords?.first?.operationID=="p","original unchanged")
let folder=URL(fileURLWithPath: CommandLine.arguments[1],isDirectory:true).appendingPathComponent("synthetic",isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
let one=folder.appendingPathComponent("one.json"), two=folder.appendingPathComponent("two.json")
let outside=folder.deletingLastPathComponent().appendingPathComponent("not-a-copy.json")
let good=try JSONEncoder().encode(Database())
try good.write(to:one);try good.write(to:two)
func allow(_ url:URL,_ list:[URL]) -> Bool { FinamiSnapshotGuard.permits(url,in:folder,current:list,readable:{ _ in true }) }
try Data([0]).write(to:one)
check(!allow(one,[one,two]),"damaged target protected when only empty cash remains")
for opening: Int64 in [50_000, -50_000] {
    var balances = Database()
    balances.accounts.append(Account(id:"bal",name:"Balance",opening:opening))
    try FinamiDatabaseSafety.validate(balances)
    try JSONEncoder().encode(balances).write(to:one)
    check(!allow(one,[one,two]),"last balance protected " + String(opening))
    check(allow(two,[one,two]),"empty ledger can be discarded beside balance")
}
try good.write(to:one)
check(!allow(one,[one]),"keep final copy")
check(allow(one,[one,two]),"two healthy copies")
check(!allow(outside,[outside,one]),"reject outside paths")
check(!allow(two,[one]),"reject unknown item")
check(!FinamiSnapshotGuard.permits(one,in:folder,current:[one,two],readable:{_ in false}),"missing attachments")
var populated = Database()
populated.operations = [Operation(id:"one",kind:.expense,amount:10,date:Date(),account:cash)]
let filled = try JSONEncoder().encode(populated)
try filled.write(to:one)
check(!allow(one,[one,two]),"empty cash is not a replacement for the last ledger")
check(allow(two,[one,two]),"empty backup may be deleted")
try filled.write(to:two)
check(allow(one,[one,two]),"two populated copies")
check(!FinamiSnapshotGuard.permits(one,in:folder,current:[one,two],readable:{_ in false}),"a populated copy with missing attachments cannot replace the last ledger")
try good.write(to:two)
for i in 0..<4 {
    var item = Database()
    if i == 0 { item.obligations = old.obligations }
    if i == 1 { item.removedInstallments = old.removedInstallments }
    if i == 2 { item.subscriptions = old.subscriptions }
    if i == 3 { item.paidRecords = old.paidRecords }
    try JSONEncoder().encode(item).write(to:one)
    check(!allow(one,[one,two]),"protect contracts, archive, subscriptions and history without operations: " + String(i))
}
try filled.write(to:one)
try Data([0]).write(to:two)
check(!allow(one,[one,two]),"damaged remaining copy")
check(FileManager.default.fileExists(atPath:one.path),"tests never remove snapshots")
if failures > 0 { exit(1) }
SWIFT
swiftc -j 5 -swift-version 5 "$tmp/full.swift" "$tmp/Sort.swift" Finora/FinamiRestartCore.swift Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiHistoryQuery.swift Finora/FinamiLookOperationsCore.swift Finora/FinamiDateText.swift Finora/FinamiCore.swift Finora/FinamiAssistantCore.swift Finora/FinamiStatementSave.swift Finora/FinamiStatementRepeats.swift Finora/FinamiStatementSubscriptions.swift Finora/FinamiIncomingChoice.swift Finora/FinamiImportPreparation.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test" "$tmp"
