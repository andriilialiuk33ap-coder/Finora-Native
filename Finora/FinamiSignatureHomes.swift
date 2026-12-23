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

/// Flat colours of the approved mockups. Text keeps a contrast of at least 4.5:1 in both modes.
struct FinamiSignaturePalette {
    let background: Color
    let ink: Color
    let muted: Color
    let line: Color
    let track: Color
    // The dock and, in Wallet, the pocket it belongs to.
    let dock: Color
    let dockInk: Color
    let active: Color
    let activeInk: Color

    static func dailyLimit(_ scheme: ColorScheme) -> Self {
        let dark = scheme == .dark
        return Self(background: finamiPaletteColor(dark ? 0x0E1712 : 0xE8EFE9), ink: finamiPaletteColor(dark ? 0xE8EFE9 : 0x13211A),
                    muted: finamiPaletteColor(dark ? 0xA9BBB0 : 0x46584E), line: finamiPaletteColor(dark ? 0x2A3B31 : 0xC6D3CA),
                    track: finamiPaletteColor(dark ? 0x2A3B31 : 0xC6DACC), dock: finamiPaletteColor(dark ? 0x22332A : 0x13211A),
                    dockInk: finamiPaletteColor(0xE8EFE9), active: finamiPaletteColor(0xE8EFE9), activeInk: finamiPaletteColor(0x13211A))
    }
    static func wallet(_ scheme: ColorScheme) -> Self {
        let dark = scheme == .dark
        return Self(background: finamiPaletteColor(dark ? 0x121117 : 0xEFEDF1), ink: finamiPaletteColor(dark ? 0xF3F1F6 : 0x1C1A22),
                    muted: finamiPaletteColor(dark ? 0xBDB8C6 : 0x5A5662), line: finamiPaletteColor(0x5D5867),
                    track: finamiPaletteColor(dark ? 0x24212B : 0xFFFFFF), dock: finamiPaletteColor(dark ? 0x24212B : 0x1C1A22),
                    dockInk: finamiPaletteColor(0xBDB8C6), active: finamiPaletteColor(0xE8B445), activeInk: finamiPaletteColor(0x1C1A22))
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
/// Rounded towards zero, so the allowance is never shown larger than it is.
func finamiWholeMoney(_ minor: Int64) -> String { finamiShortMoney(minor / 100 * 100) }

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

/// Spent part of the budget and a mark for today. Both numbers are also written beside it.
struct FinamiBudgetBar: View {
    let spent: Double
    let elapsed: Double
    let fill: Color
    let track: Color
    let mark: Color
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(track).frame(height: 12)
                Capsule().fill(fill).frame(width: max(0, geometry.size.width * CGFloat(spent)), height: 12)
                Rectangle().fill(mark).frame(width: 2, height: 22).offset(x: max(0, min(geometry.size.width - 2, geometry.size.width * CGFloat(elapsed))))
            }.frame(maxHeight: .infinity)
        }.frame(height: 22).accessibilityHidden(true)
    }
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
/// Everything the navigation bar of the other designs offers.
struct FinamiSignatureMenu: View {
    private enum Page: String, Identifiable {
        case search, accounts, blocks, order
        var id: String { rawValue }
    }
    @EnvironmentObject private var s: Store
    @State private var page: Page?
    /// 2026-12-10 (approved mock-up): a home that can be changed in place opens its edit mode from here;
    /// «Блоки головної» and «Порядок блоків» then live inside that mode.
    var editHome: (() -> Void)? = nil
    var body: some View {
        Menu {
            if let editHome {
                Button { editHome() } label: { Label("Змінити головну", systemImage: "square.grid.2x2") }.accessibilityIdentifier("qa.signature.edit")
            }
            Button { page = .search } label: { Label("Пошук", systemImage: "magnifyingglass") }
            Button { page = .accounts } label: { Label("Видимість рахунків", systemImage: "eye") }
            if editHome == nil {
                Button { page = .blocks } label: { Label("Блоки головної", systemImage: "square.grid.2x2") }
                Button { page = .order } label: { Label("Порядок блоків", systemImage: "arrow.up.arrow.down") }
            }
        } label: {
            Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel("Меню головної").accessibilityIdentifier("qa.signature.menu")
            .sheet(item: $page) { page in
                NavigationStack {
                    Group {
                        switch page {
                        case .search: FinamiGlobalSearch()
                        case .accounts: FinamiAccountVisibilityView()
                        case .blocks: DashboardSettings()
                        case .order: FinamiOrderEditor(target: .dashboard, closeButton: false)
                        }
                    }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Готово") { self.page = nil } } }
                }.environmentObject(s)
            }
    }
}
struct FinamiAttentionLink: View {
    @EnvironmentObject private var s: Store
    let color: Color
    var body: some View {
        let count = s.attentionCount
        if count > 0 {
            NavigationLink { FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                    Text("Потребують уточнення: \(count)").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }.foregroundStyle(color).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("qa.signature.attention")
        }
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

struct FinamiSignatureHome: View {
    @EnvironmentObject private var s: Store
    let design: FinamiDesign
    let items: [DashboardItem]
    /// Retired layouts were removed; a stored retired name shows the nearest Studio home (the same mapping as the
    /// migration at launch), so a failed or skipped migration never leaves the home empty.
    private var shown: FinamiDesign { design.isStudio ? design : (design.replacement ?? .ivoryLedger) }
    var body: some View {
        Group {
            // The new look has its own home; the eight Studio layouts keep theirs until the merge.
            if shown.isLook { FinamiLookHome() } else { FinamiStudioHome(design: shown, items: items) }
        }
        .toolbar(.hidden, for: .navigationBar)
        // Names the back button of the screens opened from here.
        .finamiPage().navigationTitle("Головна")
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("qa.home.design." + shown.rawValue)
    }
}

