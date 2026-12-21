#!/usr/bin/env bash
# The rules of the new look: stored home blocks, figures, «Ще», reports and the colours of the ready skins.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Preferences.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); print("PASS: " + label) }
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

// Home blocks
var home = FinamiLookHomeLayout(stored: nil, compact: nil)
check(home.shown == [.balance, .attention, .reminders, .subscriptions, .toPay, .withDebts, .cashflow], "the approved order of a fresh home")
check(home.compact == [.withDebts] && home.hiddenCount == 20, "one compact block and twenty hidden ones, as in the mock-up")
let grouped = FinamiLookBlockGroup.all.flatMap(\.blocks)
check(grouped.count == FinamiLookBlock.allCases.count && Set(grouped).count == grouped.count, "every block is offered in exactly one group")
home.hide(.reminders); check(!home.shown.contains(.reminders) && home.hiddenGroups.first?.blocks == [.reminders], "a hidden main block can be added again")
home.show(.reminders); check(home.shown == FinamiLookBlock.main, "a main block returns to its place")
home.show(.recent); home.show(.recent); check(home.shown.last == .recent && home.shown.count == 8, "another block goes to the end, once")
home.move(from: IndexSet(integer: 7), to: 0); check(home.shown.first == .recent && home.shown.count == 8, "moved to the top")
home.move(from: IndexSet(integer: 0), to: 3); check(Array(home.shown.prefix(3)) == [.balance, .attention, .recent], "moved down like a list does")
let before = home; home.move(from: IndexSet(integer: 40), to: 0); home.move(from: IndexSet(integer: 0), to: 99); check(home == before, "a move outside the list changes nothing")
home.step(.balance, by: -1); check(home == before, "the first block cannot go higher")
home.step(.recent, by: -1); check(home.shown[1] == .recent, "one step for VoiceOver")
home.setCompact(.balance, true); home.setCompact(.withDebts, false); check(home.storedCompact == ["balance"], "sizes")
let again = FinamiLookHomeLayout(stored: home.storedBlocks, compact: home.storedCompact); check(again == home, "the home survives saving")
let old = FinamiLookHomeLayout(stored: ["recurring", "obligations", "review", "attention", "fromTheFuture", "balance", "balance"], compact: ["fromTheFuture"])
check(old.shown == [.obligations, .attention, .balance], "repeated old blocks open as the ones that replaced them, without repeats")
check(old.storedBlocks == ["obligations", "attention", "balance", "fromTheFuture"], "a block of a newer version is kept")
check(FinamiLookHomeLayout(stored: [], compact: nil).shown.isEmpty, "a home where everything is hidden stays empty")
var newer = FinamiLookHomeLayout(stored: ["balance", "fromTheFuture"], compact: ["fromTheFuture", "balance", "fromTheFuture"])
newer.setCompact(.withDebts, true)
check(newer.storedCompact == ["balance", "withDebts", "fromTheFuture"], "the size of a block of a newer version survives saving again")
check(FinamiLookHomeLayout(stored: nil, compact: ["fromTheFuture"]).storedCompact == ["fromTheFuture"], "also on a home that keeps the usual order")
home.reset(); check(home == FinamiLookHomeLayout(stored: nil, compact: nil), "reset")

