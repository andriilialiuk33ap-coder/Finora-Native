#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself.
if grep -nE 'startSaving\(|changeInBackground\(' Finora/FinamiSubscriptionViews.swift Finora/FinamiAccountViews.swift Finora/FinamiObligationViews.swift \
  Finora/FinamiOperations.swift Finora/FinamiNextViews.swift Finora/FinamiReminderViews.swift; then
  echo "FAIL: an editor saves its record only with a checked command"; exit 1
fi
test "$(cat Finora/*.swift | grep -cE '_conflicts *= *State\(initialValue: *FinamiEditConflictGuard\(edit\)\)')" = 6
if grep -rnE 'ReminderScheduler\.(cancel|set|schedule)' Finora --include='*.swift'; then
  echo "FAIL: only FinamiReminderSync changes the notifications of reminders"; exit 1
fi
test "$(grep -c 'holdReminders(for: ' Finora/FinamiStore.swift)" = 2
test "$(grep -c 'releaseReminders(saved: true)' Finora/FinamiStore.swift)" = 2
test "$(grep -c 'releaseReminders(saved: false)' Finora/FinamiStore.swift)" = 2
echo "PASS: checked editors, and every write keeps reminders and notifications together"

source Tests/model-safety-fixture.sh
# The real reminder and capture settings instead of the short ones of the fixture.
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every name, date and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
check(finamiSafeProgressFraction(paid: 10, target: 20, masked: false) == 0.5, "B138 installment progress")
check(finamiSafeProgressFraction(paid: 30, target: 20, masked: false) == 1 && finamiSafeProgressFraction(paid: 10, target: 0, masked: false) == 0 && finamiSafeProgressFraction(paid: 10, target: 20, masked: true) == 0, "B138 invalid or hidden installment progress")
func result(_ command: FinamiCommand, _ d: Database) -> Database? {
    var copy = d
    do { try command.apply(to: &copy); return copy } catch { return nil }
}
func reason(_ command: FinamiCommand, _ d: Database) -> FinamiEditConflict? {
    var copy = d
    do { try command.apply(to: &copy); return nil } catch { return error as? FinamiEditConflict }
}
func related(_ conflict: FinamiEditConflict?) -> Bool {
    if case .related(let text)? = conflict { return !text.isEmpty }
    return false
}
func editor<Record: Identifiable & Equatable>(_ given: Record, _ records: [Record]) -> FinamiEditConflictGuard<Record> {
    FinamiEditConflictGuard(records.contains { $0.id == given.id } ? FinamiEdit.saved(given) : FinamiEdit.new(given))
}
// Not try?: it would not tell a new record from a conflict.
func problem(_ conflicts: FinamiEditConflictGuard<SubscriptionRecord>, _ records: [SubscriptionRecord]) -> FinamiEditConflict? {
    do { try conflicts.place(of: "s", in: records); return nil } catch { return error as? FinamiEditConflict }
}
let december = Date(timeIntervalSince1970: 1_796_900_000), january = december.addingTimeInterval(31 * 86_400)

// The guard itself.
let first = SubscriptionRecord(id: "s", name: "Music", amount: 10_000, next: december)
var moved = first
moved.next = january
let conflicts = editor(first, [first])
check(conflicts.opened == first, "the given values are kept")
check(problem(conflicts, [first]) == nil, "an unchanged record has no conflict")
check(problem(conflicts, [moved]) == .changed, "a newer record is a conflict")
check(problem(conflicts, []) == .removed, "a removed record is another conflict")
check(problem(editor(first, []), []) == nil, "a new record has nothing to compare")
let late = editor(first, [])
check(late.opened == nil, "a new record stays new")
check(problem(late, [first]) == .changed, "a new record cannot replace a saved one")
check(problem(editor(first, [moved]), [moved]) == .changed, "an editor that was opened with an old copy is a conflict too")
check(problem(FinamiEditConflictGuard(FinamiEdit.saved(first)), []) == .removed, "a saved record that is missing was removed, it is not new")

