#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ condition: Bool, _ label: String) { precondition(condition, label); print("PASS: " + label) }
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
check(try FinamiWalletJournal.read(in: root).isEmpty, "missing journal reads as empty")
let now = Date(timeIntervalSince1970: 1_800_000_000)
try FinamiWalletJournal.append(.invalidAmount, in: root, now: now.addingTimeInterval(-31 * 86400))
try FinamiWalletJournal.append(.invalidCurrency, in: root, now: now.addingTimeInterval(-2))
try FinamiWalletJournal.append(.queued, in: root, now: now)
let entries = try FinamiWalletJournal.read(in: root)
check(entries.map(\.status) == [.queued, .invalidCurrency], "ordered diagnostic history and age retention")
let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entries[0])) as! [String: Any]
check(Set(object.keys) == Set(["id", "date", "status"]), "diagnostics contain no merchant, amount, card or account")
try Data([1,2,3]).write(to: root.appendingPathComponent("corrupt.json"))
check(try FinamiWalletJournal.read(in: root).count == 2, "damaged diagnostic isolated")
for i in 1...105 { try FinamiWalletJournal.append(.invalidAccount, in: root, now: now.addingTimeInterval(Double(i))) }
check(try FinamiWalletJournal.read(in: root).count == 100, "valid journal entries capped at 100")
check(FinamiWalletAttemptStatus(error: CaptureError.invalidWalletAmount) == .invalidAmount, "specific invalid amount status")
check(FinamiWalletAttemptStatus(error: CaptureError.invalidWalletCurrency) == .invalidCurrency, "specific currency status")
check(FinamiWalletAttemptStatus(error: CaptureError.invalidWalletAccount) == .invalidAccount, "specific account status")
let inbox = root.appendingPathComponent("inbox")
let a = try captureWallet(amount: 1.25, merchant: "Demo", account: "demo", currency: "UAH")
let b = try captureWallet(amount: 1.25, merchant: "Demo", account: "demo", currency: "UAH")
try CaptureInbox.enqueue(a, in: inbox); try CaptureInbox.enqueue(b, in: inbox)
let queued = try CaptureInbox.read(in: inbox)
check(a.id != b.id && queued.count == 2, "identical real purchases retained separately in queue")
check(capturePossibleDuplicate(a, otherAccount: b.account, otherCurrency: b.currency, otherAmount: b.minor, otherIncoming: b.incoming, otherDate: b.date, otherSource: b.source, isBank: false), "similarity only flags candidate")
SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/BankCore.swift Finora/MoneyCore.swift Finora/AutomationCore.swift Finora/FinamiScanCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
