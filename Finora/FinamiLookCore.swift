import Foundation

// The rules of the new look (approved 2026-12-17) without SwiftUI or Store, so Tests/check-look.sh can run them on any
// computer. Nothing here changes the ledger. The four skins share every rule of this file.

// MARK: - Home blocks

/// Blocks of the new home. The raw values equal the old `DashboardKind` names, so the switch «hide amounts» of an old block
/// also covers the new one. The list itself is stored apart from the old home (`lookHomeBlocks`): the old looks keep theirs.
enum FinamiLookBlock: String, CaseIterable, Identifiable {
    case balance, attention, reminders, subscriptions
    /// Decision 26: «Що оплатити» is the new view of «Платежі до кінця місяця».
    case toPay = "monthlyPayments"
    /// 2026-12-22 (owner's note 9): every open installment with the payments already made.
    case installments
    /// Decision 19: accounts + what others owe − what I owe. It has no old counterpart.
    case withDebts
    case cashflow
    /// 2026-12-23 (owner, А): the largest categories of the month as a ring.
    case categories
    case accounts, paymentCalendar
    /// 2026-12-23 (owner, Л3): the limits of categories as rings. It can be added and has no old counterpart: «Бюджет» was the whole month.
    case limits = "categoryLimits"
    /// 2026-12-23 (owner, Ц1б): goals with what is left and the monthly sum. It can be added.
    case goals
    var id: String { rawValue }
    var title: String {
        switch self {
        case .balance: return "Загальний баланс"
        case .attention: return "Потребує уваги"
        case .reminders: return "Нагадування"
        case .subscriptions: return "Підписки"
        case .toPay: return "Що оплатити"
        case .installments: return "Розстрочки"
        case .withDebts: return "Разом з боргами"
        case .cashflow: return "Доходи та витрати"
        case .categories: return "Категорії витрат"
        case .accounts: return "Рахунки"
        case .paymentCalendar: return "Календар платежів"
        case .limits: return "Ліміти категорій"
        case .goals: return "Цілі"
        }
    }
    /// The blocks of a fresh home. «Рахунки», «Ліміти категорій», «Цілі» and «Календар платежів» can be added.
    static let main: [Self] = [.balance, .attention, .reminders, .subscriptions, .toPay, .installments, .withDebts, .cashflow, .categories]
    /// A stored name of any release. Decisions 13, 24 and 25: the repeated blocks open as the ones that replaced them.
    /// Since 2026-12-22 (owner) the new home has only its own blocks: an old one opens as the block with the same figures.
    /// The others are in Reports and in the windows of «Ще».
    static func stored(_ name: String) -> Self? {
        switch name {
        case "review", "uncategorized": return .attention
        case "recurring", "obligations": return .toPay
        case "debt": return .withDebts
        case "ownFunds", "creditPortfolio", "creditDebt", "availableCredit", "creditLimit", "allAvailable": return .balance
        default: return Self(rawValue: name)
        }
    }
}

struct FinamiLookBlockGroup: Equatable, Identifiable {
    let title: String
    let blocks: [FinamiLookBlock]
    var id: String { title }
    static let all: [Self] = [
        .init(title: "Основні", blocks: FinamiLookBlock.main),
        .init(title: "Гроші", blocks: [.accounts, .limits, .goals]),
        .init(title: "Платежі", blocks: [.paymentCalendar])
    ]
}

/// The order, the hidden blocks and the sizes of the home: the one place that reads and writes them.
struct FinamiLookHomeLayout: Equatable {
    private(set) var shown: [FinamiLookBlock]
    private(set) var compact: Set<FinamiLookBlock>
    /// Names of a newer version and of old blocks without a replacement. They are kept, so nothing the user chose is lost.
    private let unknown: [String]
    /// Sizes of blocks of a newer version, kept the same way.
    private let unknownCompact: [String]

