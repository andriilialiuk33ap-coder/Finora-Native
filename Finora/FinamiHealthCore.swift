import Foundation

/// One result of a check. Checks only read data. A target opens the screen where the user decides what to do.
struct FinamiHealthItem: Identifiable, Equatable {
    // skipped: there was nothing to compare or no permission to look. It is never shown as good.
    enum Status: Int { case good, skipped, review, problem }
    enum Area: Int, CaseIterable, Identifiable {
        case schedules, records, balances, inbox, backups, settings
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .schedules: return "Графіки платежів"
            case .records: return "Операції та оплати"
            case .balances: return "Залишки"
            case .inbox: return "Вхідні події"
            case .backups: return "Резервні копії"
            case .settings: return "Налаштування"
            }
        }
    }
    enum Target: Equatable {
        case obligation(String), subscription(String), operation(String)
        case audit, duplicates, inbox, automation, reconciliation, copies, export, currency, reminders, diagnostics, cashFlow
    }
    let id: String
    let area: Area
    let status: Status
    let title: String
    let detail: String
    var target: Target? = nil
    /// The same in a few words, for a row of «Перевірка даних».
    var short: String? = nil
}

/// The rows of «Перевірка даних» (ПД2). Diagnostics has no result of its own.
enum FinamiHealthCheck: CaseIterable { case reconcile, similar, quality, state }
extension FinamiHealthReport {
    static let similarID = "records-similar"
    func items(of check: FinamiHealthCheck) -> [FinamiHealthItem] {
        items.filter { item in
            switch check {
            case .reconcile: return item.area == .balances
            case .similar: return item.id == Self.similarID
            case .quality: return item.area == .records && item.id != Self.similarID
            case .state: return item.area != .balances && item.area != .records
            }
        }
    }
    func result(of check: FinamiHealthCheck) -> (status: FinamiHealthItem.Status, text: String) {
        let rows = items(of: check)
        // The records are always checked; only what is wrong with them is listed.
        if rows.isEmpty && !items.isEmpty && check == .similar { return (.good, "Нових схожих немає") }
        if rows.isEmpty && !items.isEmpty && check == .quality { return (.good, "Суперечностей немає") }
        let part = FinamiHealthReport(items: rows), wrong = rows.filter { $0.status == .problem || $0.status == .review }
        switch part.status {
        case .problem, .review:
            if wrong.count == 1, let only = wrong.first { return (part.status, only.short ?? only.title) }
            return (part.status, part.count(.problem) > 0 ? "Помилок: \(part.count(.problem))" + (part.count(.review) > 0 ? ", ще глянути: \(part.count(.review))" : "") : "Варто глянути: \(wrong.count)")
        case .skipped: return (.skipped, rows.first { $0.status == .skipped }?.title ?? "Не перевірено")
        case .good: return (.good, check == .reconcile ? "Збігається з банком" : check == .state ? "Усе працює" : "Суперечностей немає")
        }
    }
    /// How many rows need a look.
    var attention: Int { FinamiHealthCheck.allCases.filter { [.problem, .review].contains(result(of: $0).status) }.count }
}

struct FinamiHealthReport: Equatable {
    let items: [FinamiHealthItem]
    func count(_ status: FinamiHealthItem.Status) -> Int { items.filter { $0.status == status }.count }
    /// The most important results first. Equal ones keep the order of the checks.
    func items(in area: FinamiHealthItem.Area) -> [FinamiHealthItem] {
        let order: [FinamiHealthItem.Status] = [.problem, .review, .skipped, .good]
        return order.flatMap { status in items.filter { $0.area == area && $0.status == status } }
    }
    var status: FinamiHealthItem.Status {
        if count(.problem) > 0 { return .problem }
        if count(.review) > 0 { return .review }
        return items.isEmpty || count(.skipped) > 0 ? .skipped : .good
    }
}

// MARK: Schedules

