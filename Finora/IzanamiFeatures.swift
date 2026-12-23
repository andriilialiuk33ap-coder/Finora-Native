import SwiftUI
import UserNotifications

struct AppearancePreferences: Codable {
    var theme = "Crimson"
    var mode = "system"
    var font = "default"
    var largeIcons = true
    var glow = true
    var colorfulDashboard: Bool? = nil
    var design: String? = nil
    var cardTemplate: String? = nil
    var hideAmounts: Bool? = nil
    var showIncome: Bool? = nil
    var showExpenses: Bool? = nil
    var noCharts: Bool? = nil
    var accountsLayout: String? = nil
    var accountsMode: String? = nil
    var accountsShowHidden: Bool? = nil
    var accountsShowLimit: Bool? = nil
    var accountsShowUsed: Bool? = nil
    var accountsShowAvailable: Bool? = nil
    var homeTitle: String? = nil
    var voiceHideHint: Bool? = nil
    var homeAccountLayout: String? = nil
    var homeAccountRight: String? = nil
    var homeAccountFields: [String]? = nil
    /// FinamiCardFace raw value for every account without its own; nil is the compact row.
    var accountCardFace: String? = nil
    var operationsFilter: String? = nil
    var operationsSort: String? = nil
    var reportsShowChart: Bool? = nil
    /// Expense and income cards with change, three figures and spending by day; shown unless switched off.
    var reportsShowOverview: Bool? = nil
    /// Income by category; off unless switched on.
    var reportsShowIncomeSources: Bool? = nil
    var reportsShowMonths: Bool? = nil
    var reportsShowCategories: Bool? = nil
    var reportsHiddenSections: [String]? = nil
    var menuCompact: Bool? = nil
    var accountsHideOwn: Bool? = nil
    var accountsHideCredit: Bool? = nil
    var reportsPeriod: String? = nil
    var reportsAccount: String? = nil
    var reportsShowIncome: Bool? = nil
    var reportsShowIncoming: Bool? = nil
    var reportsCompareElapsed: Bool? = nil
    var reportsShowComparison: Bool? = nil
    var reportsShowAccounts: Bool? = nil
    var reportsShowReview: Bool? = nil
    var reportsCategoryLimit: Int? = nil
    // Missing account key preserves the original detailed report. Empty array hides every row.
    var reportsAccountFields: [String: [String]]? = nil
    var modernAccountGrid: Bool? = nil
    var modernCompactSpacing: Bool? = nil
    var modernPaymentIcons: String? = nil
    var modernPaymentTotal: Bool? = nil
    var modernPaymentMonthly: Bool? = nil
    var modernPaymentRemaining: Bool? = nil
    var designLayout: String? = nil
    var designDashboard: String? = nil
    var simpleHome: Bool? = nil
    var qualityQuickActions: Bool? = nil
    var designAccent: String? = nil
    var designRadius: Int? = nil
    var designLowEffects: Bool? = nil
    var designPresets: [String: [String: String]]? = nil
    var dashboardLayoutPresets: [String: Data]? = nil
    var collapsedDashboard: [String]? = nil
    var hideEmptyDashboard: Bool? = nil
    var collapsedMenu: [String]? = nil
    var collapsedReports: [String]? = nil
    // Optional, additive Design 3.0 preferences. Legacy backups decode unchanged.
    var componentStyles: [String: String]? = nil
    var componentSizes: [String: String]? = nil
    var individualCardStyles: [String: String]? = nil
    var collapsedInstallments: [String]? = nil
    var collapsedSubscriptions: [String]? = nil
    var designUpcomingCount: Int? = nil
    var designUpcomingFields: [String]? = nil
    var designSubscriptionIcons: [String: String]? = nil
    var designSubscriptionColors: [String: String]? = nil
    var designHiddenSubscriptions: [String]? = nil
    var designCalendarListCollapsed: Bool? = nil
    var designReportCharts: [String: String]? = nil
    var designEditorKeyboard: Bool? = nil
    var designEditorHaptics: Bool? = nil
    var designEditorConfirm: Bool? = nil
    var designEditorLastAccountEnabled: Bool? = nil
    var designEditorLastAccount: String? = nil
    var designEditorFavorites: [String]? = nil
    var designReportOrder: [String]? = nil
    var designReportBlockStyles: [String: String]? = nil
    /// 2026-12-10: what the main figure of a Studio home shows (`FinamiHeroFigure`). nil = «Власні кошти сьогодні».
    var homeHeroFigure: String? = nil
    // 2026-12-20: the new look keeps its own choices, so the older looks and their home stay as they were.
    // FinamiLookCore.swift is the only place that gives these values a meaning. nil = the usual state.
    var lookHomeBlocks: [String]? = nil
    var lookHomeCompact: [String]? = nil
    var lookBalance: String? = nil
    var lookBackground: String? = nil
    var lookMenuPins: [String]? = nil
    var lookMenuHidden: [String]? = nil
    var lookMenuToggled: [String]? = nil
}
/// 2026-12-10 (owner's request): the main figure at the top of a Studio home can be replaced or left out.
/// Display only: every choice reads the same ledger and follows its own block's privacy.
enum FinamiHeroFigure: String, CaseIterable, Identifiable {
    case ownFunds, monthExpense, budgetToday, forecast, hidden
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ownFunds: return "Власні кошти сьогодні"
        case .monthExpense: return "Витрати за місяць"
        case .budgetToday: return "Доступно сьогодні за бюджетом"
        case .forecast: return "Прогноз на кінець місяця"
        case .hidden: return "Без головного числа"
        }
    }
    /// An unknown stored value reads as the default, so a newer backup never empties the top of the page.
    static func stored(_ raw: String?) -> FinamiHeroFigure { raw.flatMap(FinamiHeroFigure.init(rawValue:)) ?? .ownFunds }
}
struct IzanamiTheme: Identifiable {
    var id: String { name }
    let name: String
    let color: Color
    static let all: [Self] = [
        .init(name: "Crimson", color: .init(red: 0.85, green: 0.12, blue: 0.25)),
        .init(name: "Sharingan", color: .red), .init(name: "Emerald", color: .green),
        .init(name: "Midnight", color: .indigo), .init(name: "Sakura", color: .pink),
        .init(name: "AMOLED", color: .gray), .init(name: "Gold", color: .orange),
        .init(name: "Arctic", color: .cyan), .init(name: "Ocean", color: .teal),
        .init(name: "Royal Purple", color: .purple), .init(name: "Light", color: .blue),
        .init(name: "Cyberpunk", color: .yellow)
    ]
}
struct IzanamiShell: View {
    @EnvironmentObject var s: Store
    var p: AppearancePreferences { s.db.preferences ?? .init() }
    var preset: FinamiDesign { FinamiDesign(rawValue: p.design ?? "Dark Classic") ?? .darkClassic }
    var accent: Color { finamiResolvedAccent(p) }
    var scheme: ColorScheme? { preset.appliedScheme(mode: p.mode) }
    var design: Font.Design { p.font == "rounded" ? .rounded : p.font == "serif" ? .serif : p.font == "monospaced" ? .monospaced : p.font == "preset" ? preset.font : .default }
    var body: some View {
        Root(navigationAccent: accent).tint(finamiAccentText(p)).environment(\.finamiTheme, FinamiTheme.of(p)).preferredColorScheme(scheme).environment(\.font, .system(.body, design: design)).modifier(FinamiFontChoice(design: design)).environment(\.locale, Locale(identifier:"uk_UA"))
    }
}
private struct FinamiFontChoice: ViewModifier {
    let design: Font.Design
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16.4, *) { content.fontDesign(design) } else { content }
    }
}
struct IzanamiLabel: View {
    @EnvironmentObject var s: Store
    var title: String; var icon: String; var color: Color
    var body: some View {
        let p = s.db.preferences ?? .init()
        let tint = (p.colorfulDashboard ?? true) ? color : (IzanamiTheme.all.first(where: { $0.name == p.theme })?.color ?? finoraAccent)
        HStack(spacing: 12) {
            FinamiIconTile(icon: icon, tint: tint, side: p.menuCompact == true ? 36 : 48)
            Text(title).font(.body).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
        }.frame(minHeight: 46, alignment: .leading).padding(.vertical, 2)
    }
}
struct AppearanceView: View {
    @EnvironmentObject var s: Store
    @State private var studioChosen: FinamiDesign?
    @State private var studioPro = false
    @State private var studioInitialized = false
    @State private var studioUndo: FinamiDesignUndo?

