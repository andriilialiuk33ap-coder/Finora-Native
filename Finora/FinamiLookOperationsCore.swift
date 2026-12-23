import Foundation

// «Операції» of the new look (mock-up 16, decision 9). Everything here is pure and only for the screen: no operation is
// changed, merged or removed.

/// Expenses and income of the shown rows, the same values as Reports. A transfer is in neither.
struct FinamiOperationTotals: Equatable {
    let expense: Int64
    let income: Int64
    init(expense: Int64, income: Int64) { self.expense = expense; self.income = income }
    /// nil: the sum does not fit, and a wrong number must not be shown.
    /// category: only its share of a split purchase. before: later operations are planned, Reports do not count them either.
    init?(_ rows: [Operation], category: String? = nil, before: Date? = nil) {
        var expense: Int64 = 0, income: Int64 = 0
        for row in rows where before.map({ row.date < $0 }) ?? true {
            let spent = expense.addingReportingOverflow(category.map(row.share) ?? row.expenseValue), got = income.addingReportingOverflow(row.incomeValue)
            guard !spent.overflow, !got.overflow, spent.partialValue != .min else { return nil }
            expense = spent.partialValue; income = got.partialValue
        }
        self.init(expense: expense, income: income)
    }
    /// The right side of a day's title. A day of transfers has no expenses, it does not have «0,00 ₴».
    func dayText(_ money: (Int64) -> String) -> String {
        expense > 0 ? "витрати −" + money(expense) : expense < 0 ? "повернення +" + money(-expense) : income > 0 ? "надходження +" + money(income) : "витрат немає"
    }
}

/// Every category that the list can be filtered by, also one that exists only in the parts of split purchases.
func finamiFilterCategories(_ operations: [Operation]) -> [String] {
    var names = Set<String>()
    for o in operations { names.insert(o.category); for part in o.splitParts { names.insert(part.category) } }
    return names.sorted()
}

/// One line of the list. `other` is the second bank record of the same move between own accounts.
struct FinamiOperationLine: Identifiable, Equatable {
    let main: Operation
    var other: Operation? = nil
    var id: String { main.id }
}

private func finamiIsOwnMove(_ out: Operation, _ into: Operation, _ accounts: [String: Account]) -> Bool {
    guard (out.kind == .movementOut && into.kind == .movementIn) || (out.kind == .creditRepayment && into.kind == .creditRepaymentIncoming),
          out.account != into.account, let from = accounts[out.account], let to = accounts[into.account], from.code == "UAH", to.code == "UAH",
          abs(out.date.timeIntervalSince(into.date)) <= 36 * 3600, out.amount == into.amount, finamiPlainUAH(out), finamiPlainUAH(into) else { return false }
    // An equal sum is not enough: the same amount can come from another person. The bank has to name the other card,
    // or both records have a real time and are minutes apart.
    if !finamiAccountMasks(to).isDisjoint(with: finamiCardMasks(in: out.note)) || !finamiAccountMasks(from).isDisjoint(with: finamiCardMasks(in: into.note)) { return true }
    func timed(_ date: Date) -> Bool {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return parts.minute != 0 || parts.second != 0
    }
    return timed(out.date) && timed(into.date) && abs(out.date.timeIntervalSince(into.date)) <= 600
}

