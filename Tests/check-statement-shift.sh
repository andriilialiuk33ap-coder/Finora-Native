#!/usr/bin/env bash
# C2-001: a bank that dates purchases some days later must not add a purchase that is recorded already, whichever way the
# statement comes: at once, in parts or twice. The app only asks; a person checks the pairs. All data is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{ finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'; sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
# The answers of the person: the functions of the screen itself, without its views.
python3 - "$tmp/Screen.swift" <<'PY'
import sys
s = open('Finora/BankImport.swift', encoding='utf-8').read()
def function(name):
    start, depth = s.index('    private func ' + name + '('), 0
    for i in range(s.index('{', start), len(s)):
        depth += {'{': 1, '}': -1}.get(s[i], 0)
        if depth == 0: return s[start:i + 1].replace('private func', 'func', 1)
open(sys.argv[1], 'w', encoding='utf-8').write('''import Foundation
final class Screen {
    let account = "card"
    var d: Database, facts: FinamiStatementFacts
    let batch: BankBatch
    var excluded = Set<String>(), includedMatches = Set<String>(), autoOffered = Set<String>(), checkedShifts = Set<String>(), lostAnswers = Set<String>(), reopenedPairs = Set<String>()
    var linked: [String: String] = [:], autoLinked: [String: String] = [:], transferPairs: [String: String] = [:], pendingTransfers: [String: String] = [:]
    var checkedPairs: [String: FinamiDateShift.Pair] = [:]
    init(_ d: Database, _ rows: [BankRow]) { self.d = d; batch = BankBatch(rows: rows); facts = FinamiStatementFacts(batch, account: "card", history: d.operations, in: d); joinRepeats() }
    /// The journal changes while the statement is open.
    func change(_ edit: (inout Database) -> Void) { edit(&d); facts = FinamiStatementFacts(batch, account: "card", history: d.operations, in: d); joinRepeats() }
''' + '\n'.join(map(function, ['reconsiderAutomatic', 'join', 'link', 'setShift', 'releaseShifts', 'shiftAnswered', 'joinRepeats'])) + '\n}\n')
PY
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
setvbuf(stdout, nil, _IONBF, 0)
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if ok() { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
var kyiv = Calendar(identifier: .gregorian); kyiv.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func bought(_ i: Int, month: Int = 12, first: Int = 1) -> Date { kyiv.date(from: DateComponents(year: 2026, month: month, day: first + i, hour: 19))! }
let sum: Int64 = 43_120
func purchase(_ id: String, _ date: Date) -> Operation {
    var o = Operation(id: id, kind: .expense, amount: sum, date: date, note: "Сільпо", account: "card"); o.captureSource = "Apple Pay"; return o
}
func book(_ dates: [Date]) -> Database {
    var d = Database(); d.accounts = [Account(id: "card", name: "Card", opening: 1_000_000)]
    d.operations = dates.enumerated().map { purchase("o\($0.offset)", $0.element) }
    return d
}
/// number: a bank with its own numbers. Its key says nothing about the date.
func row(_ date: Date, note: String = "Сільпо 123", number: Bool = false) -> BankRow {
    var r = BankRow(source: "Банк", date: date, signed: -sum, note: note); if number { r.reference = "acc:\(Int(date.timeIntervalSince1970))x" }; return r
}
struct Result { var added = 0, joined = 0, asked = 0 }
/// One import as BankReview does it. accept: the person has checked all pairs on the screen.
func load(_ rows: [BankRow], into d: inout Database, accept: Bool = false, add: Set<String> = []) throws -> Result {
    let batch = BankBatch(rows: rows), facts = FinamiStatementFacts(batch, account: "card", history: d.operations, in: d)
    var operations = facts.enriched.operations, linked = facts.certain, r = Result()
    if accept {
        for group in facts.shift.groups { for pair in group.pairs { if let row = pair.row { linked[row] = pair.operation } } }
        guard finamiMoveBankRows(facts.shift.groups.flatMap(\.pairs), operations: &operations, account: "card") else { throw CocoaError(.featureUnsupported) }
    }
    for row in facts.rows {
        if let id = linked[row.id] {
            guard let i = operations.firstIndex(where: { $0.id == id }), finamiAttachStatement(row, to: &operations[i], account: "card", batch: "b") else { throw CocoaError(.featureUnsupported) }
            r.joined += 1
        } else if facts.similar(row).isEmpty || add.contains(row.id) {
            var o = Operation(kind: .expense, amount: sum, date: row.date, note: row.note, account: "card"); o.importBatch = "b"; o.bankKey = row.key
            operations.append(o); r.added += 1
        } else { r.asked += 1 }
    }
    let saved = try FinamiImportPreparation.prepare(before: d, operations: operations, recordUndo: false, choices: FinamiStatementChoices(account: "card", rows: rows))
    d = try JSONDecoder().decode(Database.self, from: saved.bytes)
    try FinamiDatabaseSafety.validate(d)
    return r
}
func balance(_ d: Database) -> Int64 { FinamiLedgerIndex(operations: d.operations, accounts: d.accounts).balance(d.accounts.first { $0.id == "card" }!) }
/// Purchases that have the row of another purchase.
func wrong(_ d: Database, _ rows: [BankRow]) -> Int { d.operations.filter { o in guard let key = o.bankKey, let n = Int(o.id.dropFirst()) else { return false }; return rows[n].key != key }.count }
let week = (0..<7).map { bought($0) }, right = 1_000_000 - 7 * sum

for number in [false, true] {
    let key = number ? "the number of the bank" : "a key with the time"
    for minutes in [0.0, 5, -5] {
        let rows = week.map { row($0.addingTimeInterval(86_400 + minutes * 60), number: number) }
        var once = book(week)
        let first = try load(rows, into: &once), again = try load(rows, into: &once)
        check(first.added + again.added == 0 && first.asked == 7 && balance(once) == right, "\(key), a day and \(Int(minutes)) min later: nothing is added, all days are asked about")
        let done = try load(rows, into: &once, accept: true)
        check(done.joined == 7 && wrong(once, rows) == 0 && balance(once) == right, "the checked pairs have their own days")
        let empty = try load(rows, into: &once)
        check(empty.added + empty.joined + empty.asked == 0, "the same file again has nothing new")
        for part in [Array(rows.suffix(1)), rows] {
            var parts = book(week)
            _ = try load(Array(rows.prefix(6)), into: &parts)
            let next = try load(part, into: &parts)
            check(next.added == 0 && next.asked == 1 && balance(parts) == right, "six rows, then \(part.count): the last one is a question, not a purchase")
            let ids = Set(parts.operations.map(\.id)), before = parts.operations.map(\.date)
            let fixed = try load(part, into: &parts, accept: true)
            check(fixed.added == 0 && fixed.joined == 1 && wrong(parts, rows) == 0 && balance(parts) == right, "the saved rows go to their purchases")
            check(Set(parts.operations.map(\.id)) == ids && parts.operations.map(\.date) == before, "the purchases and their dates stay")
            let last = try load(rows, into: &parts)
            check(last.added + last.joined + last.asked == 0, "and nothing is asked again")
        }
    }
    var plain = book(week)
    let rows = week.map { row($0, number: number) }
    let six = try load(Array(rows.prefix(6)), into: &plain), seventh = try load(Array(rows.suffix(1)), into: &plain)
    check(six.joined == 6 && seventh.joined == 1 && seventh.asked == 0 && wrong(plain, rows) == 0, "\(key), right dates: no question")
    let eighth = try load([row(bought(7), number: number)], into: &plain)
    check(eighth.added == 1 && balance(plain) == right - sum, "a new purchase is added")
    var imported = book([])
    let all = try load(rows, into: &imported), more = try load([row(bought(7), number: number)], into: &imported)
    check(all.added == 7 && more.added == 1 && more.asked == 0, "rows of a statement never doubt themselves")
}

// A purchase before the first day of the statement, and one that was not recorded. The times differ a little, as in life.
let minutes: [Double] = [0, 4, -3, 6, -5, 2, -6], times = zip(week, minutes).map { $0.addingTimeInterval($1 * 60) }
var older = book(times); older.operations.append(purchase("x", bought(-1)))
let mixed = try load((times + [bought(7)]).map { row($0) }, into: &older)
check(mixed.joined == 7 && mixed.asked == 1 && mixed.added == 0, "an older purchase makes one question, not eight")

// The clock change: a day of 25 hours is one day.
let autumn = (0..<7).map { bought($0, month: 10, first: 21) }
var late = book(autumn)
let clock = try load(autumn.map { row(kyiv.date(byAdding: .day, value: 1, to: $0)!) }, into: &late)
check(clock.added == 0 && clock.asked == 7, "one day later over the clock change")
let facts = FinamiStatementFacts(BankBatch(rows: autumn.map { row(kyiv.date(byAdding: .day, value: 2, to: $0)!) }), account: "card", history: book(autumn).operations, in: book(autumn))
check(facts.shift.groups.map(\.days) == [2] && facts.shift.groups[0].pairs.count == 7 && facts.rows.allSatisfy { !facts.similar($0).isEmpty }, "two days later: one group with seven pairs")

// Pairs that a person has made stay, and an old answer never changes a newer journal.
var manual = book(Array(week.prefix(6)))
let moved = week.map { row($0.addingTimeInterval(86_400)) }
for i in 0..<6 { _ = finamiAttachStatement(moved[i], to: &manual.operations[i], account: "card", batch: "b") }
let kept = manual.operations.map(\.bankKey)
_ = try load([moved[6]], into: &manual, accept: true)
check(Array(manual.operations.map(\.bankKey).prefix(6)) == kept, "checked pairs are not changed")
var stale = book(week); _ = try load(Array(moved.prefix(6)), into: &stale)
let pairs = FinamiStatementFacts(BankBatch(rows: [moved[6]]), account: "card", history: stale.operations, in: stale).shift.groups.flatMap(\.pairs)
check(pairs.count == 7 && pairs.filter { $0.row == nil }.count == 6, "one group has the whole chain")
var control = stale.operations
check(finamiMoveBankRows(pairs, operations: &control, account: "card"), "the pairs of this journal are accepted")
var changedDates = stale.operations
let changed = changedDates.firstIndex { $0.id == pairs.first { $0.row == nil }!.operation }!
changedDates[changed].date += 3600
let beforeDateMove = changedDates
check(!finamiMoveBankRows(pairs, operations: &changedDates, account: "card") && changedDates == beforeDateMove, "a purchase with another date than on the screen: refused, nothing changes")
do {
    let one = BankBatch(rows: [moved[6]]); var next = stale; next.operations[changed].date += 300
    let old = FinamiStatementFacts(one, account: "card", history: stale.operations, in: stale), new = FinamiStatementFacts(one, account: "card", history: next.operations, in: next)
    check(old.shift.groups.map(\.id) != new.shift.groups.map(\.id), "other dates are another question")
    let seen = Dictionary(uniqueKeysWithValues: old.shift.groups.flatMap(\.pairs).compactMap { pair in pair.row.map { ($0, pair) } })
    check(old.shift.outdated(seen).isEmpty, "an answer stays while its pair is the same")
    let review = FinamiStatementReview(old, answered: [moved[6].id], moving: [], unclear: { _ in false })
    check(review.waiting.isEmpty && old.open(review.waiting).isEmpty && old.open([moved[6].id]).count == 1, "«Переглянути» leads only to a group with a waiting row")
}
var taken = stale.operations; taken[0].bankKey = "other"
let before = taken
check(!finamiMoveBankRows(pairs, operations: &taken, account: "card") && taken == before, "a purchase that has got another row keeps it")
stale.operations[3].bankKey = "other"
var untouched = stale.operations
check(!finamiMoveBankRows(pairs, operations: &untouched, account: "card") && untouched == stale.operations, "a changed journal is refused and nothing is half done")

// What waits for the person.
let d = book(week), two = FinamiStatementFacts(BankBatch(rows: moved), account: "card", history: d.operations, in: d)
func review(_ answered: Set<String>) -> FinamiStatementReview { FinamiStatementReview(two, answered: answered, moving: [], unclear: { _ in false }) }
check(review([]).waiting == moved.map(\.id) && review([]).blocked.isEmpty, "all rows wait")
check(review([moved[0].id]).waiting.count == 6, "a row that was answered or turned off is not a problem")
var elsewhere = d; var other = purchase("z", moved[0].date); other.account = "second"; other.bankKey = moved[0].key; other.importBatch = "old"
elsewhere.accounts.append(Account(id: "second", name: "Second", opening: 0)); elsewhere.operations.append(other)
let blocked = FinamiStatementReview(FinamiStatementFacts(BankBatch(rows: [moved[0]]), account: "card", history: d.operations, in: elsewhere), answered: [], moving: [], unclear: { _ in false })
check(blocked.waiting.count + blocked.blocked.count == 1, "a row of another account is counted once")

// A general name never joins by itself. A person has joined six moved rows by hand; the seventh is still a question.
for (mine, bank) in [("Аптека", "Аптека"), ("АПТЕКА", "АПТЕКА 12"), ("", "")] {
    var hand = book(week); for i in hand.operations.indices { hand.operations[i].note = mine }
    let rows = week.map { row($0.addingTimeInterval(86_400), note: bank) }
    for i in 0..<6 { _ = finamiAttachStatement(rows[i], to: &hand.operations[i + 1], account: "card", batch: "b") }
    let shift = FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: hand.operations, in: hand).shift
    let last = try load(rows, into: &hand)
    check(last.added == 0 && last.asked == 1 && balance(hand) == right && shift.groups.map(\.pairs.count) == [7], "«\(bank)»: the last row is not a new purchase")
    // The right dates give no question about moved dates.
    var plain = book(week); for i in plain.operations.indices { plain.operations[i].note = mine }
    let own = week.map { row($0, note: bank) }, now = FinamiStatementFacts(BankBatch(rows: own), account: "card", history: plain.operations, in: plain)
    check(now.shift.questions.isEmpty && now.shift.groups.isEmpty, "«\(bank)», right dates: nothing about moved dates")
    for i in 0..<7 { _ = finamiAttachStatement(own[i], to: &plain.operations[i], account: "card", batch: "b") }
    let new = try load(own + [row(bought(7), note: bank)], into: &plain)
    check(new.added == 1 && new.asked == 0, "«\(bank)»: a new purchase is added")
}