    func binding<T>(_ key: WritableKeyPath<AppearancePreferences,T>) -> Binding<T> {
        Binding(get: { (s.db.preferences ?? .init())[keyPath: key] }, set: { value in
            s.changeAppearance { p in p[keyPath: key] = value }
        })
    }

    private func initializeStudioIfNeeded() {
        guard !studioInitialized else { return }
        studioInitialized = true
        studioPro = s.db.preferences?.designDashboard == "analytics"
    }

    var body: some View {
        FinamiForm {
            Section {
                // 2026-12-20: the new look has its own page: Claude's skins, then ChatGPT's (2026-12-21).
                NavigationLink { FinamiLookGallery() } label: {
                    LabeledContent("Новий дизайн", value: "Claude · ChatGPT")
                }.accessibilityIdentifier("qa.design.newLook")
            }
            Section {
                // P3: the family cards draw their own surface, so the form row stays clear.
                FinamiDesignGallery(chosen: $studioChosen, pro: $studioPro)
                    .listRowBackground(Color.clear)
            }
            Section("Кольорові стилі") {
                FinamiAccentPicker()
            }
            Section("Додатково") {
                NavigationLink("Розширені параметри та мої пресети") { FinamiDesignLab() }
                NavigationLink("Приватність сум") { FinamiHiddenAmountsView() }
            }

            Section("Інтерфейс") {
                Button("Відновити вигляд за макетом") { s.changeAppearance { $0.applyStudioBlueprint(FinamiDesignPolicy.currentDesign($0.design)) } }
                    .accessibilityIdentifier("qa.design.resetAppearance")
                Text("Відновлює кольори, шрифт, тему, картки й відступи. Приховування сум, блоки та фінансові дані не змінюються.").font(.caption).foregroundStyle(.secondary)
                FinamiAppearancePicker(kind: .template)
                FinamiAppearancePicker(kind: .mode)
                FinamiAppearancePicker(kind: .font)
                Toggle("Великі іконки", isOn: binding(\.largeIcons))
                Toggle("Яскраве підсвічування", isOn: binding(\.glow))
                Toggle("Кольорові акценти", isOn: Binding(get:{s.db.preferences?.colorfulDashboard ?? true},set:{binding(\.colorfulDashboard).wrappedValue=$0}))
            }


        }
        .accessibilityIdentifier("qa.design.settings")
        .scrollContentBackground(.hidden)
        .background(finamiScreenBackground(s.db.preferences))
        .safeAreaInset(edge: .bottom, spacing: 0) { FinamiDesignApplyBar(chosen: $studioChosen, pro: $studioPro, undo: $studioUndo) }
        .finamiPage().navigationTitle("Finami Design")
        .onAppear { initializeStudioIfNeeded() }
    }
}