    init(stored: [String]?, compact: [String]?) {
        unknownCompact = (compact ?? []).reduce(into: [String]()) { rest, name in
            if FinamiLookBlock(rawValue: name) == nil && !rest.contains(name) { rest.append(name) }
        }
        guard let stored else {
            shown = FinamiLookBlock.main; unknown = []
            self.compact = compact.map { Set($0.compactMap(FinamiLookBlock.init(rawValue:))) } ?? [.withDebts]
            return
        }
        var blocks: [FinamiLookBlock] = [], rest: [String] = []
        for name in stored {
            if let block = FinamiLookBlock.stored(name) { if !blocks.contains(block) { blocks.append(block) } }
            else if !rest.contains(name) { rest.append(name) }
        }
        shown = blocks; unknown = rest
        self.compact = compact.map { Set($0.compactMap(FinamiLookBlock.init(rawValue:))) } ?? [.withDebts]
    }
    var storedBlocks: [String] { shown.map(\.rawValue) + unknown }
    var storedCompact: [String] { compact.map(\.rawValue).sorted() + unknownCompact }
    var hiddenGroups: [FinamiLookBlockGroup] {
        FinamiLookBlockGroup.all.compactMap { group in
            let rest = group.blocks.filter { !shown.contains($0) }
            return rest.isEmpty ? nil : .init(title: group.title, blocks: rest)
        }
    }
    var hiddenCount: Int { hiddenGroups.reduce(0) { $0 + $1.blocks.count } }
    mutating func hide(_ block: FinamiLookBlock) { shown.removeAll { $0 == block } }
    /// At its usual place among the shown blocks; a block without one goes to the end.
    mutating func show(_ block: FinamiLookBlock) {
        guard !shown.contains(block) else { return }
        guard let place = FinamiLookBlock.main.firstIndex(of: block) else { shown.append(block); return }
        let earlier = Set(FinamiLookBlock.main.prefix(place))
        if let last = shown.lastIndex(where: { earlier.contains($0) }) { shown.insert(block, at: last + 1) }
        else { shown.insert(block, at: 0) }
    }
    /// The same meaning as `onMove` of a list; offsets outside the list change nothing.
    mutating func move(from offsets: IndexSet, to place: Int) {
        guard offsets.allSatisfy({ shown.indices.contains($0) }), (0...shown.count).contains(place) else { return }
        let moved = offsets.map { shown[$0] }
        let before = offsets.filter { $0 < place }.count
        var rest = shown.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        rest.insert(contentsOf: moved, at: min(rest.count, place - before))
        shown = rest
    }
    /// One step up or down, for VoiceOver.
    mutating func step(_ block: FinamiLookBlock, by delta: Int) {
        guard let index = shown.firstIndex(of: block), shown.indices.contains(index + delta) else { return }
        shown.swapAt(index, index + delta)
    }
    mutating func setCompact(_ block: FinamiLookBlock, _ value: Bool) { if value { compact.insert(block) } else { compact.remove(block) } }
    mutating func reset() { self = Self(stored: nil, compact: nil) }
}

// MARK: - Figures of the home

/// «Потребує уваги». Every operation is counted once: `attention` holds all saved ones, `review` is the part of them whose
/// type needs an answer, so the rest only lack a category. A missed payment is a row of its own, not an operation.
struct FinamiLookAttention: Equatable {
    let incoming: Int
    let uncategorized: Int
    let review: Int
    let overdue: Int
    /// Pairs of similar saved operations.
    let duplicates: Int
    init(attention: [String], review: [String], pending: Int, overdue: Int, duplicates: Int = 0) {
        let all = Set(attention).union(review), clarify = Set(review)
        incoming = max(0, pending)
        self.review = clarify.count
        uncategorized = all.count - clarify.count
        self.overdue = max(0, overdue)
        self.duplicates = max(0, duplicates)
    }
    var operations: Int { incoming + uncategorized + review }
    var isEmpty: Bool { total == 0 }
    /// The rows of «Черга справ» (ЧС1): what is late first, then what waits for an answer.
    enum Row: CaseIterable { case overdue, incoming, review, uncategorized, duplicates }
    func count(_ row: Row) -> Int {
        switch row {
        case .overdue: return overdue
        case .incoming: return incoming
        case .review: return review
        case .uncategorized: return uncategorized
        case .duplicates: return duplicates
        }
    }
    var rows: [Row] { Row.allCases.filter { count($0) > 0 } }
    var total: Int { operations + overdue + duplicates }
    var caption: String {
        if operations > 0 { return "\(operations) " + finamiUkrainianCount(operations, "операція", "операції", "операцій") }
        if overdue > 0 { return "\(overdue) " + finamiUkrainianCount(overdue, "платіж", "платежі", "платежів") }
        return duplicates > 0 ? "\(duplicates) " + finamiUkrainianCount(duplicates, "справа", "справи", "справ") : "усе розібрано"
    }
}

// MARK: - One payment, one block

struct FinamiLookPaymentKey: Hashable {
    let id: String, day: Date
    init(id: String, date: Date) { self.id = id; day = Calendar.current.startOfDay(for: date) }
}
/// ОП3 (owner, 2026-12-23): the blocks of Home stay, but a payment is named in one of them. Its own block comes first,
/// «Що оплатити» names the rest, and a reminder about a payment that is already named is not repeated.
struct FinamiLookPaymentPlaces: Equatable {
    /// Rows of «Що оплатити», at most three.
    let toPay: [FinamiLookPaymentKey]
    /// Planned payments that did not fit and those named in their own blocks.
    let more: Int, elsewhere: Int
    /// Payments that some block names.
    let ids: Set<String>
    /// subscriptions, installments: what these blocks name when they are shown; installments name something in the small size too.
    init(shown: [FinamiLookBlock], compact: Set<FinamiLookBlock>, subscriptions: [FinamiLookPaymentKey], installments: [FinamiLookPaymentKey], planned: [FinamiLookPaymentKey]) {
        let own = Set((shown.contains(.subscriptions) && !compact.contains(.subscriptions) ? subscriptions : []) + (shown.contains(.installments) ? installments : []))
        let rest = planned.filter { !own.contains($0) }, open = shown.contains(.toPay) && !compact.contains(.toPay)
        toPay = open ? Array(rest.prefix(3)) : []
        more = rest.count - min(3, rest.count)
        elsewhere = planned.count - rest.count
        ids = Set(own.map(\.id)).union(toPay.map(\.id))
    }
}

// MARK: - All payments

