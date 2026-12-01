import Foundation

// Use only an unambiguous numeric amount; users confirm all voice drafts.
func finamiVoiceAmount(_ text: String) -> Int64? {
    let pattern = #"(?<![\d.,])\d+(?:[ \u00a0\u202f]\d{3})*(?:[,.]\d{1,2})?(?![\d.,])"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    guard matches.count == 1, let range = Range(matches[0].range, in: text) else { return nil }
    let raw = text[range].filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
    guard let amount = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")), amount > 0, amount <= 10_000_000_000 else { return nil }
    return NSDecimalNumber(decimal: amount * 100).int64Value
}