// The example of the review: 10 December, then 10 January, then the old draft.
var base = Database()
base.subscriptions = [first, SubscriptionRecord(id: "other", name: "Video", amount: 5_000, next: december)]
var renamed = first
renamed.name = "Music Family"
let rename = FinamiCommand.saveSubscription(renamed, editor(first, base.subscriptions ?? []))
var paid = base
paid.subscriptions?[0] = moved
check(reason(rename, paid) == .changed, "an old draft cannot move the next payment back")
var unrelated = base
unrelated.subscriptions?[1].amount = 9_900
unrelated.budget = 777
unrelated.operations.append(Operation(id: "new", amount: 100, date: december))
let merged = result(rename, unrelated)!
let expectedSubscriptions = [renamed, unrelated.subscriptions![1]]
check(merged.subscriptions! == expectedSubscriptions, "other records of the same kind stop nobody and stay")
check(merged.budget == 777 && merged.operations.count == 1, "so does all other data")
check(reason(rename, merged) == .changed, "the same command cannot be applied twice")
var gone = base
gone.subscriptions?.removeFirst()
let removeFirst = FinamiCommand.removeSubscription("s", editor(first, base.subscriptions ?? []))
check(reason(rename, gone) == .removed, "a removed record does not come back")
check(reason(removeFirst, gone) == .removed, "and cannot be removed twice")
check(reason(removeFirst, paid) == .changed, "a newer record cannot be removed from an old editor")
check(result(removeFirst, base)!.subscriptions!.map(\.id) == ["other"], "an unchanged record can be removed")

// Contracts.
let loan = Obligation(id: "loan", kind: .installment, name: "Phone", target: 100_000, paid: 20_000, monthly: 10_000, due: december)
let goal = Obligation(id: "goal", kind: .goal, name: "Trip", target: 50_000)
base.obligations = [loan, goal]
base.partnerGroups = [FinamiPartnerGroup(id: "g", name: "Partner", limit: 500_000, obligationIDs: ["loan"])]
base.reminders = [PersonalReminder(id: "r1", title: "Phone", date: december, linkedID: "loan"), PersonalReminder(id: "r2", title: "Trip", date: december, linkedID: "goal")]
var changedLoan = loan
changedLoan.paid = 30_000
let payment = Operation(id: "payment", kind: .creditRepayment, amount: 10_000, date: december, account: cash)
let pay = FinamiCommand.saveObligation(changedLoan, payment: FinamiEditorPayment(before: loan, operation: payment), editor(loan, base.obligations))
let payed = result(pay, base)!
check(payed.obligations == [changedLoan, goal], "a contract is saved")
check(payed.operations == [payment], "together with its payment")
check(reason(pay, payed) == .changed, "a repeated command does not record the payment twice")
var bankChanged = base
bankChanged.obligations[0].creditBank = "mono"
check(reason(pay, bankChanged) == .changed, "every field of a contract counts")
var loanGone = base
loanGone.obligations.removeFirst()
check(reason(pay, loanGone) == .removed, "a removed contract does not come back")
var noCash = base
noCash.accounts = [Account(id: "usd", name: "Dollars", currency: "USD")]
check(related(reason(pay, noCash)), "a payment without its account is refused, not skipped")
var dollarCash = base
dollarCash.accounts[0].currency = "USD"
check(related(reason(pay, dollarCash)), "also if the account has another currency now")
let archive = FinamiCommand.removeObligation("loan", FinamiEditConflictGuard(saved: loan))
let archived = result(archive, base)!
check(archived.obligations == [goal], "an installment leaves the plan")
check(archived.removedInstallments! == [loan], "and moves to the archive")
check(archived.reminders!.map(\.id) == ["r2"], "its reminders are removed")
check(archived.partnerGroups![0].obligationIDs.isEmpty, "and so is its place in a partner group")
let without = result(.removeObligation("goal", FinamiEditConflictGuard(saved: goal)), base)!
check(without.obligations == [loan] && without.removedInstallments == nil, "a goal is removed without the archive")
check(without.reminders!.map(\.id) == ["r1"], "with its own reminders only")
check(reason(archive, bankChanged) == .changed, "an old list cannot remove a newer contract")
check(reason(archive, loanGone) == .removed, "or the same contract twice")