// Attention
let attention = FinamiLookAttention(attention: ["a", "b", "c"], review: ["b", "b"], pending: 2, overdue: 1)
check(attention.incoming == 2 && attention.uncategorized == 2 && attention.review == 1 && attention.overdue == 1 && attention.operations == 5, "every operation is counted once")
check(attention.caption == "5 операцій" && !attention.isEmpty, "caption")
check(FinamiLookAttention(attention: [], review: [], pending: 0, overdue: 2).caption == "2 платежі", "only missed payments")
check(FinamiLookAttention(attention: [], review: [], pending: -4, overdue: -1).isEmpty, "nothing to do")
// 2026-12-21 (found by ChatGPT): the small block reaches every counted item
check(attention.compactRows == [.operations, .overdue], "small block: operations and missed payments each open their own list")
check(FinamiLookAttention(attention: [], review: [], pending: 0, overdue: 2).compactRows == [.overdue], "small block: only missed payments open the calendar")
check(FinamiLookAttention(attention: ["a"], review: [], pending: 0, overdue: 0).compactRows == [.operations], "small block: only operations open the inbox")
check(FinamiLookAttention(attention: [], review: [], pending: 0, overdue: 0).compactRows.isEmpty, "small block: nothing to open")
// 2026-12-21 (found by ChatGPT): the preview of «Дизайн» uses the theme the app will use
check(finamiAppliedDark(mode: "light", styleDark: true) == false, "a night style in the light theme is light, in the preview too")
check(finamiAppliedDark(mode: "dark", styleDark: nil) == true, "the dark theme wins over a light style")
check(finamiAppliedDark(mode: "preset", styleDark: true) == true && finamiAppliedDark(mode: "preset", styleDark: nil) == nil, "«як у стилі» takes the style's own theme")
check(finamiAppliedDark(mode: "system", styleDark: true) == nil && finamiAppliedDark(mode: nil, styleDark: true) == nil, "the system theme follows the phone")
check([1, 2, 5, 11, 12, 21, 22, 111, 0].map { finamiUkrainianCount($0, "a", "b", "c") } == ["a", "b", "c", "c", "c", "a", "b", "c", "c"], "Ukrainian plural forms")

// Month scale
check(finamiScaleFraction(day: 1, days: 31) == 0 && finamiScaleFraction(day: 31, days: 31) == 1 && finamiScaleFraction(day: 16, days: 31) == 0.5, "the ends and the middle of the scale")
check(finamiScaleFraction(day: 40, days: 30) == 1 && finamiScaleFraction(day: -3, days: 30) == 0 && finamiScaleFraction(day: 1, days: 0) == 0, "days outside the month")
check(finamiScaleMarks(days: [20, 3, 21, 28]) == [.init(day: 3, items: [1]), .init(day: 20, items: [0, 2]), .init(day: 28, items: [3])], "near days share a mark")
check(finamiScaleMarks(days: []).isEmpty, "no subscriptions, no marks")

// Sums
let debts = finamiWithDebts(own: 1_245_000, owed: [200_000], owe: [50_000])!
check(debts.total == 1_395_000 && debts.owed == 200_000 && debts.owe == 50_000, "together with debts")
check(finamiWithDebts(own: .max, owed: [1], owe: []) == nil && finamiWithDebts(own: 0, owed: [.max, 1], owe: []) == nil, "an overflow is not shown as a number")
check(finamiShare(5, of: 0) == 0 && finamiShare(-5, of: 10) == 0 && finamiShare(20, of: 10) == 1 && finamiShare(5, of: 10) == 0.5, "bars stay between 0 and 1")
check(finamiPercent(220_000, of: 200_000) == 110 && finamiPercent(1, of: 0) == nil, "an overrun keeps its percentage")

