#!/usr/bin/env bash
# The import as the review screen does it: a row that is joined with a recorded debit, becomes a transfer, is skipped or gets
# another kind. The functions and the button actions are taken from the screen itself. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; sed -n '/^extension Obligation {/,/^}/p' Finora/FinamiLookWindows.swift; } > "$tmp/Models.swift"
python3 - "$tmp/Screen.swift" <<'PY'
import re, sys
s = open('Finora/BankImport.swift', encoding='utf-8').read()
s = s[s.index('struct BankReview: View {'):]
def block(head):
    start, depth = s.index(head), 0
    for i in range(s.index('{', start), len(s)):
        depth += {'{': 1, '}': -1}.get(s[i], 0)
        if depth == 0: return s[start:i + 1]
def action(title, has):
    """What a button does, without its look."""
    for m in re.finditer(re.escape('Button("' + title + '") { '), s):
        body = s[m.end():s.index(' }', m.end())]
        if has in body: return body
    raise SystemExit('FAIL: no button ' + title)
parts = [block('private struct ' + n) for n in ['FactsKey', 'HintsKey', 'ReconciliationTrigger', 'DebitKey', 'ImportProposal']]
parts += [block('private var ' + n + ':') for n in ['factsKey', 'hintsKey', 'facts', 'reconciliationTrigger', 'installmentDebits']]
parts += [block('func ' + n + '(') for n in ['isSelected', 'rowNeedsReview', 'setSelected', 'reconsiderAutomatic', 'join', 'link', 'setShift', 'releaseShifts', 'shiftAnswered', 'savedShifts', 'joinRepeats',
          'installmentModes', 'installmentState', 'chooseInstallment', 'installmentEffect', 'subscriptionMoney', 'importedOperation', 'kind', 'statementAnswer', 'statementKind', 'statementCategory', 'prepareImport']]
state = []
for n in ['factsMemo', 'debitMemo', 'excluded', 'includedMatches', 'linked', 'autoLinked', 'autoOffered', 'checkedShifts', 'checkedPairs', 'reopenedPairs', 'lostAnswers', 'chosenAnswers', 'remembered', 'transferPairs', 'pendingTransfers',
          'installmentLinks', 'newInstallments', 'subscriptionLinks', 'priceAnswers', 'unlinkedAnswers', 'newSubscriptions', 'repairAccounts']:
    state.append(re.search(r'@State private var ' + n + r'\b[^\n]*', s).group(0))
