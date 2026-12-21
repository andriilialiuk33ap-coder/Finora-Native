#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Keep the cache private to AutomationCore. Compile the test in a temporary copy of the same file.
cp Finora/AutomationCore.swift "$tmp/AutomationCore.swift"
cat >> "$tmp/AutomationCore.swift" <<'SWIFT'

import Dispatch

@main
struct CaptureCacheTest {
    static func main() {
        guard #available(macOS 13, *) else { fatalError("The cache test requires macOS 13 or newer") }
        let cache = CaptureRegexCache()
        let samples = [("^[0-9]+$", "123"), ("^UAH$", "UAH"), ("^грн$", "грн")]
        DispatchQueue.concurrentPerform(iterations: 4096) { index in
            let (pattern, sample) = samples[index % samples.count]
            guard let expression = cache.regex(pattern) else { fatalError("Valid pattern failed") }
            precondition(expression === cache.regex(pattern))
            precondition(expression.pattern == pattern)
            precondition(expression.numberOfMatches(in: sample, range: NSRange(sample.startIndex..., in: sample)) == 1)
            if index.isMultiple(of: 64) { precondition(cache.regex("[") == nil) }
        }
        precondition(captureHas("UAH", in: "15 UAH"))
        precondition(captureMatches("[0-9]+", in: "1 22").count == 2)
        precondition(captureStrip("UAH", from: "1UAH2") == "1 | 2")
        precondition(captureStrip("[", from: "unchanged") == "unchanged")
        print("PASS: concurrent regex reuse, independent patterns, invalid input and capture helpers")
    }
}
SWIFT
swiftc -parse-as-library -swift-version 6 -strict-concurrency=complete -warnings-as-errors \
    Finora/BankCore.swift "$tmp/AutomationCore.swift" -o "$tmp/test"
"$tmp/test"