// Windows
// The last installment date now comes from the calendar's own dates (FinamiPayment.lastDate, check-build127).
// Report periods (ChatGPT, c946b99 №8–9)
check(finamiIsCurrentPeriod(start: calendar.dateInterval(of: .month, for: day(2026, 12, 20))!.start, unit: .month, now: day(2026, 12, 20), calendar: calendar), "this month is the current period")
for unit in [Calendar.Component.weekOfYear, .month, .year] {
    let now = calendar.dateInterval(of: unit, for: day(2026, 12, 20))!
    check(!finamiIsCurrentPeriod(start: now.end, unit: unit, now: day(2026, 12, 20), calendar: calendar), "one step ahead is not the current period: \(unit)")
    check(!finamiIsCurrentPeriod(start: calendar.dateInterval(of: unit, for: now.start.addingTimeInterval(-1))!.start, unit: unit, now: day(2026, 12, 20), calendar: calendar), "one step back is not the current period: \(unit)")
}
let march21 = day(2026, 3, 21)
let feb = finamiCustomRange(from: day(2026, 2, 1), to: day(2026, 2, 7), today: march21, calendar: calendar)
check(feb.from == day(2026, 2, 1) && feb.to == day(2026, 2, 7), "a valid custom period is kept")
check(finamiCustomEnd(afterFrom: day(2026, 2, 12), to: feb.to, calendar: calendar) == day(2026, 2, 12), "a later start moves the end with it")
check(finamiCustomEnd(afterFrom: day(2026, 2, 3), to: feb.to, calendar: calendar) == nil, "an earlier start keeps the end")
check(finamiCustomRange(from: day(2026, 2, 12), to: day(2026, 2, 12), today: march21, calendar: calendar).from == day(2026, 2, 12), "the moved pair stays in February, not this month")
let sameDay = calendar.date(from: DateComponents(year: 2026, month: 2, day: 12, hour: 9))!
check(finamiCustomRange(from: day(2026, 2, 12), to: sameDay, today: march21, calendar: calendar).to == sameDay, "the same day at an earlier hour is still a valid pair")
let fallback = finamiCustomRange(from: day(2026, 2, 12), to: day(2026, 2, 7), today: march21, calendar: calendar)
check(fallback.from == calendar.dateInterval(of: .month, for: march21)!.start && fallback.to == march21, "a pair the wrong way round falls back to this month so far")
check(finamiGoalMonthly(remaining: 100_001, until: day(2027, 2, 10), now: day(2026, 12, 20), calendar: calendar) == 50_001, "a goal is rounded up")
check(finamiGoalMonthly(remaining: 100, until: day(2026, 12, 28), now: day(2026, 12, 20), calendar: calendar) == 100, "a goal of this month needs all of it")
check(finamiGoalMonthly(remaining: 100, until: day(2026, 12, 1), now: day(2026, 12, 20), calendar: calendar) == nil && finamiGoalMonthly(remaining: 0, until: day(2027, 1, 1), now: day(2026, 12, 20), calendar: calendar) == nil, "a past or finished goal has no monthly sum")
check(finamiMonthlyPrice(120_000, perYear: 1) == 10_000 && finamiMonthlyPrice(1_000, perYear: 52) == 4_333 && finamiMonthlyPrice(.max, perYear: 52) == nil, "monthly price")

// «Ще»
let inMenu = FinamiLookPlaceGroup.menu.flatMap(\.places) + FinamiLookPlaceGroup.settings.flatMap(\.places)
check(Set(inMenu) == Set(FinamiLookPlace.allCases) && inMenu.count == FinamiLookPlace.allCases.count, "every destination has exactly one place")
var menu = FinamiLookMenuLayout(pins: nil, hidden: nil, toggled: nil)
check(menu.pins == [.inbox, .calendar, .statements, .debts], "usual pins")
menu.togglePin(.debts); menu.togglePin(.goals); menu.movePin(.goals, by: -1); check(menu.pins == [.inbox, .calendar, .goals, .statements], "pins")
for place in FinamiLookPlace.allCases { if !menu.pins.contains(place) { menu.togglePin(place) } }
check(menu.pins.count == FinamiLookMenuLayout.mostPins && !menu.canPin, "no more than eight pins")
let payments = FinamiLookPlaceGroup.menu[0], data = FinamiLookPlaceGroup.menu[3]
check(menu.isOpen(payments) && !menu.isOpen(data), "usual groups"); menu.toggle(data); menu.toggle(payments); check(!menu.isOpen(payments) && menu.isOpen(data), "opened and closed")
menu.toggleHidden(.reminders); check(!menu.visible(payments).contains(.reminders) && finamiLookSearch("нагад") == [.reminders], "a hidden place is still found")
check(FinamiLookMenuLayout(pins: menu.storedPins, hidden: menu.storedHidden, toggled: menu.storedToggled) == menu, "«Ще» survives saving")
check(FinamiLookMenuLayout(pins: ["later", "goals", "goals"], hidden: ["later"], toggled: nil).pins == [.goals], "unknown and repeated names are left out")
check(finamiLookSearch("  ").isEmpty && finamiLookSearch("зобов'язання") == [.commitments] && finamiLookSearch("тема") == [.design], "search")

