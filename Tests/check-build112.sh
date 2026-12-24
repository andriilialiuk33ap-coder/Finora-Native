#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct FinamiAuditIssue:/,/^}/p' Finora/FinamiAuditCore.swift; sed -n '/^struct FinamiExpectedIncome:/,/^}/p' Finora/Domain/FinancialRecords.swift; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every payment, account and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date { cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))! }
let now = day(2026, 12, 1)
func money(_ value: Int64, _ code: String) -> String { "\(value) \(code)" }
func stamp(_ date: Date) -> String { let c = cal.dateComponents([.year, .month, .day], from: date); return "\(c.year!)-\(c.month!)-\(c.day!)" }
func found(_ items: [FinamiHealthItem], _ id: String) -> FinamiHealthItem? { items.first { $0.id == id } }
func unique(_ items: [FinamiHealthItem]) -> Bool { Set(items.map(\.id)).count == items.count }

// Schedules: the same calculation as the totals, so the payment that stops a total is named.
func schedule(_ id: String, _ first: Date, amount: Int64 = 100, lump: Bool = false, name: String = "Service", component: Calendar.Component = .day, step: Int = 7, remaining: Int64? = nil) -> FinamiHealthSchedule {
    let calendar = cal
    return FinamiHealthSchedule(id: id, name: name, target: .subscription(id), first: first, amount: amount, lumpSum: lump) { interval in
        finamiPlannedOccurrences(id: id, start: first, amount: amount, remaining: remaining, component: component, step: step, interval: interval, calendar: calendar)
    }
}
func schedules(_ list: [FinamiHealthSchedule]) -> [FinamiHealthItem] { finamiScheduleHealth(list, now: now, calendar: cal) }
check(schedules([]).map(\.status) == [.good], "no schedules")
let fine = schedules([schedule("a", day(2026, 12, 5)), schedule("b", day(2026, 11, 20))])
check(fine.map(\.status) == [.good] && fine[0].title.contains("2"), "two missed payments are ordinary overdue ones")
let missed = schedules([schedule("a", day(2026, 12, 5)), schedule("late", day(2026, 11, 3))])
check(missed.map(\.id) == ["schedule-late-missed"] && missed[0].status == .review && missed[0].detail.contains("4") && missed[0].target == .subscription("late"), "several missed payments")
check(schedules([schedule("a", day(2026, 12, 1, hour: 0))]).map(\.status) == [.good], "today is not missed")
let ancient = schedules([schedule("good", day(2026, 12, 5)), schedule("old", day(1800, 1, 1), name: "Old")])
check(ancient.map(\.id) == ["schedule-old-dates"] && ancient[0].status == .problem && ancient[0].title == "Old", "only the broken schedule is named")
let invalid = schedules([schedule("x", Date(timeIntervalSinceReferenceDate: .infinity), name: "")])
check(invalid.map(\.id) == ["schedule-x-date"] && invalid[0].status == .problem && !invalid[0].title.isEmpty, "an invalid date, without a name")
check(schedules([schedule("x", day(2026, 12, 5), amount: 0)]).map(\.id) == ["schedule-x-amount"], "a payment without an amount")
check(schedules([schedule("x", day(2062, 12, 5))]).map(\.id) == ["schedule-x-far"], "a mistyped year")
check(schedules([schedule("x", day(2026, 12, 5), lump: true, remaining: 100)]).map(\.id) == ["schedule-x-monthly"], "a whole debt as one payment")
check(unique(schedules([schedule("x", day(2026, 9, 1), lump: true), schedule("y", day(2026, 9, 1))])), "every result has its own identifier")

let incomes = finamiIncomeHealth([.init(id: "1", name: "Salary", amount: 1, date: now), .init(id: "2", amount: 1, date: Date(timeIntervalSinceReferenceDate: .infinity))])
check(incomes.map(\.id) == ["income-2"] && incomes[0].status == .problem && incomes[0].target == .cashFlow && !incomes[0].title.isEmpty, "only a damaged income date")

