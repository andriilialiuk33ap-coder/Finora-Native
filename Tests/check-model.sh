#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let oldAccount = Data(#"{"id":"cash","name":"Cash","opening":10000}"#.utf8)
let oldOperation = Data(#"{"id":"old","kind":"expense","amount":1234,"date":0,"category":"test","note":"test","account":"cash","destination":""}"#.utf8)
let a=try JSONDecoder().decode(Account.self,from:oldAccount)
let o=try JSONDecoder().decode(Operation.self,from:oldOperation)
precondition(a.code=="UAH" && a.opening==10000 && o.amount==1234 && o.sourceMinor==nil && o.bankKey==nil)
var newer=o;newer.sourceMinor=100;newer.originalAmount=100;newer.originalCurrency="USD";newer.entryCurrency="USD";newer.exchangeRate="42.35"
let copy=try JSONDecoder().decode(Operation.self,from:JSONEncoder().encode(newer))
precondition(copy.sourceMinor==100 && copy.exchangeRate=="42.35")
var card = a; card.accountType="credit"; card.creditLimit=3000000
let cardCopy = try JSONDecoder().decode(Account.self,from:JSONEncoder().encode(card))
precondition(cardCopy.isCredit && cardCopy.limit==3000000 && !a.isCredit)
var transaction=o; transaction.kind = .creditRepaymentIncoming
precondition(transaction.signedNative == 1234 && transaction.expenseValue == 0)
transaction.kind = .creditRepayment
precondition(transaction.signedNative == -1234 && transaction.expenseValue == 0)
transaction.kind = .refund
precondition(transaction.signedNative == 1234 && transaction.expenseValue == -1234)
transaction.kind = .unclassifiedCredit
precondition(transaction.kind.needsReview && transaction.expenseValue == 0)
let corrected=try JSONDecoder().decode(Operation.self,from:JSONEncoder().encode(transaction))
precondition(corrected.kind == .unclassifiedCredit && corrected.amount == o.amount && corrected.date == o.date)
precondition(o.captureSource == nil)
var captured = o; captured.captureSource = "Apple Pay"
let capturedCopy = try JSONDecoder().decode(Operation.self, from: JSONEncoder().encode(captured))
precondition(capturedCopy.captureSource == "Apple Pay")
print("PASS: legacy Account/Operation decode; currency, credit, classification and capture source roundtrip")
SWIFT
swiftc "$tmp/Models.swift" "$tmp/main.swift" -o "$tmp/model-test"
"$tmp/model-test"
# Compile the actual non-UI Store extension against a small in-memory persistence adapter.
{ echo 'import Foundation'; cat Finora/Domain/Ledger/LedgerModels.swift Finora/Domain/Ledger/LedgerIndex.swift Finora/Domain/PaymentModels.swift Finora/Domain/FinancialRecords.swift Finora/Domain/Database.swift; sed -n '/^@MainActor extension Store {/,/^struct AutomationCenter:/p' Finora/AutomationView.swift | sed '$d'; cat <<'SWIFT'
struct DashboardItem: Codable {}
struct AppearancePreferences: Codable {}
struct SubscriptionRecord: Codable {}
struct PersonalReminder: Codable {}
struct ForecastPreferences: Codable {}
// Counts the events whose category is needed, also outside the main thread.
final class FinamiCategoryRule {
    static let lock = NSLock()
    static var asked = 0, main = 0
    init(_ database: Database) {}
    func category(_ note: String, kind: Kind) -> String {
        Self.lock.lock(); defer { Self.lock.unlock() }
        Self.asked += 1
        if Thread.isMainThread { Self.main += 1 }
        return "Без категорії"
    }
}
func finamiAllowedCategories(_ kind: Kind, database: Database) -> [String] {database.expenseCategories}
// The other commands are tested with the real models in check-build118.sh and check-build119.sh.
enum FinamiCommand { case answerCapture(FinamiCaptureAnswer) }
@MainActor final class Store {
    var error: String?
    var captureAnswering: Set<String> = []
    var captureIndex: FinamiCaptureIdentityIndex { FinamiCaptureBatch.index(db) }
    /// Keeps the results of started commands until the test asks for them.
    var holdResults = false
    var held: [() -> Void] = []
    func perform(_ command: FinamiCommand, completion: @escaping @MainActor (Bool) -> Void) -> Bool {
        let answer: FinamiCaptureAnswer
        switch command { case .answerCapture(let value): answer = value }
        let run: () -> Void = {
            var copy = self.db
            do { try answer.apply(to: &copy) } catch { self.error = error.localizedDescription; completion(false); return }
            completion(self.change { $0 = copy })
        }
        if holdResults { held.append(run) } else { run() }
        return true
    }
    func finishCapture(_ e: CapturedPayment, operation: Operation?, allowSeparatePayment: Bool = false, rememberAnswer: Bool = false, bindWalletCard: Bool = false, inbox: URL? = nil) -> Bool {
        var result = false
        let similar = allowSeparatePayment ? Set(captureReviewCandidates(e).map { FinamiSimilarRecord($0) }) : []
        let answer = FinamiCaptureAnswer(event: e, operation: operation, separate: similar, repeated: allowSeparatePayment, remember: rememberAnswer, bindCard: bindWalletCard)
        answerCapture(answer, inbox: inbox, completion: { result = $0 })
        return result
    }
    func smartCategory(_ merchant: String,kind: Kind) -> String {"Без категорії"}
    func allowedCategories(_ kind: Kind) -> [String] {db.expenseCategories}
    var db=Database()
    var capturePending:[CapturedPayment]=[]
    var captureRefreshInProgress=false
    var captureRetry:(queue:[String],version:UInt64,after:Date)?=nil
    var captureIdle:FinamiCaptureIdle?=nil
    var captureWarning:String?=nil
    var currentRate:Decimal?=nil
    var failWrite=false
    var writes=0
    var databaseVersion: UInt64 { UInt64(writes) }
    var storageHealthy=true
    var loading=false
    func change(_ update:(inout Database)->Void)->Bool {
        if failWrite {return false}
        var copy=db;update(&copy);db=copy;writes += 1;return true
    }
    enum AutomaticSave { case saved, postponed, failed }
    var automatic: AutomaticSave?
    func saveAutomatically(_ candidate: Database, expectedVersion: UInt64) async -> AutomaticSave {
        if let automatic { return automatic }
        guard expectedVersion == databaseVersion else { return .postponed }
        return change({ $0 = candidate }) ? .saved : .failed
    }
}
SWIFT
} > "$tmp/CaptureModels.swift"
{ echo 'import Foundation'; sed -n '/^extension FinamiCaptureBatch {/,/^}/p' Finora/FinamiCommands.swift; } > "$tmp/Returned.swift"
grep -qF 'static func returnedPurchases' "$tmp/Returned.swift"
cat > "$tmp/CaptureHarness.swift" <<'SWIFT'
import Foundation
@main struct CaptureHarness {
    @MainActor static func main() async throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:dir)}
        let s=Store();s.db.capturePreferences=CapturePreferences(walletAuto:true,messageAuto:true)
        let text="Оплата 125,50 UAH; Магазин: ATБ; Баланс 1000 UAH"
        let first=try captureMessage(text,account:cash)
        var repeatEvent=try captureMessage(text,account:cash)
        repeatEvent.date=first.date.addingTimeInterval(60)
        try CaptureInbox.enqueue(first,in:dir);try CaptureInbox.enqueue(repeatEvent,in:dir)
        s.loading=true;s.refreshCaptures(inbox:dir)
        precondition(s.db.operations.isEmpty && s.capturePending.isEmpty)
        s.loading=false;s.storageHealthy=false;s.refreshCaptures(inbox:dir)
        precondition(s.db.operations.isEmpty && s.capturePending.isEmpty)
        s.storageHealthy=true
        print("PASS: capture queue waits for healthy loaded database")
        s.refreshCaptures(inbox:dir)
        precondition(s.db.operations.count==1 && s.capturePending.count==1 && s.captureRepeat(repeatEvent))
        let restarted=Store();restarted.db=try JSONDecoder().decode(Database.self,from:JSONEncoder().encode(s.db))
        restarted.refreshCaptures(inbox:dir)
        precondition(restarted.db.operations.count==1 && restarted.capturePending.count==1)
        let duplicate=restarted.capturedOperation(repeatEvent,kind:.expense)!
        precondition(!restarted.finishCapture(repeatEvent,operation:duplicate,inbox:dir))
        precondition(restarted.db.operations.count==1)
        precondition(restarted.finishCapture(repeatEvent,operation:nil,inbox:dir))
        var later=try captureMessage(text,account:cash);later.date=first.date.addingTimeInterval(86400*20)
        try CaptureInbox.enqueue(later,in:dir);restarted.refreshCaptures(inbox:dir)
        precondition(restarted.db.operations.count==1 && restarted.capturePending.count==1)
        precondition(restarted.finishCapture(later,operation:restarted.capturedOperation(later,kind:.expense),allowSeparatePayment:true,inbox:dir))
        precondition(restarted.db.operations.count==2)
        let ranking = Store()
        var close = Operation(id: "close", kind: .expense, amount: 12550, date: first.date, note: "Other merchant", account: cash)
        var same = close; same.id = "same"; same.note = first.merchant; same.date = first.date.addingTimeInterval(-120)
        close.date = first.date.addingTimeInterval(-1)
        ranking.db.operations = [close, same]
        precondition(ranking.captureReviewCandidates(first).map(\.id) == ["same", "close"])
        precondition(ranking.db.operations == [close, same] && ranking.captureMatch(first))
        print("PASS: merchant ranking retains all similar payments and does not mutate ledger")
        var transfer = Operation(id: "transfer-leg", kind: .transfer, amount: 12550, date: first.date, note: "Internal", account: cash, destination: "target")
        transfer.destinationMinor = 12550
        let target = Account(id: "target", name: "Target")
        let incomingLeg = CapturedPayment(id: first.id, date: first.date, account: "target", currency: first.currency, minor: first.minor, merchant: first.merchant, source: first.source, incoming: true, clearPurchase: false)
        let index = FinamiCaptureIdentityIndex(operations: [transfer], accounts: [Account(id: cash, name: "Cash"), target], paid: [])
        precondition(index.candidates(incomingLeg).map(\.id) == [transfer.id] && index.candidates(first).map(\.id) == [transfer.id])
        print("PASS: both native legs of transfer are review candidates; no automatic merge")
        let fxSource = Account(id: "usd", name: "USD", currency: "USD")
        let part = FinamiBankPart(key: "part", date: first.date, amount: first.minor, note: "Synthetic", importBatch: nil, sourceBank: "Synthetic", originalAmount: nil, originalCurrency: nil, postingDate: nil)
        let grouped = Operation(id: "grouped", kind: .transfer, amount: first.minor, date: first.date.addingTimeInterval(-86400 * 5), account: fxSource.id, destination: target.id, groupedBankParts: [part], sourceMinor: 300, destinationMinor: first.minor, entryCurrency: "USD")
        let groupedIndex = FinamiCaptureIdentityIndex(operations: [grouped], accounts: [fxSource, target], paid: [])
        precondition(groupedIndex.candidates(incomingLeg).map(\.id) == [grouped.id])
        print("PASS: grouped conversion candidate uses actual bank-leg timestamp")

        let cent = try captureWallet(amount: 0.01, merchant: "Synthetic", account: cash, currency: "UAH")
        precondition(cent.minor == 1)
        print("PASS: one-kopek Apple Pay amount retained exactly")
        // A failed persistence must leave the source event in the queue and not mark it handled.
        let new=try captureMessage("Оплата 555 грн; Магазин: Test",account:cash)
        try CaptureInbox.enqueue(new,in:dir);restarted.failWrite=true;restarted.refreshCaptures(inbox:dir)
        precondition(restarted.db.operations.count==2 && !restarted.captureRepeat(new))
        let queued=try CaptureInbox.read(in:dir);precondition(queued==[new])
        restarted.failWrite=false;restarted.refreshCaptures(inbox:dir)
        precondition(restarted.db.operations.count==3 && restarted.captureRepeat(new))
        let routeStore = Store()
        routeStore.db.accounts = [Account(id:"card-a",name:"Test debit"), Account(id:"card-b",name:"Test credit")]
        let key = finamiWalletAliasKey("Test Card 1234")!
        routeStore.db.capturePreferences = CapturePreferences(walletAuto:true,messageAuto:true,walletBindings:[key:"card-a"])
        let w = try captureWallet(amount:503.20,merchant:"Test Shop",account:key,currency:"UAH")
        try CaptureInbox.enqueue(w,in:dir); routeStore.refreshCaptures(inbox:dir)
        precondition(routeStore.db.operations.count == 1 && routeStore.db.operations[0].account == "card-a")
        var bank = try captureMessage("Купівля 503.20UAH Test Shop VINNITSA UA 26-11-2026 16:20",account:"card-b")
        bank.date = w.date
        try CaptureInbox.enqueue(bank,in:dir); routeStore.refreshCaptures(inbox:dir)
        precondition(routeStore.db.operations.count == 1 && routeStore.capturePending.count == 1 && routeStore.captureMatch(bank))
        precondition(routeStore.finishCapture(bank,operation:nil,inbox:dir))
        let unknown = try captureWallet(amount:77,merchant:"Test Shop",account:"wallet:unknown",currency:"UAH")
        try CaptureInbox.enqueue(unknown,in:dir); routeStore.refreshCaptures(inbox:dir)
        precondition(routeStore.capturePending.count == 1 && routeStore.capturePending[0].account.isEmpty && routeStore.db.operations.count == 1)
        precondition(routeStore.finishCapture(unknown,operation:nil,inbox:dir))
        print("PASS: actual Store wallet alias routing, cross-account duplicate review, unknown card inbox")
        routeStore.captureWarning="old warning"
        routeStore.refreshCaptures(inbox:dir)
        precondition(routeStore.capturePending.isEmpty && routeStore.captureWarning == nil && routeStore.db.operations.count == 1)
        print("PASS: empty inbox clears stale status without financial mutations")
        // Build 54: valid files must progress while an unreadable file remains untouched.
        let batch = Store(); batch.db.capturePreferences = CapturePreferences(walletAuto:true,messageAuto:true)
        let broken = dir.appendingPathComponent("damaged.json")
        let brokenData = Data("broken JSON".utf8)
        try brokenData.write(to:broken)
        let a = try captureWallet(amount:11,merchant:"A",account:cash,currency:"UAH")
        let b = try captureWallet(amount:22,merchant:"B",account:cash,currency:"UAH")
        var replay = try captureWallet(amount:11,merchant:"A",account:cash,currency:"UAH"); replay.date = a.date.addingTimeInterval(1)
        let incoming = try captureMessage("Зарахування 1000 UAH; Магазин: Test",account:cash)
        for e in [a,b,replay,incoming] { try CaptureInbox.enqueue(e,in:dir) }
        batch.failWrite=true; batch.refreshCaptures(inbox:dir)
        precondition(batch.db.operations.isEmpty && batch.capturePending.count == 4 && batch.captureWarning != nil)
        precondition(try! CaptureInbox.scan(in:dir).events.count == 4)
        print("PASS: failed capture batch leaves every event queued")
        batch.failWrite=false; batch.refreshCaptures(inbox:dir)
        precondition(batch.writes == 1 && batch.db.operations.count == 2 && batch.capturePending.count == 2)
        print("PASS: two clear payments committed with one durable write; staged duplicate and incoming remain for review")
        precondition(try! Data(contentsOf:broken) == brokenData && batch.captureWarning != nil)
        print("PASS: damaged file isolated and preserved without blocking valid payments")
        precondition(batch.capturePending.contains(where:{$0.id == replay.id}) && batch.capturePending.contains(where:{$0.id == incoming.id}))
        batch.refreshCaptures(inbox:dir)
        precondition(batch.writes == 1 && batch.db.operations.count == 2 && batch.captureWarning != nil)
        print("PASS: repeated refresh does not duplicate accepted events or clear damage warning")
        try FileManager.default.removeItem(at:broken)
        batch.refreshCaptures(inbox:dir)
        precondition(batch.captureWarning == nil && batch.capturePending.count == 2)
        print("PASS: warning clears after queue file is repaired")
        // Build 107: incomplete events wait for a person, whatever automatic modes are enabled.
        let partial = Store(); partial.db.capturePreferences = CapturePreferences(walletAuto:true,messageAuto:true)
        let partialDir = dir.appendingPathComponent("partial",isDirectory:true)
        let blank = finamiWalletPayment(amount:"0.0",merchant:" ",account:cash,currency:"UAH")
        let abroad = finamiWalletPayment(amount:"$12.05",merchant:"Cafe",account:cash,currency:"UAH")
        let unclear = try captureMessage("Переказ 77 UAH. Картка *1234. Баланс 500 UAH",account:cash)
        for e in [blank,abroad,unclear] { try CaptureInbox.enqueue(e,in:partialDir) }
        partial.refreshCaptures(inbox:partialDir)
        precondition(partial.db.operations.isEmpty && partial.writes == 0 && partial.capturePending.count == 3)
        let converted = partial.capturePending.first { $0.id == abroad.id }!
        precondition(converted.account == cash && converted.currency == "UAH" && converted.amountMissing == true && converted.amountHint == "12.05 USD")
        precondition(partial.capturePending.allSatisfy { partial.capturedOperation($0,kind:.expense) == nil })
        var filled = partial.capturePending.first { $0.id == blank.id }!; filled.minor = 4550; filled.amountMissing = nil
        precondition(partial.finishCapture(filled,operation:partial.capturedOperation(filled,kind:.expense),inbox:partialDir))
        precondition(partial.db.operations.map(\.amount) == [4550] && partial.capturePending.count == 2)
        precondition(try! CaptureInbox.scan(in:partialDir).events.count == 2)
        print("PASS: missing amount, foreign amount and unknown direction wait for review; entered amount is saved once")
        // Build 108: an event marked by an older parser is never posted without a person.
        let upgraded = Store(); upgraded.db.capturePreferences = CapturePreferences(walletAuto:true,messageAuto:true)
        let upgradedDir = dir.appendingPathComponent("upgraded",isDirectory:true)
        var earlier = try captureWallet(amount:33,merchant:"Old",account:cash,currency:"UAH"); earlier.rules = nil
        try CaptureInbox.enqueue(earlier,in:upgradedDir)
        upgraded.refreshCaptures(inbox:upgradedDir)
        precondition(upgraded.db.operations.isEmpty && upgraded.capturePending.map(\.id) == [earlier.id])
        precondition(finamiCaptureReasons(upgraded.capturePending[0],state:.init()) == ["Отримано попередньою версією, перевір"])
        print("PASS: events of an older parser wait for review")
        // Learned answers complete a similar event, but only the user saves it.
        let taught = Store(); taught.db.capturePreferences = CapturePreferences(walletAuto:true,messageAuto:true)
        let taughtDir = dir.appendingPathComponent("taught",isDirectory:true)
        func transferText(_ amount: String) -> String { "Переказ " + amount + " UAH. Картка *1234. Баланс 500 UAH" }
        let question = try captureMessage(transferText("77"),account:cash)
        try CaptureInbox.enqueue(question,in:taughtDir); taught.refreshCaptures(inbox:taughtDir)
        precondition(taught.captureStates()[question.id]?.ready == nil)
        var answered = taught.capturePending[0]; answered.account = cash; answered.directionUnknown = nil
        precondition(answered.templateKey == question.templateKey)
        precondition(taught.finishCapture(answered,operation:taught.capturedOperation(answered,kind:.expense),rememberAnswer:true,inbox:taughtDir))
        precondition(taught.db.captureLessons?.items.count == 1 && taught.db.operations.count == 1)
        taught.db.accounts[0].lastFour = "1234"
        let next = try captureMessage(transferText("88"),account:cash)
        try CaptureInbox.enqueue(next,in:taughtDir); taught.refreshCaptures(inbox:taughtDir)
        precondition(taught.db.operations.count == 1 && taught.capturePending.count == 1)
        let ready = taught.captureStates()[next.id]!.ready!
        precondition(ready.operation.kind == .expense && ready.operation.amount == 8800 && ready.event.directionUnknown == nil && ready.confirmations == 1)
        // Build 109: a suggestion that no longer holds is not saved, even if its button is still visible.
        let savedLessons = taught.db.captureLessons
        taught.db.captureLessons = nil
        precondition(!taught.confirmSuggestion(ready,inbox:taughtDir) && taught.db.operations.count == 1 && taught.captureWarning != nil)
        taught.db.captureLessons = savedLessons
        // Build 119: until the answer is on the disk, the event stays, and a second tap is not a second answer.
        taught.holdResults = true
        precondition(taught.confirmSuggestion(ready,inbox:taughtDir) && !taught.confirmSuggestion(ready,inbox:taughtDir))
        let waitingEvents = try CaptureInbox.read(in:taughtDir)
        precondition(taught.held.count == 1 && taught.captureAnswering == [next.id] && taught.db.operations.count == 1)
        precondition(waitingEvents.map(\.id) == [next.id] && taught.capturePending.map(\.id) == [next.id])
        taught.holdResults = false
        for run in taught.held { run() }
        let afterAnswer = try CaptureInbox.read(in:taughtDir)
        precondition(afterAnswer.isEmpty && taught.captureAnswering.isEmpty && taught.capturePending.isEmpty)
        precondition(!taught.confirmSuggestion(ready,inbox:taughtDir))
        precondition(taught.db.operations.count == 2 && taught.db.captureLessons?.items.values.first?.confirmations == 2)
        // 2026-12-23: «Підтвердити N». Each answer changes the lesson of the next one; two equal purchases need a person.
        let several = Store(); several.db = taught.db
        let severalDir = dir.appendingPathComponent("several",isDirectory:true)
        for amount in ["91","92","93"] { try CaptureInbox.enqueue(try captureMessage(transferText(amount),account:cash),in:severalDir) }
        several.refreshCaptures(inbox:severalDir)
        let offered = several.capturePending.compactMap { several.captureStates()[$0.id]?.ready }
        precondition(offered.count == 3)
        var twin = offered[1]; twin = .init(event:twin.event,operation:{ var o = twin.operation; o.amount += 1; return o }(),confirmations:twin.confirmations)
        var confirmed: [Int] = []
        several.confirmSuggestions([offered[0],twin,offered[2]],inbox:severalDir) { confirmed.append($0) }
        precondition(confirmed == [2] && several.db.operations.count == 4 && several.capturePending.map(\.id) == [offered[1].event.id])
        several.confirmSuggestions(offered,inbox:severalDir) { confirmed.append($0) }
        precondition(confirmed == [2,1] && several.capturePending.isEmpty && several.db.operations.count == 5)
        several.confirmSuggestions(offered,inbox:severalDir) { confirmed.append($0) }
        precondition(confirmed == [2,1,0] && several.db.operations.count == 5)
        print("PASS: all suggestions are confirmed at once, a changed one stays, nothing is saved twice")
        let restoredLessons = try JSONDecoder().decode(Database.self,from:JSONEncoder().encode(taught.db))
        precondition(restoredLessons.captureLessons == taught.db.captureLessons)
        print("PASS: an earlier answer is offered, never posted by itself, counted and saved")
        // An unknown Apple Pay card is linked only when the user asks, and an existing link is kept.
        var walletCard = try captureWallet(amount:12,merchant:"Cafe",account:"wallet:new",currency:"UAH")
        walletCard = taught.routedCapture(walletCard)
        precondition(walletCard.account.isEmpty && walletCard.walletKey == "wallet:new")
        walletCard.account = cash
        precondition(taught.finishCapture(walletCard,operation:taught.capturedOperation(walletCard,kind:.expense),allowSeparatePayment:true,bindWalletCard:true,inbox:taughtDir))
        precondition(taught.db.capturePreferences?.walletBindings == ["wallet:new":cash] && taught.db.capturePreferences?.walletAuto == true)
        print("PASS: reviewed Apple Pay card is linked to its account")
        // Build 109: a reported balance stays with the account of its message. The account is changed directly here,
        // without any screen, between two accounts in the same currency.
        func balanceStore() throws -> (Store, CapturedPayment, URL) {
            let store = Store()
            store.db.accounts = [Account(id:"first",name:"First"),Account(id:"second",name:"Second")]
            let folder = dir.appendingPathComponent(UUID().uuidString,isDirectory:true)
            try CaptureInbox.enqueue(captureMessage("Оплата 100 UAH; Магазин: Test; Доступно: 500 UAH",account:"first"),in:folder)
            store.refreshCaptures(inbox:folder)
            return (store,store.capturePending[0],folder)
        }
        let (kept,keptEvent,keptDir) = try balanceStore()
        precondition(keptEvent.reportedAvailable == 50000 && keptEvent.balanceAccount == "first")
        precondition(kept.finishCapture(keptEvent,operation:kept.capturedOperation(keptEvent,kind:.expense),inbox:keptDir))
        precondition(kept.db.balanceObservations?["first"]?.available == 50000 && kept.db.balanceObservations?.count == 1)
        let (changedStore,changedEvent,changedDir) = try balanceStore()
        var elsewhere = changedEvent; elsewhere.account = "second"
        precondition(changedStore.finishCapture(elsewhere,operation:changedStore.capturedOperation(elsewhere,kind:.expense),inbox:changedDir))
        precondition(changedStore.db.operations.map(\.account) == ["second"] && (changedStore.db.balanceObservations ?? [:]).isEmpty)
        let unknownBalance = Store()
        unknownBalance.db.accounts = [Account(id:"first",name:"First")]
        var unrouted = unknownBalance.routedCapture(try captureMessage("Оплата 100 UAH; Магазин: Test; Доступно: 500 UAH",account:"auto"))
        precondition(unrouted.account.isEmpty && unrouted.balanceAccount == nil)
        unrouted.account = "first"
        precondition(unknownBalance.finishCapture(unrouted,operation:unknownBalance.capturedOperation(unrouted,kind:.expense),inbox:changedDir))
        precondition(unknownBalance.db.operations.count == 1 && (unknownBalance.db.balanceObservations ?? [:]).isEmpty)
        print("PASS: a reported balance never moves to another or guessed account")
        // Legacy databases missing new optional fields still decode.
        let old=try JSONDecoder().decode(Database.self,from:JSONEncoder().encode(Database()))
        precondition(old.captureMessageFingerprints==nil)
        // Build 117: the background check. Events leave the queue only after they are saved.
        FinamiCategoryRule.asked = 0; FinamiCategoryRule.main = 0
        let quiet = Store(); quiet.db.capturePreferences = CapturePreferences(walletAuto:true,messageAuto:true)
        let quietDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:quietDir)}
        let quietEvent = try captureWallet(amount:31,merchant:"Quiet",account:cash,currency:"UAH")
        try CaptureInbox.enqueue(quietEvent,in:quietDir)
        quiet.automatic = .postponed
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        let afterPostponed = try CaptureInbox.read(in:quietDir)
        precondition(quiet.writes == 0 && afterPostponed == [quietEvent] && quiet.capturePending.map(\.id) == [quietEvent.id] && quiet.captureWarning != nil && quiet.captureRetry == nil && !quiet.captureRefreshInProgress)
        print("PASS: a postponed current batch is visible but never written")
        quiet.captureRefreshInProgress = true; quiet.refreshCaptures(inbox:quietDir)
        precondition(quiet.writes == 0 && quiet.capturePending.map(\.id) == [quietEvent.id])
        quiet.captureRefreshInProgress = false; quiet.automatic = .failed
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        let afterFailed = try CaptureInbox.read(in:quietDir)
        precondition(afterFailed == [quietEvent] && quiet.capturePending.count == 1 && quiet.captureWarning != nil && quiet.captureRetry != nil)
        quiet.automatic = nil
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        precondition(quiet.writes == 0)
        await quiet.refreshCapturesInBackground(inbox:quietDir, force:true)
        let afterSaved = try CaptureInbox.read(in:quietDir)
        precondition(quiet.writes == 1 && quiet.db.operations.count == 1 && afterSaved.isEmpty && quiet.capturePending.isEmpty && quiet.captureWarning == nil)
        print("PASS: a failed batch stays queued and waits, and a saved one leaves the queue")
        // Build 118: the whole batch is prepared outside the main thread, and an unchanged suspicious event costs nothing.
        precondition(FinamiCategoryRule.asked == 3 && FinamiCategoryRule.main == 0)
        let copyOfSaved = CapturedPayment(date:quietEvent.date,account:quietEvent.account,currency:quietEvent.currency,minor:quietEvent.minor,merchant:quietEvent.merchant,source:quietEvent.source,incoming:false,clearPurchase:true)
        try CaptureInbox.enqueue(copyOfSaved,in:quietDir)
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        precondition(quiet.writes == 1 && quiet.capturePending.map(\.id) == [copyOfSaved.id] && quiet.captureIdle?.events.map(\.id) == [copyOfSaved.id])
        precondition(FinamiCategoryRule.asked == 3)
        quiet.capturePending = []; quiet.captureWarning = "old"
        quiet.captureIdle = quiet.captureIdle.map { FinamiCaptureIdle(events:$0.events,unreadable:$0.unreadable,version:$0.version,pending:$0.pending,warnings:["remembered"]) }
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        precondition(quiet.capturePending.map(\.id) == [copyOfSaved.id] && quiet.captureWarning == "remembered")
        let newer = try captureWallet(amount:77,merchant:"Newer",account:cash,currency:"UAH")
        try CaptureInbox.enqueue(newer,in:quietDir)
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        let afterNewer = try CaptureInbox.read(in:quietDir)
        precondition(quiet.writes == 2 && quiet.db.operations.count == 2 && afterNewer.map(\.id) == [copyOfSaved.id] && quiet.captureWarning == nil && quiet.captureIdle == nil)
        try CaptureInbox.enqueue(newer,in:quietDir)
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        let afterOld = try CaptureInbox.read(in:quietDir)
        precondition(quiet.writes == 2 && afterOld.map(\.id) == [copyOfSaved.id])
        try Data("broken".utf8).write(to:quietDir.appendingPathComponent("broken.json"))
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        precondition(quiet.captureWarning?.contains("1") == true && quiet.captureIdle?.unreadable == 1)
        _ = quiet.change { $0.budget = 5 }
        quiet.db.operations.removeAll(); _ = quiet.change { $0.budget = 6 }
        await quiet.refreshCapturesInBackground(inbox:quietDir)
        precondition(quiet.db.operations.map(\.id) == [copyOfSaved.id] && FinamiCategoryRule.main == 0)
        print("PASS: the batch is prepared in the background, and the same queue and database are not checked twice")
        print("PASS: actual Store duplicate guard, replay after restart, explicit separate purchase, failed persistence retry, database compatibility")
    }
}
SWIFT
swiftc Finora/FinamiDateText.swift Finora/FinamiIntelligenceCore.swift Finora/BankCore.swift Finora/FinamiScanCore.swift Finora/MoneyCore.swift Finora/AutomationCore.swift "$tmp/CaptureModels.swift" "$tmp/CaptureHarness.swift" Finora/FinamiRecurrence.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCaptureCore.swift "$tmp/Returned.swift" Finora/FinamiBalanceCore.swift -o "$tmp/capture-test"
"$tmp/capture-test"
