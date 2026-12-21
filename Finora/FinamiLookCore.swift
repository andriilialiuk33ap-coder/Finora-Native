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
    /// Decision 19: accounts + what others owe − what I owe. It has no old counterpart.
    case withDebts
    case cashflow
    case ownFunds, accounts, goals, debt, savings, fees
    case creditPortfolio, creditDebt, availableCredit, creditLimit, allAvailable
    case obligations, installments, paymentCalendar
    case categories, recent, budget, forecast, statistics, uncategorized
    var id: String { rawValue }
    var title: String {
        switch self {
        case .balance: return "Загальний баланс"
        case .attention: return "Потребує уваги"
        case .reminders: return "Нагадування"
        case .subscriptions: return "Підписки"
        case .toPay: return "Що оплатити"
        case .withDebts: return "Разом з боргами"
        case .cashflow: return "Доходи та витрати"
        case .ownFunds: return "Власні кошти"
        case .accounts: return "Рахунки"
        case .goals: return "Цілі"
        case .debt: return "Борги"
        case .savings: return "Частка заощаджень"
        case .fees: return "Банківські комісії"
        case .creditPortfolio: return "Кредитні кошти"
        case .creditDebt: return "Борг за рахунками"
        case .availableCredit: return "Доступно кредиту"
        case .creditLimit: return "Загальний кредитний ліміт"
        case .allAvailable: return "Власні + доступний кредит"
        case .obligations: return "Найближчі платежі"
        case .installments: return "Розстрочки"
        case .paymentCalendar: return "Календар платежів"
        case .categories: return "Категорії витрат"
        case .recent: return "Останні операції"
        case .budget: return "Бюджет"
        case .forecast: return "Фінансовий прогноз"
        case .statistics: return "Статистика місяця"
        case .uncategorized: return "Без категорії"
        }
    }
    /// The seven blocks with a view of their own. The others are drawn by the shared view of the old home.
    static let main: [Self] = [.balance, .attention, .reminders, .subscriptions, .toPay, .withDebts, .cashflow]
    var isMain: Bool { Self.main.contains(self) }
    /// A stored name of any release. Decisions 13, 24 and 25: the repeated blocks open as the ones that replaced them.
    static func stored(_ name: String) -> Self? {
        switch name {
        case "review": return .attention
        case "recurring": return .obligations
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
        .init(title: "Гроші", blocks: [.ownFunds, .accounts, .goals, .debt, .savings, .fees]),
        .init(title: "Кредит", blocks: [.creditPortfolio, .creditDebt, .availableCredit, .creditLimit, .allAvailable]),
        .init(title: "Платежі", blocks: [.obligations, .installments, .paymentCalendar]),
        .init(title: "Аналітика", blocks: [.categories, .recent, .budget, .forecast, .statistics, .uncategorized])
    ]
}

/// The order, the hidden blocks and the sizes of the home: the one place that reads and writes them.
struct FinamiLookHomeLayout: Equatable {
    private(set) var shown: [FinamiLookBlock]
    private(set) var compact: Set<FinamiLookBlock>
    /// Names of a newer version. They are kept, so a return to that version loses nothing.
    private let unknown: [String]
    /// Sizes of blocks of a newer version, kept the same way.
    private let unknownCompact: [String]