// Records: broken links are errors, possible coincidences are not.
func issue(_ id: String, _ title: String) -> FinamiAuditIssue { .init(id: id, title: title, detail: "Detail", operationIDs: []) }
func records(_ issues: [FinamiAuditIssue] = [], failure: FinamiHealthFailure? = nil, similar: Int = 0) -> [FinamiHealthItem] {
    finamiRecordHealth(operations: 5, issues: issues, failure: failure, similar: similar)
}
check(records().map(\.status) == [.good] && records()[0].detail.contains("5"), "no contradictions")
let mixed = records([issue("payment-1", "Lost link"), issue("payment-2", "Lost link"), issue("key-1", "Repeated key"), issue("account-1", "Account")])
check(mixed.map(\.title) == ["Account", "Lost link", "Repeated key"] && mixed.map(\.status) == [.problem, .problem, .review] && mixed[1].detail.contains("2") && mixed.allSatisfy { $0.target == .audit }, "grouped by rule")
check(records(failure: .init(detail: "Limit", operation: "1")).first?.target == .operation("1") && records(failure: .init(detail: "Limit", operation: nil)).first?.target == .diagnostics, "failed validation opens its operation")
check(records(similar: 3).first?.status == .review && records(similar: 100).first?.detail.contains("100 або") == true, "similar operations are only a hint")

// Balances: the result for a hidden account cannot depend on its difference.
func balance(_ id: String, _ difference: Int64?, _ date: Date = day(2026, 11, 28)) -> FinamiHealthBalance { .init(account: id, name: "Card " + id, currency: "UAH", date: date, difference: difference) }
func balances(_ list: [FinamiHealthBalance]) -> [FinamiHealthItem] { finamiBalanceHealth(list, now: now, calendar: cal, money: money, day: stamp) }
let compared = balances([balance("a", 0), balance("b", -2_500), balance("c", 700), balance("d", nil)])
check(compared.map(\.id) == ["balance-b", "balance-c", "balances", "balances-hidden"] && compared.map(\.status) == [.review, .review, .good, .skipped], "equal, different and hidden accounts")
check(compared[0].detail.contains("2500 UAH менше") && compared[1].detail.contains("700 UAH більше") && compared[0].detail.contains("2026-11-28"), "amount, direction and date")
check(!compared[3].detail.contains("Card") && !compared[3].title.contains("Card"), "a hidden account is not named")
check(balances([]).map(\.status) == [.skipped] && balances([balance("a", 50, day(2026, 10, 1))]).map(\.id) == ["balances-none"], "nothing recent is not shown as good")
check(balances([balance("a", Int64.min)])[0].detail.contains(String(Int64.max)), "the largest difference does not crash")

// Inbox.
func inbox(_ unreadable: Int?, _ pending: [Date] = [], _ waiting: Int = 0) -> [FinamiHealthItem] { finamiInboxHealth(unreadable: unreadable, pending: pending, waiting: waiting, now: now, calendar: cal) }
check(inbox(0).map(\.status) == [.good] && inbox(0, [day(2026, 11, 30)])[0].detail.contains("1"), "a new event is not a problem")
check(inbox(nil).map(\.id) == ["inbox-folder"] && inbox(2).map(\.id) == ["inbox-files"] && inbox(2)[0].status == .problem, "unreadable folder and files")
let waiting = inbox(0, [day(2026, 11, 20), day(2026, 11, 30)], 4)
check(waiting.map(\.id) == ["inbox-late", "inbox-waiting"] && waiting[0].title.contains("1") && waiting[1].title.contains("4"), "old events and unanswered operations")

// Backups: a copy on this iPhone and a saved file are different things.
func backups(_ copy: FinamiHealthCopy, _ exported: Date? = nil, data: Bool = true) -> [FinamiHealthItem] { finamiBackupHealth(copy: copy, exported: exported, hasData: data, now: now, calendar: cal, day: stamp) }
check(backups(.missing, data: false).map(\.status) == [.skipped], "an empty journal needs no copy")
check(backups(.missing).map(\.status) == [.review, .review] && backups(.damaged(nil))[0].status == .problem, "missing and damaged copies")
let safe = backups(.readable(day(2026, 11, 30)), day(2026, 11, 25))
check(safe.map(\.status) == [.good, .good] && safe[0].detail.contains("2026-11-30") && safe[1].detail.contains("2026-11-25") && safe[1].target == nil, "a readable copy and a recent export")
check(backups(.readable(nil), day(2026, 10, 31)).map(\.status) == [.good, .review] && backups(.readable(nil))[1].id == "backup-export", "an old or unknown export")