enum OperationSort: String, CaseIterable {
    case newest = "Спочатку нові", oldest = "Спочатку старі", largest = "Сума ↓", smallest = "Сума ↑", category = "Категорія А–Я", name = "Назва А–Я"
    func orders(_ a: Operation, _ b: Operation) -> Bool {
        switch self {
        case .newest: return a.date > b.date
        case .oldest: return a.date < b.date
        case .largest: return a.amount == b.amount ? a.date > b.date : a.amount > b.amount
        case .smallest: return a.amount == b.amount ? a.date > b.date : a.amount < b.amount
        case .category: return a.category.localizedCompare(b.category) == .orderedAscending
        case .name: return a.note.localizedCompare(b.note) == .orderedAscending
        }
    }
}
func ruleKey(_ note: String, kind: Kind) -> String { kind.rawValue + ":" + note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
@MainActor extension Store {
    func allowedCategories(_ kind: Kind) -> [String] { finamiAllowedCategories(kind, database: db) }
    func categoryGuess(_ note: String, kind: Kind) -> FinamiCategoryHistory.Guess? {
        guard kind == .expense || kind == .income else { return nil }
        return categoryHistory.guess(note, kind: kind, allowed: allowedCategories(kind))
    }
    func smartCategory(_ note: String, kind: Kind) -> String {
        finamiSmartCategory(note, kind: kind, database: db, rules: merchantRuleIndex, history: { categoryHistory })
    }
    /// Explains a category that comes from the journal. nil when a rule or a known shop decided.
    func categoryReason(_ note: String, kind: Kind) -> String? {
        guard suggestedCategory(note, kind: kind, database: db, rules: merchantRuleIndex) == "Без категорії", let guess = categoryGuess(note, kind: kind) else { return nil }
        return (guess.sameMerchant ? "Цей магазин" : "Ця мережа") + " у твоєму журналі: \(guess.matches) із \(guess.total) операцій"
    }
}

enum DashboardKind: String, Codable, CaseIterable, Identifiable {
    case balance, cashflow, categories, recent, accounts, budget, obligations, subscriptions, reminders, forecast, uncategorized, goals, debt, installments, recurring, statistics, fees, savings, ownFunds, creditDebt, availableCredit, review, creditLimit, creditPortfolio, allAvailable, monthlyPayments, paymentCalendar, attention
    var id: String { rawValue }
    var title: String {
        switch self {
        case .balance: return "Загальний баланс"
        case .cashflow: return "Доходи та витрати"
        case .categories: return "Категорії витрат"
        case .recent: return "Останні операції"
        case .accounts: return "Рахунки"
        case .budget: return "Бюджет"
        case .obligations: return "Найближчі платежі"
        case .subscriptions: return "Підписки"
        case .reminders: return "Нагадування"
        case .forecast: return "Фінансовий прогноз"
        case .uncategorized: return "Без категорії"
        case .goals: return "Цілі"
        case .debt: return "Борги"
        case .installments: return "Розстрочки"
        case .recurring: return "Регулярні платежі"
        case .statistics: return "Статистика місяця"
        case .fees: return "Банківські комісії"
        case .savings: return "Частка заощаджень"
        case .ownFunds: return "Власні кошти"
        case .creditDebt: return "Борг за рахунками"
        case .availableCredit: return "Доступно кредиту"
        case .review: return "Потребують уточнення"
        case .creditLimit: return "Загальний кредитний ліміт"
        case .creditPortfolio: return "Кредитні кошти"
        case .allAvailable: return "Власні + доступний кредит"
        case .monthlyPayments: return "Платежі до кінця місяця"
        case .paymentCalendar: return "Календар платежів"
        case .attention: return "Потребує уваги"
        }
    }
    var icon: String {
        switch self {
        case .balance,.accounts: return "wallet.pass.fill"
        case .cashflow: return "arrow.left.arrow.right"
        case .categories,.statistics: return "chart.pie.fill"
        case .recent: return "clock.arrow.circlepath"
        case .budget,.goals: return "target"
        case .obligations,.recurring: return "calendar.badge.clock"
        case .subscriptions: return "repeat"
        case .reminders: return "bell.badge.fill"
        case .forecast,.savings: return "chart.line.uptrend.xyaxis"
        case .uncategorized: return "tray.fill"
        case .debt,.installments,.fees,.creditDebt: return "creditcard.fill"
        case .ownFunds: return "banknote.fill"
        case .availableCredit: return "building.columns.fill"
        case .review: return "exclamationmark.bubble.fill"
        case .creditLimit,.creditPortfolio: return "creditcard.fill"
        case .allAvailable: return "wallet.pass.fill"
        case .monthlyPayments,.paymentCalendar: return "calendar"
        case .attention: return "exclamationmark.circle.fill"
        }
    }
}
extension DashboardKind {
    var tileColor: Color {
        switch self {
        case .balance: return .red
        case .ownFunds,.savings,.goals: return .green
        case .creditDebt,.fees,.debt,.review,.attention: return .orange
        case .accounts,.availableCredit,.creditLimit,.creditPortfolio,.allAvailable: return .blue
        case .subscriptions,.categories: return .purple
        case .obligations,.reminders,.recurring,.monthlyPayments,.paymentCalendar: return .cyan
        case .forecast,.statistics: return .teal
        case .cashflow,.budget: return .indigo
        case .recent,.uncategorized,.installments: return .pink
        }
    }
}
enum DashboardSize: String, Codable, CaseIterable { case small = "Компактний", medium = "Середній", large = "Великий" }
struct DashboardItem: Codable, Identifiable {
    var id: String { kind.rawValue }
    var kind: DashboardKind; var enabled: Bool; var size: DashboardSize
    var template: String? = nil
    var accentName: String? = nil
    var categorySelection: [String]? = nil
    var categoryCount: Int? = nil
    var showLimit: Bool? = nil
    var showUsed: Bool? = nil
    var showAvailable: Bool? = nil
    var showPaymentRemaining: Bool? = nil
    var showPaymentDate: Bool? = nil
    var showPaymentImage: Bool? = nil
    var showPaymentTotal: Bool? = nil
    var showPaymentNames: Bool? = nil
    var hideAmounts: Bool? = nil
    static var defaults: [Self] { DashboardKind.allCases.map { k in
        .init(kind: k, enabled: [.ownFunds,.categories,.obligations,.recent,.attention].contains(k), size: [.balance,.ownFunds,.categories,.obligations,.creditPortfolio,.recent].contains(k) ? .large : .medium)
    } }
    static func resolved(_ id: String, in stored: [Self]?) -> Self? {
        if let item = stored?.first(where: { $0.id == id }) { return item }
        guard var item = defaults.first(where: { $0.id == id }) else { return nil }
        // A block missing from a stored list is new to it and starts off, except «Потребує уваги»,
        // which replaced the «Швидкі дії на головній» switch that was on by default (2026-12-09).
        if stored != nil { item.enabled = item.kind == .attention }
        return item
    }
    static func merged(_ stored: [Self]?) -> [Self] {
        guard let stored else { return defaults }
        var seen=Set<String>()
        let clean=stored.filter{seen.insert($0.id).inserted}
        return clean + defaults.filter{!seen.contains($0.id)}.map { var x=$0;x.enabled = x.kind == .attention;return x }
    }
}
extension DashboardItem {
    /// 2026-12-10 (owner's request): blocks the Studio homes neither draw nor offer. The kind and its stored settings
    /// stay readable for migration and the legacy QA fixtures; only the Studio pages leave them out.
    static let retiredOnStudio: Set<DashboardKind> = [.balance]
    /// From ChatGPT's stage 2 (block order on the earlier homes, 2026-12-21 merge): the blocks a customized Studio home
    /// draws, in the order the editor saved, each once, never a hidden, collapsed or retired one.
    static func studioOrder(_ items: [Self], collapsed: Set<String>) -> [Self] {
        var seen = Set<String>()
        return items.filter {
            seen.insert($0.id).inserted && $0.enabled && !collapsed.contains($0.id)
                && !retiredOnStudio.contains($0.kind)
        }
    }
    /// The neobank combines budget, operation count and forecast in one card.
    /// Use its first visible component; with neither, retain the monthly summary.
    static func studioFactsAnchor(_ visible: [Self], focused: Bool) -> DashboardKind? {
        visible.first { $0.kind == .budget || ($0.kind == .forecast && !focused) }?.kind
            ?? visible.first { $0.kind == .cashflow }?.kind
    }
    /// Pure: the enabled blocks a Studio home hands to the shared block view — those it does not draw itself (or whose
    /// payment options it does not draw), never a collapsed or retired one. Order is kept.
    static func studioOthers(_ items: [Self], collapsed: Set<String>, drawnByStudio: Set<DashboardKind>, customized: (Self) -> Bool) -> [Self] {
        items.filter { item in
            item.enabled && !collapsed.contains(item.id) && !retiredOnStudio.contains(item.kind)
                && (!drawnByStudio.contains(item.kind) || customized(item))
        }
    }
    /// Pure: puts the shown blocks in `newOrder` within the places they hold in `all`; every other block keeps its place.
    /// A `newOrder` that is not a permutation of `shown` leaves `all` unchanged.
    static func reordering(_ all: [Self], shown: [String], to newOrder: [String]) -> [Self] {
        guard shown.count == newOrder.count, Set(shown) == Set(newOrder), Set(shown).count == shown.count else { return all }
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard shown.allSatisfy({ byID[$0] != nil }) else { return all }
        let places = Set(shown)
        var next = newOrder.makeIterator()
        return all.map { item in
            guard places.contains(item.id), let id = next.next(), let moved = byID[id] else { return item }
            return moved
        }
    }
}
/// 2026-12-20: home blocks are a display setting, so a block this version does not know never blocks the financial data.
/// A newer version, or a branch with its own blocks, can write a kind or a size that is unknown here. An unknown or damaged
/// entry is left out; a known block with an unreadable option keeps its switch, and amounts it may have hidden stay hidden.
private struct FinamiStoredBlock: Decodable {
    let item: DashboardItem?
    private enum Key: String, CodingKey { case kind, enabled, size, hideAmounts }
    init(from decoder: Decoder) throws {
        if let whole = try? DashboardItem(from: decoder) { item = whole; return }
        guard let values = try? decoder.container(keyedBy: Key.self), let kind = try? values.decode(DashboardKind.self, forKey: .kind) else { item = nil; return }
        var known = DashboardItem(kind: kind, enabled: (try? values.decode(Bool.self, forKey: .enabled)) ?? false,
                                  size: (try? values.decode(DashboardSize.self, forKey: .size)) ?? .medium)
        do { known.hideAmounts = try values.decodeIfPresent(Bool.self, forKey: .hideAmounts) } catch { known.hideAmounts = true }
        item = known
    }
}
extension KeyedDecodingContainer {
    /// `Database` reads its home blocks through this overload: for this type the compiler prefers it to the generic method.
    func decodeIfPresent(_ type: [DashboardItem].Type, forKey key: Key) throws -> [DashboardItem]? {
        (try? decode([FinamiStoredBlock].self, forKey: key))?.compactMap(\.item)
    }
}
struct DashboardSettings: View {
    @EnvironmentObject var s: Store
    private var studio: Bool { finamiStudioHomeShown(s.db.preferences) }
    var items: [DashboardItem] { DashboardItem.merged(s.db.dashboard).filter { !studio || !DashboardItem.retiredOnStudio.contains($0.kind) } }
    func modify(_ id: String, _ action: (inout DashboardItem)->Void) { s.change { d in var all = DashboardItem.merged(d.dashboard); if let i = all.firstIndex(where: { $0.id == id }) { action(&all[i]) }; d.dashboard = all } }
    /// 2026-12-10: the Studio homes hide a collapsed block, so its switch reads off there; switching it on clears the
    /// collapsed mark in the same write. The legacy homes still draw a collapsed block as a row and keep the plain switch.
    private func shown(_ id: String) -> Bool {
        guard let item = items.first(where: { $0.id == id }) else { return false }
        return item.enabled && !(studio && (s.db.preferences?.collapsedDashboard ?? []).contains(id))
    }
    private func setShown(_ id: String, _ value: Bool) { s.setDashboardBlock(id, shown: value, clearCollapsed: studio && value) }
    var body: some View {
        FinamiList {
            // 2026-12-09: the simplified home and the saved home configurations were removed at the owner's request.
            // Stored values (simpleHome, dashboardLayoutPresets) stay readable and are ignored.
            NavigationLink("Змінити порядок видимих блоків") { FinamiOrderEditor(target: .dashboard, closeButton: false) }
            Section("Увімкни потрібні блоки. Через «Редагувати» перетягни їх у новий порядок. Компактні блоки займають менше місця; рахунки, баланси та платежі залишаються на всю ширину для читабельності.") {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: Binding(get: { shown(item.id) }, set: { v in setShown(item.id, v) })) { Label(item.kind.title, systemImage: item.kind.icon) }
                        if item.enabled {
                            NavigationLink("Оформлення та показники") { FinamiBlockSettings(id:item.id) }
                            Picker("Розмір", selection: Binding(get: { let size = items.first(where: { $0.id == item.id })?.size ?? .medium; return studio && item.kind == .ownFunds && size == .small ? .medium : size }, set: { v in modify(item.id) { $0.size = v } })) { ForEach(DashboardSize.allCases.filter { !(studio && item.kind == .ownFunds && $0 == .small) }, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).accessibilityIdentifier("qa.dashboard.size." + item.id)
                            if studio && item.kind == .ownFunds {
                                Picker("Головне число", selection: Binding(get: { FinamiHeroFigure.stored(s.db.preferences?.homeHeroFigure) }, set: { s.setHomeHeroFigure($0) })) {
                                    ForEach(FinamiHeroFigure.allCases) { Text($0.title).tag($0) }
                                }.accessibilityIdentifier("qa.dashboard.hero")
                            }
                        }
                    }
                }.onMove { from, to in
                    // The list may leave retired blocks out, so the offsets reorder the shown blocks
                    // within the places they hold in the whole stored list.
                    let visible = items.map(\.id)
                    var reordered = visible
                    reordered.move(fromOffsets: from, toOffset: to)
                    s.change { d in d.dashboard = DashboardItem.reordering(DashboardItem.merged(d.dashboard), shown: visible, to: reordered) }
                }
            }
            Button("Блоки за замовчуванням") { s.change { $0.dashboard = DashboardItem.defaults } }
        }.finamiPage().navigationTitle("Блоки головної").toolbar { EditButton() }
    }
}
/// True when the home is one of the Studio homes (a stored retired name opens the nearest Studio home too).
func finamiStudioHomeShown(_ preferences: AppearancePreferences?) -> Bool {
    FinamiDesign(rawValue: preferences?.design ?? "")?.hasOwnHome == true
}
extension Store {
    /// 2026-12-10: the choice of the main figure; the default is stored as nil, as before the choice existed.
    func setHomeHeroFigure(_ figure: FinamiHeroFigure) { changeAppearance { $0.homeHeroFigure = figure == .ownFunds ? nil : figure.rawValue } }
    /// One write that switches a home block on or off. Switching it on can also clear its collapsed mark, which the
    /// Studio homes treat as hidden. Used by «Блоки головної» and by the minus and plus of «Змінити головну».
    func setDashboardBlock(_ id: String, shown: Bool, clearCollapsed: Bool) {
        change { d in
            var all = DashboardItem.merged(d.dashboard)
            if let i = all.firstIndex(where: { $0.id == id }) { all[i].enabled = shown }
            d.dashboard = all
            if clearCollapsed, let ids = d.preferences?.collapsedDashboard, ids.contains(id) {
                var preferences = d.preferences ?? .init()
                preferences.collapsedDashboard = ids.filter { $0 != id }
                d.preferences = preferences
            }
        }
    }
}
extension Database {
    /// 2026-12-09: the card «Потребує уваги» became the block `.attention`, and the «Швидкі дії на головній» switch was removed.
    /// Someone who had switched it off keeps the card hidden. Runs once at load, before anything is shown; nothing is written
    /// until the next ordinary save.
    mutating func adoptAttentionBlock() {
        guard preferences?.qualityQuickActions == false, dashboard?.contains(where: { $0.kind == .attention }) != true else { return }
        var blocks = DashboardItem.merged(dashboard)
        guard let index = blocks.firstIndex(where: { $0.kind == .attention }) else { return }
        blocks[index].enabled = false
        dashboard = blocks
    }
}
struct ForecastPreferences: Codable, Equatable { var expected: Int64 = 0; var planned: Int64 = 0; var reserve: Int64 = 0; var days: Int = 30; var daily: Int64? = nil; var incomeDate: Date? = nil; var includeSchedule: Bool? = nil; var incomes: [FinamiExpectedIncome]? = nil; var weekend: Int64? = nil; var spendingFromHistory: Bool? = nil; var otherIncomes: [String]? = nil }
enum ReminderRepeat: String, Codable, CaseIterable { case once = "Один раз", daily = "Щодня", weekly = "Щотижня", monthly = "Щомісяця", yearly = "Щороку" }
struct PersonalReminder: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var title = ""; var date = Date(); var linkedID: String? = nil; var enabled = true; var recurrence: ReminderRepeat = .once; var hideDetails = false
    static func requestID(_ id: String) -> String { "izanami.reminder." + id }
    var requestID: String { Self.requestID(id) }
}
enum SubscriptionPeriod: String, Codable, CaseIterable { case week = "Тиждень", month = "Місяць", year = "Рік"; var component: Calendar.Component { self == .week ? .day : self == .month ? .month : .year }; var step: Int { self == .week ? 7 : 1 } }
struct SubscriptionPayment: Codable, Identifiable, Equatable { var id = UUID().uuidString; var date: Date; var amount: Int64; var currency: String; var through: Date }
struct SubscriptionRecord: Codable, Identifiable, Equatable {
    var id = UUID().uuidString; var name = ""; var amount: Int64 = 0; var currency = "UAH"; var period: SubscriptionPeriod = .month; var next = Date(); var active = true; var automatic = false; var notes = ""; var payments: [SubscriptionPayment] = []
    // Agreed billing day (29...31) while a shorter month shows an earlier date. nil = the day of next.
    var billingDay: Int? = nil
}
// MARK: 2026-12-10 · home redesign (approved mock-up): pure display helpers, no state.
extension SubscriptionRecord {
    /// The monthly sum of the active subscriptions in minor units, or nil when it cannot be shown honestly:
    /// a currency other than UAH, a hidden subscription (its price would follow from the total), a negative price or an overflow.
    /// A weekly price counts 52 weeks a year and a yearly one a twelfth, rounded to the nearest kopiyka.
    static func monthlyUAH(_ records: [SubscriptionRecord], hidden: Set<String>) -> Int64? {
        let active = records.filter(\.active)
        guard !active.isEmpty else { return 0 }
        var total: Int64 = 0
        for record in active {
            guard record.currency == "UAH", !hidden.contains(record.id), record.amount >= 0 else { return nil }
            let monthly: Int64
            switch record.period {
            case .month: monthly = record.amount
            // Rounded to the nearest kopiyka without adding first, so the largest valid amount cannot overflow.
            case .year: monthly = record.amount / 12 + (record.amount % 12 >= 6 ? 1 : 0)
            case .week:
                let weeks = record.amount.multipliedReportingOverflow(by: 52)
                guard !weeks.overflow else { return nil }
                monthly = weeks.partialValue / 12 + (weeks.partialValue % 12 >= 6 ? 1 : 0)
            }
            let (sum, overflow) = total.addingReportingOverflow(monthly)
            guard !overflow else { return nil }
            total = sum
        }
        return total
    }
}
/// «сьогодні», «завтра», «через 3 дні», «через 22 дні», «через 5 днів»; a past date is «прострочено».
func finamiDaysUntilText(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    if days < 0 { return "прострочено" }
    if days == 0 { return "сьогодні" }
    if days == 1 { return "завтра" }
    let tens = days % 100, ones = days % 10
    let word = ones == 1 && tens != 11 ? "день" : (2...4).contains(ones) && !(12...14).contains(tens) ? "дні" : "днів"
    return "через \(days) \(word)"
}
/// The leading emoji of a category name such as «🍽️ Ресторани», or nil.
func finamiLeadingEmoji(_ text: String) -> String? {
    guard let first = text.trimmingCharacters(in: .whitespaces).first,
          let scalar = first.unicodeScalars.first,
          scalar.properties.isEmojiPresentation || (scalar.properties.isEmoji && scalar.value > 0x238C) else { return nil }
    return String(first)
}
/// «🛒 Продукти» as its icon and its name, so a row shows one icon. A name of an icon alone stays a name.
func finamiCategoryParts(_ category: String) -> (emoji: String?, name: String) {
    let whole = category.trimmingCharacters(in: .whitespaces)
    guard let emoji = finamiLeadingEmoji(whole) else { return (nil, whole) }
    let name = whole.dropFirst(emoji.count).trimmingCharacters(in: .whitespaces)
    return name.isEmpty ? (nil, whole) : (emoji, name)
}
/// The SF Symbol of an expense category by its words, or nil. Apostrophes are compared in one form (’ ʼ ' `).
func finamiCategorySymbol(_ category: String) -> String? {
    var name = category.lowercased()
    for mark in ["ʼ", "'", "`", "‘"] { name = name.replacingOccurrences(of: mark, with: "’") }
    if name.contains("без категор") { return "questionmark" }
    let icons: [(String, String)] = [
        ("продукт", "cart"), ("супермаркет", "cart"), ("дискаунт", "cart"), ("кава", "cup.and.saucer"), ("кафе", "cup.and.saucer"),
        ("ресторан", "fork.knife"), ("харч", "fork.knife"), ("їжа", "fork.knife"), ("доставк", "takeoutbag.and.cup.and.straw"),
        ("алкогол", "wineglass"), ("тютюн", "smoke"), ("транспорт", "bus"), ("таксі", "car"), ("пальн", "fuelpump"), ("авто", "car"),
        ("парков", "parkingsign"), ("здоров", "cross.case"), ("аптек", "pills"), ("лік", "pills"), ("спорт", "figure.run"),
        ("краса", "sparkles"), ("одяг", "tshirt"), ("взутт", "shoeprint.fill"), ("житл", "house"), ("оренд", "house"), ("комунал", "house"),
        ("підпис", "repeat"), ("покуп", "bag"), ("маркетплейс", "shippingbox"), ("зв’яз", "iphone"), ("мобіл", "iphone"), ("інтернет", "wifi"),
        ("телеком", "iphone"), ("техні", "desktopcomputer"), ("електрон", "desktopcomputer"), ("подорож", "airplane"), ("готел", "bed.double"),
        ("подар", "gift"), ("освіт", "book"), ("книг", "book"), ("розваг", "gamecontroller"), ("кіно", "film"), ("ігри", "gamecontroller"),
        ("тварин", "pawprint"), ("діт", "figure.and.child.holdinghands"), ("комісі", "building.columns"), ("банк", "building.columns"),
        ("кредит", "creditcard"), ("благод", "heart"), ("донат", "heart"), ("податк", "doc.text"), ("страхув", "shield")
    ]
    return icons.first(where: { name.contains($0.0) })?.1
}
/// The first letter of a name for a tile without a logo, and a stable colour slot (the same name, the same colour, on every launch).
func finamiNameInitial(_ name: String) -> String {
    let letters = name.unicodeScalars.filter { CharacterSet.letters.contains($0) }
    return letters.first.map { String(Character($0)).uppercased() } ?? "•"
}
func finamiStableSlot(_ name: String, count: Int) -> Int {
    guard count > 0 else { return 0 }
    var sum = 0
    for scalar in name.lowercased().unicodeScalars { sum = (sum &* 31 &+ Int(scalar.value)) % 1_000_003 }
    return sum % count
}
func currencyMoney(_ amount: Int64, _ currency: String) -> String { finamiRealMinus((Decimal(amount)/100).formatted(.currency(code: currency).locale(Locale(identifier:"uk_UA")))) }
extension URL {
    var resourceValuesDate: Date? { (try? resourceValues(forKeys: [.creationDateKey]))?.creationDate }
}
struct SnapshotView: View {
    @EnvironmentObject var s: Store
    @State private var selected: URL?; @State private var confirm = false
    var body: some View {
        FinamiList {
            Text("Зберігаються до 12 останніх, щоденні за 14 днів, щотижневі за 4 календарні тижні та до 8 захищених точок перед важливими змінами. Частина копій збігається. Оформлення зберігається окремо до наступного запису бази. Вони не захищають від видалення застосунку. Для цього експортуй JSON у «Файли».").font(.caption)
            ForEach(s.snapshotURLs(), id: \.self) { u in
                Button { selected = u; confirm = true } label: { Text((u.resourceValuesDate ?? Date.distantPast).formatted(FinamiDateText.dayTimeSeconds)) }
            }
        }.finamiPage().navigationTitle("Локальні копії").confirmationDialog("Замінити поточні дані попередньою копією?",isPresented:$confirm){Button("Відновити",role:.destructive){if let selected { s.restoreSnapshot(selected) } };Button("Скасувати",role:.cancel){} }
    }
}
struct CurrencyCalculator: View {
    @State private var amount = ""; @AppStorage("izanami.converter.rate") private var rate = ""; @State private var usd = true
    var result: Int64? { guard let a = cents(amount), a >= 0, let r = fxRate(rate) else { return nil }; return fxMinor(a, rate: r, divide: !usd) }
    var body: some View {
        FinamiForm {
            Picker("Напрямок",selection:$usd){Text("USD → UAH").tag(true);Text("UAH → USD").tag(false)}.pickerStyle(.segmented)
            FinamiField("Сума", text: $amount, keyboard: .decimalPad)
            FinamiField("Власний курс: грн за 1 USD", text: $rate, keyboard: .decimalPad)
            if let result { Text(currencyMoney(result, usd ? "UAH" : "USD")).font(.largeTitle.bold()) }
            Text("Довідковий калькулятор. Не створює валютної операції та не змінює баланс.").font(.caption)
        }.finamiPage().navigationTitle("Конвертер валют")
    }
}