// Accounts. The bank balance is fixed, but the journal can change before the turn of the command.
let card = Account(id: "card", name: "Card", opening: 1_000)
base.accounts.append(card)
var namedCard = card
namedCard.name = "Main card"
let reconcile = FinamiCommand.saveAccount(namedCard, balance: FinamiBankBalance(net: 50_000, date: january, estimated: true), editor(card, base.accounts))
func balance(_ d: Database?) -> Int64? {
    guard let d, let account = d.accounts.first(where: { $0.id == "card" }) else { return nil }
    return FinamiLedgerIndex(operations: d.operations, accounts: d.accounts).balanceAt(account, date: january)
}
var spent = base
spent.operations.append(Operation(id: "spent", kind: .expense, amount: 7_000, date: december, account: "card"))
let early = result(reconcile, base)!, after = result(reconcile, spent)!
check(balance(early) == 50_000 && balance(after) == 50_000, "the bank balance stays exact")
let earlyCard = early.accounts[1], afterCard = after.accounts[1]
check(earlyCard.opening == 50_000 && afterCard.opening == 57_000, "the opening balance is calculated with the newest journal")
check(afterCard.name == "Main card" && afterCard.reconciliationEstimated == true, "with everything else from the editor")
var dollars = card
dollars.currency = "USD"
let convert = FinamiCommand.saveAccount(dollars, balance: nil, editor(card, base.accounts))
check(result(convert, base) != nil, "the currency of an empty account can change")
check(related(reason(convert, spent)), "but not after its first operation")

// Operations.
let coffee = Operation(id: "coffee", kind: .expense, amount: 5_000, date: december, category: "Без категорії", note: "Morning Beans", account: "card")
base.operations = [coffee, Operation(id: "last", amount: 1, date: december)]
var sorted = coffee
sorted.category = "☕ Кава"
let categorize = FinamiCommand.saveOperation(sorted, currencies: ["card": "UAH"], learn: true, editor(coffee, base.operations))
var ruled = base
ruled.merchantRules = ["expense:other shop": "Інше"]
let learned = result(categorize, ruled)!
check(learned.operations.map(\.id) == ["last", "coffee"], "an edited operation moves to the end, as before")
check(learned.operations[1] == sorted, "with its new category")
let rules = learned.merchantRules!
check(rules.count == 2 && rules["expense:other shop"] == "Інше", "a learned category keeps newer rules")
var otherCurrency = base
otherCurrency.accounts[1].currency = "USD"
check(related(reason(categorize, otherCurrency)), "amounts calculated for another currency are refused")
var edited = base
edited.operations[0].note = "Changed elsewhere"
let removeCoffee = FinamiCommand.removeOperation("coffee", editor(coffee, base.operations))
check(reason(categorize, edited) == .changed, "a newer operation is not overwritten")
check(reason(removeCoffee, edited) == .changed, "or removed")
check(result(removeCoffee, base)!.operations.map(\.id) == ["last"], "an unchanged operation can be removed")

// Reminders.
let reminder = base.reminders![0]
var postponed = reminder
postponed.date = january
let allReminders = base.reminders!
let postpone = FinamiCommand.saveReminder(postponed, editor(reminder, allReminders))
check(result(postpone, base)!.reminders! == [postponed, allReminders[1]], "a reminder keeps its place")
var renewed = base
renewed.reminders?[0].date = january.addingTimeInterval(60)
check(reason(postpone, renewed) == .changed, "a payment that moved its reminder wins")
let fresh = PersonalReminder(id: "fresh", title: "New", date: january, linkedID: "loan")
let addFresh = FinamiCommand.saveReminder(fresh, editor(fresh, allReminders))
check(result(addFresh, base)!.reminders!.count == 3, "a new reminder can be added")
check(related(reason(addFresh, loanGone)), "but not for a payment that is already removed")
check(result(postpone, loanGone) != nil, "an older reminder without its payment can still be edited")
check(result(.removeReminders(allReminders), base)!.reminders!.isEmpty, "unchanged reminders can be removed")
check(reason(.removeReminders([reminder]), renewed) == .changed, "a newer reminder stays")