/// A heading of «Усі платежі»: missed dates, a month, or everything after the next month.
enum FinamiLookPaymentPeriod: Hashable {
    case overdue, month(Date), later
}
struct FinamiLookPaymentGroup<Row>: Identifiable {
    let period: FinamiLookPaymentPeriod
    let rows: [Row]
    var id: FinamiLookPaymentPeriod { period }
}
/// `due` holds every unpaid date up to the end of the last month shown, so a sum of a month is complete. `every` holds each
/// payment once at its first date: one that is not among `due` goes to «Пізніше», which therefore has no sum.
func finamiLookPaymentGroups<Row>(_ due: [Row], every: [Row], today: Date, date: (Row) -> Date, payment: (Row) -> String, calendar: Calendar = .current) -> [FinamiLookPaymentGroup<Row>] {
    let start = calendar.startOfDay(for: today)
    func sorted(_ rows: [Row]) -> [Row] { rows.sorted { date($0) < date($1) } }
    let late = sorted(due.filter { date($0) < start })
    let months = Dictionary(grouping: due.filter { date($0) >= start }) { calendar.dateInterval(of: .month, for: date($0))?.start ?? start }
    let listed = Set(due.map(payment)), later = sorted(every.filter { !listed.contains(payment($0)) })
    var groups: [FinamiLookPaymentGroup<Row>] = []
    if !late.isEmpty { groups.append(.init(period: .overdue, rows: late)) }
    for month in months.keys.sorted() { groups.append(.init(period: .month(month), rows: sorted(months[month] ?? []))) }
    if !later.isEmpty { groups.append(.init(period: .later, rows: later)) }
    return groups
}
/// РП2: the filters of «Регулярні платежі».
enum FinamiRegularFilter: String, CaseIterable {
    case all, subscriptions, installments, other
    var title: String { self == .all ? "Усі" : self == .subscriptions ? "Підписки" : self == .installments ? "Розстрочки" : "Інші" }
    func keeps(subscription: Bool, installment: Bool) -> Bool {
        switch self {
        case .all: return true
        case .subscriptions: return subscription
        case .installments: return installment
        case .other: return !subscription && !installment
        }
    }
}
/// Late payments and the nearest month are open; the other months are one row with a sum until they are touched.
func finamiOpensByItself(_ period: FinamiLookPaymentPeriod, first: Date?) -> Bool { period == .overdue || first.map { period == .month($0) } == true }
/// «вчора», «14 днів тому»; a date that is not past is «сьогодні».
func finamiLookOverdueText(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
    if days <= 0 { return "сьогодні" }
    return days == 1 ? "вчора" : "\(days) " + finamiUkrainianCount(days, "день", "дні", "днів") + " тому"
}
/// «4 платежі, один прострочений».
func finamiLookDueSummary(_ count: Int, overdue: Int) -> String {
    guard count > 0 else { return "платежів немає" }
    let text = "\(count) " + finamiUkrainianCount(count, "платіж", "платежі", "платежів")
    if overdue <= 0 { return text }
    if count == 1 { return text + ", прострочений" }
    return text + ", " + (overdue == 1 ? "один" : "\(overdue)") + " " + finamiUkrainianCount(overdue, "прострочений", "прострочені", "прострочених")
}

/// The theme a style is shown in, as the app applies it (`IzanamiShell`): the person's choice first, the style's own only for
/// «як у стилі». nil follows the system. The preview and swatches of «Дизайн» use the same rule, so a night style in the light
/// theme looks in the preview as it will after choosing it (2026-12-21, found by ChatGPT).
func finamiAppliedDark(mode: String?, styleDark: Bool?) -> Bool? {
    switch mode {
    case "dark": return true
    case "light": return false
    case "preset": return styleDark
    default: return nil
    }
}

/// «1 операція», «3 операції», «11 операцій».
func finamiUkrainianCount(_ count: Int, _ one: String, _ few: String, _ many: String) -> String {
    let value = count.magnitude, tens = value % 100, ones = value % 10
    if ones == 1 && tens != 11 { return one }
    return (2...4).contains(ones) && !(12...14).contains(tens) ? few : many
}

/// The place of a day on the scale «1 … 31», from 0 to 1.
func finamiScaleFraction(day: Int, days: Int) -> Double {
    guard days > 1 else { return 0 }
    return Double(min(days, max(1, day)) - 1) / Double(days - 1)
}

/// Days too close to draw side by side share one mark with a number. Input and output are in the order of the days.
struct FinamiScaleMark: Equatable, Identifiable {
    let day: Int
    let items: [Int]
    var id: Int { day }
}
func finamiScaleMarks(days: [Int], gap: Int = 3) -> [FinamiScaleMark] {
    var result: [(day: Int, items: [Int])] = []
    for (index, day) in days.enumerated().sorted(by: { ($0.element, $0.offset) < ($1.element, $1.offset) }) {
        if let last = result.last, day - last.day < gap { result[result.count - 1].items.append(index) }
        else { result.append((day, [index])) }
    }
    return result.map { .init(day: $0.day, items: $0.items) }
}

