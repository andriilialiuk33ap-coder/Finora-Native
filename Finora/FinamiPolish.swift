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
        let design=FinamiDesign.shown(s.db.preferences?.design)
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

// Category artwork is decorative. Transaction direction remains visible in the signed amount.
func finamiOperationIcon(_ operation: Operation) -> String {
    finamiCategoryDisplayIcon(operation.category, kind: operation.kind)
}

func finamiCategoryDisplayIcon(_ category: String, kind: Kind) -> String {
    if kind == .transfer { return "arrow.left.arrow.right" }
    if kind == .income || kind == .receipt { return "arrow.down.left" }
    if kind != .expense { return kind.incoming ? "arrow.down.left" : "arrow.up.right" }
    // 2026-12-10: a wider word list, one form of the apostrophe, and «Без категорії» as a question mark.
    return finamiCategorySymbol(category) ?? "arrow.up.right"
}