// Settings.
var settings = FinamiHealthSettings()
check(finamiSettingsHealth(settings).map(\.status) == [.good], "notifications are not needed")
settings.reminders = ["1", "2"]
check(finamiSettingsHealth(settings).map(\.status) == [.skipped], "an unknown permission is not good")
settings.allowed = false
check(finamiSettingsHealth(settings).map(\.id) == ["settings-notifications"] && finamiSettingsHealth(settings)[0].status == .review, "denied notifications")
settings.allowed = true; settings.scheduled = ["1"]
check(finamiSettingsHealth(settings).map(\.id) == ["settings-reminders"] && finamiSettingsHealth(settings)[0].title.contains("1"), "a reminder that is not scheduled")
settings.scheduled = Set((1...64).map(String.init))
check(finamiSettingsHealth(settings).map(\.id) == ["settings-limit"], "the limit of scheduled notifications")
settings = FinamiHealthSettings(parser: false, needsRate: true)
check(finamiSettingsHealth(settings).map(\.status) == [.problem, .review], "parser and exchange rate")
settings = FinamiHealthSettings(needsRate: true, hasRate: true)
check(finamiSettingsHealth(settings).map(\.status) == [.good], "the rate is set")

// The summary never hides a worse result and never calls an incomplete check good.
func item(_ id: String, _ status: FinamiHealthItem.Status, _ area: FinamiHealthItem.Area = .records) -> FinamiHealthItem { .init(id: id, area: area, status: status, title: id, detail: "") }
func status(_ list: [FinamiHealthItem.Status]) -> FinamiHealthItem.Status { FinamiHealthReport(items: list.map { item("x", $0) }).status }
check(status([.good, .good]) == .good && status([.good, .skipped]) == .skipped && status([.skipped, .review]) == .review && status([.review, .problem, .good]) == .problem && status([]) == .skipped, "overall status")
let report = FinamiHealthReport(items: [item("1", .good), item("2", .review), item("3", .problem), item("4", .review), item("5", .problem, .inbox), item("6", .skipped)])
check(report.items(in: .records).map(\.id) == ["3", "2", "4", "6", "1"] && report.items(in: .inbox).map(\.id) == ["5"] && report.items(in: .backups).isEmpty && report.count(.review) == 2, "order inside an area")
check(FinamiHealthItem.Area.allCases.allSatisfy { !$0.title.isEmpty } && Set(FinamiHealthItem.Area.allCases.map(\.title)).count == 6, "six named areas")
// ПД2 (owner, 2026-12-23): one list of checks, each with its own result.
let list = FinamiHealthReport(items: records(similar: 3) + balances([.init(account: "a", name: "Картка", currency: "UAH", date: now, difference: -200), .init(account: "b", name: "Готівка", currency: "UAH", date: now, difference: 0)])
    + [.init(id: "settings", area: .settings, status: .good, title: "Налаштування в порядку", detail: "")])
let results = Dictionary(uniqueKeysWithValues: FinamiHealthCheck.allCases.map { ($0, list.result(of: $0)) })
check(results[.reconcile]?.status == .review && results[.reconcile]?.text.hasPrefix("Картка: різниця ") == true, "one difference is named with its account")
check(results[.similar]?.status == .review && results[.similar]?.text == "Пар чекають відповіді: 3", "similar operations have their own row")
check(results[.quality]?.status == .good && results[.state]?.status == .good, "they do not make the quality of the data worse")
check(list.attention == 2, "the headline counts the rows that need a look, not the settings behind them")
let differences = FinamiHealthReport(items: balances([.init(account: "a", name: "A", currency: "UAH", date: now, difference: 1), .init(account: "b", name: "B", currency: "UAH", date: now, difference: 2)]))
check(differences.result(of: .reconcile).text == "Варто глянути: 2" && differences.attention == 1, "several differences are counted")
let hiddenOnly = FinamiHealthReport(items: balances([.init(account: "a", name: "A", currency: "UAH", date: now, difference: nil)]))
check(hiddenOnly.result(of: .reconcile).status == .skipped && hiddenOnly.attention == 0, "a hidden account says nothing about its difference")
check(FinamiHealthReport(items: []).result(of: .state).status == .skipped, "nothing checked is never shown as good")
check(FinamiHealthCheck.allCases.flatMap { list.items(of: $0) }.count == list.items.count, "every result belongs to exactly one row")
SWIFT
swiftc "$tmp/Models.swift" Finora/FinamiRecurrence.swift Finora/FinamiHealthCore.swift "$tmp/main.swift" -o "$tmp/test"
TZ=Europe/Kyiv "$tmp/test"
