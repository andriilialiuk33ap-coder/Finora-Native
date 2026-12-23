import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct Panel<Content: View>: View {
  @Environment(\.finamiTheme) private var theme
  @ViewBuilder var content: Content
  var body: some View {
    VStack(alignment: .leading, spacing: 12) { content }.frame(
      maxWidth: .infinity, alignment: .leading
    ).padding(16).background {
      if let theme, theme.design.isStudio { FinamiSurfaceShape(cornerRadius: theme.preferences.designRadius.map { CGFloat(FinamiDesignPolicy.radius($0)) } ?? theme.design.corner) }
      else { RoundedRectangle(cornerRadius: 20).fill(.regularMaterial) }
    }
  }
}
struct MonthControl: View {
  @Binding var date: Date
  var dashboardStyle = false
  var body: some View {
    HStack(spacing: 10) {
      monthButton(-1, icon:"chevron.left", label:"Попередній місяць")
      if dashboardStyle {
        Label(finamiSentenceCase(monthName(date)),systemImage:"calendar")
          .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
          .frame(maxWidth:.infinity,minHeight:44).padding(.horizontal,4)
          .background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:14))
      } else {
        Spacer()
        Text(finamiSentenceCase(monthName(date))).font(.headline)
        Spacer()
      }
      monthButton(1, icon:"chevron.right", label:"Наступний місяць")
    }.padding(.vertical, 2)
  }
  private func monthButton(_ offset:Int,icon:String,label:String)->some View {
    Button { date = shift(date,offset) } label: {
      Image(systemName:icon).frame(width:44,height:44)
        .background(dashboardStyle ? Color.primary.opacity(0.055) : Color.clear,in:RoundedRectangle(cornerRadius:14))
    }.accessibilityLabel(label)
  }
}
struct Breakdown: View {
  @EnvironmentObject var store: Store
  var ops: [Operation]
  var body: some View {
    let visible = store.aggregatesMasked ? [] : ops
    let groups = visible.reduce(into: [String: Int64]()) { sums, o in o.eachShare { sums[$0, default: 0] += $1 } }.filter { $0.value > 0 }.sorted { $0.value > $1.value }
    let total = groups.reduce(Int64(0)) { $0 + $1.value }
    if store.aggregatesMasked {
      // Even the order of the categories would reveal something about hidden amounts.
      Text(finamiHiddenCategoriesText).font(.caption).foregroundStyle(.secondary)
    } else if total == 0 {
      Text("Немає витрат за період").foregroundStyle(.secondary)
    } else {
      ForEach(Array(groups.prefix(10).map(\.key)), id: \.self) { key in
        let value = groups.first(where: { $0.key == key })?.value ?? 0
        HStack {
          Text(key)
          Spacer()
          Text(store.visibleMoney(value)).bold()
        }.font(.subheadline)
        if !store.privateAmounts && store.db.preferences?.noCharts == false { ProgressView(value: Double(value) / Double(total)).tint(finoraAccent) }
      }
    }
  }
}
