#!/usr/bin/env bash
# 2026-12-23 (owner, idea 8): copies that are saved by themselves. Files of the person in the same folder are never touched.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
# Wiring: it runs when the app opens and in the background, and only the verified write stores the date.
grep -q 'await FinamiAutoCopy.run(store)' Finora/Finora.swift && grep -q 'await FinamiAutoCopy.run(store)' Finora/FinamiCaptureBackground.swift \
  && grep -q 'FinamiAutoCopyView()' Finora/FinamiSettingsView.swift || { echo "FAIL: the automatic copy is not started"; exit 1; }
echo "PASS: started on opening and in the background, with its page in the settings"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { if !ok() { print("FAIL: " + label); exit(1) }; print("PASS: " + label) }
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Europe/Kyiv")!
func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }
func due(_ last: Date?, _ p: FinamiAutoCopyPeriod, _ now: Date) -> Bool { finamiAutoCopyDue(last: last, every: p, now: now, calendar: calendar) }
let evening = at(2026, 12, 20, 22)
check(due(nil, .month, evening), "without a copy one is due at once")
check(!due(evening, .day, at(2026, 12, 20, 23)) && due(evening, .day, at(2026, 12, 21, 7)), "every day means the next day, also in the morning")
check(!due(evening, .week, at(2026, 12, 26, 23)) && due(evening, .week, at(2026, 12, 27, 0)), "every week means seven days")
check(!due(at(2027, 1, 31, 9), .month, at(2027, 2, 27, 23)) && due(at(2027, 1, 31, 9), .month, at(2027, 2, 28, 0)), "the 31st has a copy at the end of a short month")
check(!due(at(2027, 3, 27, 22), .day, at(2027, 3, 27, 23)) && due(at(2027, 3, 27, 22), .day, at(2027, 3, 28, 1)), "the night of the clock change is one day")
check(due(at(2030, 1, 1, 0), .week, evening), "a copy from the future proves nothing")
var d = Database()
check(!finamiWorthCopying(d), "an empty base is not copied")
d.obligations = [Obligation(kind: .owe, name: "Debt", target: 100)]
check(finamiWorthCopying(d), "one record is enough")

typealias Files = FinamiAutoCopyFiles
let folder = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("copies"), manager = FileManager.default
try manager.createDirectory(at: folder, withIntermediateDirectories: true)
let foreign = ["Finami-backup.json", "Finami-auto-OTHER123-20260101-000000.json", "Finami-auto-MINE1234-notes.json", "Finami-auto-MINE1234-20260101-00000x.json", "photo.jpg"]
for name in foreign { try Data("mine".utf8).write(to: folder.appendingPathComponent(name)) }
func names() -> [String] { try! manager.contentsOfDirectory(atPath: folder.path).sorted() }
var written: [String] = []
for n in 0..<8 { written.append(try Files.write(Data("copy \(n)".utf8), to: folder, date: evening.addingTimeInterval(Double(n) * 86_400), tag: "MINE1234", keep: 5)) }
check(names().filter { Files.isOwn($0, tag: "MINE1234") } == Array(written.suffix(5)), "the five newest copies stay")
check(foreign.allSatisfy { (try? Data(contentsOf: folder.appendingPathComponent($0))) == Data("mine".utf8) }, "other files and copies of another iPhone are not touched")
check(try! Data(contentsOf: folder.appendingPathComponent(written[7])) == Data("copy 7".utf8), "the copy has the same bytes")
check(Files.extra(written, tag: "MINE1234", keep: 0).count == 7 && !Files.extra(written, tag: "MINE1234", keep: -3).contains(written[7]), "the newest copy always stays")
let before = names()
do { try Files.write(Data("x".utf8), to: folder.appendingPathComponent("missing"), date: evening, tag: "MINE1234", keep: 1); check(false, "a missing folder is an error") }
catch { check(names() == before, "a failed copy removes nothing") }
// The complete base survives the way there and back.
d.operations = [Operation(id: "a", kind: .expense, amount: 1_234, date: evening, category: "Кафе", note: "Coffee", account: cash)]
let name = try Files.write(JSONEncoder().encode(d), to: folder, date: evening.addingTimeInterval(1e6), tag: "MINE1234", keep: 5)
let back = try JSONDecoder().decode(Database.self, from: Data(contentsOf: folder.appendingPathComponent(name)))
check(back.operations == d.operations && back.obligations == d.obligations, "the copy restores the records")
SWIFT
swiftc -wmo -Onone -swift-version 5 "$tmp/Models.swift" Finora/AutomationCore.swift Finora/BankCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiCaptureCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiCategoryRule.swift Finora/FinamiCommands.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiEditConflict.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiNextCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiRecurrence.swift Finora/FinamiScanCore.swift Finora/FinamiSimilarRecord.swift Finora/MoneyCore.swift Finora/FinamiAutoCopyCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test" "$tmp"
