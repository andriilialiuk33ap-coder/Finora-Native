#!/usr/bin/env bash
# 2026-12-26 (owner's choices Б, А2, К1): closed installments live in an archive by years, and the rows of the windows are even.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
source Tests/model-safety-fixture.sh
{
  finami_safety_models | grep -vE '^struct (PersonalReminder|CapturePreferences):'
  sed -n '/^enum ReminderRepeat:/,/^enum SubscriptionPeriod:/p' Finora/IzanamiFeatures.swift | sed '$d'
} > "$tmp/Models.swift"
{ echo 'import Foundation'; sed -n '/^func finamiSafeSum/,/^}/p' Finora/FinamiLookCore.swift; } > "$tmp/Sum.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
// Every name, date and amount is invented.
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "UTC")!
func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
func record(_ id: String, _ contract: String, _ date: Date, _ amount: Int64) -> FinamiPaidRecord {
    FinamiPaidRecord(id: id, paymentID: contract, scheduledDate: date, paidDate: date, amount: amount, currency: "UAH")
}
let phone = Obligation(id: "phone", kind: .installment, name: "Phone", target: 30_000, paid: 30_000, monthly: 10_000, due: day(2026, 6, 1))
let sofa = Obligation(id: "sofa", kind: .installment, name: "Sofa", target: 60_000, paid: 60_000, monthly: 10_000, due: day(2026, 9, 1))
let lamp = Obligation(id: "lamp", kind: .installment, name: "Lamp", target: 5_000, paid: 5_000, monthly: 5_000, due: day(2024, 1, 1))
let open = Obligation(id: "open", kind: .installment, name: "Open", target: 20_000, paid: 5_000, monthly: 5_000, due: day(2026, 12, 1))
let goal = Obligation(id: "goal", kind: .goal, name: "Goal", target: 10_000, paid: 10_000)
let empty = Obligation(id: "empty", kind: .installment, name: "Draft", target: 0, paid: 0)
let taken = Obligation(id: "taken", kind: .installment, name: "Taken", target: 40_000, paid: 10_000, monthly: 10_000, due: day(2025, 5, 1))
let records = [
    record("p2", "phone", day(2026, 2, 5), 10_000), record("p1", "phone", day(2025, 12, 31), 10_000), record("p3", "phone", day(2026, 3, 5), 10_000),
    record("s1", "sofa", day(2026, 7, 1), 10_000), record("s2", "sofa", day(2026, 8, 2), 50_000),
    record("t1", "taken", day(2025, 4, 1), 10_000), record("o1", "open", day(2026, 11, 1), 5_000), record("x", "deleted", day(2026, 1, 1), 1)]
let archive = FinamiInstallmentArchive(obligations: [open, phone, goal, empty, lamp, sofa], removed: [taken], records: records, calendar: calendar)
check(archive.years.map(\.year) == [2026, 2025, nil], "years from the newest, unknown dates last")
check(archive.years.map { $0.entries.map(\.id) } == [["sofa", "phone"], ["taken"], ["lamp"]], "the last payment first; open contracts, goals and empty drafts are not there")
check(archive.count == 4 && archive.years.map(\.paid) == [90_000, 10_000, 5_000], "count and totals of the years")
let first = archive.entry("phone")!, second = archive.entry("sofa")!, third = archive.entry("taken")!, unknown = archive.entry("lamp")!
check(first.records.map(\.id) == ["p3", "p2", "p1"] && first.first == day(2025, 12, 31) && first.last == day(2026, 3, 5), "all payments of the contract, the newest first")
check(second.early && !first.early && !third.early && !unknown.early, "early only when the last payment closed several usual ones")
check(third.restorable && !first.restorable && !FinamiInstallmentArchive(obligations: [], removed: [phone], records: [], calendar: calendar).entry("phone")!.restorable, "only an unpaid contract taken off by hand can be brought back")
check(unknown.first == nil && unknown.records.isEmpty, "no invented dates")
check(archive.entry("open") == nil && archive.entry("deleted") == nil, "nothing else is in the archive")
let none = FinamiInstallmentArchive(obligations: [], removed: [], records: records, calendar: calendar)
check(none.years.isEmpty && none.count == 0, "empty archive")
var huge = phone, big = sofa; huge.paid = .max; huge.target = .max; big.paid = .max; big.target = .max
check(FinamiInstallmentArchive(obligations: [huge, big], removed: [], records: [], calendar: calendar).years[0].paid == nil, "a sum that does not fit is not shown")
check(phone.isClosedInstallment && !open.isClosedInstallment && !goal.isClosedInstallment && !empty.isClosedInstallment, "what a closed installment is")

