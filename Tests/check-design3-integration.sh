#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
{ echo 'import Foundation'; sed -n '/^struct AppearancePreferences:/,/^struct IzanamiTheme:/p' Finora/IzanamiFeatures.swift | sed '$d'; } > "$tmp/Models.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
func check(_ ok: @autoclosure () -> Bool, _ label: String) { precondition(ok(), label); print("PASS: " + label) }
var p = try JSONDecoder().decode(AppearancePreferences.self,from:Data(#"{"theme":"Gold","mode":"dark","font":"default","largeIcons":true,"glow":true,"hideAmounts":true}"#.utf8))
check(p.designShowsUpcoming("amount") && p.designChart("flow") == "None", "legacy Design 3.0 integration defaults")
for (key, options) in FinamiDesignPolicy.componentOptions.sorted(by: {$0.key < $1.key}) {
    for style in options { p.setDesignStyle(style, for: key); check(p.designStyle(for:key)==style,"style registration " + key + "/" + style) }
}
p.setDesignUpcoming("amount",visible:false)
p.setDesignUpcoming("not-real",visible:true)
check(!p.designShowsUpcoming("amount") && p.designShowsUpcoming("date") && !p.designShowsUpcoming("not-real"),"upcoming field independence")
p.setDesignChart("Donut",block:"categories");p.setDesignChart("Heatmap",block:"periods");p.setDesignChart("Donut",block:"flow")
check(p.designChart("categories")=="Donut" && p.designChart("periods")=="Heatmap" && p.designChart("flow")=="None","chart compatibility")
p.designReportOrder=["review","review","invalid","flow"]
check(p.designOrderedReportBlocks.first=="review" && Set(p.designOrderedReportBlocks)==Set(FinamiDesignPolicy.reportBlocks) && p.designOrderedReportBlocks.count==7,"report block order normalized")
p.setDesignReportStyle("financePro",block:"categories");p.setDesignReportStyle("invalid",block:"categories")
check(p.designReportStyle("categories")=="financePro" && p.designReportStyle("flow")==p.designStyle(for:"reports"),"report style override independent")
p.setDesignSize("L",for:"report.categories");p.designHiddenSubscriptions=["s1"];p.designCalendarListCollapsed=true;p.designEditorKeyboard=true;p.designEditorConfirm=true
p.applyFinamiDesign("Black Titanium")
let q = try JSONDecoder().decode(AppearancePreferences.self,from:JSONEncoder().encode(p))
check(q.hideAmounts==true && !q.designShowsUpcoming("amount") && q.designHiddenSubscriptions==["s1"] && q.designEditorConfirm==true && q.designCalendarListCollapsed==true && q.designSize(for:"report.categories")=="L" && q.designReportStyle("categories")=="financePro","new preferences persist and survive theme change")
check(FinamiDesignPolicy.fraction(40,100,masked:false)==0.4 && FinamiDesignPolicy.fraction(40,100,masked:true)==nil && FinamiDesignPolicy.fraction(40,0,masked:false)==nil,"progress privacy and zero total")
check(FinamiDesignPolicy.subscriptionEstimate([(1,"Рік"),(5,"Рік")], annual:false)==1,"round combined monthly estimate once at half minor unit")
check(FinamiDesignPolicy.subscriptionEstimate([(1,"Тиждень")], annual:true)==52,"exact annual estimate in minor units")
check(FinamiDesignPolicy.subscriptionEstimate([(Int64.max,"Місяць")], annual:true)==nil,"invalid estimate fails instead of clamping")
check(FinamiDesignPolicy.annualFactor("Тиждень")==52 && FinamiDesignPolicy.annualFactor("Місяць")==12 && FinamiDesignPolicy.annualFactor("Рік")==1,"annual subscription estimate periodicity")
check(FinamiDesignPolicy.safeMinor(Double.infinity)==0 && FinamiDesignPolicy.safeMinor(12.6)==13,"bounded display conversion")
check(FinamiDesignPolicy.calculate("10,25","2,75",operation:"+")=="13","decimal addition")
check(FinamiDesignPolicy.calculate("10","4",operation:"÷")=="2,5","decimal division")
check(FinamiDesignPolicy.calculate("10","0",operation:"÷")==nil && FinamiDesignPolicy.calculate("1","2",operation:"−")==nil,"reject zero divisor and negative result")
check(FinamiDesignPolicy.calculate("1.2.3","1",operation:"+")==nil,"reject malformed number")
var preset = AppearancePreferences(); preset.setDesignStyle("paymentTimeline", for: "upcoming"); preset.setDesignSize("L", for: "upcoming"); preset.cardTemplate = "Glass"; preset.designUpcomingCount = 5
let snapshot = preset.finamiStyleSnapshot
var changed = AppearancePreferences(); changed.hideAmounts = true; changed.collapsedInstallments = ["private"]; changed.setDesignStyle("paymentFocus", for: "upcoming"); changed.setDesignSize("S", for: "upcoming")
changed.restoreFinamiStyle(snapshot)
check(changed.designStyle(for: "upcoming") == "paymentTimeline" && changed.designSize(for: "upcoming") == "L" && changed.cardTemplate == "Glass" && changed.designUpcomingCount == 5, "new preset restores component styles and sizes")
check(changed.hideAmounts == true && changed.collapsedInstallments == ["private"], "preset does not change privacy or individual collapsed cards")
changed.restoreFinamiStyle(["template":"Bank"])
check(changed.cardTemplate == "Bank" && changed.designStyle(for: "upcoming") == "paymentTimeline", "old preset retains unsaved component settings")
var audit = AppearancePreferences(); audit.hideAmounts = true; audit.designLayout = "grid"; audit.modernAccountGrid = true
for right in ["art","photo","expenses","credit","actions","last","count","none"] {
    audit.designLayout = "grid"; audit.modernAccountGrid = true
    audit.selectHomeAccountRight(right)
    check(audit.finamiLayout == "cards" && audit.homeAccountRight == right && audit.hideAmounts == true,"right panel activates full cards: " + right)
}
audit.selectHomeAccountRight(""); check(audit.homeAccountRight == nil,"automatic right side restored")
for template in ["premium","detailed","compact","physical"] {
    audit.selectGlobalAccountVariant("creditRing"); audit.designLayout = "list"
    audit.selectHomeAccountTemplate(template)
    check(audit.homeAccountLayout == template && audit.finamiLayout == "cards" && audit.designStyle(for:"accounts") == "original","legacy account template overrides shared variant: " + template)
}
audit.setDesignAccountStyle("auroraCard",for:"personal")
for variant in FinamiDesignPolicy.componentOptions["accounts"]! {
    audit.designLayout = "grid"; audit.selectGlobalAccountVariant(variant)
    check(audit.finamiLayout == "cards" && audit.designAccountStyle(for:"ordinary") == variant && audit.designAccountStyle(for:"personal") == "auroraCard","global variant and personal override: " + variant)
}
audit.theme = "Crimson"
for accent in FinamiDesignPolicy.accents {
    audit.selectFinamiAccent(accent)
    let roundTrip = try JSONDecoder().decode(AppearancePreferences.self,from:JSONEncoder().encode(audit))
    check(roundTrip.theme == "Preset" && roundTrip.designAccent == accent && roundTrip.hideAmounts == true,"shared accent survives persistence: " + accent)
}
audit.selectFinamiAccent("preset"); check(audit.designAccent == nil && audit.theme == "Preset","accent resets to design without legacy conflict")

for name in ["Original Neo Classic", "Original Graphite Pro", "Original Soft Glass", "Original Sapphire Blue", "Original Obsidian Black"] {
    var original = AppearancePreferences(); original.hideAmounts = true; original.designHiddenSubscriptions = ["private"]
    original.applyFinamiDesign(name)
    let decoded = try JSONDecoder().decode(AppearancePreferences.self, from: JSONEncoder().encode(original))
    check(decoded.design == name && decoded.finamiLayout == "list" && decoded.theme == "Preset" && decoded.hideAmounts == true && decoded.designHiddenSubscriptions == ["private"], "Original 4.0 profile " + name)
}

SWIFT
swiftc -swift-version 5 -warnings-as-errors Finora/FinamiDesignPolicy.swift "$tmp/Models.swift" "$tmp/main.swift" -o "$tmp/test"
"$tmp/test"
