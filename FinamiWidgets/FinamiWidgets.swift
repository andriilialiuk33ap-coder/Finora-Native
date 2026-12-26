import SwiftUI
import WidgetKit

struct FinamiWidgetEntry: TimelineEntry {
    let date: Date
    let summary: FinamiWidgetSnapshot?
}
struct FinamiWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> FinamiWidgetEntry { .init(date: Date(), summary: nil) }
    func getSnapshot(in context: Context, completion: @escaping (FinamiWidgetEntry) -> Void) { completion(.init(date: Date(), summary: context.isPreview ? nil : FinamiWidgetSnapshot.read())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<FinamiWidgetEntry>) -> Void) {
        let now = Date(), summary = FinamiWidgetSnapshot.read()
        var entries = [FinamiWidgetEntry(date: now, summary: summary)]
        // Explicit redacted entry at expiry, even if the next provider refresh is delayed.
        if let summary, summary.expiresAt > now {
            entries.append(FinamiWidgetEntry(date: summary.expiresAt, summary: nil))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(1800))))
    }
}
private struct FinamiWidgetView: View {
    let entry: FinamiWidgetEntry
    let kind: String
    @Environment(\.colorScheme) private var scheme
    private var studio: FinamiStudioTokens? {
        guard let name = entry.summary?.appearance else { return nil }
        return FinamiStudioTokens.shown(name, dark: scheme == .dark)
    }
    private func tokenColor(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255)/255, green: Double((hex >> 8) & 255)/255, blue: Double(hex & 255)/255)
    }
    private var surface: Color { studio.map { tokenColor($0.surface) } ?? Color(uiColor: .secondarySystemBackground) }
    private func money(_ value: Int64, _ currency: String) -> String { (Decimal(value)/100).formatted(.currency(code: currency).locale(Locale(identifier: "uk_UA"))) }
    private var title: String { kind == "balance" ? "Власні кошти" : kind == "payments" ? "Найближчий платіж" : "Швидка витрата" }
    private var icon: String { kind == "balance" ? "wallet.pass" : kind == "payments" ? "calendar" : "plus.circle.fill" }
    private var accent: Color {
        switch entry.summary?.accent {
        case "gold": return Color(red: 0.86, green: 0.71, blue: 0.40)
        case "blue": return Color(red: 0.23, green: 0.46, blue: 0.95)
        case "emerald": return Color(red: 0.10, green: 0.73, blue: 0.56)
        case "rose": return Color(red: 0.95, green: 0.33, blue: 0.55)
        case "violet": return Color(red: 0.57, green: 0.39, blue: 0.94)
        case "silver": return Color(red: 0.64, green: 0.67, blue: 0.74)
        case "red": return Color(red: 0.90, green: 0.24, blue: 0.24)
        case "cyan": return Color(red: 0.12, green: 0.74, blue: 0.76)
        default:
            return studio.map { tokenColor($0.accent) } ?? .teal
        }
    }
    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) { content.containerBackground(surface, for: .widget) }
        else { content.padding().background(surface) }
    }
    private var content: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack { Image(systemName: icon).foregroundStyle(accent).padding(7).background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9)); Spacer(); Text("Finami").font(.caption2.weight(.bold)).foregroundStyle(.secondary) }
            Spacer(minLength: 2)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if kind == "balance", let snapshot = entry.summary {
                // 2026-12-09 · S1: the same sum as «Власні кошти» on Home, or «••••» when Home hides it.
                Text(snapshot.ownMasked == true ? "••••" : money(snapshot.ownUAH,"UAH")).font(.title2.bold()).minimumScaleFactor(0.5).lineLimit(1).privacySensitive()
                Text(snapshot.ownMasked == true ? "Відкрий Finami, щоб побачити суму" : "Як на головній · на сьогодні").font(.caption2).foregroundStyle(.secondary)
            } else if kind == "payments", let snapshot = entry.summary {
                if let amount = snapshot.dueAmount, let currency = snapshot.dueCurrency, let date = snapshot.dueDate {
                    Text(money(amount,currency)).font(.title2.bold()).minimumScaleFactor(0.5).lineLimit(1).privacySensitive()
                    Text(date.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "Europe/Kyiv") ?? .current).day().month(.wide).locale(Locale(identifier:"uk_UA")))).font(.caption).privacySensitive()
                } else { Text("Немає відкритих даних про платіж").font(.subheadline.weight(.semibold)) }
            } else { Text(kind == "quick" ? "Додати операцію" : "Відкрити Finami").font(.headline); Text(kind == "quick" ? "Натисни для запису" : "Суми приховано").font(.caption2).foregroundStyle(.secondary) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
         .widgetURL(URL(string: "finami-widget://" + kind))
    }
}
struct FinamiBalanceWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "FinamiBalance", provider: FinamiWidgetProvider()) { FinamiWidgetView(entry:$0,kind:"balance") }.configurationDisplayName("Власні кошти").description("Власні кошти в гривні або швидкий доступ до рахунків.").supportedFamilies([.systemSmall,.systemMedium]) }
}
struct FinamiPaymentsWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "FinamiPayments", provider: FinamiWidgetProvider()) { FinamiWidgetView(entry:$0,kind:"payments") }.configurationDisplayName("Найближчий платіж").description("Запланована оплата або перехід у календар.").supportedFamilies([.systemSmall,.systemMedium]) }
}
struct FinamiQuickWidget: Widget {
    var body: some WidgetConfiguration { StaticConfiguration(kind: "FinamiQuick", provider: FinamiWidgetProvider()) { FinamiWidgetView(entry:$0,kind:"quick") }.configurationDisplayName("Швидка витрата").description("Відкриває форму нової операції.").supportedFamilies([.systemSmall]) }
}
@main struct FinamiWidgetBundle: WidgetBundle {
    var body: some Widget { FinamiBalanceWidget(); FinamiPaymentsWidget(); FinamiQuickWidget() }
}
