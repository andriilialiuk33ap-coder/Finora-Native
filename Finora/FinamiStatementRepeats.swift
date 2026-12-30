import Foundation

/// How a bank message and its statement name one shop. Only a person's «Одна покупка» teaches it (`Database.shopPairs`), never a pair
/// that the import joined itself or a name edited later. Two answers about two payments that are still in the journal make it known.
struct FinamiShopAliases {
    private var known = Set<String>()
    init(_ pairs: [String: [String]]? = nil, operations: [Operation] = []) {
        guard let pairs, !pairs.isEmpty else { return }
        let confirmed = Set(operations.filter { $0.bankKey != nil }.map(\.id))
        known = Set(pairs.filter { Set($0.value).intersection(confirmed).count >= 2 }.keys)
    }
    /// nil: the names already are the same, or one of them says nothing about the shop.
    static func key(_ note: String, _ row: String) -> String? {
        let own = finamiMerchantKey(note), name = finamiMerchantKey(row)
        guard finamiShopsDiffer(own, name), !finamiGeneralName(own), !finamiGeneralName(name) else { return nil }
        return own + "|" + name
    }
    func same(_ note: String, _ row: String) -> Bool { finamiSameShop(note, row) || Self.key(note, row).map(known.contains) == true }
}
/// The same payment without a question (owner, 2026-12-26): the same account, sum and shop, and at most ten minutes apart. Without a
/// name, or with another one, a person always answers. The pair must be
/// the only one from both sides: two equal coffees in ten minutes stay a question. A row without a time of day never joins by itself.
/// The result is row → operation. It is only a choice made in advance: the screen shows it, and nothing is recorded before «Зберегти».
func finamiCertainRepeats(_ rows: [BankRow], account: String, matches: [String: [Operation]], aliases: FinamiShopAliases = .init()) -> [String: String] {
    let window: TimeInterval = 600
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
    var found: [String: String] = [:], uses: [String: Int] = [:]
    for row in rows {
        let near = (matches[row.id] ?? []).filter { abs($0.date.timeIntervalSince(row.date)) <= window }
        // Every row near an operation counts, also one that cannot be joined itself.
        for operation in near { uses[operation.id, default: 0] += 1 }
        let time = calendar.dateComponents([.hour, .minute, .second], from: row.date)
        guard near.count == 1, var operation = near.first, aliases.same(operation.note, row.note), row.warning == nil, row.directionUnknown != true,
              time.hour != 0 || time.minute != 0 || time.second != 0,
              finamiAttachStatement(row, to: &operation, account: account) else { continue }
        found[row.id] = operation.id
    }
    return found.filter { uses[$0.value] == 1 }
}

/// A bank can date every purchase some days later. A purchase made at the same time every day then meets the row of the day
/// before, the first purchase is left without a row and the last row without a purchase. Such a row is never a new purchase by
/// itself, and such pairs are never made without a person. The pairs that the import makes itself, at most ten minutes apart, are
/// doubted then. Pairs with other dates were chosen by a person: they are looked through as well, but they change only when the
/// person checks other ones.
struct FinamiDateShift {
    /// One purchase and the row that it would have if the dates are moved.
    struct Pair: Equatable, Identifiable {
        let operation: String
        /// When the purchase was made, and its date in the statement.
        let date: Date
        let key: String
        let bankDate: Date
        /// The row of this statement. nil: the row is saved already and confirms `holder` now.
        let row: String?
        let holder: String?
        /// The dates too: another date on the screen is another question.
        var id: String { [key, operation, String(date.timeIntervalSince1970), String(bankDate.timeIntervalSince1970)].joined(separator: "|") }
    }
    /// The purchases of one shop with one sum.
    struct Group: Equatable, Identifiable {
        let days: Int
        let note: String
        let signed: Int64
        let pairs: [Pair]
        var id: String { pairs.map(\.id).joined(separator: "|") }
        /// Some rows are saved already: one of them can change only together with all the others.
        var saved: Bool { pairs.contains { $0.row == nil } }
        /// linked: the answers of the person (row → purchase). A purchase that the person gave to another row is not free for a saved one.
        func answered(_ linked: [String: String]) -> Bool {
            let given = saved ? Set(linked.values) : []
            return pairs.allSatisfy { pair in pair.row.map { linked[$0] == pair.operation } ?? !given.contains(pair.operation) }
        }
    }
    /// A new row without a purchase → the purchases without a row that the moved dates lead to.
    private(set) var questions: [String: [Operation]] = [:]
    /// New rows whose certain pair may be the purchase of another day.
    private(set) var doubtful = Set<String>()
    /// Purchases of the days before that a person can choose for a row that is a question. No saved row confirms them.
    private(set) var choices: [String: [Operation]] = [:]
    /// Nothing changes before a person has checked the pairs.
    private(set) var groups: [Group] = []