// Reports
check(finamiSpendingSentence(current: 88, previous: 100, period: "1–17 листопада") == "Витрати на 12% менші, ніж за 1–17 листопада.", "less")
check(finamiSpendingSentence(current: 150, previous: 100, period: "листопад") == "Витрати на 50% більші, ніж за листопад.", "more")
check(finamiSpendingSentence(current: 100, previous: 100, period: "листопад") == "Витрати майже такі самі, як за листопад.", "the same")
check(finamiSpendingSentence(current: 100, previous: 0, period: "листопад") == nil, "nothing to compare with")
let shifts = finamiCategoryShifts(current: ["Кафе": 300, "Таксі": 100, "Дім": 50], previous: ["Кафе": 100, "Таксі": 100, "Одяг": 500])
check(shifts.map(\.category) == ["Одяг", "Кафе", "Дім"] && shifts[0].percent == -100 && shifts[1].percent == 200 && shifts[2].percent == nil, "what changed most")

let instrumental = (1...12).map { finamiLookMonthInstrumental(day(2026, $0, 15), calendar: calendar) }
check(instrumental.first == "січнем" && instrumental[10] == "листопадом" && instrumental.last == "груднем" && Set(instrumental).count == 12, "«з листопадом»: every month in its own form")

// Limits
let parse: (String) -> Int64? = { Int64($0).map { $0 * 100 } }
check(finamiLimitInput("", masked: true, parse: parse) == .keep && finamiLimitInput("  ", masked: true, parse: parse) == .keep, "hidden amounts: an empty field keeps the limit")
check(finamiLimitInput("", masked: false, parse: parse) == .set(0), "visible amounts: an empty field removes the limit, as before")
check(finamiLimitInput("0", masked: true, parse: parse) == .set(0) && finamiLimitInput(" 250 ", masked: true, parse: parse) == .set(25_000), "a typed sum is saved either way")
check(finamiLimitInput("abc", masked: false, parse: parse) == .invalid && finamiLimitInput("-5", masked: true, parse: parse) == .invalid, "not a sum")

// Bars around zero
let refund = finamiSignedBars([100, -30])!
check(abs(refund.above - 100.0 / 130) < 1e-9 && abs(refund.heights[1] + 30.0 / 130) < 1e-9 && refund.hasNegative, "a refund day goes below the line")
let onlyRefunds = finamiSignedBars([0, -30])!
check(onlyRefunds.above == 0 && onlyRefunds.heights == [0, -1], "only refunds: everything below the line")
check(finamiSignedBars([0, 0]) == nil && finamiSignedBars([]) == nil, "nothing to draw")
check(finamiSignedBars([10, 40])!.heights == [0.25, 1] && !finamiSignedBars([10, 40])!.hasNegative, "spending only")
let extreme = finamiSignedBars([Int64.max, Int64.min])!
check(extreme.above > 0.49 && extreme.above < 0.51, "the widest range does not overflow")