// The USDT journal and partner groups.
let income = FinamiExchangeRecord(id: "in", kind: "income", date: december, units: 500)
let receipt = Operation(id: "receipt", kind: .income, amount: 20_000, date: january, account: "card", sourceBank: "Test")
base.exchangeDiary = [income]
base.operations.append(receipt)
let sale = FinamiExchangeRecord(id: "out", kind: "sale", date: january, units: 400, receivedUAH: 20_000, rate: "42", linkedReceiptIDs: ["receipt"])
let sell = FinamiCommand.saveExchange(sale, editor(sale, [income]))
check(result(sell, base)!.exchangeDiary! == [income, sale], "a sale with its receipt is saved")
var noReceipt = base
noReceipt.operations.removeAll { $0.id == "receipt" }
var emptied = base
emptied.exchangeDiary = [FinamiExchangeRecord(id: "in", kind: "income", date: december, units: 300)]
check(related(reason(sell, noReceipt)), "a sale is checked with the newest receipts")
check(reason(sell, emptied) != nil, "and with the newest balance")
var sold = base
sold.exchangeDiary = [income, sale]
check(related(reason(.removeExchange("in", FinamiEditConflictGuard(saved: income)), sold)), "the balance never becomes negative")
check(result(.removeExchange("out", FinamiEditConflictGuard(saved: sale)), sold)!.exchangeDiary! == [income], "a sale can be removed")
let group = base.partnerGroups![0]
var bigger = group
bigger.limit = 900_000
let resize = FinamiCommand.savePartnerGroup(bigger, editor(group, [group]))
check(result(resize, base)!.partnerGroups! == [bigger], "a partner group is saved")
var groupWithoutLoan = base
groupWithoutLoan.obligations = [goal]
check(related(reason(resize, groupWithoutLoan)), "a group cannot keep a removed contract")
let second = FinamiPartnerGroup(id: "second", name: "Second", limit: 1_000, obligationIDs: ["loan"])
check(related(reason(.savePartnerGroup(second, editor(second, [group])), base)), "a contract belongs to one group")
check(result(.removePartnerGroup("g", FinamiEditConflictGuard(saved: group)), base)!.partnerGroups!.isEmpty, "an unchanged group can be removed")
check(reason(.removePartnerGroup("g", FinamiEditConflictGuard(saved: bigger)), base) == .changed, "a newer group stays")
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift "$tmp/main.swift" -o "$tmp/commands"
"$tmp/commands"

