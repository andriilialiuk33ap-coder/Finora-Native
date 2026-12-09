import SwiftUI
import Charts

// Read-only presentation of existing report snapshots. Negative net categories
// remain in the original table; part-to-whole charts are only valid for nonnegative data.
struct FinamiDesignCategoryChart: View {
    var values: [String: Int64]
    var style: String
    var showsLegend = true
    /// Reports A: the ring alone, smaller, for the summary card; nothing when it cannot show shares.
    var compact = false
    @State private var selected: String?
    /// 2026-12-09: the ring is drawn inside its square (inset by half the widest stroke), with a small gap between
    /// segments and the total in whole hryvnias, so it no longer spills over its frame or squeezes «Всього».
    @ViewBuilder private func ring(_ data: [Row], total: Double, side: CGFloat, line: CGFloat) -> some View {
        let gap = data.count > 1 ? 0.004 : 0
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: line).padding(line / 2 + 2).accessibilityHidden(true)
            ForEach(Array(data.enumerated()), id: \.element.id) { i, row in
                let start = data.prefix(i).reduce(0) { $0 + $1.value } / total
                let end = start + row.value / total
                Circle().trim(from: CGFloat(start), to: CGFloat(max(start, end - gap)))
                    .stroke(row.color, style: StrokeStyle(lineWidth: selected == row.id ? line + 4 : line, lineCap: .butt))
                    .rotationEffect(.degrees(-90)).padding(line / 2 + 2)
                    .opacity(selected == nil || selected == row.id ? 1 : 0.35)
            }
            let chosen = data.first(where: { $0.id == selected })
            VStack(spacing: 2) {
                Text(chosen?.id ?? "Всього").font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Text(finamiShortMoney(Int64(((chosen?.value ?? total) * 100).rounded()))).font(.caption.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            }.multilineTextAlignment(.center).frame(width: max(0, side - 2 * line - 16))
        }.frame(width: side, height: side)
            .accessibilityElement(children: .ignore).accessibilityLabel("Категорії витрат")
    }
    private static let colors: [Color] = [.purple,.blue,.teal,.orange,.pink,.indigo,.mint,.cyan]
    static func categoryColor(at index: Int) -> Color { colors[index % colors.count] }
    private var rows: [Row] { values.filter { $0.value != 0 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.enumerated().map { Row(id: $0.element.key, value: Double($0.element.value)/100, color: Self.categoryColor(at: $0.offset)) } }
    private struct Row: Identifiable { let id: String; let value: Double; let color: Color }
    var body: some View {
        let data = rows
        let total = data.reduce(0) { $0 + $1.value }
        let validParts = total > 0 && data.allSatisfy { $0.value >= 0 }
        if compact {
            if validParts && !data.isEmpty { ring(data, total: total, side: 112, line: 12) }
        } else if !data.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if style == "Donut" && validParts {
                    ring(data, total: total, side: 155, line: 18).frame(maxWidth: .infinity)
                } else if style == "Treemap" && validParts {
                    GeometryReader { geo in
                        HStack(spacing: 0) {
                            ForEach(data) { row in
                                Rectangle().fill(row.color.opacity(selected == nil || selected == row.id ? 0.85 : 0.3)).frame(width: geo.size.width * CGFloat(row.value/total)).overlay { if row.value/total > 0.17 { Text(row.id).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.6).padding(2) } }.accessibilityLabel(row.id)
                            }
                        }.clipShape(RoundedRectangle(cornerRadius: 10))
                    }.frame(height: 92)
                } else {
                    Chart(data) { row in
                        BarMark(x: .value("UAH",row.value), y: .value("Категорія",row.id)).foregroundStyle(row.color.opacity(selected == nil || selected == row.id ? 1 : 0.35))
                    }.frame(height: CGFloat(min(440,max(100,data.count*27))))
                    if style != "Horizontal Bars" && !validParts { Text("Є від’ємні чисті витрати: використано стовпчики замість часток.").font(.caption2).foregroundStyle(.secondary) }
                }
                if showsLegend {
                    ForEach(data) { row in
                        Button { selected = selected == row.id ? nil : row.id } label: {
                            HStack { Circle().fill(row.color).frame(width: 9,height: 9); Text(row.id).font(.caption); Spacer(); Text(row.value.formatted(.currency(code: "UAH").locale(Locale(identifier: "uk_UA")))).font(.caption.monospacedDigit()); if selected == row.id { Image(systemName: "checkmark") } }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                    }
                } else {
                    Menu {
                        Button("Усі категорії") { selected = nil }
                        ForEach(data) { row in Button(row.id) { selected = row.id } }
                    } label: {
                        Label(selected.flatMap { id in data.first(where: { $0.id == id })?.id } ?? "Виділити категорію", systemImage: "chart.pie")
                            .font(.subheadline).frame(minHeight: 44)
                    }
                }
            }
        }
    }
}
struct FinamiDesignWaterfall: View {
    var totals: FinamiReportTotals
    private struct Step: Identifiable { let id: String; let start: Double; let end: Double; let color: Color }
    var body: some View {
        let income = Double(totals.income)/100, net = Double(totals.net)/100
        let steps = [Step(id: "Доходи",start:0,end:income,color:.teal), Step(id: "Витрати",start:income,end:net,color:.orange), Step(id: "Різниця",start:0,end:net,color:.purple)]
        Chart(steps) { row in
            BarMark(x: .value("Показник",row.id), yStart: .value("Початок",min(row.start,row.end)), yEnd: .value("Кінець",max(row.start,row.end))).foregroundStyle(row.color)
        }.frame(height: 150)
    }
}