struct FinamiHealthSchedule {
    let id: String
    let name: String
    let target: FinamiHealthItem.Target
    let first: Date
    let amount: Int64
    // An installment or a regular payment without a monthly amount: everything that is left counts as one payment.
    let lumpSum: Bool
    let occurrences: @Sendable (DateInterval) -> [FinamiPlannedOccurrence]?
}
/// Uses the same calculation as every total, so it names exactly the payment that stops one.
func finamiScheduleHealth(_ schedules: [FinamiHealthSchedule], now: Date, calendar: Calendar = .current) -> [FinamiHealthItem] {
    func summary(_ status: FinamiHealthItem.Status, _ title: String, _ detail: String) -> [FinamiHealthItem] {
        [.init(id: "schedules", area: .schedules, status: status, title: title, detail: detail)]
    }
    guard !schedules.isEmpty else { return summary(.good, "Активних графіків немає", "Немає розстрочок, боргів, регулярних платежів або підписок.") }
    let today = calendar.startOfDay(for: now)
    guard let end = calendar.date(byAdding: .year, value: 1, to: today), let far = calendar.date(byAdding: .year, value: 5, to: today) else {
        return summary(.skipped, "Графіки не перевірено", "Не вдалося визначити період перевірки.")
    }
    var result: [FinamiHealthItem] = []
    for schedule in schedules {
        func add(_ kind: String, _ status: FinamiHealthItem.Status, _ detail: String) {
            result.append(.init(id: "schedule-" + schedule.id + "-" + kind, area: .schedules, status: status,
                                title: schedule.name.isEmpty ? "Платіж без назви" : schedule.name, detail: detail, target: schedule.target))
        }
        guard FinamiRecurrence.valid(schedule.first) else {
            add("date", .problem, "Некоректна дата оплати. Поки її не виправлено, підсумки платежів, у які входить цей графік, не показуються.")
            continue
        }
        guard schedule.amount > 0 else {
            add("amount", .review, "Суму не вказано, тому платіж не входить у підсумки.")
            continue
        }
        if schedule.lumpSum { add("monthly", .review, "Не задано щомісячний платіж, тому весь залишок рахується одним платежем.") }
        if schedule.first > far { add("far", .review, "Наступна оплата більш ніж через 5 років. Перевір дату.") }
        guard schedule.first < end else { continue }
        guard let dates = schedule.occurrences(DateInterval(start: schedule.first, end: end)) else {
            add("dates", .problem, "Не вдалося порахувати всі дати. Найчастіша причина: дуже давня дата наступної оплати. Поки її не виправлено, підсумки платежів, у які входить цей графік, не показуються.")
            continue
        }
        let missed = dates.filter { $0.date < today }.count
        if missed >= 3 { add("missed", .review, "Пропущено платежів: \(missed). Усі вони входять у прострочені. Перевір дату наступної оплати або запиши сплачені платежі.") }
    }
    return result.isEmpty ? summary(.good, "Усі графіки пораховано: \(schedules.count)", "Перевірено дати на рік уперед, зокрема всі пропущені платежі.") : result
}

/// An expected income with a damaged date also stops Cash Flow.
func finamiIncomeHealth(_ incomes: [FinamiExpectedIncome]) -> [FinamiHealthItem] {
    incomes.filter { !FinamiRecurrence.valid($0.date) }.map {
        .init(id: "income-" + $0.id, area: .schedules, status: .problem, title: $0.name.isEmpty ? "Очікуваний дохід" : $0.name,
              detail: "Некоректна дата доходу. Поки її не виправлено, Грошовий потік не показує прогноз.", target: .cashFlow)
    }
}

// MARK: Records