# Reminders: failures, changes on other screens and the end of the process after every step.
{ echo 'import Foundation'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Reminder.swift"
cat > "$tmp/Harness.swift" <<'SWIFT'
import Foundation
extension FinamiLocalList {
    var items: [String] { (try? read()) ?? ["unreadable"] }
    func put(_ items: [String]) { try! write(items) }
}
enum Failure: Error { case step }
let now = Date(timeIntervalSince1970: 1_800_000_000)
let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
/// Everything that is still there after the process ends.
struct Remains: Equatable {
    let saved: [PersonalReminder]
    let shown: [String: PersonalReminder]
    let list: [String]
}
struct Interference {
    let step: String
    let value: [PersonalReminder]
    let refused: Bool
}
/// The database, the notifications and the list of one iPhone.
@MainActor final class Phone {
    var saved: [PersonalReminder]
    var shown: [String: PersonalReminder]
    var failing = Set<String>()
    var interference: [Interference] = []
    var usable = true
    var remains: [Remains] = []
    private(set) var reports = 0
    private(set) var questions = 0
    let list: FinamiLocalList
    private(set) lazy var sync = FinamiReminderSync(center: center, list: FinamiServiceList(file: list.file), saved: { self.usable ? self.saved : nil },
                                                    report: { _ in self.reports += 1 }, now: { now })
    init(_ start: Remains) {
        saved = start.saved
        shown = start.shown
        list = FinamiLocalList(file: folder.appendingPathComponent(UUID().uuidString))
        list.put(start.list)
    }
    private var center: FinamiReminderCenter {
        FinamiReminderCenter(allow: { asks in
            if asks { self.questions += 1 }
            await self.pass("allow")
            if self.failing.contains("allow") { throw Failure.step }
        }, set: { reminder in
            await self.pass("before set")
            // All notifications or none of them.
            if self.failing.contains("set") { self.shown[reminder.id] = nil; throw Failure.step }
            self.shown[reminder.id] = reminder
            await self.pass("after set")
        }, clear: { id in
            self.shown[id] = nil
            self.remember()
        }, shown: { Set(self.shown.keys) })
    }
    private func pass(_ step: String) async {
        remember()
        if let next = interference.first, next.step == step {
            interference.removeFirst()
            write(next.value, refused: next.refused)
        }
        await Task.yield()
        remember()
    }
    func remember() {
        let state = Remains(saved: saved, shown: shown, list: list.items)
        if remains.last != state { remains.append(state) }
    }
    func forget() { list.put([]) }
    /// The same order as in Store: hold, replace the file, release.
    func write(_ value: [PersonalReminder], refused: Bool = false, byPerson: Bool = true) {
        sync.hold(finamiChangedReminders(saved, value), byPerson: byPerson)
        remember()
        if !refused { saved = value }
        remember()
        if sync.release(saved: !refused) { sync.start() }
        remember()
    }
    func settle() async {
        // A change during this pass adds one more pass after it.
        for _ in 0..<6 { await sync.start().value }
        remember()
    }
    /// What the saved reminders need. Nothing else may be shown.
    var expected: [String: PersonalReminder] {
        Dictionary(uniqueKeysWithValues: saved.filter { finamiReminderNotifies($0, now: now) }.map { ($0.id, $0) })
    }
}
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
@main struct Harness {
    @MainActor static func main() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func reminder(_ title: String, _ offset: Double, _ recurrence: ReminderRepeat = .once, enabled: Bool = true) -> PersonalReminder {
            PersonalReminder(id: "r", title: title, date: now.addingTimeInterval(offset), enabled: enabled, recurrence: recurrence)
        }
        let notifies = [reminder("a", 1), reminder("a", -1), reminder("a", -1, .monthly), reminder("a", 1, enabled: false)].map { finamiReminderNotifies($0, now: now) }
        check(notifies == [true, false, true, false], "a disabled or past reminder has no notifications")
        let other = PersonalReminder(id: "other", title: "Other", date: now.addingTimeInterval(60))
        let oldest = reminder("a", 1), newest = reminder("b", 1)
        check(finamiChangedReminders([other], [other]).isEmpty, "the same reminders have no changes")
        check(finamiChangedReminders([other], [other, oldest]) == ["r"], "an added reminder is found")
        check(finamiChangedReminders([oldest, other], [other, newest]) == ["r"], "a changed reminder is found in any order")
        check(finamiChangedReminders([other], []) == ["other"], "a removed reminder is found")

        let values: [[PersonalReminder]] = [[], [reminder("old", 500)], [reminder("old", -500)], [reminder("old", -500, .monthly)], [reminder("old", 500, enabled: false)]]
        let drafts: [[PersonalReminder]] = [[], [reminder("new", 900)], [reminder("new", -900, .monthly)], [reminder("new", 900, enabled: false)], [reminder("new", -900)]]
        var interferences: [[Interference]] = [[]]
        for step in ["allow", "before set", "after set"] {
            for value in [[], [reminder("other", 700)], [reminder("other", 700, enabled: false)]] as [[PersonalReminder]] {
                for refused in [false, true] { interferences.append([Interference(step: step, value: value, refused: refused)]) }
            }
        }
        interferences.append([Interference(step: "allow", value: [reminder("a", 100)], refused: false), Interference(step: "before set", value: [reminder("b", 200)], refused: false),
                              Interference(step: "after set", value: [reminder("c", 300)], refused: false)])
        var cases = 0, restarts = 0, reported = 0
        for value in values {
            for draft in drafts where draft != value {
                for interference in interferences {
                    for failing in [[], ["allow"], ["set"]] as [Set<String>] {
                        cases += 1
                        let phone = Phone(Remains(saved: value, shown: [:], list: []))
                        phone.shown = phone.expected
                        phone.failing = failing
                        phone.interference = interference
                        phone.write(draft)
                        await phone.settle()
                        if failing.isEmpty {
                            precondition(phone.shown == phone.expected && phone.list.items.isEmpty, "both places match")
                        } else {
                            precondition(phone.shown.allSatisfy { phone.expected[$0.key] == $0.value }, "an old notification is never shown")
                            precondition(phone.shown == phone.expected || phone.list.items == ["r"], "everything that is missing is on the list")
                            reported += phone.reports
                        }
                        // The next launch with every state in which the process could end.
                        for state in phone.remains {
                            restarts += 1
                            let next = Phone(state)
                            await next.sync.start().value
                            precondition(next.shown == next.expected && next.list.items.isEmpty, "the next launch brings both places together")
                            precondition(next.reports == 0 && next.questions == 0, "a launch shows nothing and asks for nothing")
                            next.forget()
                        }
                        // The same process after the problem is solved.
                        let reports = phone.reports, questions = phone.questions
                        phone.failing = []
                        phone.interference = []
                        await phone.settle()
                        precondition(phone.shown == phone.expected && phone.list.items.isEmpty && phone.reports == reports && phone.questions == questions, "a later attempt is silent")
                    }
                }
            }
        }
        check(reported > 0, "\(cases) combinations and \(restarts) ends of the process keep reminders and notifications together")

        // A failure is shown once for one change.
        let denied = Phone(Remains(saved: [], shown: [:], list: []))
        denied.failing = ["allow"]
        denied.write([reminder("a", 100)])
        await denied.settle()
        check(denied.reports == 1 && denied.questions == 1 && denied.saved[0].enabled && denied.list.items == ["r"], "a failure is shown once and never changes the saved reminder")

        // A copy restored on another iPhone: its reminders are saved, but nothing is scheduled here.
        let copied = Phone(Remains(saved: [reminder("a", 100)], shown: [:], list: []))
        await copied.settle()
        check(copied.shown.isEmpty && copied.questions == 0, "a reminder that is not on the list is never scheduled")
        copied.write([reminder("b", 100)], refused: true)
        await copied.settle()
        check(copied.shown.isEmpty && copied.list.items.isEmpty, "also after a refused change")
        copied.sync.request(["r"])
        await copied.settle()
        check(copied.shown == copied.expected && copied.questions == 1 && copied.list.items.isEmpty, "saving it without a change sets its notifications")
        copied.failing = ["allow"]
        copied.write([reminder("c", 100)], byPerson: false)
        await copied.settle()
        check(copied.reports == 0 && copied.questions == 1 && copied.shown.isEmpty && copied.list.items == ["r"], "a restored copy asks for nothing and shows no message")

        // The database cannot be read: an empty list of reminders would remove every notification.
        let blocked = Phone(Remains(saved: [reminder("a", 100)], shown: ["r": reminder("a", 100)], list: ["r"]))
        blocked.usable = false
        await blocked.settle()
        check(blocked.shown.count == 1 && blocked.list.items == ["r"], "nothing changes while the database is blocked")

        // A slow write: its reminder is held while the list is being processed.
        let slow = Phone(Remains(saved: [reminder("a", 100)], shown: [:], list: ["r"]))
        slow.sync.hold(["r"], byPerson: true)
        await slow.settle()
        check(slow.shown.isEmpty && slow.list.items == ["r"], "a reminder waits until its change is written")
        slow.saved = [reminder("b", 200)]
        if slow.sync.release(saved: true) { await slow.sync.start().value }
        check(slow.shown == slow.expected && slow.list.items.isEmpty, "and follows the new value")

        // The list and the marks of unfinished saves.
        let file = folder.appendingPathComponent("list.json")
        let list = FinamiLocalList(file: file)
        check(list.items.isEmpty && !FileManager.default.fileExists(atPath: file.path), "an empty list has no file")
        list.put(["one", "two"])
        check(FinamiLocalList(file: file).items == ["one", "two"], "the list survives")
        list.put([])
        check(!FileManager.default.fileExists(atPath: file.path), "the last item removes the file")
        let missing: [[String]] = [finamiUnfinishedSaves([], saved: nil), finamiUnfinishedSaves(["a"], saved: "a"), finamiUnfinishedSaves(["a", "b", "c"], saved: "a"),
                                   finamiUnfinishedSaves(["a"], saved: "older"), finamiUnfinishedSaves(["a"], saved: nil)]
        let wanted: [[String]] = [[], [], ["b", "c"], ["a"], ["a"]]
        check(missing == wanted, "only changes that are not in the file are missing")
    }
}
SWIFT
swiftc -O -swift-version 5 "$tmp/Reminder.swift" Finora/FinamiLocalList.swift Finora/FinamiReminderSaving.swift "$tmp/Harness.swift" -o "$tmp/reminders"
"$tmp/reminders"