/// Own money + owed to me − I owe. nil when the sum does not fit, instead of a wrong number.
func finamiWithDebts(own: Int64, owed: [Int64], owe: [Int64]) -> (total: Int64, owed: Int64, owe: Int64)? {
    guard let plus = finamiSafeSum(owed), let minus = finamiSafeSum(owe) else { return nil }
    let (sum, high) = own.addingReportingOverflow(plus)
    let (total, low) = sum.subtractingReportingOverflow(minus)
    return high || low ? nil : (total, plus, minus)
}
func finamiSafeSum(_ values: [Int64]) -> Int64? {
    var total: Int64 = 0
    for value in values {
        let (sum, overflow) = total.addingReportingOverflow(value)
        guard !overflow else { return nil }
        total = sum
    }
    return total
}
/// A share from 0 to 1 for a bar; nothing is divided by zero and an overrun fills the bar.
func finamiShare(_ part: Int64, of whole: Int64) -> Double {
    guard whole > 0, part > 0 else { return 0 }
    return min(1, Double(part) / Double(whole))
}
/// «33»; an overrun is shown as it is («110»). nil without a whole.
func finamiPercent(_ part: Int64, of whole: Int64) -> Int? {
    guard whole > 0 else { return nil }
    let value = (Double(part) / Double(whole) * 100).rounded()
    guard value.isFinite, abs(value) < 1_000_000 else { return nil }
    return Int(value)
}

// MARK: - Limits of categories

/// One ring of «Ліміти категорій».
struct FinamiLookLimit: Identifiable, Equatable {
    enum Level { case calm, near, over }
    let category: String
    let spent: Int64
    let limit: Int64
    var id: String { category }
    var share: Double { finamiShare(spent, of: limit) }
    /// Refunds can be larger than the spending: that is still nothing spent.
    var percent: Int { max(0, finamiPercent(spent, of: limit) ?? 0) }
    /// Below zero: the limit is exceeded by that much.
    var left: Int64 {
        let (value, overflow) = limit.subtractingReportingOverflow(spent)
        return overflow ? (spent < 0 ? .max : .min) : value
    }
    var level: Level { spent > limit ? .over : share >= 0.8 ? .near : .calm }
}
/// The limit closest to its end first. While sums are hidden the order is only the alphabet, so it says nothing about them.
func finamiLookLimits(_ limits: [String: Int64], masked: Bool, spent: (String) -> Int64) -> [FinamiLookLimit] {
    let rows = limits.filter { $0.value > 0 }.map { FinamiLookLimit(category: $0.key, spent: masked ? 0 : spent($0.key), limit: $0.value) }
    func used(_ row: FinamiLookLimit) -> Double { Double(row.spent) / Double(row.limit) }
    return rows.sorted { masked || used($0) == used($1) ? $0.category < $1.category : used($0) > used($1) }
}

// MARK: - Categories of the month