// Choosing a skin keeps the person's settings
var chosen = AppearancePreferences()
chosen.selectStudioLayout("Finami Accent")
chosen.font = "rounded"; chosen.designAccent = "rose"; chosen.designLayout = "grid"; chosen.modernAccountGrid = true
chosen.simpleHome = true; chosen.mode = "dark"; chosen.hideAmounts = true; chosen.noCharts = true
chosen.setDesignStyle("minimal", for: "editor")
check(chosen.chooseLook("Finami Night") && chosen.design == "Finami Night", "the skin changes")
check(chosen.font == "rounded" && chosen.designAccent == "rose" && chosen.designLayout == "grid" && chosen.modernAccountGrid == true, "font, accent and layout stay")
check(chosen.simpleHome == true && chosen.mode == "dark" && chosen.hideAmounts == true && chosen.noCharts == true, "simple home, theme, hidden amounts and charts stay")
check(chosen.designStyle(for: "editor") == "minimal", "a chosen screen layout stays")
check(!chosen.chooseLook("Finami Night") && !chosen.chooseLook("Finami Premium") && !chosen.chooseLook("Ivory Ledger"), "the same skin, one without colours or an older style is not a skin choice")

// ChatGPT's four skins (mock-up v9) live on keys of their own; the eight earlier styles stay as they were
check(FinamiDesignPolicy.gptLooks.count == 4 && FinamiDesignPolicy.gptLooks.allSatisfy { FinamiDesignPolicy.readyLooks.contains($0) && FinamiDesignPolicy.looks.contains($0) }, "ChatGPT's four skins can be chosen")
check(Set(FinamiDesignPolicy.gptLooks).isDisjoint(with: FinamiDesignPolicy.studioDesigns) && Set(FinamiDesignPolicy.gptLooks).isDisjoint(with: FinamiDesignPolicy.claudeLooks), "ChatGPT's keys are new, not the earlier eight or Claude's")
check(FinamiDesignPolicy.studioDesigns.allSatisfy { FinamiDesignPolicy.currentDesign($0) == $0 && FinamiDesignPolicy.activeDesigns.contains($0) }, "the eight earlier styles are still there to go back to")
check(FinamiDesignPolicy.looks == FinamiDesignPolicy.claudeLooks + FinamiDesignPolicy.gptLooks, "Claude's four first, then ChatGPT's")
for (gpt, earlier) in [("Finami GPT Night", "Studio Orbit"), ("Finami GPT Accent", "Ivory Ledger"), ("Finami GPT Premium", "Nordic Slate"), ("Finami GPT Hybrid", "Metro Glass")] {
    check(FinamiStudioTokens.resolve(earlier, dark: false) != nil && FinamiStudioTokens.resolve(gpt, dark: true) != nil, "colours of " + gpt + " and of " + earlier)
}
check(FinamiStudioTokens.resolve("Studio Orbit", dark: true) == FinamiStudioTokens.resolve("Finami GPT Night", dark: true), "ChatGPT's night keeps the colours of Orbit, as in its mock-up")
check(FinamiStudioTokens.resolve("Finami GPT Accent", dark: false)!.accent == 0x155CAA && FinamiStudioTokens.resolve("Finami GPT Premium", dark: true)!.background == 0x08142B && FinamiStudioTokens.resolve("Finami GPT Hybrid", dark: false)!.accent == 0x534797, "colours taken from the mock-up")
var gptChoice = AppearancePreferences()
gptChoice.selectStudioLayout("Finami Night")
gptChoice.font = "rounded"; gptChoice.mode = "light"; gptChoice.hideAmounts = true; gptChoice.simpleHome = true
check(gptChoice.chooseLook("Finami GPT Hybrid") && gptChoice.design == "Finami GPT Hybrid" && gptChoice.font == "rounded" && gptChoice.mode == "light" && gptChoice.hideAmounts == true && gptChoice.simpleHome == true, "a ChatGPT skin is chosen like Claude's, settings stay")
let gptStored = try! JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(gptChoice))
check(gptStored.design == "Finami GPT Hybrid" && FinamiDesignPolicy.currentDesign(gptStored.design) == "Finami GPT Hybrid", "a ChatGPT skin survives saving")
check(FinamiDesignPolicy.paradigm(for: "Finami GPT Night") == .studioProTelemetry && FinamiDesignPolicy.paradigm(for: "Finami GPT Accent") == .clarityBento, "ChatGPT's night behaves like the night skins")

