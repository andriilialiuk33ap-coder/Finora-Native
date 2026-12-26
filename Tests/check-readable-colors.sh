#!/usr/bin/env bash
# Audit 22.12 (7, 8, 49, AI3-76): text in the light theme needs a contrast of at least 4.5:1.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
python3 - > "$tmp/main.swift" <<'PY'
import re
read = lambda name: open('Finora/' + name, encoding='utf-8').read()
accents = re.findall(r'init\(key: "(\w+)".*?red: ([\d.]+), green: ([\d.]+), blue: ([\d.]+)', read('FinamiDesignLab.swift'))
assert len(accents) == 8
# The light page and card of every look. Both night looks share one line.
tokens = open('WidgetShared/FinamiStudioTokens.swift', encoding='utf-8').read()
light = re.findall(r': \.init\(background:0x(\w{6}),surface:0x(\w{6})', tokens)
assert len(light) == 7
parts = read('FinamiLookParts.swift')
positive = re.search(r'var positive: Color .*', parts).group(0)
greens = [m[1] for m in re.findall(r'shade\(0x(\w{6}), 0x(\w{6})\)', positive)]
assert len(greens) == 3
print('''import Foundation
var failures = 0
func check(_ ok: Bool, _ label: String) { if ok { print("PASS: " + label) } else { failures += 1; print("FAIL: " + label) } }
func lum(_ h: UInt32) -> Double { FinamiContrast.luminance(Double(h >> 16 & 255) / 255, Double(h >> 8 & 255) / 255, Double(h & 255) / 255) }
check(abs(FinamiContrast.ratio(lum(0xFFFFFF), lum(0x000000)) - 21) < 0.01, "black on white")''')
for key, r, g, b in accents:
    print(f'do {{ let c = FinamiContrast.readable({r}, {g}, {b}); check(FinamiContrast.ratio(FinamiContrast.luminance(c.red, c.green, c.blue), lum(0xF2F2F7)) >= 4.5, "accent {key} as text on a light page") }}')
print('do { let c = FinamiContrast.readable(0.1, 0.1, 0.3); check(c.red == 0.1 && c.blue == 0.3, "a dark colour stays as it is") }')
for name in ('finamiWarningHex', 'finamiPositiveHex'):
    print(f'check(FinamiContrast.ratio(lum({name}), lum(0xF2F2F7)) >= 4.5, "{name} on a light page")')
for i, green in enumerate(greens):
    # The rows of the two GPT skins are darker than their cards; the first colour belongs to the mint skin on white.
    for page in [('FFFFFF',)] if i == 0 else light + [('D5E5F6', 'E3E3F2')] if i == 1 else light:
        for shade in page:
            print(f'check(FinamiContrast.ratio(lum(0x{green}), lum(0x{shade})) >= 4.5, "income {green} on {shade}")')
# A paid day or payment: the green text on a green wash over every card (FinamiLook.paid), both themes.
cards = re.findall(r'\.init\(background:0x(\w{6}),surface:0x(\w{6})', tokens)
assert len(cards) == 14
assert 'incomeBar.opacity(dark ? 0.20 : 0.16), positive' in parts
print('func over(_ a: UInt32, _ share: Double, _ b: UInt32) -> Double { func c(_ s: UInt32) -> Double { (Double(a >> s & 255) * share + Double(b >> s & 255) * (1 - share)) / 255 }; return FinamiContrast.luminance(c(16), c(8), c(0)) }')
night = [m[0] for m in re.findall(r'shade\(0x(\w{6}), 0x(\w{6})\)', positive)]
bars = re.search(r'var incomeBar: Color .*shade\(0x(\w{6}), 0x(\w{6})\)', parts).groups()
for index, (_, surface) in enumerate(cards):
    dark = index % 2 == 0
    for i, ink in enumerate(night if dark else greens):
        # The mint skin has a bar of its own colour.
        bar = ink if i == 0 else bars[0 if dark else 1]
        print(f'check(FinamiContrast.ratio(lum(0x{ink}), over(0x{bar}, {0.20 if dark else 0.16}, 0x{surface})) >= 4.5, "paid {ink} on {surface}")')
print('if failures > 0 { print("\\(failures) failed"); exit(1) }')
PY
swiftc -swift-version 5 -warnings-as-errors Finora/FinamiContrast.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
bad=0
no() { if grep -rnE "$1" Finora --include=*.swift | grep -v 'RuleMark' ; then echo "FAIL: $2"; bad=1; fi; }
no 'foregroundStyle\((Color)?\.(orange|green)\)' "bright orange or green text is pale in the light theme"
no 'foregroundStyle\([^()]*Color\.(orange|green)' "bright orange or green text is pale in the light theme"
grep -qF 'state == .overdue ? look.mark(.red).ink' Finora/FinamiLookCalendar.swift || { echo "FAIL: red numbers on a red day"; bad=1; }
grep -qF '"прострочено"' Finora/FinamiLookCalendar.swift || { echo "FAIL: VoiceOver does not say that a day is overdue"; bad=1; }
[ "$bad" = 0 ] || exit 1
echo "PASS: text colours of the light theme"