// Deleting: only the contract goes, from both places, in one step.
var d = Database()
d.accounts = [Account(id: "card", name: "Card", opening: 1_000_000)]
d.operations = [Operation(id: "op", kind: .creditRepayment, amount: 10_000, date: day(2026, 3, 5), account: "card")]
d.obligations = [open, phone]; d.removedInstallments = [taken]; d.paidRecords = records
let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
for id in ["phone", "taken"] {
    let shown = FinamiInstallmentArchive(obligations: d.obligations, removed: d.removedInstallments ?? [], records: d.paidRecords ?? [], calendar: calendar).entry(id)!
    let command = finamiDeleteArchived(shown)
    var next = d; try command.apply(to: &next)
    let ids = next.obligations.map(\.id) + (next.removedInstallments ?? []).map(\.id)
    check(!ids.contains(id) && ids.count == 2, "\(id) is deleted, the others stay")
    let kept = try encoder.encode(next.paidRecords) == encoder.encode(d.paidRecords)
    check(kept && next.operations == d.operations && next.accounts == d.accounts, "\(id): operations, balances and recorded payments stay")
    var changed = d
    if id == "phone" { changed.obligations[1].name = "Renamed" } else { changed.removedInstallments![0].name = "Renamed" }
    var refused = false
    do { try command.apply(to: &changed) } catch { refused = true }
    check(refused, "\(id): a contract changed since it was shown is not deleted")
}
SWIFT
swiftc -swift-version 5 "$tmp/Models.swift" "$tmp/Sum.swift" Finora/BankCore.swift Finora/MoneyCore.swift Finora/FinamiScanCore.swift Finora/AutomationCore.swift Finora/FinamiDatabaseSafety.swift Finora/FinamiRecurrence.swift Finora/FinamiIntelligenceCore.swift Finora/FinamiPaymentCore.swift Finora/FinamiBalanceCore.swift Finora/FinamiNextCore.swift Finora/FinamiCaptureLearning.swift Finora/FinamiEditConflict.swift Finora/FinamiSimilarRecord.swift Finora/FinamiCategoryRule.swift Finora/FinamiCaptureCore.swift Finora/FinamiPaymentPlan.swift Finora/FinamiCommands.swift Finora/FinamiInstallmentArchive.swift "$tmp/main.swift" -o "$tmp/archive"
"$tmp/archive"
python3 - <<'PY'
from pathlib import Path
read = lambda name: Path('Finora/' + name).read_text(encoding='utf-8')
archive, windows, parts, calendar, money = map(read, ['FinamiLookArchive.swift', 'FinamiLookWindows.swift', 'FinamiLookParts.swift', 'FinamiLookCalendar.swift', 'FinamiLookMoney.swift'])
listing, one = archive.split('struct FinamiLookArchivedInstallment: View {')
assert 'hidden(entry) ? "••••"' in listing and 'contains(where: hidden) ? "••••"' in listing, 'sums of rows and years are masked'
assert 'hidden ? "••••"' in one and 's.paidRecordAmount(record, masked: mask)' in one, 'sums of the contract and its payments are masked'
assert 'forceSnapshot: true' in one and 'role: .destructive' in one, 'deleting asks first and keeps a copy'
print('PASS: the archive hides sums and asks before deleting')
row = parts.split('struct FinamiLookExpandable')[1].split('struct FinamiLookLine')[0]
assert '.padding(isOpen ? 12 : 0)' not in row and '.padding(.horizontal, 12)' in row
print('PASS: a row of a window has the same side insets open and closed')
assert 'look.mark(.green)' not in calendar and 'state == .paid ? look.paid.fill' in calendar and 'look.positive' in calendar
print('PASS: paid days have the colour of the legend')
day = calendar.split('func day(_')[1].split('var monthRows')[0] if 'var monthRows' in calendar else calendar.split('func day(_')[1]
assert 'Divider()' in day and '.frame(minHeight: 56)' in calendar.split('func eventRow')[1].split('func day(_')[0]
assert '.frame(minHeight: 56)' in money.split('struct FinamiLookCategoryOperations')[1]
print('PASS: even rows under the calendar and in the operations of a category')
for name in ['FinamiSignatureHomes.swift', 'FinamiLookMenu.swift', 'FinamiLookReports.swift']:
    assert '.finamiUnderClock().toolbar(.hidden, for: .navigationBar)' in read(name), name
print('PASS: pages without a bar do not run under the clock')
PY
