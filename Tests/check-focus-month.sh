#!/usr/bin/env bash
# C1 (2026-12): the month shared by Reports, Operations and category limits.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself.
grep -q 'private var date: Date { FinamiFocusMonth.resolve(focusMonth) }' Finora/FinamiReports.swift
grep -q 'private var selectedAccount: String { s.focusAccount }' Finora/FinamiReports.swift
grep -q 'private var month: Date { FinamiFocusMonth.resolve(focusMonth) }' Finora/FinamiPlanningView.swift
grep -q 'private var accountFilter: String { s.focusAccount }' Finora/FinamiOperations.swift
grep -q 'if on { syncPeriod(force: true) }' Finora/FinamiOperations.swift
grep -q 'removeObject(forKey: FinamiFocusMonth.key)' Finora/FinamiQAFixtures.swift
# H1: Home keeps its own current month and never reads the shared one.
if grep -nE 'FinamiFocusMonth\.resolve' Finora/FinamiStudioHomes.swift; then
  echo "FAIL: Home always shows the current month"; exit 1
fi
echo "PASS: one month and one account for the tabs"

{ echo 'import Foundation'; sed -n '/^enum FinamiFocusMonth {/,/^}/p' Finora/FinamiFocusPeriod.swift; } > "$tmp/Focus.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
let today = day(2026, 12, 31)
check(FinamiFocusMonth.stored(today, today: today, calendar: calendar) == "", "the current month is stored as empty")
check(FinamiFocusMonth.stored(day(2026, 2, 3), today: today, calendar: calendar) == "2026-02", "another month is stored as yyyy-MM")
check(FinamiFocusMonth.resolve("", today: today, calendar: calendar) == today, "empty means today")
for damaged in ["2026", "2026-13", "2026-00", "26-02", "2026-2", "abcd-ef", "2026-02-01", "-2026-02", "0000-05"] {
    check(FinamiFocusMonth.resolve(damaged, today: today, calendar: calendar) == today, "a damaged value \(damaged) means today")
}
check(FinamiFocusMonth.resolve("2026-12", today: today, calendar: calendar) == today, "the current month gives today")
let february = FinamiFocusMonth.resolve("2026-02", today: today, calendar: calendar)
check(calendar.component(.month, from: february) == 2 && calendar.component(.day, from: february) == 28, "day 31 is clamped to 28 February")
let leap = FinamiFocusMonth.resolve("2028-02", today: today, calendar: calendar)
check(calendar.component(.day, from: leap) == 29, "and to 29 in a leap year")
let april = FinamiFocusMonth.resolve("2026-04", today: day(2026, 12, 15), calendar: calendar)
check(calendar.component(.day, from: april) == 15, "a day that exists stays")
check(FinamiFocusMonth.stored(february, today: today, calendar: calendar) == "2026-02", "a resolved month is stored again unchanged")
let bounds = FinamiFocusMonth.bounds(february, calendar: calendar)!
check(calendar.component(.day, from: bounds.from) == 1 && calendar.component(.day, from: bounds.to) == 28 && calendar.component(.month, from: bounds.to) == 2, "the period covers the whole month")
SWIFT
swiftc -swift-version 5 "$tmp/Focus.swift" "$tmp/main.swift" -o "$tmp/focus"
"$tmp/focus"
