#!/usr/bin/env bash
# Synthetic icon choices in an isolated suite. Does not read the user's account preferences.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var n = 0
func verify(_ value:Bool,_ label:String) { precondition(value,label); n += 1; print("PASS",label) }
typealias Icon = FinamiAccountIcon
let suite = "Finami.Test." + UUID().uuidString
let defaults = UserDefaults(suiteName:suite)!
defer { defaults.removePersistentDomain(forName:suite) }
for b in FinamiBrand.allCases where b.isBank { verify(FinamiBrand.match(b.name,banksOnly:true) == b,b.name) }
verify(FinamiBrand.match("mono ПУМБ",banksOnly:true) == nil,"ambiguous")
for (name,bank) in [("Сенс",FinamiBrand.sense),("Райф",.raif),("Ощад",.oschad),("УкрСиб",.ukrsib)] {
 for title in [name,name.lowercased(),name.uppercased()] {
    verify(FinamiBrand.match(title,banksOnly:true) == bank,"bank alias " + title)
    verify(FinamiBrand.match(title) == nil,"no alias in general search " + title)
 }
}
for title in ["Сенсор","Ощадливий"] {
 verify(FinamiBrand.match(title) == nil,"no partial match outside banks " + title)
}
for title in ["Сенсор","Ощадливий","Райф Сенс","Ощад ПУМБ","УкрСиб Приват"] {
 verify(FinamiBrand.match(title,banksOnly:true) == nil,"no ambiguous or partial alias " + title)
}
verify(Icon.title(bank:"  ",account:"Моно") == "Моно","fallback")
verify(Icon.canAdd("Банк Зоря",to:[]),"new")
verify(!Icon.canAdd("Банк-Зоря",to:["БАНК ЗОРЯ"]),"duplicate")
verify(!Icon.canAdd("mono",to:[]),"built-in")
verify(!Icon.canAdd(" .. ",to:[]),"empty")
verify(Icon.custom("БАНК ЗОРЯ",in:["Банк-Зоря"])=="Банк-Зоря","lookup")
verify(Icon.custom("Зоря",in:["Банк Зоря"]) == nil,"no substring")
verify(Icon.read(Data([0])) == .automatic,"invalid")
for icon in [Icon.bank("pumb"),.photo(Data([1,2,3])),.symbol("banknote.fill"),.automatic] {
 try icon.save("one",defaults:defaults)
 verify(Icon.load("one", defaults:defaults) == icon,"round trip")
 verify(Icon.load("two", defaults:defaults) == .automatic,"isolated")
}
verify(defaults.data(forKey:Icon.key("one")) == nil,"reset")
verify(Icon.names(Data([0])).isEmpty,"corrupt bank catalog")
verify(Icon.photoKey("Банк Зоря") == Icon.photoKey("банк-зоря"),"normalized photo key")
verify(Icon.photoKey("Банк Зоря") != Icon.key("Банк Зоря"),"account and bank keys separate")
print(n,"passed")
SWIFT
swiftc -warnings-as-errors Finora/FinamiBrandCore.swift "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