/// One arc of the ring and its row. `start` and `end` are parts of the whole ring.
struct FinamiLookCategoryShare: Identifiable, Equatable {
    let name: String
    let amount: Int64
    let percent: String
    let start: Double
    let end: Double
    /// «Інші · 3»: everything after the largest ones.
    let isRest: Bool
    var id: String { (isRest ? "rest:" : "category:") + name }
}
/// The largest categories and the rest together. A single category after them keeps its own name.
/// Categories without spending are left out; nil when the sums cannot be added.
func finamiLookCategoryShares(_ categories: [(key: String, value: Int64)], limit: Int) -> [FinamiLookCategoryShare]? {
    let rows = categories.filter { $0.value > 0 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    var whole: Int64 = 0
    for row in rows {
        let next = whole.addingReportingOverflow(row.value)
        if next.overflow { return nil }
        whole = next.partialValue
    }
    guard whole > 0 else { return [] }
    let top = max(1, limit), kept = rows.count <= top + 1 ? rows.count : top
    var parts = rows.prefix(kept).map { (name: $0.key, amount: $0.value, isRest: false) }
    let rest = rows.dropFirst(kept)
    if !rest.isEmpty { parts.append((name: "Інші · \(rest.count)", amount: rest.reduce(Int64(0)) { $0 + $1.value }, isRest: true)) }
    var passed: Int64 = 0
    return parts.map { part in
        let start = finamiShare(passed, of: whole)
        passed += part.amount
        let percent = finamiPercent(part.amount, of: whole) ?? 0
        return .init(name: part.name, amount: part.amount, percent: percent == 0 ? "<1%" : "\(percent)%", start: start, end: finamiShare(passed, of: whole), isRest: part.isRest)
    }
}

// MARK: - Balance card

/// Which balance the card of «Головна» shows (mock-up Д3, 2026-12-22). The choice is stored in `lookBalance`.
enum FinamiLookBalance: String, CaseIterable {
    case own, credit, together
    /// The coloured parts of the bar, always in this order.
    enum Part: CaseIterable { case own, free, used }
    var title: String {
        switch self {
        case .own: return "Власні кошти"
        case .credit: return "Кредитний ліміт"
        case .together: return "Власні + кредит"
        }
    }
    var next: FinamiLookBalance { self == .own ? .credit : self == .credit ? .together : .own }
    /// Without a credit card, or with a value of a newer version, only own funds are left.
    static func stored(_ value: String?, hasCredit: Bool) -> FinamiLookBalance {
        guard hasCredit, let value else { return .own }
        return FinamiLookBalance(rawValue: value) ?? .own
    }
    /// Used credit is a part of the limit, but nobody can spend it again, so it is not a part of «Власні + кредит».
    func includes(_ part: Part) -> Bool {
        switch self {
        case .own: return part == .own
        case .credit: return part != .own
        case .together: return part != .used
        }
    }
}
/// The sums of the card in kopiykas. nil: the rate is missing, so the sum is unknown. It is never counted as zero.
struct FinamiLookBalanceFigures: Equatable {
    let own: Int64?, limit: Int64?, free: Int64?, used: Int64?
    struct Share: Equatable { let part: FinamiLookBalance.Part, share: Double }
    var hasCredit: Bool { limit != 0 || used != 0 }
    func value(_ balance: FinamiLookBalance) -> Int64? {
        switch balance {
        case .own: return own
        case .credit: return limit
        case .together:
            guard let own, let free else { return nil }
            return finamiSafeSum([own, free])
        }
    }
    func amount(_ part: FinamiLookBalance.Part) -> Int64? { part == .own ? own : part == .free ? free : used }
    /// Parts of a full bar. An empty part is left out, a tiny one stays visible.
    var shares: [Share] {
        guard let own, let free, let used else { return [] }
        let parts: [(FinamiLookBalance.Part, Double)] = [(.own, Double(own)), (.free, Double(free)), (.used, Double(used))].filter { $0.1 > 0 }
        let whole = parts.reduce(0) { $0 + $1.1 }, least = 0.02
        guard whole > 0 else { return [] }
        return parts.map { .init(part: $0.0, share: least + (1 - least * Double(parts.count)) * ($0.1 / whole)) }
    }
}
/// The eye of the card. It hides and shows only this card; a sum hidden for another reason needs the window with the reasons.
enum FinamiLookBalanceEye {
    case hide, show, reasons
    /// - policy: a hidden account, the eye of the whole app. - card: this eye. - shown: «••••» is on the card now.
    static func tap(policy: Bool, card: Bool, shown: Bool) -> FinamiLookBalanceEye {
        if policy { return .reasons }
        if card { return .show }
        return shown ? .reasons : .hide
    }
}

// MARK: - Report periods

/// Whether a report period is the one running now. Half-open: the next period starts where this one ends and is not it.
func finamiIsCurrentPeriod(start: Date, unit: Calendar.Component, now: Date, calendar: Calendar = .current) -> Bool {
    guard let current = calendar.dateInterval(of: unit, for: now) else { return true }
    return current.start <= start && start < current.end
}
/// The custom report period, compared by calendar days. A pair the wrong way round falls back to this month so far.
func finamiCustomRange(from: Date?, to: Date?, today: Date, calendar: Calendar = .current) -> (from: Date, to: Date) {
    let start = calendar.dateInterval(of: .month, for: today)?.start ?? today
    let a = from ?? start, b = to ?? today
    return calendar.startOfDay(for: a) <= calendar.startOfDay(for: b) ? (a, b) : (start, today)
}
/// A new «Від» day: the end moves to it only when the end would be an earlier day; nil keeps the end as it is.
func finamiCustomEnd(afterFrom new: Date, to end: Date, calendar: Calendar = .current) -> Date? {
    calendar.startOfDay(for: end) < calendar.startOfDay(for: new) ? new : nil
}

// MARK: - Figures of the windows

/// «Треба щомісяця ≈»: the rest divided by the months until the date, this month included, rounded up to a kopiyka.
func finamiGoalMonthly(remaining: Int64, until due: Date, now: Date, calendar: Calendar = .current) -> Int64? {
    guard remaining > 0, due > now, let a = calendar.dateInterval(of: .month, for: now)?.start, let b = calendar.dateInterval(of: .month, for: due)?.start,
          let months = calendar.dateComponents([.month], from: a, to: b).month, months >= 0, months < 1200 else { return nil }
    let parts = Int64(max(1, months))
    return remaining / parts + (remaining % parts > 0 ? 1 : 0)
}
/// З3: the first thing a window still needs before it can save.
func finamiFirstMissing(_ steps: [(met: Bool, missing: String)]) -> String? { steps.first { !$0.met }?.missing }
/// The line beside a closed «Зберегти». It is never without a reason, also for a rule that has no words of its own.
func finamiSaveLine(ready: Bool, missing: String?) -> String? { ready ? nil : missing ?? "Перевір поля" }
/// ПП3: what «Зберегти» of «Перевірка платежу» still waits for; nil when it can save.
func finamiCaptureBlock(unanswered: Bool, direction: Bool, amount: Bool, account: Bool, ready: Bool) -> String? {
    if unanswered { return "Спершу дай відповідь" }
    if !direction { return "Вибери напрям" }
    if !amount { return "Введи суму" }
    if !account { return "Вибери рахунок" }
    return ready ? nil : "Перевір рахунок і курс"
}
/// Which fields the window of an account shows for its type. A field that is already written is never out of sight.
struct FinamiAccountFields: Equatable {
    let card: Bool, limit: Bool
    init(card: Bool, limit: Bool) { self.card = card; self.limit = limit }
    init(type: String, filled: Bool) { self.init(card: type != "cash" || filled, limit: type == "credit") }
}
func finamiAccountVisibility(hidden: [String]) -> String { hidden.isEmpty ? "видно всюди" : "сховано: " + hidden.joined(separator: ", ") }
/// The last line of a goal on Home.
enum FinamiGoalPlan: Equatable { case done, late(String), monthly(String, Int64) }
func finamiGoalPlan(remaining: Int64, monthly: Int64?, day: String) -> FinamiGoalPlan {
    remaining <= 0 ? .done : monthly.map { .monthly(day, $0) } ?? .late(day)
}
/// Monthly price of one subscription; the same rounding as `SubscriptionRecord.monthlyUAH`.
func finamiMonthlyPrice(_ amount: Int64, perYear: Int64) -> Int64? {
    guard amount >= 0, perYear > 0 else { return nil }
    let year = amount.multipliedReportingOverflow(by: perYear)
    guard !year.overflow else { return nil }
    return year.partialValue / 12 + (year.partialValue % 12 >= 6 ? 1 : 0)
}

// MARK: - «Ще»

/// Every destination of «Ще». The raw value is stored in the pinned and hidden lists, so it never changes.
enum FinamiLookPlace: String, CaseIterable, Identifiable {
    case calendar, subscriptions, installments, reminders, recurring
    case accounts, debts, currency
    case budgets, goals, forecast
    case inbox, statements, importHub, reconcile, applePay
    case checks, health, quality, review, insights, assistant, diagnostics
    case design, homeBlocks, categories, brands, widgets, accountSettings, currencySettings, settings, help
    var id: String { rawValue }
    var title: String {
        switch self {
        case .calendar: return "Платежі й календар"
        case .subscriptions: return "Підписки"
        case .installments: return "Розстрочки"
        case .reminders: return "Нагадування"
        case .recurring: return "Регулярні платежі"
        case .accounts: return "Рахунки"
        case .debts: return "Борги"
        case .currency: return "Валюта"
        case .budgets: return "Бюджети й ліміти"
        case .goals: return "Цілі"
        case .forecast: return "Прогноз"
        case .inbox: return "Черга справ"
        case .statements: return "Виписки"
        case .importHub: return "Імпорт і експорт"
        case .reconcile: return "Звірка"
        case .applePay: return "Apple Pay і SMS"
        case .checks: return "Перевірка даних"
        case .health: return "Стан застосунку"
        case .quality: return "Якість даних"
        case .review: return "Перевірка операцій"
        case .insights: return "Фінансові підсумки"
        case .assistant: return "Помічник"
        case .diagnostics: return "Діагностика"
        case .design: return "Дизайн"
        case .homeBlocks: return "Блоки головної"
        case .categories: return "Категорії"
        case .brands: return "Іконки брендів"
        case .widgets: return "Віджети iPhone"
        case .accountSettings: return "Налаштування рахунків"
        case .currencySettings: return "Курси валют"
        case .settings: return "Захист і копії"
        case .help: return "Допомога"
        }
    }
    /// A short name for a pinned tile.
    var short: String { self == .calendar ? "Календар" : self == .budgets ? "Бюджети" : self == .inbox ? "Справи" : title }
    var icon: String {
        switch self {
        case .calendar: return "calendar"
        case .subscriptions: return "repeat"
        case .installments: return "creditcard"
        case .reminders: return "bell"
        case .recurring: return "arrow.triangle.2.circlepath"
        case .accounts: return "wallet.pass"
        case .debts: return "person.2"
        case .currency: return "arrow.triangle.2.circlepath"
        case .currencySettings: return "dollarsign.circle"
        case .budgets: return "chart.pie"
        case .goals: return "target"
        case .forecast: return "chart.line.uptrend.xyaxis"
        case .inbox: return "checklist"
        case .statements: return "doc.text"
        case .importHub: return "square.and.arrow.down"
        case .reconcile: return "checkmark.circle"
        case .applePay: return "wave.3.right"
        case .checks: return "checkmark.shield"
        case .health: return "heart.text.square"
        case .quality: return "checklist"
        case .review: return "checkmark.seal"
        case .insights: return "chart.bar.xaxis"
        case .assistant: return "sparkles"
        case .diagnostics: return "stethoscope"
        case .design: return "paintpalette"
        case .homeBlocks: return "square.grid.2x2"
        case .categories: return "tag"
        case .brands: return "app.badge"
        case .widgets: return "apps.iphone"
        case .accountSettings: return "slider.horizontal.3"
        case .settings: return "lock.shield"
        case .help: return "questionmark.circle"
        }
    }
    /// The rows of «Перевірка даних» (ПД2, owner, 2026-12-23). Each keeps its own name for the search and for a stored pin.
    static let checkPages: [Self] = [.reconcile, .review, .quality, .health, .diagnostics]
    /// The row of «Ще» that leads to this place.
    var menuPlace: Self {
        switch self {
        case .recurring: return .calendar
        case .statements, .applePay: return .importHub
        case .accountSettings: return .accounts
        case .currencySettings: return .currency
        default: return Self.checkPages.contains(self) ? .checks : self
        }
    }
    /// М2 (owner, 2026-12-26): one thing has one row. These pages open from another row, from the search and from a pin.
    static let innerPages: [Self] = [.recurring, .statements, .applePay, .accountSettings, .currencySettings]
    /// What else is behind a row of «Ще».
    var inside: String? {
        switch self {
        case .calendar: return "+ регулярні платежі"
        case .currency: return "+ конвертер і курси"
        case .budgets: return "+ ліміти категорій"
        case .importHub: return "+ виписки, Apple Pay і SMS"
        default: return nil
        }
    }
    /// A stored pin of a page that became a part of another one. nil: the name is unknown.
    static func pinned(_ name: String) -> Self? {
        switch name {
        case "commitments": return .recurring
        case "credits": return .accounts
        case "envelopes": return .budgets
        default: return Self(rawValue: name)
        }
    }
    /// More words the search understands.
    var keywords: String {
        switch self {
        case .calendar: return "календар платежі оплата графік"
        case .installments: return "кредит частинами договір"
        case .recurring: return "зобов’язання майбутні підписка розстрочка"
        case .debts: return "позичив винен борг"
        case .currency: return "конвертер курс долар калькулятор обмін usd"
        case .statements: return "банк pdf excel csv"
        case .importHub: return "скриншот чек імпорт"
        case .reconcile: return "баланс залишок звірити"
        case .applePay: return "автоматизація повідомлення wallet"
        case .inbox: return "вхідні нові операції уточнити дублікат прострочені"
        case .design: return "тема колір вигляд темна світла"
        case .settings: return "копія резервна захист face id експорт"
        case .accounts: return "кредитні картки кредитка пільговий"
        case .budgets: return "категорій конверти"
        default: return ""
        }
    }
}

struct FinamiLookPlaceGroup: Identifiable {
    let title: String
    let places: [FinamiLookPlace]
    /// Closed until the user opens it.
    var closed = false
    var id: String { title }
    /// The groups of «Ще».
    static let menu: [Self] = [
        .init(title: "Платежі", places: [.calendar, .subscriptions, .installments, .reminders]),
        .init(title: "Гроші", places: [.accounts, .debts, .currency]),
        .init(title: "План", places: [.budgets, .goals, .forecast, .insights, .assistant]),
        .init(title: "Дані", places: [.inbox, .importHub, .checks], closed: true)
    ]
    /// The page behind the gear.
    static let settings: [Self] = [
        .init(title: "Вигляд", places: [.design, .homeBlocks, .brands, .widgets]),
        .init(title: "Записи", places: [.categories]),
        .init(title: "Додаток", places: [.settings, .help])
    ]
}

/// What the user changed in «Ще»: pinned, hidden and opened or closed groups. Display only, stored apart from the data.
struct FinamiLookMenuLayout: Equatable {
    static let standardPins: [FinamiLookPlace] = [.inbox, .calendar, .statements, .debts]
    static let mostPins = 8
    private(set) var pins: [FinamiLookPlace]
    private(set) var hidden: [FinamiLookPlace]
    /// Groups whose state differs from the usual one.
    private(set) var toggled: Set<String>
    init(pins: [String]?, hidden: [String]?, toggled: [String]?) {
        func unique(_ places: [FinamiLookPlace]) -> [FinamiLookPlace] {
            var seen = Set<FinamiLookPlace>()
            return places.filter { seen.insert($0).inserted }
        }
        self.pins = Array((pins.map { unique($0.compactMap(FinamiLookPlace.pinned)) } ?? Self.standardPins).prefix(Self.mostPins))
        // Only a row can be hidden. A page that is no longer a row must not hide the row it moved into.
        self.hidden = unique((hidden ?? []).compactMap(FinamiLookPlace.init(rawValue:)).filter { $0.menuPlace == $0 })
        self.toggled = Set(toggled ?? [])
    }
    var storedPins: [String] { pins.map(\.rawValue) }
    var storedHidden: [String] { hidden.map(\.rawValue) }
    var storedToggled: [String] { toggled.sorted() }
    /// A hidden place leaves the groups, never the search.
    func visible(_ group: FinamiLookPlaceGroup) -> [FinamiLookPlace] { group.places.filter { !hidden.contains($0) } }
    func isOpen(_ group: FinamiLookPlaceGroup) -> Bool { group.closed == toggled.contains(group.title) }
    var canPin: Bool { pins.count < Self.mostPins }
    mutating func togglePin(_ place: FinamiLookPlace) {
        if let index = pins.firstIndex(of: place) { pins.remove(at: index) } else if canPin { pins.append(place) }
    }
    mutating func movePin(_ place: FinamiLookPlace, by delta: Int) {
        guard let index = pins.firstIndex(of: place), pins.indices.contains(index + delta) else { return }
        pins.swapAt(index, index + delta)
    }
    mutating func toggleHidden(_ place: FinamiLookPlace) {
        if let index = hidden.firstIndex(of: place) { hidden.remove(at: index) } else { hidden.append(place) }
    }
    mutating func toggle(_ group: FinamiLookPlaceGroup) {
        if toggled.contains(group.title) { toggled.remove(group.title) } else { toggled.insert(group.title) }
    }
}
/// Places whose title or keywords contain every word, in the order of the menu. Apostrophes and case do not matter.
func finamiLookSearch(_ text: String) -> [FinamiLookPlace] {
    func plain(_ value: String) -> String {
        var result = value.lowercased()
        for mark in ["’", "ʼ", "'", "`", "‘"] { result = result.replacingOccurrences(of: mark, with: "") }
        return result
    }
    let words = plain(text).split(whereSeparator: { $0.isWhitespace }).map(String.init)
    guard !words.isEmpty else { return [] }
    return FinamiLookPlace.allCases.filter { place in
        let haystack = plain(place.title + " " + place.keywords)
        return words.allSatisfy { haystack.contains($0) }
    }
}

// MARK: - Reports

/// «Витрати на 12% менші, ніж за 1–17 листопада.» nil when there is nothing to compare with (decision 10).
func finamiSpendingSentence(current: Int64, previous: Int64, period: String) -> String? {
    guard previous > 0, current >= 0 else { return nil }
    let change = (Double(current) - Double(previous)) / Double(previous) * 100
    guard change.isFinite else { return nil }
    let percent = Int(min(9_999, abs(change)).rounded())
    if percent == 0 { return "Витрати майже такі самі, як за \(period)." }
    return "Витрати на \(percent)% \(change < 0 ? "менші" : "більші"), ніж за \(period)."
}
/// The categories whose sums changed most, the largest change first.
struct FinamiCategoryShift: Equatable, Identifiable {
    let category: String
    let previous: Int64
    let current: Int64
    var id: String { category }
    /// nil: there was nothing before, so a percentage would mean nothing.
    var percent: Int? {
        guard previous > 0 else { return nil }
        let value = (Double(current) - Double(previous)) / Double(previous) * 100
        return value.isFinite && abs(value) < 100_000 ? Int(value.rounded()) : nil
    }
}
/// «↑5%» beside a sum of an account: more or less than in the period before. nil when there is nothing to compare or to see.
struct FinamiChangeMark: Equatable {
    let more: Bool
    let percent: Int
    var text: String { (more ? "↑" : "↓") + "\(percent)%" }
    var spoken: String { "на \(percent)% " + (more ? "більше" : "менше") + ", ніж у минулому періоді" }
}
func finamiChangeMark(from previous: Int64, to current: Int64) -> FinamiChangeMark? {
    guard let change = FinamiCategoryShift(category: "", previous: previous, current: current).percent, change != 0 else { return nil }
    return .init(more: change > 0, percent: abs(change))
}
func finamiCategoryShifts(current: [String: Int64], previous: [String: Int64], limit: Int = 3) -> [FinamiCategoryShift] {
    Set(current.keys).union(previous.keys)
        .map { FinamiCategoryShift(category: $0, previous: max(0, previous[$0] ?? 0), current: max(0, current[$0] ?? 0)) }
        .filter { $0.previous != $0.current }
        .sorted {
            let a = $0.current.subtractingReportingOverflow($0.previous).partialValue.magnitude
            let b = $1.current.subtractingReportingOverflow($1.previous).partialValue.magnitude
            return (b, $0.category) < (a, $1.category)
        }
        .prefix(max(0, limit)).map { $0 }
}

/// «листопадом»: the month after «з» (instrumental case).
func finamiLookMonthInstrumental(_ date: Date, calendar: Calendar = .current) -> String {
    let names = ["січнем", "лютим", "березнем", "квітнем", "травнем", "червнем", "липнем", "серпнем", "вереснем", "жовтнем", "листопадом", "груднем"]
    let index = calendar.component(.month, from: date) - 1
    return names.indices.contains(index) ? names[index] : "попереднім місяцем"
}

// MARK: - Limits

/// What saving the field of a limit does. While amounts are hidden the field opens empty, so the old sum is not shown;
/// left empty it keeps the stored limit, and «0» removes the limit on purpose.
enum FinamiLimitInput: Equatable { case keep, set(Int64), invalid }
func finamiLimitInput(_ text: String, masked: Bool, parse: (String) -> Int64?) -> FinamiLimitInput {
    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.isEmpty { return masked ? .keep : .set(0) }
    guard let minor = parse(value), minor >= 0 else { return .invalid }
    return .set(minor)
}

// MARK: - Charts

/// Bars around a zero line. A day whose refunds were larger than its spending goes below the line instead of showing zero.
struct FinamiSignedBars: Equatable {
    /// The part of the height above the zero line.
    let above: Double
    /// Each value as a share of the whole height: up when positive, down when negative.
    let heights: [Double]
    var hasNegative: Bool { heights.contains { $0 < 0 } }
}
func finamiSignedBars(_ values: [Int64]) -> FinamiSignedBars? {
    let top = max(0, values.max() ?? 0), bottom = min(0, values.min() ?? 0)
    // Doubles, so the span between Int64.max and Int64.min cannot overflow.
    let span = Double(top) - Double(bottom)
    guard span > 0 else { return nil }
    return .init(above: Double(top) / span, heights: values.map { Double($0) / span })
}

// MARK: - Choosing a skin

extension AppearancePreferences {
    /// Choosing another skin changes the skin only. Font, accent, layout, the simple home, theme, privacy and every other
    /// setting stay as the person left them; a screen's layout is filled in only where nothing was chosen yet.
    @discardableResult mutating func chooseLook(_ name: String) -> Bool {
        guard FinamiDesignPolicy.readyLooks.contains(name), design != name else { return false }
        let mode = self.mode
        selectStudioLayout(name, keepSimple: true)
        self.mode = mode
        return design == name
    }
}
