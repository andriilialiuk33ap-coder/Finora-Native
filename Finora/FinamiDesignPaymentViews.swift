import SwiftUI
import UIKit

struct FinamiInstallmentDesign: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiMask) private var masked
    var obligation: Obligation
    private func visible(_ amount: Int64) -> String { masked ? "••••" : s.visibleMoney(amount) }
    var body: some View {
        let p = s.db.preferences ?? .init()
        let pro = p.designStyle(for: "installments") == "timelineProgressPro"
        let compact = p.designSize(for: "installments") == "S"
        VStack(alignment: .leading, spacing: compact ? 4 : 9) {
            if let progress = FinamiDesignPolicy.fraction(obligation.paid, obligation.target, masked: s.privateAmounts || masked) {
                HStack(spacing: 10) {
                    if pro && !compact {
                        ZStack {
                            Circle().stroke(Color.secondary.opacity(0.15), lineWidth: 5)
                            Circle().trim(from: 0, to: CGFloat(progress)).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                            Text(progress.formatted(.percent.precision(.fractionLength(0)))).font(.caption2.bold())
                        }.frame(width: 52, height: 52)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: progress).tint(.accentColor)
                        if let schedule = obligation.importedSchedule, !schedule.isEmpty, !compact {
                            let rows = Array(schedule.sorted { $0.date < $1.date }.prefix(24))
                            HStack(spacing: 2) { ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                                let matched = row.amount > 0 && (s.db.paidRecords ?? []).contains { $0.paymentID == obligation.id && $0.amount >= row.amount && Calendar.current.isDate($0.scheduledDate, inSameDayAs: row.date) }
                                Capsule().fill(matched ? Color.green : Color.secondary.opacity(0.25)).frame(height: 5)
                            } }
                            Text(obligation.confirmedSchedule == nil ? "Довідковий графік · підтверджені оплати зеленим" : "Підтверджений графік · оплати зеленим").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !compact {
                LabeledContent(obligation.confirmedSchedule == nil ? "Щомісяця" : "Регулярний внесок (довідково)", value: visible(obligation.monthly)).font(.caption)
                LabeledContent("Наступний платіж", value: visible(obligation.nextCharge)).font(.caption)
            }
            if obligation.remaining > 0 && Calendar.current.startOfDay(for: obligation.due) < Calendar.current.startOfDay(for: Date()) { Text("Прострочено").font(.caption).foregroundStyle(Color.finamiWarning) }
        }
    }
}
struct FinamiUpcomingDesign: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiMask) private var masked
    var item: DashboardItem
    var open: (FinamiPayment) -> Void
    private var p: AppearancePreferences { s.db.preferences ?? .init() }
    private var size: DashboardSize { switch p.componentSizes?["upcoming"] { case "S": return .small; case "M": return .medium; case "L": return .large; default: return item.size } }
    private func amount(_ v: Int64, _ c: String) -> String { masked ? "••••" : s.visibleMoney(v,c) }
    var body: some View {
        let style = p.designStyle(for: "upcoming") ?? "original"
        let count = size == .small || style == "original" ? 1 : max(1, min(10, p.designUpcomingCount ?? 3))
        let all = s.upcomingPayments
        let payments = Array(all.prefix(count))
        VStack(alignment: .leading, spacing: 10) {
            if payments.isEmpty { Text("Немає запланованих платежів").font(.caption).foregroundStyle(.secondary) }
            if style == "bankingPro" && size != .small && p.designShowsUpcoming("month") && p.designShowsUpcoming("amount") {
                ForEach(["UAH", "USD"], id: \.self) { code in LabeledContent("До кінця місяця · " + code, value: s.aggregatesMasked ? "••••" : s.scheduledThisMonth(currency: code).map { amount($0, code) } ?? "Перевір графіки").font(.caption) }
            }
            ForEach(payments) { payment in
                Button { open(payment) } label: {
                    if (style == "original" || (style == "paymentFocus" && payment.id == payments.first?.id)) && p.designUpcomingFields == nil && item.showPaymentNames != false && !(p.designHiddenSubscriptions ?? []).contains(payment.id) { // finami-privacy-allow: hides the name, not an amount
                        FinamiPaymentCard(payment: payment, showRemaining: item.showPaymentRemaining ?? true, showDate: item.showPaymentDate ?? true, showImage: item.showPaymentImage ?? true, dashboardSize: size)
                    } else {
                        HStack(alignment: .center, spacing: 8) {
                            if p.designShowsUpcoming("date") && item.showPaymentDate != false && style == "paymentTimeline" { VStack { Text(payment.date.formatted(.finamiDate.day().locale(Locale(identifier: "uk_UA")))).font(.title3.bold()); Text(payment.date.formatted(.finamiDate.month(.abbreviated).locale(Locale(identifier: "uk_UA")))).font(.caption2) }.frame(minWidth: 38) }
                            else if p.designShowsUpcoming("image") && item.showPaymentImage != false {
                                if let data = s.db.paymentPhotos?[payment.id], let image = FinamiImageCache.shared.image(data) { Image(uiImage: image).resizable().scaledToFill().frame(width: 36,height: 36).clipShape(RoundedRectangle(cornerRadius: 8)) }
                                else { FinamiBrandTile(name: payment.name, icon: payment.subscription ? "repeat" : "creditcard.fill", tint: .indigo, side: 36, paymentStyle: true) }
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                if p.designShowsUpcoming("name") && item.showPaymentNames != false { Text(payment.name).font(.subheadline.bold()) }
                                if p.designShowsUpcoming("kind") { Text(payment.kind).font(.caption) }
                                if p.designShowsUpcoming("date") && style != "paymentTimeline" && item.showPaymentDate != false { Text(payment.date.formatted(FinamiDateText.day)).font(.caption) }
                                if p.designShowsUpcoming("overdue") && payment.overdue { Text("Прострочено").font(.caption2).foregroundStyle(Color.finamiWarning) }
                                if p.designShowsUpcoming("days") && !payment.overdue { Text("Днів: " + String(max(0,Calendar.current.dateComponents([.day],from: Calendar.current.startOfDay(for: Date()),to: Calendar.current.startOfDay(for: payment.date)).day ?? 0))).font(.caption2).foregroundStyle(.secondary) }
                            }
                            Spacer(minLength: 2)
                            if p.designShowsUpcoming("amount") { Text(s.paymentMasked(payment.id) ? "••••" : amount(payment.amount,payment.currency)).font(style == "paymentFocus" && payment.id == payments.first?.id ? .title3.bold() : .subheadline.bold()).monospacedDigit() }
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.padding(style == "paymentFocus" && payment.id == payments.first?.id ? 14 : 8).background(Color.accentColor.opacity(style == "paymentFocus" && payment.id == payments.first?.id ? 0.13 : 0.04), in: RoundedRectangle(cornerRadius: 12))
                    }
                }.buttonStyle(.plain)
            }
            if !all.isEmpty { FinamiAllPaymentsLink(count: all.count, masked: masked) }
        }
    }
}

struct FinamiDesignKeyboard: View {
    @Binding var amount: String
    var haptics: Bool = true
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
            ForEach(["1","2","3","4","5","6","7","8","9",",","0","⌫"], id: \.self) { key in
                Button { if haptics { UISelectionFeedbackGenerator().selectionChanged() }; if key == "⌫" { if !amount.isEmpty { amount.removeLast() } } else if key == "," { if !amount.contains(",") && !amount.contains(".") { amount += amount.isEmpty ? "0," : "," } } else if amount.count < 18 {
                    if let separator = amount.lastIndex(where: { $0 == "," || $0 == "." }),
                       amount.distance(from: separator, to: amount.endIndex) > 2 { return }
                    amount += key
                } } label: {
                    Text(key).font(.title3.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44).background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(.plain)
            }
        }
    }
}
