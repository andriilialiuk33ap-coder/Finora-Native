import Foundation

// Presentation only. Never reads or mutates the ledger.
enum FinamiDesignPolicy {
    // Fixed component geometry, separate from the user-selected card radius.
    // Fusion Crystal's five tiles deliberately retain identical minimum heights.
    static let navigationCorner: CGFloat = 22
    static let navigationTileCorner: CGFloat = 15
    static let navigationTileHeight: CGFloat = 60
    static let navigationAccessibleHeight: CGFloat = 82
    static let paymentGlyphCorner: CGFloat = 12
    // The eight styles before the new look. Removed on 2026-12-23 (owner): a person cannot choose them and a stored one opens
    // «Акцент». The names stay readable; only UI tests in the simulator still draw them.
    static let studioDesigns = ["Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance", "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism"]
    /// The skins of the new look (decision 20, 2026-12-17), the only designs a person can choose.
    static let claudeLooks = ["Finami Accent", "Finami Premium", "Finami Hybrid", "Finami Night"]
    /// ChatGPT's four skins (mock-up v9, 2026-12-21), written on keys of their own so the eight designs above stay as they were.
    static let gptLooks = ["Finami GPT Accent", "Finami GPT Premium", "Finami GPT Hybrid", "Finami GPT Night"]
    static let looks = claudeLooks + gptLooks
    /// The skins whose colours are in FinamiStudioTokens. Since 2026-12-22 («Premium», «Hybrid») these are all of them.
    static let readyLooks = looks
    static let activeDesigns = studioDesigns + readyLooks
    /// What a stored name opens: one of the eight looks as it is, everything else and nothing at all as «Акцент».
    static func currentDesign(_ name: String?) -> String { name.flatMap { readyLooks.contains($0) ? $0 : nil } ?? "Finami Accent" }
    /// The nearest of the known drawings for a name of an earlier release. Never a choice for the person.
    static func legacyDesign(_ name: String?) -> String {
        guard let name else { return "Ivory Ledger" }
        if activeDesigns.contains(name) { return name }
        switch name {
        case "Dark Classic", "Original Graphite Pro", "Original Obsidian Black", "Black Titanium", "Titanium Mono", "Obsidian", "Graphite", "Graphite Glass": return "Ink Balance"
        case "Wallet Stack", "Digital Bank", "Original Sapphire Blue", "Bank Classic", "Midnight Blue", "Ocean", "Aurora Surface": return "Studio Orbit"
        case "Bento Focus", "Bento Analytics", "Emerald Analytics", "Mosaic", "Levels", "Heat Map": return "Studio Atlas"
        case "Finami Crimson", "Crimson Pulse", "Carbon Red", "Rose", "Pulse", "Original Soft Glass", "Daily Limit", "Test Main": return "Studio Pulse"
        case "Aurora Glass", "Aurora", "Liquid Glass", "Amethyst", "Premium Neon": return "Metro Glass"
        case "Grid Precision", "Ledger Compact", "Nordic White", "Nord", "Compact Pro": return "Nordic Slate"
        case "Horizon", "Month Route", "Now and Later", "Month Stack", "Account Bars": return "Studio Prism"
        default: return "Ivory Ledger"
        }
    }
    enum DesignParadigm: String, CaseIterable, Sendable {
        case clarityBento
        case studioProTelemetry

        var title: String {
            switch self {
            case .clarityBento: return "Рідний iOS"
            case .studioProTelemetry: return "Необанк"
            }
        }
    }