// Skins
check(FinamiDesignPolicy.readyLooks.allSatisfy { FinamiDesignPolicy.looks.contains($0) && FinamiDesignPolicy.currentDesign($0) == $0 }, "ready skins can be chosen")
for name in FinamiDesignPolicy.looks where !FinamiDesignPolicy.readyLooks.contains(name) { check(FinamiDesignPolicy.currentDesign(name) == "Finami Accent", "a skin without colours opens the main one: " + name) }
for name in FinamiDesignPolicy.readyLooks { for dark in [false, true] {
    let t = FinamiStudioTokens.resolve(name, dark: dark)!
    let pairs = [(t.ink, t.background), (t.ink, t.surface), (t.muted, t.background), (t.muted, t.surface), (t.accent, t.surface), (t.accent, t.background), (t.onAccent, t.accent), (t.onSoft, t.soft)]
    check(pairs.allSatisfy { FinamiStudioTokens.contrast($0.0, $0.1) >= 4.5 }, "text contrast " + name + (dark ? " dark" : " light"))
} }
SWIFT
swiftc -warnings-as-errors WidgetShared/FinamiStudioTokens.swift Finora/FinamiDesignPolicy.swift Finora/FinamiLookCore.swift "$tmp/Preferences.swift" "$tmp/main.swift" -o "$tmp/test" 2>"$tmp/errors" || { cat "$tmp/errors" >&2; exit 1; }
"$tmp/test"

# ChatGPT's review of c946b99: wiring that the pure checks above cannot reach (source checks).
python3 - <<'PY'
from pathlib import Path
def text(name): return Path('Finora/' + name).read_text(encoding='utf-8')
calendar, payments, reports, parts, windows = text('FinamiLookCalendar.swift'), text('FinamiPayments.swift'), text('FinamiLookReports.swift'), text('FinamiLookParts.swift'), text('FinamiLookWindows.swift')
checks = {
    "a calendar row never opens another payment date": 'upcomingPayments.first(where: { $0.id == event.paymentID })' not in calendar and 'if let target = event.payment {' in calendar,
    "a paid calendar date opens its operation": 'event.operationID' in calendar and '.sheet(item: $operation) { OpEditor(.saved($0))' in calendar and 'operationID: r.operationID' in text('FinamiIntelligence.swift'),
    "a remainder the app filled in is hidden with the account": 'hidePayment && amountFilledByApp' in payments and payments.count('filledAmount = enteredAmount') == 2,
    "report rows keep their own order when sums are hidden": reports.count('finamiBreakdown(') == 2 and 'fixed: s.db.accounts.map(\\.id)' in reports and 'masked ? group.categories.sorted' in reports,
    "refund rows stay in the breakdown": 'groups.refunded' in reports and 'rows.refunded' in reports and '.filter { $0.amount > 0 }' not in reports and '$0.value.expense > 0 }' not in reports,
    "the current period is compared half-open": 'finamiIsCurrentPeriod(' in reports and '.contains(interval.start)' not in reports,
    "a new start reads the end first": 'finamiCustomEnd(afterFrom:' in reports and 'finamiCustomRange(' in reports,
    "a paid-off ring says so": '"Погашено"' in parts,
    "the last installment date is the calendar's": '?.lastDate' in windows,
    "a later missed or planned date opens nothing": 'if item.isFirstUnpaid { Button { payment = item.payment }' in calendar and 'Button { payment = item.payment } label: {\n' not in calendar and text('FinamiLookHome.swift').count('if row.isFirstUnpaid {') == 3,
    "the classic editor never shows a hidden sum in its field": 'if editorMasked || s.operationAmountsMasked(o) {\n        // Hidden amounts' in text('FinamiOperations.swift') and '!(editorMasked || s.operationAmountsMasked(o)) && s.db.preferences?.designEditorKeyboard' in text('FinamiOperations.swift'),
}
for name, ok in checks.items():
    assert ok, name
    print('PASS: ' + name)
PY
