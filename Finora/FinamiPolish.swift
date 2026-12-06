import SwiftUI

// Local, semantic colours keep the components legible in all ten presets.
struct FinamiIconTile: View {
    @Environment(\.colorScheme) private var scheme
    var icon: String
    var tint: Color
    var side: CGFloat = 44
    var body: some View {
        RoundedRectangle(cornerRadius: side * 0.26)
            .fill(scheme == .dark ? Color(red:0.045,green:0.045,blue:0.055) : tint.opacity(0.10))
            .overlay { RoundedRectangle(cornerRadius:side*0.26).strokeBorder(tint.opacity(scheme == .dark ? 0.24 : 0.10),lineWidth:1) }
            .overlay { Image(systemName:icon).font(.system(size:side*0.40,weight:.semibold)).foregroundStyle(tint) }
            .frame(width:side,height:side).accessibilityHidden(true)
    }
}
struct FinamiAccountSurface: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    var tint: Color
    var radius: CGFloat
    var body: some View {
        let design=FinamiDesign(rawValue:s.db.preferences?.design ?? "Dark Classic") ?? .darkClassic
        let r=s.db.preferences?.designRadius.map { CGFloat(FinamiDesignPolicy.radius($0)) } ?? radius
        RoundedRectangle(cornerRadius:r).fill(finamiDesignSurface(design,scheme:scheme))
            .overlay { if s.db.preferences?.designLowEffects != true { RoundedRectangle(cornerRadius:r).fill(LinearGradient(colors:[tint.opacity(scheme == .dark ? 0.13 : 0.08),tint.opacity(0.015)],startPoint:.topLeading,endPoint:.bottomTrailing)) } }
            .overlay { RoundedRectangle(cornerRadius:r).strokeBorder(tint.opacity(0.16),lineWidth:1) }
    }
}
struct FinamiDashboardSurface: ViewModifier {
    @EnvironmentObject private var s: Store
    var isAccounts: Bool
    var tint: Color
    var template: String?
    var aurora = false
    @ViewBuilder func body(content: Content) -> some View {
        if isAccounts { content }
        else if aurora && (template ?? s.db.preferences?.cardTemplate ?? FinamiCardTemplate.automatic.rawValue) == FinamiCardTemplate.automatic.rawValue { content.modifier(FinamiAuroraSurface(tint: tint)) }
        else { content.modifier(FinamiCardStyle(tint: tint, template: template)) }
    }
}
// A full-width, informative header for every collapsed dashboard section.
struct FinamiCollapsedDashboardCard: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var typeSize
    var title: String
    var summary: String
    var icon: String
    var tint: Color
    var template: String?
    private var accent: Color {
        finamiDesignAccent(s.db.preferences?.designAccent) ?? tint
    }
    var body: some View {
        HStack(alignment:.center,spacing:12) {
            FinamiIconTile(icon:icon,tint:accent,side:typeSize.isAccessibilitySize ? 44 : 42)
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.headline).foregroundStyle(.primary).fixedSize(horizontal:false,vertical:true)
                Text(summary).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Image(systemName:"chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .padding(.horizontal,14).padding(.vertical,12)
        .frame(maxWidth:.infinity,minHeight:76,alignment:.leading)
        .background {
            if s.db.preferences?.designLowEffects != true && !reduceTransparency {
                LinearGradient(colors:[accent.opacity(scheme == .dark ? 0.03 : 0.01),accent.opacity(scheme == .dark ? 0.14 : 0.06)],startPoint:.bottomLeading,endPoint:.topTrailing)
            }
        }
        .modifier(FinamiCardStyle(tint:accent,template:template))
        .contentShape(Rectangle())
    }
}
struct FinamiSectionTitle: View {
    var title: String
    var subtitle: String
    var icon: String
    var tint: Color
    var body: some View {
        HStack(spacing: 12) {
            FinamiIconTile(icon: icon, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
struct FinamiEmptyCard: View {
    var title: String
    var detail: String
    var icon: String
    var body: some View {
        VStack(spacing: 12) {
            FinamiIconTile(icon: icon, tint: .teal, side: 60)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding(24).frame(maxWidth: .infinity).modifier(FinamiCardStyle(tint: .teal))
    }
}
struct FinamiReportPanel<Content: View>: View {
    @EnvironmentObject private var s: Store
    var title: String
    var icon: String
    var tint: Color
    @Binding var hidden: Bool
    @ViewBuilder var content: () -> Content
    @State private var reasons = false
    // Hidden for the whole app or by one account or subscription. The switch of this section cannot change that.
    private var locked: Bool { s.privateAmounts || (block != "review" && s.privacyPolicy.masksAggregates) }
    private var block: String { ["wallet.pass.fill":"flow", "arrow.left.arrow.right":"comparison", "chart.bar.xaxis":"chart", "tag.fill":"categories", "creditcard.fill":"accounts", "calendar":"months", "checkmark.shield":"review"][icon] ?? icon }
    private var prefs: AppearancePreferences { s.db.preferences ?? .init() }
    private var studio: Bool { FinamiDesignPolicy.activeDesigns.contains(prefs.design ?? "") }
    private var style: String { prefs.designReportStyle(block) }
    private var size: String { prefs.componentSizes?["report." + block] ?? prefs.designSize(for: "reports") }
    private var collapsed: Bool { (s.db.preferences?.collapsedReports ?? []).contains(icon) }
    private func toggleCollapsed() { s.changeAppearance { p in var ids=Set(p.collapsedReports ?? []);if ids.contains(icon) { ids.remove(icon) } else { ids.insert(icon) };p.collapsedReports=ids.sorted() } }
    var body: some View {
        VStack(alignment: .leading, spacing: studio || style == "minimalReports" ? 6 : 14) {
            HStack { if style != "minimalReports" { FinamiIconTile(icon: icon, tint: tint, side: studio ? 26 : style == "bankingPremium" ? 44 : 36) }; Button { toggleCollapsed() } label: { Text(title).font(.headline).foregroundStyle(.primary).frame(minHeight:44,alignment:.leading) }.buttonStyle(.plain).accessibilityLabel((collapsed ? "Розгорнути " : "Згорнути ") + title); Spacer(minLength: 4)
                Button { if locked { reasons = true } else { hidden.toggle() } } label: { Image(systemName: hidden ? "eye.slash" : "eye").frame(minWidth: 44, minHeight: 44) }.buttonStyle(.plain).accessibilityLabel(hidden ? "Показати суми" : "Приховати суми")
            }
            if collapsed { Button("Розгорнути") { toggleCollapsed() }.font(.caption) }
            else if hidden { Text("••••").font(.title.bold()).accessibilityLabel("Суми приховано") } else { content() }
        }.finamiHiddenAmounts($reasons).modifier(FinamiAdaptiveConceptPanel(tint: style == "minimalReports" ? .gray : tint, padding: size == "S" ? 8 : size == "L" ? 20 : studio ? 10 : prefs.modernCompactSpacing == true ? 12 : 16))
    }
}
struct FinamiMenuGroup<Content: View>: View {
    @EnvironmentObject private var s: Store
    var title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                s.changeAppearance { p in var groups=Set(p.collapsedMenu ?? []);if groups.contains(title) { groups.remove(title) } else { groups.insert(title) };p.collapsedMenu=groups.sorted() }
            } label: {
                HStack { Text(title.uppercased()).font(.caption.weight(.semibold)).tracking(0.7);Spacer();Image(systemName:(s.db.preferences?.collapsedMenu ?? []).contains(title) ? "chevron.down" : "chevron.up") }.foregroundStyle(.secondary).frame(minHeight:44).padding(.horizontal,4).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Згорнути або розгорнути " + title)
            if !(s.db.preferences?.collapsedMenu ?? []).contains(title) {
                VStack(alignment:.leading,spacing:s.db.preferences?.menuCompact == true ? 2 : 6) { content() }
                    .padding(10).modifier(FinamiCardStyle(tint:.teal))
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FinamiMenuLabel: View {
    var title: String
    var icon: String
    var color: Color
    var body: some View {
        HStack(spacing: 10) {
            IzanamiLabel(title: title, icon: icon, color: color)
            Spacer(minLength: 2)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

// Category artwork is decorative. Transaction direction remains visible in the signed amount.
func finamiOperationIcon(_ operation: Operation) -> String {
    finamiCategoryDisplayIcon(operation.category, kind: operation.kind)
}

func finamiCategoryDisplayIcon(_ category: String, kind: Kind) -> String {
    if kind == .transfer { return "arrow.left.arrow.right" }
    if kind == .income || kind == .receipt { return "arrow.down.left" }
    if kind != .expense { return kind.incoming ? "arrow.down.left" : "arrow.up.right" }
    let name = category.lowercased()
    let icons: [(String, String)] = [("продукт", "cart"), ("кава", "cup.and.saucer"), ("харч", "fork.knife"), ("транспорт", "bus"), ("таксі", "car"), ("пальн", "fuelpump"), ("авто", "car"), ("здоров", "cross.case"), ("житл", "house"), ("комунал", "house"), ("підпис", "repeat"), ("покуп", "bag"), ("зв’яз", "iphone"), ("подорож", "airplane"), ("подар", "gift"), ("освіт", "book"), ("розваг", "gamecontroller")]
    return icons.first(where: { name.contains($0.0) })?.1 ?? "arrow.up.right"
}

/// Compact, equal-height quick actions with an accessible vertical fallback.
struct FinamiDashboardQuickActions: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var open: (Kind) -> Void
    private func tile(_ kind: Kind, _ title: String, _ icon: String, _ tint: Color) -> some View {
        Button { open(kind) } label: {
            VStack(spacing: 6) {
                FinamiIconTile(icon: icon, tint: tint, side: 34)
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
            }.frame(maxWidth: .infinity, minHeight: 72).padding(8)
                .modifier(FinamiCardStyle(tint: tint)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.home.quick." + kind.rawValue)
    }
    @ViewBuilder private var tiles: some View {
        tile(.expense, "Витрата", "minus", .orange)
        tile(.income, "Дохід", "plus", .green)
        tile(.transfer, "Переказ", "arrow.left.arrow.right", .blue)
    }
    var body: some View {
        if typeSize.isAccessibilitySize { VStack(spacing: 8) { tiles } }
        else { HStack(spacing: 8) { tiles } }
    }
}