    static func paradigm(for designName: String?) -> DesignParadigm {
        switch legacyDesign(designName) {
        case "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism", "Finami Night", "Finami GPT Night":
            return .studioProTelemetry
        default:
            return .clarityBento
        }
    }
    struct InterfaceProfile: Equatable {
        let panelPadding: CGFloat
        let rowSpacing: CGFloat
        let metricSerif: Bool
        let rail: Bool
        let menuColumns: Int
    }
    static func interfaceProfile(_ name: String?) -> InterfaceProfile {
        switch legacyDesign(name) {
        // Interface A «Рідний iOS» keeps the system typeface for amounts, like Wallet and Settings.
        case "Ivory Ledger": return .init(panelPadding: 18, rowSpacing: 12, metricSerif: false, rail: false, menuColumns: 2)
        case "Nordic Slate": return .init(panelPadding: 14, rowSpacing: 10, metricSerif: false, rail: false, menuColumns: 2)
        case "Metro Glass": return .init(panelPadding: 16, rowSpacing: 11, metricSerif: false, rail: false, menuColumns: 2)
        case "Ink Balance": return .init(panelPadding: 12, rowSpacing: 8, metricSerif: false, rail: false, menuColumns: 1)
        case "Studio Orbit": return .init(panelPadding: 16, rowSpacing: 9, metricSerif: false, rail: false, menuColumns: 2)
        case "Studio Pulse": return .init(panelPadding: 17, rowSpacing: 12, metricSerif: false, rail: false, menuColumns: 2)
        case "Studio Atlas": return .init(panelPadding: 12, rowSpacing: 8, metricSerif: false, rail: true, menuColumns: 3)
        case "Finami Accent": return .init(panelPadding: 14, rowSpacing: 11, metricSerif: false, rail: false, menuColumns: 1)
        case "Finami Premium": return .init(panelPadding: 16, rowSpacing: 11, metricSerif: false, rail: false, menuColumns: 1)
        case "Finami Hybrid": return .init(panelPadding: 15, rowSpacing: 10, metricSerif: false, rail: false, menuColumns: 1)
        case "Finami Night": return .init(panelPadding: 16, rowSpacing: 10, metricSerif: false, rail: false, menuColumns: 1)
        case "Finami GPT Accent": return .init(panelPadding: 15, rowSpacing: 11, metricSerif: false, rail: false, menuColumns: 1)
        case "Finami GPT Premium": return .init(panelPadding: 17, rowSpacing: 11, metricSerif: false, rail: false, menuColumns: 1)
        case "Finami GPT Hybrid": return .init(panelPadding: 14, rowSpacing: 10, metricSerif: false, rail: false, menuColumns: 1)
        case "Finami GPT Night": return .init(panelPadding: 16, rowSpacing: 9, metricSerif: false, rail: false, menuColumns: 1)
        default: return .init(panelPadding: 15, rowSpacing: 10, metricSerif: false, rail: true, menuColumns: 2)
        }
    }
    // Account-level summaries are independent; global/individual privacy is checked separately.
    static func masksAccountType(credit: Bool, hideOwn: Bool?, hideCredit: Bool?) -> Bool {
        credit ? hideCredit == true : hideOwn == true
    }
    static let layouts = ["grid", "list", "cards"]
    static let dashboards = ["compact", "premium", "analytics"]
    static let accents = ["gold", "blue", "emerald", "rose", "violet", "silver", "red", "cyan"]
    static func radius(_ value: Int) -> Int { min(30, max(0, value)) }
    static func layout(_ value: String?, legacyGrid: Bool?) -> String {
        if let value, layouts.contains(value) { return value }
        return legacyGrid == true ? "grid" : "cards"
    }
    static func primaryField(fields: Set<String>, credit: Bool, mode: String) -> String? {
        let candidates = credit && mode != "own" ? ["available", "own", "used", "limit"] : ["own"]
        return candidates.first { fields.contains($0) && ($0 != "own" || mode != "credit") }
    }
    static func profile(_ name: String) -> (layout: String, dashboard: String, lowEffects: Bool, template: String, charts: Bool)? {
        switch name {
        case "Original Neo Classic": return ("list", "premium", false, "Soft", true)
        case "Original Graphite Pro": return ("list", "analytics", false, "Premium", true)
        case "Original Soft Glass": return ("list", "premium", false, "Glass", true)
        case "Original Sapphire Blue": return ("list", "analytics", false, "Gradient", true)
        case "Original Obsidian Black": return ("list", "compact", true, "Minimal", true)
        case "Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance", "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism",
             "Finami Accent", "Finami Premium", "Finami Hybrid", "Finami Night",
             "Finami GPT Accent", "Finami GPT Premium", "Finami GPT Hybrid", "Finami GPT Night":
            return ("list", "premium", true, "За дизайном", true)
        case "Grid Precision", "Ledger Compact", "Titanium Mono", "Studio Crisp", "Crimson Pulse", "Aurora Surface", "Bento Analytics", "Bank Classic":
            return ("list", "premium", true, "За дизайном", true)
        case "Daily Limit", "Wallet Stack", "Test Main": return ("list", "premium", true, "За дизайном", true)
        case "Horizon", "Month Route", "Month Stack", "Account Bars", "Mosaic", "Heat Map", "Levels", "Now and Later":
            return ("list", "premium", true, "За дизайном", true)
        case "Finami Crimson": return ("list", "premium", false, "Soft", true)
        case "Aurora Glass": return ("list", "analytics", false, "Glass", true)
        case "Bento Focus": return ("grid", "analytics", false, "Gradient", true)
        case "Black Titanium": return ("grid", "compact", true, "За дизайном", false)
        case "Digital Bank": return ("cards", "premium", false, "Bank", false)
        case "Compact Pro": return ("list", "compact", true, "Compact", false)
        case "Liquid Glass": return ("grid", "premium", true, "За дизайном", false)
        case "Emerald Analytics": return ("grid", "analytics", true, "За дизайном", true)
        case "White Studio": return ("grid", "compact", true, "За дизайном", false)
        default: return nil
        }
    }
}

