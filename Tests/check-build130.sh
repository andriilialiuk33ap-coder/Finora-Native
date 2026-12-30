#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ value: @autoclosure () -> Bool, _ label: String) { precondition(value(), label); print("PASS: " + label) }
check(FinamiBrand.allCases.count == 52, "52 stable brand identifiers (8 subscriptions added 2026-12-10)")
check(Set(FinamiBrand.allCases.map(\.rawValue)).count == 52, "unique raw ids")
check(FinamiBrand.allCases.filter(\.isBank).count == 10, "bank classification")
for (text, expected): (String, FinamiBrand) in [("Sense SuperApp",.sense),("Райффайзен",.raif),("Apple Music",.appleMusic),("Apple TV+",.appleTV),("Google One",.googleOne),("Google Play",.googlePlay),("ChatGPT Plus",.chatgpt),("Нова пошта",.novaPoshta),("Bolt Food",.boltFood),("Bolt trip",.bolt),("MEGOGO",.megogo),("SWEET.TV",.sweettv),("Uklon",.uklon),("PlayStation",.playstation),("APPLE.COM/BILL",.appleServices),("Claude.ai subscription",.claude),("Telegram Premium",.telegram),("DUOLINGO",.duolingo),("Canva Pro",.canva),("NOTION.SO",.notion),("Deezer",.deezer),("Google AI Pro",.gemini)] { check(FinamiBrand.match(text) == expected,"recognize " + text) }
check(FinamiBrand.match("Apple Music Apple TV") == nil, "ambiguous brands not guessed")
check(FinamiBrand.match("Bolt Bolt Food") == nil, "two independent services ambiguous")
check(FinamiBrand.match("ubermensch") == nil, "no substring false match")
check(FinamiBrand.match("Spotify",banksOnly:true) == nil, "bank-only filter")
check(FinamiBrand.match("ПУМБ ChatGPT",merchantsOnly:true) == .chatgpt, "merchant-only filter")
check(FinamiBrand.chatgpt.matchesSearch("openai") && FinamiBrand.kyivstar.matchesSearch("КИЇВСТАР"), "search aliases and case")
let now = Date(timeIntervalSince1970: 2000000)
let snap = FinamiWidgetSnapshot(ownUAH: 123, dueAmount: nil, dueCurrency: nil, dueDate: nil, updated: now)
let data = try JSONEncoder().encode(snap)
check(snap.expiresAt == now.addingTimeInterval(86400), "explicit snapshot expiry")
check(FinamiWidgetSnapshot.decode(data,now:now.addingTimeInterval(86399)) != nil,"valid before expiry")
check(FinamiWidgetSnapshot.decode(data,now:snap.expiresAt) == nil,"reject at expiry")
func availability(_ container: Bool = true, _ locked: Bool = false, _ masked: Bool = false, _ healthy: Bool = true, _ loading: Bool = false) -> FinamiWidgetAvailability { .evaluate(hasContainer:container,locked:locked,privateAmounts:masked,storageHealthy:healthy,loading:loading) }
check(availability() == .ready,"widget permitted only when ready")
check(availability(false) == .noContainer,"missing entitlement")
check(availability(true,true) == .locked,"lock blocks sharing")
check(availability(true,false,true) == .privateAmounts,"global privacy blocks sharing")
check(availability(true,false,false,false) == .storageUnavailable,"unhealthy storage blocks sharing")
check(availability(true,false,false,true,true) == .storageUnavailable,"loading blocks sharing")
SWIFT
swiftc -warnings-as-errors Finora/FinamiBrandCore.swift WidgetShared/FinamiWidgetData.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
python3 - <<'PY'
import json,re,struct
from pathlib import Path
p=Path('Finora/FinamiBrandCore.swift').read_text()
ids=[]
# Only the stable brand enum owns these bundled assets.
brand_body = p.split('enum FinamiBrand:', 1)[1].split('\n}', 1)[0]
for line in brand_body.splitlines():
    if line.startswith('    case '): ids.extend(x.strip() for x in line[9:].split(','))
assert len(ids)==52
for brand in ids:
    folder=Path('Finora/Assets.xcassets')/('Brand-'+brand+'.imageset')
    meta=json.loads((folder/'Contents.json').read_text())
    data=(folder/meta['images'][0]['filename']).read_bytes()
    assert data[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack('>II',data[16:24])==(192,192),brand
print('PASS: all 52 original local graphic assets available')
more=Path('Finora/FinamiLookMenu.swift').read_text(); regular=Path('Finora/FinamiLookPayments.swift').read_text(); ob=Path('Finora/FinamiObligationViews.swift').read_text()
assert 'case .recurring: FinamiLookPaymentsHub(regular: true)' in more and 'Obligations(kind: .recurring)' in regular and 'qa.recurring.suggestions' in ob
print('PASS: unified recurring navigation and preserved discovery')
assert not any('Кредитний центр' in p.read_text() for p in Path('Finora').rglob('*.swift'))
print('PASS: consistent credit title')
bridge=Path('Finora/FinamiWidgetBridge.swift').read_text(); widget=Path('FinamiWidgets/FinamiWidgets.swift').read_text()
assert 'availability == .ready' in bridge and '.disabled(!share && availability != .ready)' in bridge and 'summary.expiresAt, summary: nil' in widget
print('PASS: shared privacy gate, revoke and expiry entry')
PY