struct FinamiHealthFailure: Equatable {
    let detail: String
    let operation: String?
}
/// similar: the same number as in «Черга справ». A pair that a person called different is not counted.
func finamiRecordHealth(operations: Int, issues: [FinamiAuditIssue], failure: FinamiHealthFailure?, similar: Int) -> [FinamiHealthItem] {
    var result: [FinamiHealthItem] = []
    if let failure {
        result.append(.init(id: "records-limits", area: .records, status: .problem, title: "Дані не проходять перевірку",
                            detail: failure.detail, target: failure.operation.map { .operation($0) } ?? .diagnostics))
    }
    let groups = Dictionary(grouping: issues, by: \.title)
    for title in groups.keys.sorted() {
        guard let rows = groups[title], let first = rows.first else { continue }
        let broken = rows.contains { $0.id.hasPrefix("account-") || $0.id.hasPrefix("payment-") }
        result.append(.init(id: "records-" + title, area: .records, status: broken ? .problem : .review, title: title,
                            detail: "Знайдено: \(rows.count). " + first.detail, target: .audit))
    }
    if similar > 0 {
        result.append(.init(id: "records-similar", area: .records, status: .review, title: "Схожі операції",
                            detail: (similar >= 100 ? "Пар: 100 або більше. " : "Пар: \(similar). ") + "Вони можуть бути справжніми окремими покупками.", target: .duplicates,
                            short: "Пар чекають відповіді: " + (similar >= 100 ? "100 або більше" : "\(similar)")))
    }
    if result.isEmpty {
        result.append(.init(id: "records", area: .records, status: .good, title: "Суперечностей не знайдено",
                            detail: "Операцій: \(operations). Перевірено суми, дати, рахунки, банківські ключі, зв’язки оплат і схожі операції."))
    }
    return result
}

// MARK: Balances

struct FinamiHealthBalance: Equatable {
    let account: String
    let name: String
    let currency: String
    let date: Date
    // nil for a hidden account. It is not compared at all, so nothing here can reveal whether it differs.
    let difference: Int64?
}
func finamiBalanceHealth(_ balances: [FinamiHealthBalance], now: Date, calendar: Calendar = .current, money: (Int64, String) -> String, day: (Date) -> String) -> [FinamiHealthItem] {
    let start = calendar.date(byAdding: .day, value: -30, to: now) ?? now
    let recent = balances.filter { $0.date >= start }
    var result: [FinamiHealthItem] = [], equal = 0
    for balance in recent {
        guard let difference = balance.difference else { continue }
        if difference == 0 { equal += 1; continue }
        // magnitude has no overflow, unlike abs. The sign says which of the two amounts is larger.
        let amount = money(Int64(clamping: difference.magnitude), balance.currency)
        result.append(.init(id: "balance-" + balance.account, area: .balances, status: .review, title: balance.name,
                            detail: "Станом на " + day(balance.date) + " у банку на " + amount + (difference > 0 ? " більше" : " менше") + ", ніж у Finami. Причиною може бути блокування коштів, комісія, зміна ліміту або пропущена операція.",
                            target: .reconciliation, short: balance.name + ": різниця " + amount))
    }
    if equal > 0 {
        result.append(.init(id: "balances", area: .balances, status: .good, title: "Збігаються з банком: \(equal)", detail: "Порівняно з останнім залишком від банку не старішим за 30 днів."))
    }
    if recent.contains(where: { $0.difference == nil }) {
        result.append(.init(id: "balances-hidden", area: .balances, status: .skipped, title: "Приховані рахунки не порівнюються", detail: "Покажи суми рахунку, щоб перевірити його залишок."))
    }
    if recent.isEmpty {
        result.append(.init(id: "balances-none", area: .balances, status: .skipped, title: "Немає свіжих залишків від банку",
                            detail: "За останні 30 днів немає залишку для порівняння. Рахунок можна звірити вручну.", target: .reconciliation))
    }
    return result
}

// MARK: Inbox