/// The rows of one day. A move between own accounts that two statements recorded separately becomes one line, only when
/// each record has exactly one possible partner. A record that waits for an answer is always shown.
func finamiOperationLines(_ rows: [Operation], accounts: [Account], masked: (Operation) -> Bool) -> [FinamiOperationLine] {
    let kinds: Set<Kind> = [.movementOut, .movementIn, .creditRepayment, .creditRepaymentIncoming]
    let legs = rows.filter { kinds.contains($0.kind) }
    guard legs.count > 1 else { return rows.map { FinamiOperationLine(main: $0) } }
    let known = Dictionary(accounts.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var partners: [String: [Operation]] = [:]
    for same in Dictionary(grouping: legs, by: \.amount).values where same.count > 1 {
        for out in same where !out.kind.incoming {
            for into in same where into.kind.incoming && finamiIsOwnMove(out, into, known) {
                partners[out.id, default: []].append(into); partners[into.id, default: []].append(out)
            }
        }
    }
    var used = Set<String>()
    return rows.compactMap { row in
        guard !used.contains(row.id) else { return nil }
        guard let found = partners[row.id], found.count == 1, let other = found.first, partners[other.id]?.count == 1,
              masked(row) == masked(other) else { return FinamiOperationLine(main: row) }
        used.insert(other.id)
        return row.kind.incoming ? FinamiOperationLine(main: other, other: row) : FinamiOperationLine(main: row, other: other)
    }
}

/// The name of a row. The person's words and the shop come first; «Bank message» says nothing, so the bank and the type
/// replace it, and only when the record really names them.
func finamiOperationTitle(_ o: Operation, accounts: [Account]) -> String {
    let note = o.note.trimmingCharacters(in: .whitespacesAndNewlines)
    guard note.isEmpty || note.lowercased() == "bank message" else { return finamiMerchantDisplay(note) }
    if o.cashWithdrawal == true { return o.displayKindTitle }
    if o.kind == .transfer { return finamiOwnMoveTitle(from: o.account, to: o.destination, accounts: accounts) }
    if o.kind.isReportCategory, !["", "Без категорії"].contains(o.category) { return o.category }
    guard let bank = o.sourceBank?.trimmingCharacters(in: .whitespacesAndNewlines), !bank.isEmpty else { return o.displayKindTitle }
    let type = o.kind == .movementIn || o.kind == .movementOut ? "переказ" : o.displayKindTitle.lowercased()
    return bank + " · " + type
}
func finamiOwnMoveTitle(from: String, to: String, accounts: [Account]) -> String {
    let credit = Set(accounts.filter(\.isCredit).map(\.id))
    return credit.contains(to) && !credit.contains(from) ? "Погашення кредитки" : "Між своїми рахунками"
}

/// The tiles of the editor: favourites, then the categories used last, then the rest. The chosen one is always among them,
/// and choosing a tile does not move the others.
func finamiQuickCategories(selected: String, favorites: [String], recent: [String], all: [String], limit: Int = 6) -> [String] {
    guard limit > 0 else { return [] }
    let allowed = Set(all)
    var seen: Set<String> = ["Без категорії"]
    var result = Array((favorites + recent + all).filter { allowed.contains($0) && seen.insert($0).inserted }.prefix(limit))
    if allowed.contains(selected), selected != "Без категорії", !result.contains(selected) {
        if result.count == limit { result.removeLast() }
        result.append(selected)
    }
    return result
}
/// «Часто» under the account: the other accounts used most in the latest records. A hidden account is never offered.
func finamiFrequentAccounts(selected: String, operations: [Operation], accounts: [Account], limit: Int = 2) -> [Account] {
    var uses: [String: Int] = [:]
    for o in operations.suffix(150) { uses[o.account, default: 0] += 1; if !o.destination.isEmpty { uses[o.destination, default: 0] += 1 } }
    let known = accounts.filter { $0.id != selected && $0.hiddenInAccounts != true && uses[$0.id] != nil }
    // Equal use keeps the order of the accounts, so the row does not jump.
    return Array(known.enumerated().sorted { a, b in
        let x = uses[a.element.id] ?? 0, y = uses[b.element.id] ?? 0
        return x == y ? a.offset < b.offset : x > y
    }.prefix(max(0, limit)).map(\.element))
}
/// The window «Розділити»: the main category keeps what the parts leave. Nothing is saved until every part is right.
struct FinamiSplitDraft: Equatable {
    struct Row: Identifiable, Equatable {
        var id = UUID()
        var category: String
        var text: String
    }
    static let limit = 10
    let total: Int64
    let category: String
    var rows: [Row]
    init(_ o: Operation) {
        total = o.amount; category = o.category
        rows = o.splitParts.map { Row(category: $0.category, text: finamiMinorText($0.amount)) }
    }
    /// The first free category for one more part; nil when every category is taken.
    func next(_ categories: [String]) -> String? {
        let used = Set(rows.map(\.category) + [category])
        return rows.count < Self.limit ? categories.first { !used.contains($0) } : nil
    }
    /// What stays in the main category; nil while a sum is wrong or the parts take everything.
    func rest(_ parse: (String) -> Int64?) -> Int64? {
        var rest = total
        for row in rows {
            guard let amount = parse(row.text), amount > 0, amount < rest else { return nil }
            rest -= amount
        }
        return rest
    }
    func problem(_ parse: (String) -> Int64?) -> String? {
        var used: Set<String> = [category]
        for row in rows {
            guard used.insert(row.category).inserted else { return "Категорія «\(row.category)» повторюється." }
            guard let amount = parse(row.text), amount > 0 else { return "Введи суму для «\(row.category)»." }
        }
        return rest(parse) == nil ? "Частини мають бути меншими за всю суму." : nil
    }
    func parts(_ parse: (String) -> Int64?) -> [FinamiSplitPart]? {
        guard problem(parse) == nil else { return nil }
        return rows.compactMap { row in parse(row.text).map { .init(category: row.category, amount: $0) } }
    }
}
/// «Сьогодні, 19:03», «17 груд., 19:03»; the year only when it is another one.
func finamiEditorDate(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
    let time = date.formatted(.finamiDate.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "uk_UA")))
    if calendar.isDate(date, inSameDayAs: now) { return "Сьогодні, " + time }
    if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) { return "Вчора, " + time }
    if calendar.isDate(date, equalTo: now, toGranularity: .year) { return date.formatted(.finamiDate.day().month(.abbreviated).locale(Locale(identifier: "uk_UA"))) + ", " + time }
    return date.formatted(.finamiDate.day().month(.abbreviated).year().locale(Locale(identifier: "uk_UA"))) + ", " + time
}