save = block('func save(')
choices = save[save.index('let choices = '):save.index('saving = true')]
code = '\n'.join(state + parts).replace('@State ', '').replace('private ', '')
open(sys.argv[1], 'w', encoding='utf-8').write('import Foundation\n' + """
final class Ledger {
    var db: Database { didSet { databaseVersion += 1 } }
    var databaseVersion: UInt64 = 0
    init(_ d: Database) { db = d }
    func historyForAccount(_ id: String) -> [Operation] { db.operations.filter { $0.account == id || $0.destination == id } }
    func smartCategory(_ note: String, kind: Kind) -> String { "Без категорії" }
    func paymentMasked(_ id: String) -> Bool { false }
    func visibleMoney(_ n: Int64, _ code: String) -> String { String(n) }
}
extension Date.FormatStyle { static var finamiDate: Date.FormatStyle { .dateTime } }
final class Screen {
    let s: Ledger, batch: BankBatch, account = "card", statementMasked = false
    var periodStart = Date.distantPast, periodEnd = Date.distantFuture
    init(_ d: Database, _ rows: [BankRow]) { s = Ledger(d); batch = BankBatch(rows: rows); joinRepeats() }
    /// The journal changes while the statement is open.
    func change(_ edit: (inout Database) -> Void) { var d = s.db; edit(&d); s.db = d; joinRepeats() }
""" + code + """
    func pair(_ row: BankRow, with id: String) { """ + action('Записати як переказ', 'transferPairs[row.id] = id') + """ }
    func unpair(_ row: BankRow) { """ + action('Скасувати', 'transferPairs.removeValue') + """ }
    func toOther(_ row: BankRow, _ other: String) { struct T { let otherAccount: String }; let t = T(otherAccount: other); """ + action('Записати як переказ', 'pendingTransfers[row.id] = t') + """ }
    func notTransfer(_ row: BankRow) { """ + action('Не переказ', 'pendingTransfers.removeValue') + """ }
    /// The same proposal and answers as the button «Імпортувати».
    func save() throws -> (d: Database, notes: [String])? {
        guard let proposal = prepareImport() else { return nil }
        let waiting: [(key: String, name: String)] = []
        """ + choices + """
        let saved = try FinamiImportPreparation.prepare(before: s.db, operations: proposal.operations, recordUndo: false, choices: choices)
        try FinamiDatabaseSafety.validate(saved.database)
        return (saved.database, saved.notes)
    }
}
""")
PY
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func check(_ ok: @autoclosure () throws -> Bool, _ label: String) { if (try? ok()) == true { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-43_200)
func day(_ n: Int) -> Date { noon.addingTimeInterval(Double(-n) * 86_400) }
let loan = Obligation(id: "loan", kind: .installment, name: "Phone", target: 100_000, paid: 25_000, monthly: 25_000, due: day(20))
/// loan: a bank text that says it is a loan payment. Otherwise a person answers.
func row(_ ago: Int, _ sum: Int64 = 25_000, loan: Bool = true, tag: String = "") -> BankRow { BankRow(source: "Банк", date: day(ago), signed: -sum, note: (loan ? "Погашення кредиту " : "Phone shop ") + tag) }
func debit(_ id: String, _ ago: Int, _ kind: Kind = .creditRepayment, _ sum: Int64 = 25_000) -> Operation { Operation(id: id, kind: kind, amount: sum, date: day(ago), note: "Phone", account: "card") }
func book(_ operations: [Operation] = [], _ records: [FinamiPaidRecord] = []) -> Database {
    var d = Database()
    d.accounts = [Account(id: "card", name: "Card", opening: 10_000_000), Account(id: "other", name: "Other", opening: 10_000_000)]
    d.obligations = [loan]; d.operations = operations; d.paidRecords = records
    return d
}
func paid(_ d: Database) -> Int64 { d.obligations[0].paid }
extension Screen {
    var contract: Obligation { s.db.obligations[0] }
    /// The first suggested button.
    func choose(_ row: BankRow) { if let mode = installmentModes(contract, row: row).first { chooseInstallment(contract, mode, row: row) } }
    func effect(_ row: BankRow) -> String { installmentLinks[row.id].map { installmentEffect(contract, $0.mode, row: row) } ?? "" }
    func counts(_ row: BankRow) -> Bool { effect(row).hasPrefix("Борг стане") }
    func inert(_ row: BankRow) -> Bool { effect(row) == "Цей рядок не змінить борг за розстрочкою." }
}
// 1. A row joined with a debit that is written down already.
do {
    let r = row(20), s = Screen(book([debit("own", 21)]), [r])
    s.choose(r); s.join(r.id, "own")
    let promised = s.counts(r), out = try s.save()!, record = out.d.paidRecords?.first
    check(promised && paid(out.d) == 50_000, "a joined loan payment counts, as the screen says")
    check(out.d.operations.count == 1 && record?.operationID == "own" && record?.paidDate == day(21), "the payment belongs to the recorded debit with its own date")
}
do {
    let r = row(20), s = Screen(book([debit("shop", 20, .expense)]), [r])
    s.choose(r); s.join(r.id, "shop")
    let quiet = s.inert(r), out = try s.save()!
    check(quiet && paid(out.d) == 25_000 && out.d.operations.count == 1 && (out.d.paidRecords ?? []).isEmpty, "a row joined with an ordinary purchase changes no debt")
    s.join(r.id, nil); s.setSelected(r, true)
    let again = s.counts(r), late = try s.save()!
    check(again && paid(late.d) == 50_000 && late.d.operations.count == 2, "without the link the same answer counts again")
}
do {
    var d = book([debit("own", 20)]); d.obligations[0].paid = 50_000; d.obligations[0].due = day(-10)
    d.paidRecords = [FinamiPaidRecord(paymentID: "loan", scheduledDate: day(20), paidDate: day(20), amount: 25_000, currency: "UAH", accountID: "card", operationID: "own")]
    let r = row(19), s = Screen(d, [r])
    s.choose(r); s.join(r.id, "own")
    let quiet = s.inert(r), out = try s.save()!
    check(quiet && paid(out.d) == 50_000 && out.d.paidRecords?.count == 1 && out.d.operations.count == 1, "a debit that is a payment already never pays twice")
}
do {
    // The payment is recorded in another window while the statement is open.
    let r = row(20), s = Screen(book([debit("own", 20)]), [r])
    s.choose(r); s.join(r.id, "own"); let before = s.counts(r)
    s.change { d in d.obligations[0].paid = 50_000; d.paidRecords = [FinamiPaidRecord(paymentID: "loan", scheduledDate: day(20), paidDate: day(20), amount: 25_000, currency: "UAH", accountID: "card", operationID: "own")] }
    let out = try s.save()!
    check(before && !s.counts(r) && paid(out.d) == 50_000 && out.d.paidRecords?.count == 1, "a payment recorded meanwhile takes the answer away at once")
}
do {
    // Two rows with different dates, but both recorded debits have one moment: only the first is a payment.
    var d = book([debit("one", 20), debit("two", 20)]); d.obligations[0].due = day(50)
    let a = row(21, tag: "a"), b = row(19, tag: "b"), s = Screen(d, [b, a])
    s.choose(a); s.choose(b); let apart = s.counts(a) && s.counts(b); s.join(a.id, "one"); s.join(b.id, "two")
    let first = s.counts(a), second = s.counts(b), out = try s.save()!
    check(apart && first && !second && paid(out.d) == 50_000 && out.d.paidRecords?.map(\.operationID) == ["one"] && out.d.operations.count == 2, "the date of a joined debit decides, not the date of its row")
}
// 2. Transfers of both kinds.
do {
    var leg = Operation(id: "leg", kind: .movementIn, amount: 25_000, date: day(20), note: "Зі своєї картки", account: "other"); leg.bankKey = "other-key"; leg.importBatch = "old"
    let r = row(20, loan: false), s = Screen(book([leg]), [r])
    s.chosenAnswers[r.id] = .init(kind: .creditRepayment); s.choose(r); let before = s.counts(r)
    s.pair(r, with: "leg")
    let quiet = s.inert(r), out = try s.save()!
    check(before && quiet && paid(out.d) == 25_000 && out.d.operations.count == 1 && out.d.operations[0].kind == .transfer && (out.d.paidRecords ?? []).isEmpty, "a pair of transfer legs changes no debt")
    s.unpair(r); let held = s.inert(r); s.setSelected(r, true)
    let late = try s.save()!
    check(held && s.counts(r) && paid(late.d) == 50_000 && late.d.operations.count == 2, "after the pair is cancelled a row that is turned on counts again")
}
do {
    let r = row(20, loan: false), s = Screen(book(), [r])
    s.chosenAnswers[r.id] = .init(kind: .creditRepayment); s.choose(r); s.toOther(r, "other")
    let quiet = s.inert(r), out = try s.save()!
    check(quiet && paid(out.d) == 25_000 && out.d.operations.map(\.kind) == [.transfer] && out.d.operations[0].destination == "other", "a transfer whose other half is not here yet changes no debt")
    s.notTransfer(r)
    let late = try s.save()!
    check(s.counts(r) && paid(late.d) == 50_000 && late.d.operations.map(\.kind) == [.creditRepayment], "«Не переказ» gives the answer back")
}
// 3. Another kind, a skipped row and what they do to the next one.
do {
    let a = row(20, loan: false, tag: "a"), b = row(1, tag: "b"), s = Screen(book(), [b, a])
    s.chosenAnswers[a.id] = .init(kind: .creditRepayment); s.choose(a); s.choose(b)
    let both = s.installmentState(s.contract, row: b).paid
    s.chosenAnswers[a.id] = .init(kind: .expense, category: "Без категорії")
    let one = s.installmentState(s.contract, row: b).paid, quiet = s.inert(a), out = try s.save()!
    check(both == 50_000 && one == 25_000 && quiet && paid(out.d) == 50_000, "a payment that became a purchase leaves the queue, and the next row takes its place")
    s.chosenAnswers[a.id] = .init(kind: .creditRepayment)
    let back = try s.save()!
    check(s.installmentState(s.contract, row: b).paid == 50_000 && paid(back.d) == 75_000, "the answer comes back together with the kind")
    s.setSelected(a, false)
    let skipped = try s.save()!
    check(s.installmentLinks[a.id] == nil && s.installmentState(s.contract, row: b).paid == 25_000 && paid(skipped.d) == 50_000 && skipped.d.operations.count == 1, "a skipped row is not recorded and pays nothing")
}
// 4. The same statement once more.
do {
    let rows = [row(1, tag: "b"), row(20, tag: "a")], s = Screen(book(), rows)
    for r in rows.reversed() { s.choose(r) }
    let first = try s.save()!, next = Screen(first.d, rows)
    check(paid(first.d) == 75_000 && next.facts.rows.isEmpty && next.prepareImport()?.added == 0, "a repeated statement finds its rows")
}
// 5. Random taps: what the screen says is what is saved.
struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s } }
var dice = Dice(s: 20_261_229), compared = 0, linkedRows = 0, moved = 0, wrong: [String] = []
for n in 0..<1_500 {
    let days = Set((0..<Int.random(in: 2...5, using: &dice)).map { _ in Int.random(in: 1...80, using: &dice) }).sorted()
    let rows = days.map { row($0, [25_000, 25_000, 10_000, 25_001].randomElement(using: &dice)!, loan: Bool.random(using: &dice), tag: "\(n)-\($0)") }
    var journal: [Operation] = []
    for (i, r) in rows.enumerated() where Bool.random(using: &dice) { journal.append(debit("j\(i)", days[i], Bool.random(using: &dice) ? .creditRepayment : .expense, abs(r.signed))) }
    for (i, r) in rows.enumerated() where Bool.random(using: &dice) { var leg = Operation(id: "l\(i)", kind: .movementIn, amount: abs(r.signed), date: r.date, note: "Leg", account: "other"); leg.bankKey = "k\(i)"; journal.append(leg) }
    var start = book(journal); start.obligations[0].due = day(Int.random(in: -5...70, using: &dice))
    let s = Screen(start, rows); var log: [String] = []
    for _ in 0..<Int.random(in: 4...14, using: &dice) {
        let i = rows.indices.randomElement(using: &dice)!, r = rows[i]
        switch Int.random(in: 0..<12, using: &dice) {
        case 0...4: if s.installmentLinks[r.id] == nil, s.kind(r) == .creditRepayment { let modes = s.installmentModes(s.contract, row: r); if let m = modes.randomElement(using: &dice) { s.chooseInstallment(s.contract, m, row: r); log.append("вибір \(i)") } }
        case 5: s.chosenAnswers[r.id] = .init(kind: Bool.random(using: &dice) ? .creditRepayment : .expense); log.append("тип \(i)")
        case 6: if journal.contains(where: { $0.id == "j\(i)" }), !s.linked.values.contains("j\(i)") { s.join(r.id, "j\(i)"); s.transferPairs[r.id] = nil; log.append("зв'язок \(i)") }
        case 7: if s.linked[r.id] != nil { s.join(r.id, nil); log.append("без зв'язку \(i)") }
        case 8: if s.linked[r.id] == nil, journal.contains(where: { $0.id == "l\(i)" }) { s.pair(r, with: "l\(i)"); log.append("пара \(i)") }
        case 9: if s.transferPairs[r.id] != nil { s.unpair(r); log.append("без пари \(i)") } else if s.pendingTransfers[r.id] != nil { s.notTransfer(r); log.append("не переказ \(i)") } else { s.toOther(r, "other"); log.append("переказ \(i)") }
        case 10: s.setSelected(r, Bool.random(using: &dice)); log.append("вибрано \(i)")
        default:
            if let pick = s.installmentLinks[r.id], pick.mode == .current || pick.mode == .early {
                let state = s.installmentState(s.contract, row: r), sum = abs(r.signed)
                if state.needsTermChoice(sum) { s.installmentLinks[r.id]?.answerBasis = state; s.installmentLinks[r.id]?.wholeMonth = false } else if sum > state.remaining { s.installmentLinks[r.id]?.answerBasis = state; s.installmentLinks[r.id]?.closesRounding = true }
            }
        }
    }
    let said = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, s.effect($0)) }), debits = s.installmentDebits
    guard let out = try s.save() else { wrong.append("імпорт відхилено: " + log.joined(separator: ", ")); continue }
    linkedRows += s.linked.count; moved += s.transferPairs.count + s.pendingTransfers.count
    var last: Int64 = 25_000
    for r in finamiPaymentRows(rows) where s.installmentLinks[r.id] != nil {
        compared += 1
        let text = said[r.id]!, promise = text.hasPrefix("Борг стане") || text.hasPrefix("Додамо") || text.hasPrefix("До позначеної")
        let done = debits[r.id].map { o in out.d.paidRecords?.contains { rec in rec.operationID == o.id || out.d.operations.contains { $0.id == rec.operationID && $0.bankKey == r.key } } == true } ?? false
        if promise != done { wrong.append("«\(text)», збережено \(done): " + log.joined(separator: ", ")) }
        if text.hasPrefix("Борг стане"), let rest = Int64(text.dropFirst("Борг стане ".count).prefix { $0.isNumber }) { last = 100_000 - rest }
    }
    if last != paid(out.d) { wrong.append("екран \(last), база \(paid(out.d)): " + log.joined(separator: ", ")) }
    let sums = out.d.operations.filter { $0.account == "card" }.reduce(Int64(0)) { $0 + $1.amount }
    if sums > journal.filter({ $0.account == "card" }).reduce(Int64(0), { $0 + $1.amount }) + rows.reduce(Int64(0), { $0 + abs($1.signed) }) { wrong.append("зайві гроші: " + log.joined(separator: ", ")) }
}
check(wrong.isEmpty && compared > 1_500 / 2 && linkedRows > 0 && moved > 0, "random taps: every promise of the screen is kept (\(compared) answers, \(linkedRows) joined, \(moved) transfers)")
for w in wrong.prefix(4) { print("  " + w) }
if failures > 0 { print("FAIL: \(failures), різних \(wrong.count)"); exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Screen.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiStatementSubscriptions.swift Finora/FinamiIncomingChoice.swift Finora/FinamiImportPreparation.swift Finora/FinamiStatementSave.swift Finora/FinamiStatementFacts.swift Finora/FinamiStatementRepeats.swift Finora/FinamiStatementAnswer.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