/// unreadable: nil when the folder itself could not be read. waiting: saved operations that still need an answer.
func finamiInboxHealth(unreadable: Int?, pending: [Date], waiting: Int, now: Date, calendar: Calendar = .current) -> [FinamiHealthItem] {
    var result: [FinamiHealthItem] = []
    if let unreadable {
        if unreadable > 0 {
            result.append(.init(id: "inbox-files", area: .inbox, status: .problem, title: "Не вдалося прочитати файли: \(unreadable)",
                                detail: "Файли збережено, Finami спробує ще раз. Якщо число не зменшується, повідомлення могли не потрапити до журналу.", target: .automation))
        }
    } else {
        result.append(.init(id: "inbox-folder", area: .inbox, status: .problem, title: "Черга недоступна",
                            detail: "Finami не може прочитати папку вхідних подій.", target: .automation))
    }
    let limit = calendar.date(byAdding: .day, value: -3, to: now) ?? now
    let late = pending.filter { $0 < limit }.count
    if late > 0 {
        result.append(.init(id: "inbox-late", area: .inbox, status: .review, title: "Чекають понад 3 дні: \(late)",
                            detail: "Ці події ще не записано в журнал, тому витрати й залишки можуть бути неповними.", target: .inbox))
    }
    if waiting > 0 {
        result.append(.init(id: "inbox-waiting", area: .inbox, status: .review, title: "Треба уточнити операцій: \(waiting)",
                            detail: "Вони вже в журналі, але тип або категорію ще не визначено.", target: .inbox))
    }
    if result.isEmpty {
        result.append(.init(id: "inbox", area: .inbox, status: .good, title: "Черга в порядку",
                            detail: pending.isEmpty ? "Нових подій немає." : "Нових подій: \(pending.count)."))
    }
    return result
}

// MARK: Backups

enum FinamiHealthCopy: Equatable { case missing, readable(Date?), damaged(Date?) }
/// exported: when a JSON or an encrypted copy was last saved. Finami cannot know where that file is now.
func finamiBackupHealth(copy: FinamiHealthCopy, exported: Date?, hasData: Bool, now: Date, calendar: Calendar = .current, day: (Date) -> String) -> [FinamiHealthItem] {
    guard hasData || copy != .missing else {
        return [.init(id: "backups", area: .backups, status: .skipped, title: "Копія ще не потрібна", detail: "У базі ще немає твоїх даних або змінених налаштувань.")]
    }
    func created(_ date: Date?) -> String { date.map { "Створено " + day($0) + ". " } ?? "" }
    var result: [FinamiHealthItem] = []
    switch copy {
    case .missing:
        result.append(.init(id: "backup-local", area: .backups, status: .review, title: "Локальних копій ще немає",
                            detail: "Finami створює їх перед змінами. Поки що збережи копію вручну.", target: .export))
    case .readable(let date):
        result.append(.init(id: "backup-local", area: .backups, status: .good, title: "Остання локальна копія читається",
                            detail: created(date) + "Перевірено дані та файли фото. Ця копія лише на цьому iPhone."))
    case .damaged(let date):
        result.append(.init(id: "backup-local", area: .backups, status: .problem, title: "Остання локальна копія пошкоджена",
                            detail: created(date) + "Вона не читається, не проходить перевірку, або бракує фото. Поточна база не змінюється. Збережи нову копію.", target: .export))
    }
    let warning = "Finami знає лише дату збереження, а не те, де файл і чи він досі є. Тримай копію не тільки на цьому iPhone."
    if let exported {
        let old = exported < (calendar.date(byAdding: .day, value: -30, to: now) ?? now)
        result.append(.init(id: "backup-export", area: .backups, status: old ? .review : .good,
                            title: old ? "Копію не експортовано понад 30 днів" : "Копію експортовано",
                            detail: "Востаннє " + day(exported) + ". " + warning, target: old ? .export : nil))
    } else {
        result.append(.init(id: "backup-export", area: .backups, status: .review, title: "Немає даних про експорт копії",
                            detail: "Локальні копії зникнуть разом із застосунком або телефоном. Збережи JSON або зашифровану копію. Дату експорту Finami запам’ятовує з Build 112.", target: .export))
    }
    return result
}

