#!/usr/bin/env bash
# 2026-12-15, owner: the event that arrived last is at the top of «Вхідні операції». Every amount and shop is invented.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
let day = Date(timeIntervalSinceReferenceDate: 800_000_000)
func event(_ id: String, paid: TimeInterval, received: TimeInterval?) -> CapturedPayment {
    var e = CapturedPayment(id: id, date: day.addingTimeInterval(paid), account: "card", currency: "UAH", minor: 1000,
                            merchant: "Test shop", source: "Bank message", incoming: false, clearPurchase: true)
    e.receivedAt = received.map { day.addingTimeInterval($0) }
    return e
}
let ids = { (list: [CapturedPayment]) in list.map(\.id) }
// A morning payment whose message arrived last is on top, above a later payment that arrived earlier.
let morning = event("00000000-0000-4000-8000-000000000001", paid: 0, received: 7200)
let noon = event("00000000-0000-4000-8000-000000000002", paid: 3600, received: 3600)
check(ids(finamiInboxNewestFirst([noon, morning])) == [morning.id, noon.id], "the event that arrived last is first")
// Events without an arrival time fall back to their payment date, so old queues keep a sensible order.
let oldA = event("00000000-0000-4000-8000-000000000003", paid: 100, received: nil)
let oldB = event("00000000-0000-4000-8000-000000000004", paid: 200, received: nil)
check(ids(finamiInboxNewestFirst([oldA, oldB])) == [oldB.id, oldA.id], "without an arrival time the later payment is first")
// Same arrival time: the later payment first, then a fixed order by id, whatever the input order.
let tieA = event("00000000-0000-4000-8000-00000000000a", paid: 50, received: 500)
let tieB = event("00000000-0000-4000-8000-00000000000b", paid: 50, received: 500)
let tieC = event("00000000-0000-4000-8000-00000000000c", paid: 90, received: 500)
check(ids(finamiInboxNewestFirst([tieB, tieA, tieC])) == [tieC.id, tieA.id, tieB.id], "ties are ordered the same way every time")
check(ids(finamiInboxNewestFirst([tieA, tieC, tieB])) == [tieC.id, tieA.id, tieB.id], "input order does not matter")
check(finamiInboxNewestFirst([]).isEmpty, "an empty inbox stays empty")
// A new event knows when it was made, that is when the message reached Finami.
let before = Date()
let made = CapturedPayment(id: "00000000-0000-4000-8000-000000000005", date: day, account: "card", currency: "UAH", minor: 1000,
                           merchant: "Test shop", source: "Bank message", incoming: false, clearPurchase: true)
check(made.receivedAt.map { $0 >= before && $0 <= Date() } == true, "a new event records when it arrived")
// The queue keeps the event exactly as it was given, and is read oldest payment first; only the screen reorders it.
let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("finami-inbox-" + UUID().uuidString)
defer { try? FileManager.default.removeItem(at: dir) }
try CaptureInbox.enqueue(noon, in: dir)
var fresh = event("00000000-0000-4000-8000-000000000005", paid: 0, received: 9000)
try CaptureInbox.enqueue(fresh, in: dir)
let read = try CaptureInbox.read(in: dir)
check(read == [fresh, noon], "the queue returns events unchanged, in payment order for processing")
try CaptureInbox.enqueue(noon, in: dir)
let again = try CaptureInbox.read(in: dir)
check(again == read, "an unchanged event queued again keeps its arrival time")
check(ids(finamiInboxNewestFirst(read)) == [fresh.id, noon.id], "on screen the last arrival is first")
// A file written by an older build has no arrival time; it takes the time of its file, the same on every reading,
// and the file is not rewritten.
fresh.id = "00000000-0000-4000-8000-000000000006"
fresh.receivedAt = nil
let legacy = try JSONEncoder().encode(fresh)
check(!String(decoding: legacy, as: UTF8.self).contains("receivedAt"), "an old event has no arrival field")
let legacyURL = dir.appendingPathComponent(fresh.id + ".json")
try legacy.write(to: legacyURL)
let attributes = try FileManager.default.attributesOfItem(atPath: legacyURL.path)
let fileTime = (attributes[.creationDate] as? Date) ?? (attributes[.modificationDate] as? Date)
let scanned = try CaptureInbox.scan(in: dir)
let old = scanned.events.first { $0.id == fresh.id }
check(scanned.unreadable == 0 && old != nil, "an old queue file is still read")
check(fileTime != nil && old?.receivedAt == fileTime, "an old event takes the time of its queue file, not the time of reading")
Thread.sleep(forTimeInterval: 1.1)
let reopened = try CaptureInbox.scan(in: dir).events.first { $0.id == fresh.id }
check(reopened?.receivedAt == old?.receivedAt, "reopening the inbox keeps that time")
let after = try Data(contentsOf: legacyURL)
check(after == legacy, "the old queue file is not changed")
// A real bank text with its own payment date (ChatGPT, 15.12). Only on the Mac: on Windows the Foundation DateFormatter
// itself crashes with the Europe/Kyiv zone, before any Finami code runs.
#if os(macOS)
let beforeMessage = Date()
let dated = try captureBankNotification(title: nil, body: "Оплата 500.00 UAH; Магазин: Test; 12.01.2025 10:00", account: "test")
var kyiv = Calendar(identifier: .gregorian)
kyiv.timeZone = TimeZone(identifier: "Europe/Kyiv")!
let paid = kyiv.date(from: DateComponents(year: 2025, month: 1, day: 12, hour: 10, minute: 0))!
check(dated.date == paid, "a bank message keeps the payment date from its text")
check(dated.receivedAt.map { $0 >= beforeMessage && $0 <= Date() } == true, "and records separately when it arrived")
check(ids(finamiInboxNewestFirst([noon, dated])) == [dated.id, noon.id], "an old payment that arrived now is at the top")
#else
print("SKIP: bank message with a date (Foundation DateFormatter crashes on this OS; checked on the Mac)")
#endif
SWIFT
swiftc -warnings-as-errors Finora/BankCore.swift Finora/AutomationCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
