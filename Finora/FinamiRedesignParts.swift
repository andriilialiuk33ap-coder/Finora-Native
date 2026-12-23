import SwiftUI

// December 2026 redesign (docs/FINAMI-REDESIGN-2026-12-UK.md): shared parts of the eight Studio styles.
// Pure helpers first, then views. Nothing here writes to the database.

/// The elapsed part of a calendar month: «8 з 31 днів». nil for a date the calendar cannot place.
struct FinamiMonthProgress: Equatable {
    let day: Int
    let days: Int
    init?(_ date: Date, calendar: Calendar = .current) {
        guard let range = calendar.range(of: .day, in: .month, for: date), range.count > 0 else { return nil }
        let value = calendar.component(.day, from: date)
        guard value >= 1, value <= range.count else { return nil }
        day = value
        days = range.count
    }
    var fraction: Double { Double(day) / Double(days) }
}

/// Paid and total payments of a contract when its numbers give them exactly; nil instead of a guess.
/// A confirmed bank schedule may have unequal payments, so it never yields a count here.
func finamiPaymentCount(target: Int64, paid: Int64, monthly: Int64, confirmedSchedule: Bool) -> (paid: Int, total: Int)? {
    guard !confirmedSchedule, target > 0, monthly > 0, paid >= 0, paid <= target else { return nil }
    let (whole, rest) = target.quotientAndRemainder(dividingBy: monthly)
    let total = whole + (rest == 0 || (whole > 0 && finamiRoundingTail(rest, monthly: monthly)) ? 0 : 1)
    guard total >= 1, total <= 600 else { return nil }
    // A contract paid in full has every payment done, even when the last one was smaller or it was closed early.
    let done = paid >= target ? total : min(total, paid / monthly)
    return (Int(done), Int(total))
}

enum FinamiPaymentStatus: Equatable {
    case overdue, today, later(Int)
}

/// Compares calendar days, not moments, so a payment due later today is still «Сьогодні».
func finamiPaymentStatus(_ date: Date, now: Date, calendar: Calendar = .current) -> FinamiPaymentStatus {
    let due = calendar.startOfDay(for: date), today = calendar.startOfDay(for: now)
    let days = calendar.dateComponents([.day], from: today, to: due).day ?? 0
    if days < 0 { return .overdue }
    if days == 0 { return .today }
    return .later(days)
}

/// «через 1 день», «через 3 дні», «через 11 днів».
func finamiInDays(_ days: Int) -> String {
    if days == 1 { return "Завтра" }
    let last = days % 10, lastTwo = days % 100
    let word = (last == 1 && lastTwo != 11) ? "день" : ((2...4).contains(last) && !(12...14).contains(lastTwo)) ? "дні" : "днів"
    return "через \(days) \(word)"
}

/// «з 1 платежу», «з 10 платежів».
func finamiPaymentsOf(_ paid: Int, _ total: Int) -> String {
    "\(paid) з \(total) " + (total % 10 == 1 && total % 100 != 11 ? "платежу" : "платежів")
}

@MainActor extension Store {
    /// The count of a contract payment; subscriptions and unknown contracts have none.
    func paymentCount(_ payment: FinamiPayment) -> (paid: Int, total: Int)? {
        guard !payment.subscription, let contract = db.obligations.first(where: { $0.id == payment.id }) else { return nil }
        return finamiPaymentCount(target: contract.target, paid: contract.paid, monthly: contract.monthly, confirmedSchedule: contract.confirmedSchedule != nil)
    }
}

/// Status colours that keep their meaning in every style, with a darker shade on light surfaces.
struct FinamiStatusColors {
    let overdue: Color
    let today: Color
    let overdueFill: Color
    let todayFill: Color
    init(_ scheme: ColorScheme) {
        let dark = scheme == .dark
        overdue = finamiPaletteColor(dark ? 0xFB923C : 0xB45309)
        today = finamiPaletteColor(dark ? 0x60A5FA : 0x1D4ED8)
        overdueFill = finamiPaletteColor(dark ? 0x3A2312 : 0xFDEBD9)
        todayFill = finamiPaletteColor(dark ? 0x14233D : 0xDBE8FB)
    }
}