extension AppearancePreferences {
    var finamiLayout: String { FinamiDesignPolicy.layout(designLayout, legacyGrid: modernAccountGrid) }
    var finamiSpacing: CGFloat { FinamiDesignPolicy.activeDesigns.contains(design ?? "") ? (modernCompactSpacing == false ? 14 : 8) : (designDashboard == "premium" ? 16 : modernCompactSpacing == false ? 16 : 10) }
    var finamiInterfaceSpacing: CGFloat {
        guard FinamiDesignPolicy.activeDesigns.contains(design ?? "") else { return finamiSpacing }
        let base = FinamiDesignPolicy.interfaceProfile(design).rowSpacing
        return modernCompactSpacing == false ? base + 4 : base
    }
    mutating func applyFinamiDesign(_ name: String) {
        design = name; theme = "Preset"; mode = "preset"; font = "preset"
        designAccent = nil; designRadius = nil
        if let profile = FinamiDesignPolicy.profile(name) {
            designLayout = profile.layout; modernAccountGrid = profile.layout == "grid"
            designDashboard = profile.dashboard; designLowEffects = profile.lowEffects
            cardTemplate = profile.template; modernCompactSpacing = profile.dashboard != "premium"
            noCharts = !profile.charts
            if name == "Digital Bank" { homeAccountLayout = "physical" }
        }
    }
    // Only the new layouts are selectable. Preserve independent user settings when changing composition.
    mutating func selectStudioLayout(_ name: String, keepSimple: Bool = false) {
        guard FinamiDesignPolicy.activeDesigns.contains(name) else { return }
        design = name
        theme = "Preset"
        if designLayout == nil { designLayout = "list"; modernAccountGrid = false }
        if designDashboard == nil { designDashboard = "premium" }
        if designLowEffects == nil { designLowEffects = true }
        if modernCompactSpacing == nil { modernCompactSpacing = true }
        if cardTemplate == nil { cardTemplate = "За дизайном" }
        if noCharts == nil { noCharts = false }
        if !keepSimple { simpleHome = false }
        for (key, style) in [("accounts","bankingSplit"), ("editor","bankingPro"), ("installments","timelineProgressPro"), ("subscriptions","compactList"), ("calendar","calendarPro"), ("reports","financePro"), ("operations","compactLedger")] where designStyle(for: key) == nil {
            setDesignStyle(style, for: key)
        }
        if designReportCharts?["categories"] == nil { setDesignChart("Donut", block: "categories") }
        if designReportCharts?["periods"] == nil { setDesignChart("Bar Chart", block: "periods") }
    }
    /// A removed style opens a look. Its own card shape goes with it; colour, font, theme, privacy and everything else stay.
    mutating func adoptLook(_ name: String) {
        guard FinamiDesignPolicy.readyLooks.contains(name) else { return }
        selectStudioLayout(name, keepSimple: true)
        designRadius = nil; cardTemplate = "За дизайном"
    }
    mutating func resetStudioAppearance() {
        let target = FinamiDesignPolicy.legacyDesign(design)
        designAccent = nil; designRadius = nil; mode = "preset"; font = "preset"
        cardTemplate = "За дизайном"; designLayout = "list"; modernAccountGrid = false
        designDashboard = "premium"; modernCompactSpacing = true; designLowEffects = true
        largeIcons = false; glow = false; colorfulDashboard = true
        selectStudioLayout(target, keepSimple: true)
    }
    // Explicit user action only: apply the visual blueprint instead of inheriting old styling.
    // Do not change dashboard visibility, account-specific fields, privacy, filters or chart opt-outs.
    mutating func applyStudioBlueprint(_ name: String) {
        guard FinamiDesignPolicy.activeDesigns.contains(name) else { return }
        selectStudioLayout(name)
        resetStudioAppearance()
        modernCompactSpacing = name == "Ink Balance"
        let layouts: [String: String] = ["Nordic Slate": "grid", "Metro Glass": "cards", "Studio Atlas": "grid"]
        designLayout = layouts[name] ?? "list"; modernAccountGrid = designLayout == "grid"
        let journal: [String: String] = ["Ivory Ledger": "compactLedger", "Nordic Slate": "dailyJournal", "Metro Glass": "merchantCards", "Ink Balance": "compactLedger", "Studio Orbit": "classicPremium", "Studio Pulse": "dailyJournal", "Studio Atlas": "merchantCards", "Studio Prism": "dailyJournal"]
        setDesignStyle(journal[name] ?? "compactLedger", for: "operations")
        setDesignStyle(name == "Metro Glass" ? "auroraCard" : name == "Studio Orbit" ? "creditRing" : "bankingSplit", for: "accounts")
        setDesignStyle(name == "Studio Atlas" ? "analyticsBento" : name == "Ink Balance" ? "minimalReports" : "financePro", for: "reports")
        setDesignStyle(name == "Studio Prism" ? "agendaTimeline" : name == "Studio Pulse" ? "heatmap" : "calendarPro", for: "calendar")
        let editor: [String: String] = ["Ivory Ledger": "minimal", "Nordic Slate": "quickEntry", "Metro Glass": "bankingPro", "Ink Balance": "minimal", "Studio Orbit": "smartEntry", "Studio Pulse": "quickEntry", "Studio Atlas": "smartEntry", "Studio Prism": "bankingPro"]
        let subscription: [String: String] = ["Ivory Ledger": "compactList", "Nordic Slate": "billingCycle", "Metro Glass": "premiumCards", "Ink Balance": "compactList", "Studio Orbit": "subscriptionPro", "Studio Pulse": "billingCycle", "Studio Atlas": "subscriptionPro", "Studio Prism": "premiumCards"]
        let upcoming: [String: String] = ["Ivory Ledger": "paymentTimeline", "Nordic Slate": "paymentFocus", "Metro Glass": "bankingPro", "Ink Balance": "paymentTimeline", "Studio Orbit": "bankingPro", "Studio Pulse": "paymentFocus", "Studio Atlas": "paymentFocus", "Studio Prism": "paymentTimeline"]
        setDesignStyle(editor[name] ?? "minimal", for: "editor")
        setDesignStyle(subscription[name] ?? "compactList", for: "subscriptions")
        setDesignStyle(upcoming[name] ?? "paymentTimeline", for: "upcoming")
        setDesignStyle("timelineProgressPro", for: "installments")
    }
    // Only appearance. Never restore privacy, filters or account visibility from a style preset.
    var finamiStyleSnapshot: [String: String] {
        var result = ["design": design ?? "Dark Classic", "theme": theme, "mode": mode, "font": font,
                      "layout": finamiLayout, "dashboard": designDashboard ?? "compact",
                      "effects": designLowEffects == true ? "off" : "on", "template": cardTemplate ?? "За дизайном",
                      "spacing": modernCompactSpacing == false ? "loose" : "compact", "charts": noCharts == false ? "on" : "off",
                      "icons": modernPaymentIcons ?? "black", "largeIcons": largeIcons ? "on" : "off",
                      "glow": glow ? "on" : "off", "colorful": colorfulDashboard == false ? "off" : "on"]
        if let homeAccountLayout { result["cardLayout"] = homeAccountLayout }
        if let homeAccountRight { result["cardRight"] = homeAccountRight }
        if let designAccent { result["accent"] = designAccent }
        if let designRadius { result["radius"] = String(FinamiDesignPolicy.radius(designRadius)) }
        // Versioned additions preserve component settings in new style snapshots.
        // No account IDs, hidden amounts, ledger data or filters are captured.
        result["componentSchema"] = "1"
        for key in FinamiDesignPolicy.componentOptions.keys {
            if let style = designStyle(for: key) { result["componentStyle." + key] = style }
        }
        for (key, size) in componentSizes ?? [:] where FinamiDesignPolicy.componentSizes.contains(size) {
            result["componentSize." + key] = size
        }
        if let count = designUpcomingCount { result["upcomingCount"] = String(count) }
        return result
    }
    mutating func restoreFinamiStyle(_ values: [String: String]) {
        if let name = values["design"] { design = name }
        if let value = values["theme"] { theme = value }
        if let value = values["mode"], ["preset","system","light","dark"].contains(value) { mode = value }
        if let value = values["font"], ["preset","default","rounded","serif","monospaced"].contains(value) { font = value }
        if let value = values["layout"], FinamiDesignPolicy.layouts.contains(value) { designLayout = value; modernAccountGrid = value == "grid" }
        if let value = values["dashboard"], FinamiDesignPolicy.dashboards.contains(value) { designDashboard = value }
        if let value = values["template"] { cardTemplate = value }
        designAccent = values["accent"].flatMap { FinamiDesignPolicy.accents.contains($0) ? $0 : nil }
        designRadius = values["radius"].flatMap(Int.init).map(FinamiDesignPolicy.radius)
        if let value = values["effects"] { designLowEffects = value == "off" }
        if let value = values["spacing"] { modernCompactSpacing = value == "compact" }
        if let value = values["charts"] { noCharts = value != "on" }
        if let value = values["icons"], ["black","color"].contains(value) { modernPaymentIcons = value }
        if let value = values["largeIcons"] { largeIcons = value == "on" }
        if let value = values["glow"] { glow = value == "on" }
        if let value = values["colorful"] { colorfulDashboard = value == "on" }
        homeAccountLayout = values["cardLayout"].flatMap { ["premium","detailed","compact","physical"].contains($0) ? $0 : nil }
        homeAccountRight = values["cardRight"].flatMap { ["art","photo","expenses","credit","actions","last","count","none"].contains($0) ? $0 : nil }
        if values["componentSchema"] == "1" {
            componentStyles = [:]; componentSizes = [:]
            for key in FinamiDesignPolicy.componentOptions.keys {
                setDesignStyle(values["componentStyle." + key], for: key)
            }
            for (key, size) in values where key.hasPrefix("componentSize.") {
                setDesignSize(size, for: String(key.dropFirst("componentSize.".count)))
            }
            designUpcomingCount = values["upcomingCount"].flatMap(Int.init).map { min(10, max(1, $0)) }
        }
    }
}

