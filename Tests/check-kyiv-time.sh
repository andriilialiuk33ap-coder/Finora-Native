#!/usr/bin/env bash
# 2026-12-22, owner's decision (№38, AI3-40): days are counted in Kyiv time, also on a phone that is abroad. A statement row
# without a time was shown one day earlier in Warsaw and could fall into another month.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var failures = 0
func check(_ ok: Bool, _ label: String) { if ok { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
// 1 December 2025 without a time in a Ukrainian statement: midnight in Kyiv.
let row = Date(timeIntervalSince1970: 1_764_540_000)
for phone in ["Europe/Warsaw", "Europe/Lisbon", "America/New_York", "Asia/Tokyo"] {
    NSTimeZone.default = TimeZone(identifier: phone)!
    FinamiKyivTime.start()
    let parts = Calendar.current.dateComponents([.year, .month, .day, .hour], from: row)
    check(parts.month == 12 && parts.day == 1 && parts.hour == 0, phone + ": the row stays on 1 December")
    check(row.formatted(.finamiDate.day()) == "1" && row.formatted(FinamiDateText.time).contains("00"), phone + ": the text says the same")
    check(DateFormatter().timeZone.secondsFromGMT(for: row) == 7_200, phone + ": files are written in the same time")
}
let summer = Date(timeIntervalSince1970: 1_751_317_200)
check(TimeZone.finami.secondsFromGMT(for: summer) == 10_800, "summer time is known")
var wall = finamiNotificationTime(DateComponents(hour: 9, minute: 30))
check(wall.timeZone == .finami && wall.hour == 9, "a notification keeps the Kyiv hour")
if failures > 0 { exit(1) }
SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/FinamiDateText.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
# One forgotten style shows another day than the calendar next to it.
if grep -rnE '[^a-zA-Z]\.dateTime\b|\.formatted\(date:|autoupdatingCurrent\b' Finora --include='*.swift' | grep -v 'Finora/FinamiDateText.swift'; then echo "FAIL: a date in the time of the phone"; exit 1; fi
need() { grep -qF -- "$2" "$1" || { echo "FAIL: $3"; exit 1; }; }
need Finora/Finora.swift 'FinamiKyivTime.start()' "the app does not start in Kyiv time"
need Finora/Finora.swift '.environment(\.timeZone, .finami)' "date pickers use the time of the phone"
need Finora/Finora.swift '.environment(\.calendar, .current)' "date pickers use the calendar of the phone"
need FinamiWidgets/FinamiWidgets.swift 'TimeZone(identifier: "Europe/' "the widget uses the time of the phone"
if grep -nE 'UNCalendarNotificationTrigger\(dateMatching: ' Finora/*.swift | grep -v 'finamiNotificationTime('; then echo "FAIL: a reminder in the time of the phone"; exit 1; fi
echo "PASS: every screen, reminder and widget uses Kyiv time"
