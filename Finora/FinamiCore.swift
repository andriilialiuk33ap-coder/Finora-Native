import Foundation

// Use only an unambiguous numeric amount; users confirm all voice drafts.
// "5 тисяч 200 гривень 50 копійок" is one amount. An amount beside its currency wins over other numbers. A thousand said
// without digits, another currency or two amounts give nothing: an empty field is better than a wrong sum.
func finamiVoiceAmount(_ text: String) -> Int64? {
    let said = text.lowercased()
    guard said.range(of: #"[$€£]|(?<!\p{L})(?:долар|бакс|євро|злот|фунт|usd|eur|pln)"#, options: .regularExpression) == nil else { return nil }
    let number = #"(?<![\d.,])(\d+(?:[ \u00a0\u202f]\d{3})*(?:[,.]\d{1,2})?)(?![.,]?\d)"#
    let thousands = #"(?:\s*(тисяч\p{L}{0,3}|тис\.?|мільйон\p{L}{0,2}|млн\.?)(?!\p{L})(?:\s+(\d{1,3})(?![.,]?\d)(?!\s*(?:-?(?:го|ого)(?!\p{L})|січн|лют|берез|квітн|травн|червн|липн|серпн|вересн|жовтн|листопад|грудн|числ)))?)?"#
    let unit = #"(?:\s*(грн\.?|гривень|гривн\p{L}{1,3}|₴|uah|копій\p{L}{1,3}|коп\.?)(?!\p{L}))?"#
    let coins = #"(?:\s*(?:та\s+|і\s+)?(\d{1,2})\s*(?:копій\p{L}{1,3}|коп\.?)(?!\p{L}))?"#
    guard let regex = try? NSRegularExpression(pattern: number + thousands + unit + coins) else { return nil }
    let matches = regex.matches(in: said, range: NSRange(said.startIndex..., in: said))
    func part(_ match: NSTextCheckingResult, _ index: Int) -> String? { Range(match.range(at: index), in: said).map { String(said[$0]) } }
    var rest = said
    for match in matches.reversed() { if let range = Range(match.range, in: rest) { rest.replaceSubrange(range, with: " ") } }
    guard rest.range(of: #"(?<!\p{L})(?:тисяч|тис(?!\p{L})|мільйон|півтор|двісті(?!\p{L})|триста(?!\p{L})|чотириста|п.ятсот|шістсот|сімсот|вісімсот|дев.ятсот)"#, options: .regularExpression) == nil else { return nil }
    let named = matches.filter { part($0, 2) != nil || part($0, 4) != nil }
    guard let match = named.count == 1 ? named.first : (named.isEmpty && matches.count == 1 ? matches.first : nil), let digits = part(match, 1),
          var amount = Decimal(string: digits.filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")) else { return nil }
    if let word = part(match, 2) {
        amount *= word.hasPrefix("тис") ? 1_000 : 1_000_000
        if let more = part(match, 3).flatMap({ Int($0) }) {
            guard word.hasPrefix("тис") else { return nil }
            amount += Decimal(more)
        }
    }
    let onlyCoins = part(match, 4)?.hasPrefix("коп") == true
    if let coins = part(match, 5).flatMap({ Int($0) }) {
        guard !onlyCoins, !digits.contains(","), !digits.contains(".") else { return nil }
        amount += Decimal(coins) / 100
    }
    if onlyCoins { amount /= 100 }
    guard amount > 0, amount <= 10_000_000_000 else { return nil }
    return NSDecimalNumber(decimal: amount * 100).int64Value
}
