#!/usr/bin/env bash
# №44: before every save the revision of the file on the disk is compared with the one in memory. The whole ledger was decoded
# for this one value. Now its bytes are searched first, and only a different file is decoded.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; echo 'enum Gate {'; echo 'enum Failure: Error { case stale }'; tr -d '\r' < Finora/FinamiScanStorage.swift | sed -n '/^    private struct Generation/p;/^    static func holds(/,/^    }/p;/^    static func verify(/,/^    }/p'; echo '}'; } > "$tmp/Gate.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: Bool, _ label: String) { precondition(ok, label); print("PASS: " + label) }
struct Row: Codable { var note: String }
struct Ledger: Codable { var operations: [Row]; var appearanceRevision: String?; var undo: Data? }
let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
func write(_ ledger: Ledger, pretty: Bool = false) throws {
    let encoder = JSONEncoder(); if pretty { encoder.outputFormatting = .prettyPrinted }
    try encoder.encode(ledger).write(to: file)
}
func accepted(_ expected: String?) -> Bool { (try? Gate.verify(file: file, expected: expected)) != nil }
let own = UUID().uuidString, other = UUID().uuidString
try write(Ledger(operations: [Row(note: "Coffee")], appearanceRevision: own))
check(try Gate.holds(Data(contentsOf: file), revision: own), "the revision is found without decoding the file")
check(accepted(own) && !accepted(other) && !accepted(nil), "the same revision passes, another one does not")
// A note can hold the same words. Its quotation marks are escaped in the file, so it can never pass for the revision.
let trick = "\"appearanceRevision\":\"" + own + "\""
let undo = try JSONEncoder().encode(Ledger(operations: [], appearanceRevision: own))
try write(Ledger(operations: [Row(note: trick)], appearanceRevision: other, undo: undo))
check(!accepted(own) && accepted(other), "text of a note or an older copy inside the file is not the revision")
try write(Ledger(operations: [], appearanceRevision: own), pretty: true)
check(accepted(own) && !accepted(other), "a file with spaces is decoded as before")
try write(Ledger(operations: [], appearanceRevision: nil))
check(accepted(nil) && !accepted(own), "a file without a revision")
try Data("{".utf8).write(to: file)
check(!accepted(own), "a damaged file does not pass")
try FileManager.default.removeItem(at: file)
check(accepted(nil) && !accepted(own), "a missing file passes only when none was expected")
if CommandLine.arguments.contains("measure") {
    try write(Ledger(operations: (0..<400_000).map { Row(note: "Shop number \($0) with an ordinary long description") }, appearanceRevision: own))
    var start = Date(); _ = accepted(own); print("search ms", Int(Date().timeIntervalSince(start) * 1000))
    start = Date(); _ = accepted(other); print("decode ms", Int(Date().timeIntervalSince(start) * 1000)); try FileManager.default.removeItem(at: file)
}
SWIFT
swiftc -O -swift-version 5 "$tmp/Gate.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test" "$@"