// The same shop written longer, two days later: a question.
var one = book([bought(3)])
let named = try load([row(bought(6).addingTimeInterval(-9 * 3_600))], into: &one)
check(named.added == 0 && named.asked == 1, "«Сільпо» and «Сільпо 123» some days later are asked about")
let foreign = try load([row(bought(6).addingTimeInterval(-9 * 3_600), note: "АТБ")], into: &one)
check(foreign.added == 1, "another shop is not")
/// Every offered pair is the right one. The number in a key is the purchase.
func matched(_ s: FinamiDateShift) -> Bool { s.groups.flatMap(\.pairs).allSatisfy { "o" + $0.key.components(separatedBy: "txn")[1] == $0.operation } }
// Only some purchases are dated later (review of 27.12). An own number for every row: two rows can have the same time.
func numbered(_ days: [Int]) -> [BankRow] { days.enumerated().map { i, late in var r = row(bought(i + late), note: "Сільпо"); r.reference = "txn\(i)"; return r } }
do {
    var d = book(week); var other = purchase("shop", bought(0)); other.note = "Rozetka"; other.amount = 11_000; d.operations.append(other)
    var late = row(bought(1), note: "Rozetka"); late.signed = -11_000; late.reference = "shop"
    let rows = numbered([0, 0, 0, 0, 0, 0, 0]) + [late], facts = FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d)
    check((0..<7).allSatisfy { facts.certain[rows[$0].id] == "o\($0)" } && facts.shift.groups.isEmpty, "one late purchase in another shop does not move the days of this one")
    let two = FinamiStatementFacts(BankBatch(rows: numbered([2, 2, 2, 2, 2, 2, 2]) + [late]), account: "card", history: d.operations, in: d).shift
    check(two.groups.map(\.days) == [2] && two.groups[0].pairs.count == 7 && matched(two), "a purchase of another shop that is one day late does not make two days one")
}
do {
    let rows = numbered([2, 2, 2, 2, 2, 2, 2]); var d = book(week)
    let part = FinamiStatementFacts(BankBatch(rows: Array(rows[0..<6])), account: "card", history: d.operations, in: d)
    check(part.shift.groups.isEmpty && (0..<6).allSatisfy { part.certain[rows[$0].id] == nil && !part.similar(rows[$0]).isEmpty }, "one or two days explain the same: only questions")
    check((0..<6).allSatisfy { i in part.choices(rows[i]).contains { $0.id == "o\(i)" } }, "and the right purchase can be chosen")
    // The person has chosen the wrong day everywhere. The purchase that is left must not be recorded again.
    for i in 0..<6 { _ = finamiAttachStatement(rows[i], to: &d.operations[i + 1], account: "card", batch: "b") }
    let first = try load(rows, into: &d); check(first.added == 0 && first.asked == 1, "a wrong answer before: the last row is a question")
    _ = try load(rows, into: &d, accept: true); check(d.operations.count == 7 && balance(d) == right && wrong(d, rows) == 0, "the checked pairs repair the days")
}
do {
    let rows = numbered([0, 0, 0, 0, 0, 0, 0]); var d = book(week)
    for i in 1..<7 { _ = finamiAttachStatement(rows[i], to: &d.operations[i - 1], account: "card", batch: "b") }
    let again = try load(rows, into: &d); check(again.added == 0 && again.asked == 1 && balance(d) == right, "a row left over by wrong pairs is a question, not a purchase")
}
do {
    // The same, but the bank writes a purchase a quarter of an hour later, so no row has the time of its purchase.
    let rows = week.indices.map { i in var r = row(bought(i).addingTimeInterval(900), note: "Сільпо"); r.reference = "txn\(i)"; return r }; var d = book(week)
    for i in 1..<7 { _ = finamiAttachStatement(rows[i], to: &d.operations[i - 1], account: "card", batch: "b") }
    let again = try load(rows, into: &d); check(again.added == 0 && again.asked == 1 && balance(d) == right, "and with a quarter of an hour between a purchase and its row")
}
do {
    // The last purchase got the row of a day that was not recorded. No purchase is free, and the row that is left is still a question.
    let rows = numbered([0, 0, 0, 0, 0, 0, 0, 0]); var d = book(week)
    for i in 1...7 { _ = finamiAttachStatement(rows[i], to: &d.operations[i - 1], account: "card", batch: "b") }
    let again = try load(rows, into: &d); check(again.added == 0 && again.asked == 1 && d.operations.count == 7, "every purchase has the row of the next day: the first row is a question")
}
// The dates of the bank may be right as well: no day is moved without a sign (review of 27.12).
func late(_ dates: [Date], _ days: Int, unrecorded: Set<String> = []) -> FinamiStatementFacts {
    var d = book(dates); d.operations.removeAll { unrecorded.contains($0.id) }
    let rows = dates.enumerated().map { i, date in var r = row(kyiv.date(byAdding: .day, value: days, to: date)!, note: "Сільпо"); r.reference = "txn\(i)"; return r }
    return FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d)
}
let twice = week.flatMap { [$0, $0.addingTimeInterval(300)] }, midnight = week.map { kyiv.startOfDay(for: $0) }
for (name, dates) in [("two equal purchases in five minutes", twice), ("a bank without a time of day", midnight), ("one purchase a day", week)] {
    let own = late(dates, 0).shift
    check(own.groups.isEmpty && own.questions.isEmpty && own.doubtful.isEmpty, "\(name), right dates: nothing about moved dates")
    for days in 1...4 {
        let s = late(dates, days).shift
        check(s.groups.map(\.days) == [days] && s.groups[0].pairs.count == dates.count && matched(s), "\(name), \(days) days later: every pair is right")
    }
}
check(late(twice, 0, unrecorded: ["o2", "o3", "o7"]).shift.groups.isEmpty, "purchases that were not recorded do not move the other days")
do {
    // The right dates, a new purchase and an older one without a row. Three days later explains two rows, and the right dates do too.
    let rows = [0, 2, 5].map { i in var r = row(bought(i), note: "Сільпо"); r.reference = "txn\(i)"; return r }, d = book([bought(-1), bought(0), bought(2)])
    let facts = FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d)
    check(facts.shift.groups.isEmpty && !facts.similar(rows[2]).isEmpty, "three days explain as much as the right dates: a question without ready pairs")
}
do {
    // Two equal purchases every day and a statement that starts a day after the journal. Every row has its own purchase.
    let before = [bought(-1), bought(-1).addingTimeInterval(300)], d = book(before + twice)
    let rows = twice.enumerated().map { i, date in var r = row(date, note: "Сільпо"); r.reference = "txn\(i)"; return r }
    let shift = FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d).shift
    check(shift.groups.isEmpty && shift.questions.isEmpty && shift.doubtful.isEmpty, "older purchases without a row are no sign of moved dates when every row has its own purchase")
}
do {
    // Two equal purchases a day, the right dates, and the last day was not recorded. Every recorded purchase has its own row.
    let shift = late(Array(twice.prefix(6)), 0, unrecorded: ["o4", "o5"]).shift
    check(shift.groups.isEmpty && shift.questions.isEmpty && shift.doubtful.isEmpty, "a new day with two equal purchases is no sign of moved dates")
}
do {
    let s = late([bought(0), bought(1), bought(1).addingTimeInterval(300), bought(2)], 1).shift
    check(s.groups.map(\.pairs.count) == [4] && matched(s), "one purchase, two and one again: every pair is offered")
}
do {
    let rows = numbered([0, 0, 0, 1, 1, 1, 1]), d = book(week), facts = FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d)
    check((0..<3).allSatisfy { facts.certain[rows[$0].id] == "o\($0)" } && facts.shift.groups.map(\.pairs.count) == [4] && matched(facts.shift), "only the last purchases are dated later: the first keep their days")
}
// The clock of the bank is some minutes ahead, and the time of the purchase differs from day to day.
func ahead(_ minutes: [Double], days: Int, clock: Double) -> [BankRow] {
    minutes.enumerated().map { i, m in var r = row(bought(i + days).addingTimeInterval((m + clock) * 60), note: "Сільпо"); r.reference = "txn\(i)"; return r }
}
do {
    // Every row has exactly the time of the next purchase, so the neighbour fits better than the right one.
    let minutes: [Double] = [0, 5, 10, 15, 20, 25, 30], rows = ahead(minutes, days: 1, clock: 5)
    for (part, questions) in [(6, 1), (7, 7)] {
        var d = book(zip(week, minutes).map { $0.addingTimeInterval($1 * 60) })
        _ = try load(Array(rows.prefix(part)), into: &d)
        let all = try load(rows, into: &d); check(all.added == 0 && all.asked == questions && balance(d) == right, "a day later and five minutes ahead, \(part) rows first: nothing is added, questions: \(questions)")
    }
}
// The clock of the bank is a little uneven, so the purchase of the next day fits better by chance (review of 28.12).
func uneven(step: Int, clock: Int, last: Int, days: Int) -> (dates: [Date], rows: [BankRow]) {
    let minutes = week.indices.map { Double($0 * step) }, dates = zip(week, minutes).map { $0.addingTimeInterval($1 * 60) }
    return (dates, Array(ahead(minutes, days: days, clock: Double(clock)).dropLast()) + [ahead(minutes, days: days, clock: Double(last))[6]])
}
func listed(_ facts: FinamiStatementFacts, _ rows: [BankRow]) -> Bool { rows.indices.allSatisfy { i in facts.choices(rows[i]).contains { $0.id == "o\(i)" } } }
do {
    // Six rows have exactly the time of the next purchase. The bank may be right as well, so the app asks about all of them.
    let (dates, rows) = uneven(step: 3, clock: 3, last: 5, days: 1); var d = book(dates)
    let facts = FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d)
    check(facts.certain.isEmpty && facts.shift.groups.isEmpty && facts.shift.questions[rows[6].id]?.map(\.id) == ["o0"], "one more row has a purchase a day before: no pair is certain, and the question names the purchase without a row")
    check(listed(facts, rows), "every list has the right purchase, so no answer has to add an extra one")
    let once = try load(rows, into: &d); check(once.added == 0 && once.asked == 7 && balance(d) == right, "nothing is added without an answer")
    var parts = book(dates); _ = try load(Array(rows.prefix(4)), into: &parts)
    let rest = try load(rows, into: &parts); check(rest.added == 0 && rest.asked > 0 && balance(parts) == right, "the same statement in two parts: nothing is added without an answer")
}
do {
    var another = 0, added = 0, unlisted = 0
    for step in 2...9 { for clock in [0, 2, 4, 6, 8] { for last in [0, 2, 4, 6, 8] { for days in 1...2 {
        let (dates, rows) = uneven(step: step, clock: clock, last: last, days: days); var d = book(dates)
        if !listed(FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d), rows) { unlisted += 1 }
        added += try load(rows, into: &d).added; another += wrong(d, rows)
    } } } }
    check(another == 0 && added == 0 && unlisted == 0, "400 uneven clocks, one and two days later: no row joins another day by itself (\(another)), nothing is added (\(added)), every list has the right purchase (\(unlisted))")
}
do {
    // The same clocks and the right dates: every row joins by itself, and a purchase that was not recorded is one question.
    var bad = 0
    for step in 2...9 { for clock in [0, 2, 4, 6, 8] { for gap in [-1, 0, 3, 6] {
        let (dates, rows) = uneven(step: step, clock: clock, last: clock, days: 0); var d = book(dates); d.operations.removeAll { $0.id == "o\(gap)" }
        let r = try load(rows, into: &d)
        if r.joined != (gap < 0 ? 7 : 6) || r.asked != (gap < 0 ? 0 : 1) || r.added > 0 || wrong(d, rows) > 0 { bad += 1 }
    } } }
    check(bad == 0, "160 uneven clocks with the right dates: no needless question (\(bad))")
}
do {
    // Two purchases in five minutes and rows ten minutes later. The first row could take the purchase that the second one needs.
    let dates = [bought(0).addingTimeInterval(300), bought(3), bought(3).addingTimeInterval(300)], d = book(dates)
    let rows = [1, 2].map { i in var r = row(dates[i].addingTimeInterval(600), note: "Сільпо"); r.reference = "txn\(i)"; return r }
    let shift = FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d).shift
    check(shift.groups.isEmpty && shift.questions.isEmpty && shift.doubtful.isEmpty, "every row can have its own purchase: an older purchase is no sign of moved dates")
}
do {
    let minutes: [Double] = [0, 12, -9, 22, -18, 33, -27, 7], rows = ahead(minutes, days: 0, clock: 3)
    var d = book(zip(week, minutes).map { $0.addingTimeInterval($1 * 60) }); d.operations.append(purchase("x", bought(-1).addingTimeInterval(2_400)))
    let old = try load(Array(rows.prefix(7)), into: &d), new = try load(rows, into: &d)
    check(old.joined == 7 && new.added == 1 && new.asked == 0, "right dates and three minutes ahead: a new purchase is added without a question, although an older one has no row")
}
do {
    // The same with a statement some days late, to the second: the times of the purchases and of the rows are seconds of their own day.
    var another = 0, added = 0, unlisted = 0
    for (days, paid, dated) in [(3, [85_851, 85_890, 85_978, 86_121, 86_175, 86_283], [86_128, 85_664, 85_809, 85_912, 86_343, 86_307]),
                                (4, [68_405, 68_463, 68_511, 68_560, 68_595, 68_592, 68_618, 68_689, 68_694], [68_500, 68_901, 68_800, 69_206, 69_008, 68_702, 69_013, 68_888, 69_158])] {
        let start = bought(0).addingTimeInterval(-68_400)
        let dates = paid.enumerated().map { start.addingTimeInterval(Double($0 * 86_400 + $1)) }
        let rows = dated.enumerated().map { i, s in var r = row(start.addingTimeInterval(Double((i + days) * 86_400 + s)), note: "Сільпо"); r.reference = "txn\(i)"; return r }
        var d = book(dates)
        if !listed(FinamiStatementFacts(BankBatch(rows: rows), account: "card", history: d.operations, in: d), rows) { unlisted += 1 }
        added += try load(rows, into: &d).added; another += wrong(d, rows)
    }
    check(another == 0 && added == 0 && unlisted == 0, "three and four days later, to the second: no row joins another day by itself (\(another)), nothing is added (\(added)), every list has the right purchase (\(unlisted))")
}
// A checked group with saved rows holds only as a whole.
do {
    var d = book(week); _ = try load(Array(moved.prefix(6)), into: &d)
    let shift = FinamiStatementFacts(BankBatch(rows: [moved[6]]), account: "card", history: d.operations, in: d).shift, group = shift.groups[0], first = group.pairs.first { $0.row == nil }!
    var answers = [moved[6].id: group.pairs.first { $0.row != nil }!.operation]
    check(group.answered(answers) && shift.broken([group.id], answers).isEmpty, "all pairs are checked")
    answers["another row"] = first.operation
    check(!group.answered(answers) && shift.broken([group.id], answers) == [group], "a purchase that went to another row lets the whole group go")
    check(shift.broken([group.id], [:]) == [group] && shift.broken([], [:]).isEmpty, "a row with another answer too, and only a checked group")
}
// The journal changes while the statement is open (an Apple Pay purchase comes): an answer of the person stays, whatever the app offered
// for the row before.
do {
    let s = Screen(book(week), moved), last = moved[6].id, pair = s.facts.shift.groups[0].pairs.first { $0.row == last }!
    s.link(pair, true); s.join(last, nil); s.join(last, "o6")
    s.change { $0.operations.append(purchase("new", bought(7))) }
    check(s.facts.shift.groups.isEmpty && s.linked[last] == "o6" && s.excluded.contains(last), "a purchase from the list stays, although the same pair was checked and taken off before")
}
do {
    let s = Screen(book(week), week.map { row($0) }), first = s.batch.rows[0].id
    check(s.linked.count == 7 && s.autoLinked[first] == "o0", "the right dates: the app joins the rows")
    s.join(first, nil); s.join(first, "o0")
    s.change { $0.operations.append(purchase("new", week[0].addingTimeInterval(120))) }
    check(s.facts.certain[first] == nil && s.linked[first] == "o0", "a purchase that the person took off and chose again is an answer of the person")
}
do {
    // Two shops, and the first six rows of both are saved with the next day. The person has checked both groups.
    var d = book(week); d.operations += week.indices.map { i in var o = purchase("p\(i)", bought(i).addingTimeInterval(-36_000)); o.amount = 9_900; o.note = "Аптека Доброго Дня"; return o }
    let pills = week.map { var r = row($0.addingTimeInterval(86_400 - 36_000), note: "Аптека Доброго Дня"); r.signed = -9_900; return r }
    _ = try load(Array(moved.prefix(6)) + Array(pills.prefix(6)), into: &d)
    let s = Screen(d, moved + pills); for group in s.facts.shift.groups { s.setShift(group, true) }
    check(s.facts.shift.groups.count == 2 && s.facts.shift.groups.allSatisfy { $0.saved && s.shiftAnswered($0) }, "both groups are checked")
    s.change { d in d.operations[d.operations.firstIndex { $0.id == "o3" }!].amount += 100 }
    let other = s.facts.shift.groups.first { $0.signed == -9_900 }!
    check(s.shiftAnswered(other) && s.checkedShifts == [other.id] && s.linked[pills[6].id] == "p6" && s.linked[moved[6].id] == nil, "a change in one shop asks about that shop again and leaves the other one checked")
}
// The ten minutes of the bank clock are counted to the second. GPT, 2026-12-28: 121 and 721 seconds are ten minutes apart, but the count
// from a whole minute left a row out, and six rows were joined to the purchases of the next day.
do {
    let bought7 = week.enumerated().map { $0.element.addingTimeInterval(Double($0.offset * 180)) }
    func rows(_ first: Int, _ last: Int) -> [BankRow] { bought7.enumerated().map { row($0.element.addingTimeInterval(86_400 + Double($0.offset == 6 ? last : first)), note: "Сільпо") } }
    for apart in [599, 600] { for first in [120, 121, 150, 179, 180, -1, -59, -61, -121, -480] {
        for (a, z) in [(first, first + apart), (first, first - apart)] {
            let s = Screen(book(bought7), rows(a, z)), all = s.batch.rows
            check(s.linked.isEmpty && all.allSatisfy { !s.facts.similar($0).isEmpty } && all.indices.allSatisfy { i in s.facts.choices(all[i]).contains { $0.id == "o\(i)" } }, "the bank clock \(a) and \(z) s: seven questions, each with its purchase")
        }
    } }
    check(FinamiDateShift.explained([86_400 + 3_500, 200_000 + 86_400 + 4_000], [0, 200_000], days: 1).map(\.count).max() == 1, "the bank clock is never more than an hour ahead")
    let night = (0..<7).map { bought($0).addingTimeInterval(4 * 3_600 + 3_540 + Double($0 * 20)) }
    let late = Screen(book(night), night.enumerated().map { row($0.element.addingTimeInterval(86_400 + ($0.offset == 6 ? 631 : 31)), note: "Сільпо") })
    check(late.batch.rows.enumerated().allSatisfy { n, r in late.linked[r.id] == nil && late.facts.choices(r).contains { $0.id == "o\(n)" } }, "the same around midnight")
    for first in [0.0, 1, 59, 61, 121.5, -121.25, -3_000] {
        let times = (0..<7).map { Double($0) * 100_000 }, bank = times.enumerated().map { $0.element + 86_400 + first + ($0.offset == 6 ? 600 : 0) }
        check(FinamiDateShift.explained(bank, times, days: 1).map(\.count).max() == 7, "all seven rows fit into ten minutes from \(first) s")
        check(FinamiDateShift.explained(bank.dropLast() + [bank[6] + 1], times, days: 1).map(\.count).max() == 6, "one second more does not fit, from \(first) s")
    }
}
// A purchase chosen by hand is deleted or changed while the statement is open: the row waits again, or the import could not be saved.
do {
    let late = row(week[0].addingTimeInterval(7_200), note: "Сільпо"), changes: [(String, (inout Database) -> Void)] = [
        ("deleted", { $0.operations.removeAll { $0.id == "o0" } }), ("with another sum", { $0.operations[0].amount += 100 }), ("moved to another week", { $0.operations[0].date += 7 * 86_400 }), ("joined to another row", { $0.operations[0].bankKey = "other" })]
    for (name, change) in changes {
        let s = Screen(book([week[0], week[3]]), [late]); s.join(late.id, "o0"); s.change(change)
        check(s.linked[late.id] == nil && !s.excluded.contains(late.id) && s.lostAnswers == [late.id], "the chosen purchase is \(name): the row waits for a new answer")
        s.join(late.id, "o3"); check(s.lostAnswers.isEmpty, "a new answer ends the question")
    }
    let s = Screen(book([week[0], week[3]]), [late]); s.join(late.id, "o0"); s.change { $0.operations[1].amount += 100; $0.operations[0].category = "Інше" }
    check(s.linked[late.id] == "o0" && s.excluded.contains(late.id) && s.lostAnswers.isEmpty, "a change of something else leaves the answer")
    let saved = Screen(book([week[0], week[3]]), [late]); saved.join(late.id, "o0"); saved.change { _ = finamiAttachStatement(late, to: &$0.operations[0], account: "card", batch: "b") }
    check(saved.facts.rows.isEmpty && saved.linked.isEmpty, "a row that is saved meanwhile holds no purchase")
    let sure = Screen(book(week), week.map { row($0) }); sure.change { $0.operations.removeAll { $0.id == "o2" } }
    check(sure.lostAnswers.isEmpty && sure.linked.count == 6, "a pair of the app itself is no answer of the person")
    var d = book(week); _ = try load(Array(moved.prefix(6)), into: &d)
    let group = Screen(d, moved); group.setShift(group.facts.shift.groups[0], true); group.change { $0.operations[0].category = "Інше" }
    check(group.facts.shift.groups.count == 1 && group.shiftAnswered(group.facts.shift.groups[0]), "a checked group with saved rows stays whole")
}
// The purchase chosen by hand is gone, and another one now looks certain for the row: the app never takes it instead of the answer.
do {
    let first = bought(0), second = first.addingTimeInterval(90), chosen = row(first, note: "Сільпо")
    let changes: [(String, (inout Database) -> Void)] = [
        ("deleted", { $0.operations.removeAll { $0.id == "o0" } }), ("with another sum", { $0.operations[0].amount += 1 }), ("moved to another account", { $0.operations[0].account = "other" })]
    for (name, change) in changes {
        let s = Screen(book([first, second]), [chosen]); check(s.linked.isEmpty && s.facts.choices(chosen).count == 2, "two purchases 90 seconds apart: a question")
        s.join(chosen.id, "o0"); s.change(change)
        check(s.facts.certain[chosen.id] == "o1" && s.linked.isEmpty && s.autoLinked.isEmpty && !s.excluded.contains(chosen.id) && s.lostAnswers == [chosen.id], "the chosen purchase is \(name): the other one is not joined instead")
        s.change { _ in }; s.change { $0.operations[$0.operations.count - 1].category = "Інше" }
        check(s.linked.isEmpty && s.lostAnswers == [chosen.id], "\(name): later updates do not join it either")
        let none = Screen(book([first, second]), [chosen]); none.join(chosen.id, "o0"); none.change(change); none.join(chosen.id, nil); none.change { _ in }
        check(none.linked.isEmpty && none.lostAnswers.isEmpty, "\(name): an answer taken off by the person is not replaced")
        s.join(chosen.id, "o1"); s.change { _ in }
        check(s.linked[chosen.id] == "o1" && s.autoLinked.isEmpty && s.excluded.contains(chosen.id) && s.lostAnswers.isEmpty, "\(name): the new answer of the person holds")
    }
    // Two other purchases are left at first, and only a later change makes one of them certain.
    let slow = Screen(book([first, second, first.addingTimeInterval(180)]), [chosen]); slow.join(chosen.id, "o0"); slow.change { $0.operations.removeAll { $0.id == "o0" } }
    check(slow.facts.certain.isEmpty && slow.lostAnswers == [chosen.id], "two other purchases are left: the row waits")
    slow.change { $0.operations.removeAll { $0.id == "o1" } }
    check(slow.facts.certain[chosen.id] == "o2" && slow.linked.isEmpty && slow.lostAnswers == [chosen.id], "the last other purchase is not joined instead of the lost answer")
    let app = Screen(book([first, second]), [chosen]); app.change { $0.operations.removeAll { $0.id == "o0" } }
    check(app.linked[chosen.id] == "o1" && app.autoLinked[chosen.id] == "o1", "without an answer of the person the only purchase is still joined")
}
// Names without anything in common, joined by hand, and one of them is a general word.
for (own, shop) in [("Аптека", "Сільпо"), ("", "Сільпо"), ("АТБ", "Сільпо")] {
    var d = book(week); for i in d.operations.indices { d.operations[i].note = own }
    let rows = week.indices.map { row(bought($0 + 1), note: shop) }
    for i in 0..<6 { _ = finamiAttachStatement(rows[i], to: &d.operations[i + 1], account: "card", batch: "b") }
    let last = try load(rows, into: &d); check(last.added == 0 && last.asked == 1 && d.operations.count == 7, "«\(own)» joined by hand with «\(shop)»: the last row is a question")
    var full = book(week); for i in full.operations.indices { full.operations[i].note = own; _ = finamiAttachStatement(row(bought(i), note: shop), to: &full.operations[i], account: "card", batch: "b") }
    let new = row(bought(7), note: shop), added = try load([new], into: &full); check(added.added == 1 && full.operations.count == 8, "«\(own)» and «\(shop)»: a new purchase is still added")
}
do {
    let entry = row(bought(1).addingTimeInterval(600))
    let screen = Screen(book([bought(1)]), [entry])
    check(screen.autoLinked[entry.id] == "o0", "ten-minute pair is visible")
    screen.reconsiderAutomatic(entry.id, "stale")
    check(screen.linked[entry.id] == "o0", "a stale action cannot detach another pair")
    screen.reconsiderAutomatic(entry.id, "o0")
    screen.change { $0.operations.removeAll() }
    check(screen.linked.isEmpty && screen.autoLinked.isEmpty && screen.lostAnswers.contains(entry.id), "reopened row waits after deletion")
    screen.change { $0.operations = [purchase("o1", bought(1))] }
    check(screen.linked.isEmpty && screen.lostAnswers.contains(entry.id), "reopened row never switches silently")
    screen.join(entry.id, "o1")
    check(screen.linked[entry.id] == "o1" && screen.lostAnswers.isEmpty, "person can confirm a new pair")
    let later = row(bought(1).addingTimeInterval(601))
    check(Screen(book([bought(1)]), [later]).autoLinked.isEmpty, "601 seconds needs an answer")
}
if failures > 0 { print("FAIL: \(failures)"); exit(1) }
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Screen.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiContractIdentity.swift Finora/FinamiAuditCore.swift Finora/FinamiStatementMatch.swift Finora/FinamiStatementLinks.swift Finora/FinamiStatementSubscriptions.swift Finora/FinamiIncomingChoice.swift Finora/FinamiImportPreparation.swift Finora/FinamiStatementSave.swift Finora/FinamiStatementFacts.swift Finora/FinamiStatementRepeats.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
s = open('Finora/BankImport.swift', encoding='utf-8').read()
save = s.split('private func prepareImport()')[1].split('func save() {')[0]
assert 0 < save.index('finamiMoveBankRows(shifts') < save.index('finamiAttachStatement(row'), 'saved rows move before a new one is joined'
assert 'matches:facts.similar(row)' in save, 'a question is never added by itself'
card = s.split('private func shiftCard(')[1].split('private func shiftDates(')[0]
assert 'statementMoney(group.signed)' in card and 'visibleMoney' not in card, 'the sum follows the privacy of the account'
bar = s.split('private func reviewRows(')[1].split('var body: some View')[0]
assert 'lostAnswers.contains(row.id)' in s.split('private func rowNeedsReview(')[1].split('private func setSelected(')[0], 'a lost answer is a question, never a new operation by itself'
assert 'qa.statement.review' in bar and 'scrollTo' in bar and 'facts.open(review.waiting)' in bar
assert 'shift.outdated(checkedPairs)' in s and 'facts.choices(row)' in s, 'an answer to other dates is asked again, and every purchase can be chosen'
for name, part in {'a row': s.split('private func setSelected(')[1].split('private func linksOnly(')[0], 'a purchase': s.split('Picker("Пов’язати з операцією"')[1].split('ForEach(')[0],
                   '«Одна покупка»': s.split('Button("Одна покупка")')[1].split('.accessibilityIdentifier')[0], 'a pair': card}.items():
    assert 'releaseShifts()' in part, name + ': another answer lets a broken group go'
    assert name.startswith('a row') or name == 'a pair' or 'join(row.id' in part, name + ': the answer of the person replaces the one of the app'
print('PASS: the import screen asks and shows the questions (source check)')
PY
