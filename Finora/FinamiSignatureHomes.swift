import Combine
import SwiftUI

// MARK: - Shared parts

/// Root owns the tabs and the quick action sheet. Home screens only ask for them.
struct FinamiShellActions {
    var add: () -> Void = {}
    var selectTab: (Int) -> Void = { _ in }
}
private struct FinamiShellKey: EnvironmentKey { static let defaultValue = FinamiShellActions() }
extension EnvironmentValues {
    var finamiShell: FinamiShellActions {
        get { self[FinamiShellKey.self] }
        set { self[FinamiShellKey.self] = newValue }
    }
}

/// Every custom accent is light enough for black text. The preset accents are dark in light mode and light in dark mode.
func finamiOnAccent(_ preferences: AppearancePreferences?, scheme: ColorScheme) -> Color {
    if finamiDesignAccent(preferences?.designAccent) != nil { return .black }
    return scheme == .dark ? .black : .white
}

/// "842 ₴", and kopiykas only when there are some.
func finamiShortMoney(_ minor: Int64, _ code: String = "UAH") -> String {
    finamiRealMinus((Decimal(minor) / 100).formatted(.currency(code: code).precision(.fractionLength(minor % 100 == 0 ? 0 : 2)).locale(Locale(identifier: "uk_UA"))))
}

@MainActor extension Store {
    func operations(on day: Date) -> [Operation] {
        month(day).filter { Calendar.current.isDate($0.date, inSameDayAs: day) }.sorted { $0.date > $1.date }
    }
    /// Operations with a later date are planned. They are never shown as money already spent.
    func monthSpending(_ now: Date = Date()) -> (actual: Int64, planned: Int64) {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        var actual: Int64 = 0, planned: Int64 = 0
        for operation in month(now) {
            if operation.date < tomorrow { actual += operation.expenseValue } else { planned += operation.expenseValue }
        }
        return (actual, max(0, planned))
    }
    func dailyLimit(_ now: Date = Date()) -> FinamiDailyLimit? {
        let spending = monthSpending(now)
        return FinamiDailyLimit(budget: db.budget, spent: spending.actual, spentToday: totals(operations(on: now), .expense), planned: spending.planned, now: now)
    }
    var attentionCount: Int { savedAttentionCount + capturePending.count }
}

/// The eye of the whole app. If amounts are also hidden somewhere else, it says where instead of doing nothing.
struct FinamiHideAmountsButton: View {
    @EnvironmentObject private var s: Store
    /// For toolbars: the size and style of the other buttons there.
    var compact = false
    @State private var reasons = false
    private func tap() {
        if s.hiddenAmounts.onlyAll { s.changeAppearance { $0.hideAmounts = false } }
        else if s.privateAmounts || s.aggregatesMasked { reasons = true }
        else { s.changeAppearance { $0.hideAmounts = true } }
    }
    @ViewBuilder private var button: some View {
        let hidden = s.privateAmounts || s.aggregatesMasked
        if compact {
            Button(action: tap) { Image(systemName: hidden ? "eye.slash" : "eye") }
        } else {
            Button(action: tap) {
                Image(systemName: hidden ? "eye.slash" : "eye").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
    var body: some View {
        button
            .accessibilityLabel("Приховати або показати суми")
            .accessibilityValue(s.privateAmounts || s.aggregatesMasked ? "Приховано" : "Показано")
            .accessibilityIdentifier("qa.amounts.toggle")
            .finamiHiddenAmounts($reasons)
    }
}
/// Keeps "today" correct after midnight and after the app returns to the screen.
struct FinamiTodayModifier: ViewModifier {
    @Binding var today: Date
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in today = Date() }
            .onChange(of: phase) { value in if value == .active { today = Date() } }
    }
}

/// The Home tab. The screen draws its own header, so the bar is hidden.
struct FinamiHomeScreen: View {
    @EnvironmentObject private var s: Store
    var body: some View {
        FinamiLookHome()
            .finamiUnderClock().toolbar(.hidden, for: .navigationBar)
            // Names the back button of the screens opened from here.
            .finamiPage().navigationTitle("Головна")
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("qa.home.design." + FinamiDesign.shown(s.db.preferences?.design).rawValue)
    }
}