// Stable storage keys; no financial values or navigation style in this registry.
extension FinamiDesignPolicy {
    static let componentOptions: [String: [String]] = [
        "operations": ["classicPremium", "compactLedger", "merchantCards", "dailyJournal"],
        "accounts": ["original", "bankingSplit", "creditRing", "auroraCard"],
        "installments": ["paymentTimeline", "timelineProgressPro"],
        "upcoming": ["original", "paymentTimeline", "paymentFocus", "bankingPro"],
        "subscriptions": ["original", "compactList", "premiumCards", "billingCycle", "subscriptionPro"],
        "calendar": ["original", "calendarPro", "agendaTimeline", "cashFlow", "heatmap"],
        "editor": ["original", "quickEntry", "bankingPro", "minimal", "smartEntry"],
        "reports": ["original", "financePro", "analyticsBento", "minimalReports", "smartInsights", "bankingPremium"]
    ]
    static func styleTitle(_ key: String) -> String {
        switch key {
        case "classicPremium": return "Класичний"
        case "compactLedger": return "Компактний журнал"
        case "merchantCards": return "Картки продавців · пробний"
        case "dailyJournal": return "Щоденний журнал · пробний"
        case "original": return "Стандартний"
        case "bankingSplit": return "Банківський список"
        case "creditRing": return "Кредитний індикатор"
        case "auroraCard": return "Картка з акцентом"
        case "paymentTimeline": return "Графік платежів"
        case "timelineProgressPro": return "Графік із прогресом"
        case "paymentFocus": return "Акцент на оплаті"
        case "bankingPro": return "Банківський"
        case "compactList": return "Компактний список"
        case "premiumCards": return "Преміальні картки"
        case "billingCycle": return "Цикл оплати"
        case "subscriptionPro": return "Розширені підписки"
        case "calendarPro": return "Розширений календар"
        case "agendaTimeline": return "Порядок денний"
        case "cashFlow": return "Грошовий потік"
        case "quickEntry": return "Швидке введення"
        case "smartEntry": return "Розумне введення"
        case "financePro": return "Фінансова аналітика"
        case "analyticsBento": return "Модульна аналітика"
        case "minimalReports": return "Мінімальні звіти"
        case "smartInsights": return "Розумні підказки"
        case "bankingPremium": return "Банківська аналітика"
        case "minimal": return "Мінімальний"
        case "heatmap": return "Теплова карта"
        default: return "За дизайном"
        }
    }
    // A masked or unavailable metric has no graphical representation either.
    static func creditFraction(used: Int64, limit: Int64, masked: Bool) -> Double? {
        guard !masked, limit > 0 else { return nil }
        return min(1, max(0, Double(used) / Double(limit)))
    }
    static let componentSizes = ["S", "M", "L"]
    static func validatedStyle(_ value: String?, component: String) -> String? {
        guard let value, componentOptions[component]?.contains(value) == true else { return nil }
        return value
    }
}
extension AppearancePreferences {
    func designStyle(for component: String) -> String? {
        FinamiDesignPolicy.validatedStyle(componentStyles?[component], component: component)
    }
    mutating func setDesignStyle(_ value: String?, for component: String) {
        guard FinamiDesignPolicy.componentOptions[component] != nil else { return }
        if let value, FinamiDesignPolicy.validatedStyle(value, component: component) == nil { return }
        var styles = componentStyles ?? [:]; styles[component] = value; componentStyles = styles
    }
    func designSize(for key: String) -> String {
        let size = componentSizes?[key] ?? "M"
        return FinamiDesignPolicy.componentSizes.contains(size) ? size : "M"
    }
    mutating func setDesignSize(_ value: String, for key: String) {
        guard FinamiDesignPolicy.componentSizes.contains(value), !key.isEmpty else { return }
        var sizes = componentSizes ?? [:]; sizes[key] = value; componentSizes = sizes
    }
    func designAccountStyle(for id: String) -> String? {
        FinamiDesignPolicy.validatedStyle(individualCardStyles?[id], component: "accounts") ?? designStyle(for: "accounts")
    }
    mutating func setDesignAccountStyle(_ value: String?, for id: String) {
        guard !id.isEmpty else { return }
        if let value, FinamiDesignPolicy.validatedStyle(value, component: "accounts") == nil { return }
        var styles = individualCardStyles ?? [:]; styles[id] = value; individualCardStyles = styles
    }
    func isDesignCardCollapsed(_ id: String, subscription: Bool) -> Bool {
        (subscription ? collapsedSubscriptions : collapsedInstallments)?.contains(id) == true
    }
    mutating func toggleDesignCard(_ id: String, subscription: Bool) {
        var ids = Set((subscription ? collapsedSubscriptions : collapsedInstallments) ?? [])
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        if subscription { collapsedSubscriptions = ids.sorted() } else { collapsedInstallments = ids.sorted() }
    }
}