// MARK: Settings

struct FinamiHealthSettings {
    var parser = true
    var needsRate = false
    var hasRate = false
    // Request identifiers of the reminders that must be scheduled now.
    var reminders: [String] = []
    var notifiesSaved = false
    // nil: not checked.
    var allowed: Bool? = nil
    var scheduled: Set<String> = []
    // Lists on this iPhone: marks of unfinished saves and reminders that wait for their notifications.
    var listFailed = false
    var listDamaged = false
    var waitingSaves = 0
    var waitingReminders = 0
}
func finamiSettingsHealth(_ settings: FinamiHealthSettings) -> [FinamiHealthItem] {
    var result: [FinamiHealthItem] = []
    func add(_ id: String, _ status: FinamiHealthItem.Status, _ title: String, _ detail: String, _ target: FinamiHealthItem.Target) {
        result.append(.init(id: "settings-" + id, area: .settings, status: status, title: title, detail: detail, target: target))
    }
    if !settings.parser { add("parser", .problem, "Розпізнавання не пройшло тест", "Банківські повідомлення можуть читатися неправильно. Перевіряй кожну подію вручну.", .diagnostics) }
    if settings.needsRate && !settings.hasRate { add("rate", .review, "Немає курсу долара", "Доларові залишки або платежі не входять у спільний прогноз.", .currency) }
    if settings.listFailed { add("list", .problem, "Службовий список не записано", "Фінансові зміни зберігаються, але після раптового закриття Finami може не попередити про втрачену зміну або не оновити нагадування. Перевір вільне місце на iPhone.", .diagnostics) }
    if settings.listDamaged { add("damaged", .review, "Службовий список було пошкоджено", "Після цього запуску невідомо, чи завершилися останні зміни та чи оновлено всі нагадування. Перевір останню дію й нагадування.", .reminders) }
    if settings.waitingSaves > 0 { add("queue", .review, "Змін чекає на запис: \(settings.waitingSaves)", "Не закривай Finami, доки запис не завершиться. Потім повтори перевірку.", .diagnostics) }
    if settings.waitingReminders > 0 { add("waiting", .review, "Нагадувань чекає на оновлення: \(settings.waitingReminders)", "Finami спробує ще раз під час наступного відкриття. Якщо це не допоможе, перевір дозвіл на сповіщення.", .reminders) }
    if !settings.reminders.isEmpty || settings.notifiesSaved {
        switch settings.allowed {
        case nil: add("notifications", .skipped, "Сповіщення не перевірено", "Не вдалося дізнатися, чи дозволено сповіщення.", .diagnostics)
        case false?: add("notifications", .review, "Сповіщення не дозволено", settings.reminders.isEmpty ? "Finami не зможе повідомити про збережені оплати." : "Нагадування не з’являться. Дозволь сповіщення Finami в налаштуваннях iPhone.", .diagnostics)
        case true?:
            let missing = settings.reminders.filter { !settings.scheduled.contains($0) }.count
            if missing > 0 { add("reminders", .review, "Не заплановано нагадувань: \(missing)", "Відкрий список нагадувань і натисни «Встановити сповіщення на цьому iPhone». Так буває, наприклад, після відновлення копії на іншому iPhone.", .reminders) }
            if settings.scheduled.count >= 64 { add("limit", .review, "Забагато запланованих сповіщень", "iOS зберігає не більше 64 найближчих сповіщень застосунку. Вимкни зайві нагадування.", .reminders) }
        }
    }
    if result.isEmpty {
        result.append(.init(id: "settings", area: .settings, status: .good, title: "Налаштування в порядку", detail: "Перевірено розпізнавання, курс долара, дозвіл на сповіщення та нагадування."))
    }
    return result
}
