#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(secondsFromGMT: 0)!
func date(_ day: Int) -> Date { cal.date(from: DateComponents(year:2026,month:11,day:day))! }
let start = date(1), end = date(30).addingTimeInterval(86400)
func amounts(_ first: Date, _ remaining: Int64?, _ component: Calendar.Component, _ step: Int, from: Date) -> [Int64]? {
    finamiPlannedOccurrences(id:"x",start:first,amount:1000,remaining:remaining,component:component,step:step,interval:DateInterval(start:from,end:end),calendar:cal)?.map(\.amount)
}
precondition(amounts(date(2),nil,.day,7,from:start) == [1000,1000,1000,1000,1000])
precondition(amounts(date(4),2500,.day,7,from:start) == [1000,1000,500])
precondition(amounts(date(1),2500,.month,1,from:date(2)) == [])
precondition(amounts(end,nil,.month,1,from:start) == [])
precondition(amounts(start,0,.month,1,from:start) == [])
precondition(finamiVoiceAmount("Витратив 450 гривень в АТБ") == 45000)
precondition(finamiVoiceAmount("Заплатив 1 250,50 грн") == 125050)
precondition(finamiVoiceAmount("20 грн і 50 грн") == nil)
precondition(finamiVoiceAmount("без суми") == nil)
precondition(finamiVoiceAmount("0 грн") == nil)
print("PASS: Finami monthly schedule and safe voice draft (10 assertions)")
SWIFT
swiftc -warnings-as-errors Finora/FinamiCore.swift "$tmp/main.swift" Finora/FinamiRecurrence.swift -o "$tmp/finami-tests"
"$tmp/finami-tests"