/// Step 2 · 3c: the date on the left, the count and segments under the name, the amount with a status dot on the right.
/// Masking replaces only the amount: status, dates and the number of payments stay visible.
struct FinamiPaymentStatusRow: View {
    let payment: FinamiPayment
    let count: (paid: Int, total: Int)?
    let masked: Bool
    let palette: FinamiHomePalette
    let accent: Color
    var now = Date()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    private var status: FinamiPaymentStatus { finamiPaymentStatus(payment.date, now: now) }
    private var colors: FinamiStatusColors { FinamiStatusColors(scheme) }
    private var statusText: String {
        switch status {
        case .overdue: return "Прострочено"
        case .today: return "Сьогодні"
        case .later(let days): return finamiInDays(days)
        }
    }
    private var statusColor: Color {
        switch status {
        case .overdue: return colors.overdue
        case .today: return colors.today
        case .later: return palette.muted
        }
    }
    private var subtitle: String {
        if let count { return finamiPaymentsOf(count.paid, count.total) }
        return payment.subscription ? "Підписка" : payment.kind
    }
    private var badge: some View {
        let fill: Color, ink: Color
        switch status {
        case .overdue: fill = colors.overdueFill; ink = colors.overdue
        case .today: fill = colors.todayFill; ink = colors.today
        case .later: fill = palette.fill(1).color; ink = palette.fill(1).ink
        }
        return VStack(spacing: 0) {
            Text(String(Calendar.current.component(.day, from: payment.date))).font(.subheadline.weight(.semibold)).monospacedDigit()
            Text(payment.date.formatted(.finamiDate.month(.abbreviated).locale(Locale(identifier: "uk_UA")))).font(.system(size: 9, weight: .medium))
        }.foregroundStyle(ink).frame(width: 40, height: 40)
            .background(fill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .accessibilityHidden(true)
    }
    @ViewBuilder private var segments: some View {
        if let count, count.total > 0 {
            let paidTint = status == .overdue ? colors.overdue : accent
            if count.total <= 36 {
                HStack(spacing: 2) {
                    ForEach(0..<count.total, id: \.self) { index in
                        Capsule().fill(index < count.paid ? paidTint : palette.track).frame(height: 4)
                    }
                }.accessibilityHidden(true)
            } else {
                GeometryReader { box in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.track)
                        Capsule().fill(paidTint).frame(width: box.size.width * CGFloat(count.paid) / CGFloat(count.total))
                    }
                }.frame(height: 4).accessibilityHidden(true)
            }
        }
    }
    private var amount: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(masked ? "••••" : finamiShortMoney(payment.amount, payment.currency))
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
            HStack(spacing: 4) {
                Circle().fill(statusColor).frame(width: 6, height: 6).accessibilityHidden(true)
                Text(statusText).font(.caption2.weight(.medium)).foregroundStyle(statusColor)
            }
        }
    }
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            badge
            VStack(alignment: .leading, spacing: 3) {
                Text(payment.name).font(.subheadline.weight(.medium)).foregroundStyle(palette.ink).fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.caption).foregroundStyle(palette.muted)
                segments.padding(.top, 2)
            }.frame(maxWidth: .infinity, alignment: .leading)
            amount.layoutPriority(2)
        }.frame(minHeight: 52).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel([payment.name, subtitle, masked ? "сума прихована" : finamiShortMoney(payment.amount, payment.currency), statusText].joined(separator: ", "))
    }
}

/// Step 5 · F: a filter or shortcut capsule under the title. The visible capsule is small, the tap area is 44 pt high.
struct FinamiFilterChip: View {
    let title: String
    var icon = "chevron.right"
    var selected = false
    let palette: FinamiHomePalette
    var body: some View {
        HStack(spacing: 5) {
            Text(title).lineLimit(1)
            Image(systemName: icon).font(.caption2.weight(.bold)).accessibilityHidden(true)
        }.font(.subheadline.weight(.medium))
            .foregroundStyle(selected ? palette.fill(0).ink : palette.ink)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(selected ? palette.fill(0).color : palette.surface, in: Capsule())
            .frame(minHeight: 44).contentShape(Rectangle())
    }
}

/// A thin bar of the elapsed month. It shows days, not money, so it stays when amounts are hidden.
struct FinamiMonthBar: View {
    let fraction: Double
    let fill: Color
    let track: Color
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: box.size.width * CGFloat(min(1, max(0, fraction))))
            }
        }.frame(height: 5).accessibilityHidden(true)
    }
}