struct CurrencySettings: View {
    @EnvironmentObject var s:Store
    @State private var rate=""; @State private var display="dual"
    var body:some View {
        FinamiForm {
            Section("Поточний курс") { FinamiField("UAH за 1 USD", text: $rate, keyboard: .decimalPad);Text("Використовується для оцінки залишків і довідкового відображення. Старі операції зберігають власний курс.").font(.caption) }
            Picker("Відображення огляду",selection:$display){Text("Гривня").tag("UAH");Text("Долар (еквівалент)").tag("USD");Text("Обидві").tag("dual")}
            Button("Зберегти"){s.change{$0.currencyPreferences=CurrencyPreferences(usdRate:rate,display:display)}}.disabled(fxRate(rate)==nil)
            Section("Операції цього місяця за оригінальною валютою") {
                ForEach(finamiCurrencyTotals(s.month(Date()), now: Date())) { line in
                    LabeledContent("Дохід \(line.code)", value: s.aggregateMoney(line.income, line.code))
                    LabeledContent("Витрати \(line.code)", value: s.aggregateMoney(line.expense, line.code))
                    if line.unknown > 0 { Text("Ще \(line.unknown) оп.: банк не вказав суму у \(line.code), тому тут її немає.").font(.caption).foregroundStyle(.secondary) }
                }
            }
            Section("Разом у гривні, як у звітах") {
                let month = s.dashboardMetrics(Date())
                LabeledContent("Дохід", value: s.aggregateMoney(month.income))
                LabeledContent("Витрати", value: s.aggregateMoney(month.expense))
            }
            Section("Окремі залишки") {ForEach(["UAH","USD"],id:\.self){code in LabeledContent(code,value:s.aggregateMoney(s.db.accounts.filter{$0.code==code}.reduce(0){$0+s.todayBalance($1)},code))}}
            Text("Щоб записати доларовий дохід, створи рахунок USD або вибери USD при введенні операції на рахунку UAH. Для обміну обери переказ між рахунками різних валют і фактичний курс.").font(.caption)
        }.finamiPage().navigationTitle("Валюти та курси").onAppear {rate=s.db.currencyPreferences?.usdRate ?? "";display=s.db.currencyPreferences?.display ?? "dual"}
    }
}