extension FinamiDesignPolicy {
    static func componentTitle(_ key: String) -> String {
        ["installments":"Розстрочки", "upcoming":"Найближчі платежі", "subscriptions":"Підписки", "calendar":"Календар", "editor":"Редактор операцій", "reports":"Звіти"][key] ?? key
    }
    static let chartOptions = ["categories": ["None", "Donut", "Horizontal Bars", "Treemap"], "periods": ["None", "Bar Chart", "Area Chart", "Heatmap", "Income vs Expense"], "flow": ["None", "Cash Flow Waterfall"]]
    static func chartTitle(_ key: String) -> String { ["None":"Без діаграми", "Donut":"Кільцева", "Horizontal Bars":"Горизонтальні смуги", "Treemap":"Мозаїка", "Bar Chart":"Стовпчикова", "Area Chart":"З областю", "Heatmap":"Теплова карта", "Income vs Expense":"Доходи й витрати", "Cash Flow Waterfall":"Каскадна"][key] ?? "За дизайном" }
    static func chartBlockTitle(_ key: String) -> String { ["categories":"Категорії", "periods":"Періоди", "flow":"Потік"][key] ?? key }
    static func safeMinor(_ value: Double) -> Int64 { guard value.isFinite else { return 0 }; return Int64(min(Double(Int64.max).nextDown, max(Double(Int64.min), value.rounded()))) }
    static func annualFactor(_ period: String) -> Double { period == "Тиждень" ? 52 : period == "Рік" ? 1 : 12 }
    // Estimate only; sum a single currency, round once after aggregation.
    static func subscriptionEstimate(_ rows: [(Int64, String)], annual: Bool) -> Int64? {
        var total = Decimal.zero
        for (amount, period) in rows {
            guard amount >= 0, amount <= 1_000_000_000_000 else { return nil }
            let factor: Int
            switch period { case "Тиждень": factor = 52; case "Місяць": factor = 12; case "Рік": factor = 1; default: return nil }
            total += Decimal(amount) * Decimal(factor)
        }
        var input = annual ? total : total / Decimal(12)
        var rounded = Decimal.zero
        NSDecimalRound(&rounded, &input, 0, .plain)
        guard !rounded.isNaN, rounded >= 0, rounded <= Decimal(Int64.max) else { return nil }
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    static func fraction(_ paid: Int64, _ total: Int64, masked: Bool) -> Double? { guard !masked, total > 0 else { return nil }; return FinamiAntiBug.safeFraction(Double(paid), over: Double(total)) }
}
extension AppearancePreferences {
    func designChart(_ block: String) -> String { let value = designReportCharts?[block] ?? (FinamiDesignPolicy.activeDesigns.contains(design ?? "") ? (["categories":"Donut", "periods":"Bar Chart"][block] ?? "None") : "None"); return FinamiDesignPolicy.chartOptions[block]?.contains(value) == true ? value : "None" }
    mutating func setDesignChart(_ value: String, block: String) { guard FinamiDesignPolicy.chartOptions[block]?.contains(value) == true else { return }; var charts = designReportCharts ?? [:]; charts[block] = value; designReportCharts = charts }
}

extension FinamiDesignPolicy {
    static let upcomingFields = ["date", "name", "amount", "kind", "days", "overdue", "month", "image"]
    static func upcomingTitle(_ key: String) -> String { ["date":"Дата платежу", "name":"Назва", "amount":"Сума", "kind":"Тип", "days":"Днів до оплати", "overdue":"Прострочення", "month":"Підсумок місяця", "image":"Зображення"][key] ?? key }
}
extension AppearancePreferences {
    func designShowsUpcoming(_ key: String) -> Bool { (designUpcomingFields ?? FinamiDesignPolicy.upcomingFields).contains(key) }
    mutating func setDesignUpcoming(_ key: String, visible: Bool) { guard FinamiDesignPolicy.upcomingFields.contains(key) else { return }; var fields = Set(designUpcomingFields ?? FinamiDesignPolicy.upcomingFields); if visible { fields.insert(key) } else { fields.remove(key) }; designUpcomingFields = fields.sorted() }
}

extension FinamiDesignPolicy {
    // A calculator only prepares the amount text; the existing editor validates and saves it.
    static func calculate(_ left: String, _ right: String, operation: String) -> String? {
        let locale = Locale(identifier: "en_US_POSIX")
        func number(_ raw: String) -> Decimal? {
            let normalized = raw.replacingOccurrences(of: ",", with: ".")
            guard !normalized.isEmpty, normalized.count <= 18, normalized.allSatisfy({ $0.isNumber || $0 == "." }), normalized.filter({ $0 == "." }).count <= 1 else { return nil }
            return Decimal(string: normalized, locale: locale)
        }
        guard let a = number(left), let b = number(right) else { return nil }
        var result: Decimal
        switch operation { case "+": result = a+b; case "−": result = a-b; case "×": result = a*b; case "÷": guard b != 0 else { return nil }; result = a/b; default: return nil }
        guard !result.isNaN, result > 0, result < Decimal(1_000_000_000_000) else { return nil }
        var rounded = Decimal(); NSDecimalRound(&rounded, &result, 2, .plain)
        guard rounded > 0 else { return nil }
        return NSDecimalNumber(decimal: rounded).stringValue.replacingOccurrences(of: ".", with: ",")
    }
    static let reportBlocks = ["flow", "comparison", "chart", "categories", "accounts"]
    static func reportBlockTitle(_ key: String) -> String { ["flow":"Доходи та витрати", "comparison":"Порівняння", "chart":"Динаміка", "categories":"Категорії", "accounts":"Рахунки", "months":"Періоди", "review":"Якість обліку"][key] ?? key }
}
extension AppearancePreferences {
    var designOrderedReportBlocks: [String] {
        let standard = FinamiDesignPolicy.activeDesigns.contains(design ?? "") ? ["categories", "chart", "flow", "comparison", "accounts"] : FinamiDesignPolicy.reportBlocks
        var seen = Set<String>(); return ((designReportOrder ?? []) + standard).filter { FinamiDesignPolicy.reportBlocks.contains($0) && seen.insert($0).inserted }
    }
    func designReportStyle(_ block: String) -> String { FinamiDesignPolicy.validatedStyle(designReportBlockStyles?[block], component: "reports") ?? designStyle(for: "reports") ?? "original" }
    mutating func setDesignReportStyle(_ style: String?, block: String) {
        guard FinamiDesignPolicy.reportBlocks.contains(block) else { return }; if let style, FinamiDesignPolicy.validatedStyle(style, component: "reports") == nil { return }
        var styles = designReportBlockStyles ?? [:]; styles[block] = style; designReportBlockStyles = styles
    }
}

extension AppearancePreferences {
    // Right-side controls need the full layout, rather than silently doing nothing in a grid.
    mutating func selectHomeAccountRight(_ value: String) {
        guard value.isEmpty || ["art","photo","expenses","credit","actions","last","count","none"].contains(value) else { return }
        homeAccountRight = value.isEmpty ? nil : value
        designLayout = "cards"; modernAccountGrid = false
    }
    mutating func selectHomeAccountTemplate(_ value: String) {
        guard ["premium","detailed","compact","physical"].contains(value) else { return }
        homeAccountLayout = value; designLayout = "cards"; modernAccountGrid = false
        setDesignStyle("original", for: "accounts")
    }
    mutating func selectGlobalAccountVariant(_ value: String) {
        guard FinamiDesignPolicy.validatedStyle(value, component: "accounts") != nil else { return }
        setDesignStyle(value, for: "accounts"); designLayout = "cards"; modernAccountGrid = false
    }
    mutating func selectFinamiAccent(_ value: String) {
        guard value == "preset" || FinamiDesignPolicy.accents.contains(value) else { return }
        theme = "Preset"; designAccent = value == "preset" ? nil : value
    }
}

// Presentation-only safe division. Domain modules use their own typed results.
enum FinamiAntiBug {
    static func safeFraction(_ numerator: Double, over denominator: Double) -> Double {
        guard numerator.isFinite, denominator.isFinite, denominator > 0 else { return 0 }
        let value = numerator / denominator
        guard value.isFinite else { return 0 }
        return min(1, max(0, value))
    }

}