    init(stored: [String]?, compact: [String]?) {
        unknownCompact = (compact ?? []).reduce(into: [String]()) { rest, name in
            if FinamiLookBlock.stored(name) == nil && !rest.contains(name) { rest.append(name) }
        }
        guard let stored else {
            shown = FinamiLookBlock.main; unknown = []
            self.compact = compact.map { Set($0.compactMap(FinamiLookBlock.stored)) } ?? [.withDebts]
            return
        }
        var blocks: [FinamiLookBlock] = [], rest: [String] = []
        for name in stored {
            if let block = FinamiLookBlock.stored(name) { if !blocks.contains(block) { blocks.append(block) } }
            else if !rest.contains(name) { rest.append(name) }
        }
        shown = blocks; unknown = rest
        self.compact = compact.map { Set($0.compactMap(FinamiLookBlock.stored)) } ?? [.withDebts]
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
    init(attention: [String], review: [String], pending: Int, overdue: Int) {
        let all = Set(attention).union(review), clarify = Set(review)
        incoming = max(0, pending)
        self.review = clarify.count
        uncategorized = all.count - clarify.count
        self.overdue = max(0, overdue)
    }
    var operations: Int { incoming + uncategorized + review }
    var isEmpty: Bool { operations == 0 && overdue == 0 }
    /// The small block: operations open the inbox, missed payments the calendar, so each counted item can be reached
    /// (2026-12-21, found by ChatGPT: «Переглянути все» counted missed payments but opened only the inbox).
    enum Row: Equatable { case operations, overdue }
    var compactRows: [Row] { (operations > 0 ? [.operations] : []) + (overdue > 0 ? [.overdue] : []) }
    var caption: String {
        if operations > 0 { return "\(operations) " + finamiUkrainianCount(operations, "операція", "операції", "операцій") }
        return overdue > 0 ? "\(overdue) " + finamiUkrainianCount(overdue, "платіж", "платежі", "платежів") : "усе розібрано"
    }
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
    case calendar, subscriptions, installments, reminders, commitments, recurring
    case accounts, debts, currency, credits, exchange
    case budgets, goals, forecast, envelopes
    case inbox, statements, importHub, reconcile, applePay
    case health, quality, review, insights, assistant, diagnostics
    case design, homeBlocks, categories, brands, widgets, accountSettings, currencySettings, settings, help
    var id: String { rawValue }
    var title: String {
        switch self {
        case .calendar: return "Платежі й календар"
        case .subscriptions: return "Підписки"
        case .installments: return "Розстрочки"
        case .reminders: return "Нагадування"
        case .commitments: return "Зобов’язання"
        case .recurring: return "Регулярні платежі"
        case .accounts: return "Рахунки"
        case .debts: return "Борги"
        case .currency: return "Валюта"
        case .credits: return "Кредитні картки"
        case .exchange: return "Журнал USDT"
        case .budgets: return "Бюджети й ліміти"
        case .goals: return "Цілі"
        case .forecast: return "Прогноз"
        case .envelopes: return "Ліміти категорій"
        case .inbox: return "Вхідні"
        case .statements: return "Виписки"
        case .importHub: return "Імпорт і експорт"
        case .reconcile: return "Звірка"
        case .applePay: return "Apple Pay і SMS"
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
        case .settings: return "Усі налаштування"
        case .help: return "Допомога"
        }
    }
    /// A short name for a pinned tile.
    var short: String { self == .calendar ? "Календар" : self == .budgets ? "Бюджети" : title }
    var icon: String {
        switch self {
        case .calendar: return "calendar"
        case .subscriptions: return "repeat"
        case .installments: return "creditcard"
        case .reminders: return "bell"
        case .commitments: return "list.bullet.rectangle"
        case .recurring: return "arrow.triangle.2.circlepath"
        case .accounts: return "wallet.pass"
        case .debts: return "person.2"
        case .currency, .currencySettings: return "dollarsign.circle"
        case .credits: return "creditcard.fill"
        case .exchange: return "arrow.left.arrow.right"
        case .budgets: return "chart.pie"
        case .goals: return "target"
        case .forecast: return "chart.line.uptrend.xyaxis"
        case .envelopes: return "tray.2"
        case .inbox: return "tray.and.arrow.down"
        case .statements: return "doc.text"
        case .importHub: return "square.and.arrow.down"
        case .reconcile: return "checkmark.circle"
        case .applePay: return "wave.3.right"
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
        case .settings: return "gearshape"
        case .help: return "questionmark.circle"
        }
    }
    /// More words the search understands.
    var keywords: String {
        switch self {
        case .calendar: return "календар платежі оплата графік"
        case .installments: return "кредит частинами договір"
        case .debts: return "позичив винен борг"
        case .currency: return "курс долар калькулятор usd"
        case .statements: return "банк pdf excel csv"
        case .importHub: return "скриншот чек імпорт"
        case .reconcile: return "баланс залишок звірити"
        case .applePay: return "автоматизація повідомлення wallet"
        case .inbox: return "нові операції уточнити"
        case .design: return "тема колір вигляд темна світла"
        case .settings: return "копія резервна захист face id експорт"
        case .credits: return "ліміт пільговий"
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
        .init(title: "План", places: [.budgets, .goals, .forecast]),
        .init(title: "Дані", places: [.inbox, .statements, .importHub, .reconcile, .applePay], closed: true),
        .init(title: "Інше", places: [.commitments, .recurring, .credits, .exchange, .envelopes, .insights, .assistant], closed: true),
        .init(title: "Перевірка даних", places: [.health, .quality, .review, .diagnostics], closed: true)
    ]
    /// The page behind the gear.
    static let settings: [Self] = [
        .init(title: "Вигляд", places: [.design, .homeBlocks, .brands, .widgets]),
        .init(title: "Записи", places: [.categories, .accountSettings, .currencySettings]),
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
        func places(_ names: [String]) -> [FinamiLookPlace] {
            var seen = Set<FinamiLookPlace>()
            return names.compactMap(FinamiLookPlace.init(rawValue:)).filter { seen.insert($0).inserted }
        }
        self.pins = Array((pins.map(places) ?? Self.standardPins).prefix(Self.mostPins))
        self.hidden = places(hidden ?? [])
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