    /// Answers whose pair is not offered any more, or has other dates now: these rows are questions again.
    func outdated(_ answers: [String: Pair]) -> [String] {
        let now = Set(groups.flatMap { $0.pairs.map(\.id) })
        return answers.filter { !now.contains($0.value.id) }.map(\.key)
    }

    /// Checked groups that another answer has broken: a purchase went to another row, or a row got another answer. Such a group is let
    /// go as a whole: a row of this file cannot take a purchase that a saved row still has.
    func broken(_ checked: Set<String>, _ linked: [String: String]) -> [Group] { groups.filter { checked.contains($0.id) && !$0.answered(linked) } }

    private struct Row { let key: String; let id: String?; let date: Date; let signed: Int64; let note: String; var shop: String? = nil }
    private struct Place: Hashable { let signed: Int64; let day: Int }
    private static let zone = TimeZone(identifier: "Europe/Kyiv") ?? .current
    /// Only for a question. «Аптека» or a purchase without a name never joins by itself, but a person joins it by hand, and then the
    /// same doubt remains.
    private static func close(_ first: String, _ second: String) -> Bool {
        let a = finamiMerchantKey(first), b = finamiMerchantKey(second)
        return a == b || !a.isEmpty && !b.isEmpty && ((" " + a + " ").contains(" " + b + " ") || (" " + b + " ").contains(" " + a + " "))
    }
    /// Seconds on the clock of the bank, so a day with 25 hours is still one day.
    private static func clock(_ date: Date) -> Double { date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date)) }

    /// paired: rows that are questions already, because a purchase without a row is near.
    init(_ all: [BankRow], new: [BankRow], operations: [Operation], account: String, certain: [String: String], paired: Set<String>, aliases: FinamiShopAliases) {
        let open = new.filter { certain[$0.id] == nil && $0.directionUnknown != true }
        guard !open.isEmpty else { return }
        let mine = operations.filter { $0.account == account && $0.kind != .transfer && $0.groupedBankParts == nil }
        let dates = Dictionary(all.map { ($0.key, $0.date) }, uniquingKeysWith: { first, _ in first })
        let names = Dictionary(all.map { ($0.key, $0.note) }, uniquingKeysWith: { first, _ in first })
        var rowOf: [String: Row] = [:], closed = Set<String>(), places: [Place: [Operation]] = [:]
        for o in mine {
            places[Place(signed: o.signedNative, day: Int((Self.clock(o.date) / 86_400).rounded(.down))), default: []].append(o)
            guard let key = o.bankKey else { continue }
            // An operation that the statement itself has written is its own row. A key without a date proves nothing.
            if let date = o.bankRowDate ?? dates[key] ?? Self.date(of: key), o.importBatch == nil || o.captureSource != nil || o.bankRowDate != nil {
                rowOf[o.id] = Row(key: key, id: nil, date: date, signed: o.signedNative, note: o.note, shop: names[key] ?? Self.note(of: key) ?? "?")
            } else { closed.insert(o.id) }
        }
        // The purchase of this very time has the row of another day. Somebody has moved the dates, so this row may be left over from
        // that: it is a question, never a new purchase by itself.
        for r in open {
            let at = Self.clock(r.date), day = Int((at / 86_400).rounded(.down))
            for back in -1...1 { for o in places[Place(signed: r.signed, day: day - back)] ?? [] where o.bankKey != nil && abs(at - Self.clock(o.date)) <= 600 {
                guard let row = rowOf[o.id], row.key != r.key, abs(Self.clock(row.date) - Self.clock(o.date)) > 43_200, aliases.same(o.note, r.note) || Self.close(o.note, r.note) || Self.close(row.shop ?? "", r.note) else { continue }
                questions[r.id, default: []].append(o)
            } }
        }
        guard mine.contains(where: { $0.bankKey == nil }) else { return }
        /// Purchases without a saved row at the time of this row.
        func beside(_ r: BankRow) -> [Operation] {
            let day = Int((Self.clock(r.date) / 86_400).rounded(.down))
            var found: [Operation] = []
            for d in (day - 1)...(day + 1) {
                for o in places[Place(signed: r.signed, day: d)] ?? [] where o.bankKey == nil && abs(o.date.timeIntervalSince(r.date)) <= 600 { found.append(o) }
            }
            return found
        }
        let byID = Dictionary(mine.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for r in new { if let id = certain[r.id] { rowOf[id] = Row(key: r.key, id: r.id, date: r.date, signed: r.signed, note: r.note) } }
        // Two equal purchases within ten minutes: a person says which row is which, but both rows are there. Such a purchase is not
        // left without a row.
        for r in open.sorted(by: { $0.date < $1.date }) {
            let free = beside(r).filter { rowOf[$0.id] == nil && (aliases.same($0.note, r.note) || Self.close($0.note, r.note)) }
            guard let o = free.min(by: { $0.date != $1.date ? $0.date < $1.date : $0.id < $1.id }) else { continue }
            rowOf[o.id] = Row(key: r.key, id: r.id, date: r.date, signed: r.signed, note: r.note)
        }
        // The purchase that has the row now.
        let holder = Dictionary(rowOf.map { ($0.value.key, $0.key) }, uniquingKeysWith: { first, _ in first })

        /// By how many seconds the row is later on the clock than the purchase, whatever the days are.
        func apart(_ row: Row, _ o: Operation) -> Double {
            let late = Self.clock(row.date) - Self.clock(o.date)
            return late - (late / 86_400).rounded() * 86_400
        }
        /// Purchases of the same sum and shop at the same time some days before the row, the nearest time first. 0: the same day.
        /// clock: how much later the clock of the bank may be. alike: the same for rows that are looked through together. all: every
        /// purchase that a person can choose. These three only ask about a row, they never offer a pair.
        func earlier(_ row: Row, days: ClosedRange<Int>, own: Bool = false, clock: Double? = nil, alike: ClosedRange<Double>? = nil, all: Bool = false) -> [Operation] {
            // The new place must fit the clock as well as the pair that the row has now. One minute: a statement has no seconds.
            var limit: Double = 3_600
            if !all, let id = holder[row.key], let now = byID[id] {
                // Pairs with other dates were checked by a person. They are looked through as well: a purchase may still be left
                // without a row, and then the next row is a question and not a purchase.
                limit = min(limit, abs(apart(row, now)) + 60)
            }
            let at = Self.clock(row.date), day = Int((at / 86_400).rounded(.down))
            var found: [(operation: Operation, apart: Double)] = []
            for back in (days.lowerBound - 1)...(days.upperBound + 1) {
                for o in places[Place(signed: row.signed, day: day - back)] ?? [] where !closed.contains(o.id) && (own || rowOf[o.id]?.key != row.key) {
                    let whole = ((at - Self.clock(o.date)) / 86_400).rounded(), signed = apart(row, o), far = abs(signed)
                    guard days.contains(Int(whole)), alike.map({ $0.contains(signed) }) ?? (far <= limit || far <= 3_600 && clock.map({ abs(signed - $0) <= 60 }) == true) else { continue }
                    if aliases.same(o.note, row.note) || Self.close(o.note, row.note) || rowOf[o.id]?.shop.map({ $0 == "?" || Self.close($0, row.note) }) == true { found.append((o, far)) }
                }
            }
            return found.sorted { $0.apart != $1.apart ? $0.apart < $1.apart : $0.operation.id < $1.operation.id }.map(\.operation)
        }

        // A row can wait only for a purchase of the same sum that has no row yet. For the other rows there is nothing to look for.
        let sums = Set(mine.filter { rowOf[$0.id] == nil && !closed.contains($0.id) }.map(\.signedNative)), waiting = open.filter { sums.contains($0.signed) }
        // Every new row looks at the same history, so the way back from a row is worked out once.
        var known: [String: [Operation]] = [:]
        func before(_ row: Row) -> [Operation] {
            if let found = known[row.key] { return found }
            let found = earlier(row, days: 0...4)
            known[row.key] = found
            return found
        }
        /// New rows of one shop with one sum, all rows on the way to a purchase without a row, and those purchases.
        var asked: [(rows: [Row], near: [String: Row], free: [String: [Operation]])] = []
        for r in waiting {
            // A name that joins nothing by itself: a purchase at the same time already asks about this row.
            if !aliases.same(r.note, r.note), !beside(r).isEmpty { continue }
            let start = Row(key: r.key, id: r.id, date: r.date, signed: r.signed, note: r.note)
            var seen = [start.key: start], queue = [start], from: [String: [String]] = [:], ends = Set<String>(), free: [Operation] = [], i = 0
            while i < queue.count {
                let row = queue[i]; i += 1
                for o in before(row) {
                    if let other = rowOf[o.id] {
                        from[other.key, default: []].append(row.key)
                        if seen[other.key] == nil { seen[other.key] = other; queue.append(other) }
                    } else {
                        ends.insert(row.key)
                        if !free.contains(where: { $0.id == o.id }) { free.append(o) }
                    }
                }
            }
            guard !free.isEmpty else { continue }
            var back = Array(ends), reached = ends
            while let key = back.popLast() { for next in from[key] ?? [] where reached.insert(next).inserted { back.append(next) } }
            let n = asked.firstIndex { $0.rows[0].signed == r.signed && (aliases.same($0.rows[0].note, r.note) || Self.close($0.rows[0].note, r.note)) } ?? asked.count
            if n == asked.count { asked.append((rows: [], near: [:], free: [:])) }
            asked[n].rows.append(start); asked[n].free[r.id] = free
            for key in reached { asked[n].near[key] = seen[key] }
        }
        for group in asked {
            let order = group.near.values.sorted { $0.date != $1.date ? $0.date < $1.date : $0.key < $1.key }
            /// How many of these rows can have a purchase of their own when the statement is so many days late. The other rows keep theirs.
            func fits(_ days: Int) -> Int {
                let near = order.map { row in earlier(row, days: days...days, own: true).filter { o in rowOf[o.id].map { group.near[$0.key] != nil } ?? true }.map(\.id) }
                var given: [String: Int] = [:]
                // Two purchases can be near one row. A row gives its purchase up when it can have the other one.
                func give(_ row: Int, _ tried: inout Set<String>) -> Bool {
                    for id in near[row] where tried.insert(id).inserted {
                        if let other = given[id], !give(other, &tried) { continue }
                        given[id] = row
                        return true
                    }
                    return false
                }
                return order.indices.reduce(0) { count, row in var tried = Set<String>(); return give(row, &tried) ? count + 1 : count }
            }
            let own = fits(0), late = (1...4).map(fits), most = late.max() ?? 0
            // Moved dates need a sign: a row without a purchase at its own time, and a number of days that explains at least as
            // much. Two equal purchases every day are no sign. A row that is a question anyway then gets no hint about dates.
            let moved = own < order.count && most >= own
            for row in group.rows { if let id = row.id, moved || !paired.contains(id) { questions[id] = (group.free[id] ?? []) + (questions[id] ?? []) } }
            guard moved else { continue }
            for row in order { if let id = row.id, certain[id] != nil { doubtful.insert(id) } }
            // Pairs are offered at once only for the one number of days that explains more than any other, their own time too.
            // Otherwise nobody can tell which one is right, and the rows stay questions. One pair alone is an ordinary question.
            guard most > own, late.filter({ $0 == most }).count == 1, let days = late.firstIndex(of: most).map({ $0 + 1 }) else { continue }
            var pairs: [Pair] = [], keys = Set<String>(), used = Set<String>()
            var placed = Set<String>()
            for start in group.rows.sorted(by: { $0.date < $1.date }) where !keys.contains(start.key) {
                var chain: [Pair] = [], row = start
                while let o = earlier(row, days: days...days).first(where: { !used.contains($0.id) }), keys.insert(row.key).inserted {
                    used.insert(o.id)
                    chain.append(Pair(operation: o.id, date: o.date, key: row.key, bankDate: row.date, row: row.id, holder: row.id == nil ? holder[row.key] : nil))
                    // The purchase has no row, or its row has got another purchase already.
                    guard let next = rowOf[o.id], !placed.contains(next.key) else { pairs += chain; placed.formUnion(chain.map(\.key)); break }
                    row = next
                }
            }
            guard pairs.count > 1 else { continue }
            groups.append(Group(days: days, note: group.rows[0].note, signed: group.rows[0].signed, pairs: pairs.sorted { $0.bankDate < $1.bankDate }))
        }
        // The purchases of so many days before can explain more rows than the purchases of the same day, while all the clocks differ
        // nearly alike, within ten minutes. The pair of the same day may still be some minutes nearer, and nothing tells which one is
        // right. So no pair is certain on the way from a row without a purchase to a purchase without a row. No pairs are offered.
        let bought = Dictionary(grouping: mine.filter { sums.contains($0.signedNative) && !closed.contains($0.id) }, by: \.signedNative)
        for (signed, equal) in Dictionary(grouping: new.filter { sums.contains($0.signed) && $0.directionUnknown != true }, by: \.signed) {
            var left = equal.filter { holder[$0.key] == nil }
            while let one = left.first {
                func same(_ note: String) -> Bool { aliases.same(note, one.note) || Self.close(note, one.note) }
                let rows = equal.filter { $0.id == one.id || same($0.note) }, ids = Set(rows.map(\.id)), alone = left.filter { ids.contains($0.id) }
                left.removeAll { ids.contains($0.id) }
                guard rows.contains(where: { certain[$0.id] != nil }) else { continue }
                let times = rows.map { Self.clock($0.date) }.sorted(), first = times[0] - 5 * 86_400, last = times[times.count - 1] + 86_400
                let paid = (bought[signed] ?? []).filter { same($0.note) }.map { Self.clock($0.date) }.filter { $0 > first && $0 < last }.sorted()
                let own = max(rows.count - alone.count, Self.explained(times, paid, days: 0).map(\.count).max() ?? 0)
                guard own < min(rows.count, paid.count) else { continue }
                for days in 1...4 {
                    // Every ten minutes look at the same purchases, so they are found once.
                    var found: [String: [(operation: Operation, late: Double)]] = [:]
                    func near(_ row: Row) -> [(operation: Operation, late: Double)] {
                        if let known = found[row.key] { return known }
                        let all = earlier(row, days: days...days, alike: -3_600...3_600).map { ($0, apart(row, $0)) }
                        found[row.key] = all
                        return all
                    }
                    for clocks in Self.explained(times, paid, days: days) where clocks.count > own { for r in alone {
                    var way = [Row(key: r.key, id: r.id, date: r.date, signed: r.signed, note: r.note)], seen: Set<String> = [r.key], free: [Operation] = [], i = 0
                    while i < way.count {
                        let row = way[i]; i += 1
                        for (o, late) in near(row) where late >= clocks.late && late <= clocks.late + 600 {
                            guard let next = rowOf[o.id] else { free.append(o); continue }
                            if seen.insert(next.key).inserted { way.append(next) }
                        }
                    }
                    let unsure = way.compactMap(\.id).filter { certain[$0] != nil }
                    guard !free.isEmpty, !unsure.isEmpty else { continue }
                    doubtful.formUnion(unsure)
                    if questions[r.id] == nil { questions[r.id] = free }
                } } }
            }
        }
        // The clock of the bank can differ by some minutes, and a neighbour can fit better by chance. That is no sign of moved dates,
        // but no row becomes a new purchase by itself while a purchase of the days before may still wait for it.
        for r in waiting where questions[r.id] == nil && !paired.contains(r.id) {
            let start = Row(key: r.key, id: r.id, date: r.date, signed: r.signed, note: r.note)
            var free: [Operation] = []
            for first in before(start) {
                let clock = apart(start, first)
                var seen: Set<String> = [start.key], queue = [first], i = 0
                while i < queue.count {
                    let o = queue[i]; i += 1
                    if let row = rowOf[o.id] { if seen.insert(row.key).inserted { queue += earlier(row, days: 0...4, clock: clock) } }
                    else if !free.contains(where: { $0.id == o.id }) { free.append(o) }
                }
            }
            if !free.isEmpty { questions[r.id] = free }
        }
        // A row that waits for an answer shows every purchase that it can be, also when a nearer one is there.
        let ask = doubtful.union(questions.keys).union(waiting.map(\.id))
        for r in new where ask.contains(r.id) {
            choices[r.id] = earlier(Row(key: r.key, id: r.id, date: r.date, signed: r.signed, note: r.note), days: 0...4, all: true).filter { rowOf[$0.id].map { $0.id != nil } ?? true }
        }
    }
    /// How many rows can have a purchase of their own when the statement is so many days late and its clock is from `late` to ten
    /// minutes more seconds ahead, no farther than an hour. Both lists are sorted by time. Every difference starts its own ten minutes,
    /// to the second: from a whole minute they would leave out rows that fit.
    static func explained(_ rows: [Double], _ bought: [Double], days: Int) -> [(late: Double, count: Int)] {
        let day = Double(days) * 86_400
        var clocks = Set<Double>(), start = 0
        for row in rows {
            while start < bought.count, row - day - bought[start] > 3_600 { start += 1 }
            var j = start
            while j < bought.count, row - day - bought[j] >= -3_600 { clocks.insert(row - day - bought[j]); j += 1 }
        }
        return clocks.sorted().map { late in
            var count = 0, i = 0, j = 0
            while i < rows.count, j < bought.count {
                let apart = rows[i] - day - bought[j]
                if apart < late { i += 1 } else if apart > min(late + 600, 3_600) { j += 1 } else { count += 1; i += 1; j += 1 }
            }
            return (late, count)
        }
    }
    private static func note(of key: String) -> String? {
        let parts = key.split(separator: "|", omittingEmptySubsequences: false)
        return parts.count >= 5 ? parts[3..<(parts.count - 1)].joined(separator: "|") : nil
    }
    /// The time inside a key that is made of the time, sum and text. A key with the number of the bank has none.
    private static func date(of key: String) -> Date? {
        let parts = key.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count >= 5, let seconds = Int64(parts[1]) else { return nil }
        return Date(timeIntervalSince1970: Double(seconds))
    }
}
/// Gives saved rows to the purchases of a group that a person has checked. Sums, dates and the number of operations stay. The new
/// rows are joined afterwards like any other row. false: something is not as it was on the screen, and nothing has changed.
func finamiMoveBankRows(_ pairs: [FinamiDateShift.Pair], operations: inout [Operation], account: String) -> Bool {
    let saved = pairs.filter { $0.row == nil }, released = Set(saved.compactMap(\.holder))
    let positions = Dictionary(operations.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
    guard Set(pairs.map(\.operation)).count == pairs.count, Set(pairs.map(\.key)).count == pairs.count, released.count == saved.count else { return false }
    var result = operations
    var moved: [(index: Int, from: Operation, date: Date)] = []
    for pair in saved {
        guard let holder = pair.holder, let i = positions[holder], operations[i].bankKey == pair.key, operations[i].account == account,
              let j = positions[pair.operation], operations[j].account == account, operations[j].kind != .transfer, operations[j].groupedBankParts == nil,
              operations[j].signedNative == operations[i].signedNative, operations[j].bankKey == nil || released.contains(pair.operation),
              operations[j].date == pair.date, operations[i].bankRowDate.map({ $0 == pair.bankDate }) ?? true,
              abs(operations[j].date.timeIntervalSince(pair.bankDate)) <= finamiLatePosting else { return false }
        moved.append((j, operations[i], pair.bankDate))
        result[i].bankKey = nil; result[i].bankRowDate = nil; result[i].bankPostingDate = nil; result[i].bankPostingKnown = nil
    }
    for item in moved {
        result[item.index].bankKey = item.from.bankKey
        result[item.index].bankRowDate = item.date
        result[item.index].bankPostingDate = item.from.bankPostingDate
        result[item.index].bankPostingKnown = item.from.bankPostingKnown
    }
    operations = result
    return true
}
