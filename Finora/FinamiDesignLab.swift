import SwiftUI
import UIKit

func finamiPaletteColor(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
}

func finamiAdaptivePaletteColor(light: UInt32, dark: UInt32) -> Color {
    Color(uiColor: UIColor { traits in
        let hex = traits.userInterfaceStyle == .dark ? dark : light
        return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    })
}

extension Color {
    static let finamiWarning = finamiTextColor(finamiWarningHex, dark: .systemOrange)
    static let finamiPositive = finamiTextColor(finamiPositiveHex, dark: .systemGreen)
}
private func finamiTextColor(_ light: UInt32, dark: UIColor) -> Color {
    Color(uiColor: UIColor { traits in
        guard traits.userInterfaceStyle != .dark else { return dark.resolvedColor(with: traits) }
        return UIColor(red: CGFloat((light >> 16) & 255) / 255, green: CGFloat((light >> 8) & 255) / 255, blue: CGFloat(light & 255) / 255, alpha: 1)
    })
}
/// The chosen accent for links and text buttons: a darker shade in the light theme, where gold or silver is hard to read.
/// Cards and icons take the accent itself.
func finamiAccentText(_ p: AppearancePreferences) -> Color {
    guard finamiDesignAccent(p.designAccent) != nil else { return finamiResolvedAccent(p) }
    let accent = UIColor(finamiResolvedAccent(p))
    return Color(uiColor: UIColor { traits in
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        guard traits.userInterfaceStyle != .dark, accent.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return accent }
        let shade = FinamiContrast.readable(Double(red), Double(green), Double(blue))
        return UIColor(red: shade.red, green: shade.green, blue: shade.blue, alpha: 1)
    })
}

func finamiOriginalBackground(_ design: FinamiDesign, scheme: ColorScheme) -> Color {
    switch design {
    case .neoClassic: return finamiPaletteColor(scheme == .dark ? 0x211B17 : 0xFAF6F1)
    case .graphitePro: return finamiPaletteColor(scheme == .dark ? 0x0B0B0D : 0xF4F2EE)
    case .softGlass: return finamiPaletteColor(scheme == .dark ? 0x24151F : 0xFFF2F3)
    case .sapphireBlue: return finamiPaletteColor(scheme == .dark ? 0x081529 : 0xEAF2FF)
    case .obsidianBlack: return finamiPaletteColor(scheme == .dark ? 0x000000 : 0xF2F3F5)
    default: return Color(uiColor: .systemGroupedBackground)
    }
}

// Stable stored keys: palette changes do not require a database migration.
private struct FinamiAccentOption: Identifiable {
    let key: String
    let title: String
    let detail: String
    let color: Color
    var id: String { key }
    static let all: [Self] = [
        .init(key: "gold", title: "Золотий", detail: "Теплий металевий", color: Color(red: 0.86, green: 0.71, blue: 0.40)),
        .init(key: "blue", title: "Синій", detail: "Кобальтовий", color: Color(red: 0.23, green: 0.46, blue: 0.95)),
        .init(key: "emerald", title: "Смарагдовий", detail: "Насичений зелений", color: Color(red: 0.10, green: 0.73, blue: 0.56)),
        .init(key: "rose", title: "Рожевий", detail: "Ягідний", color: Color(red: 0.95, green: 0.33, blue: 0.55)),
        .init(key: "violet", title: "Фіолетовий", detail: "Аметистовий", color: Color(red: 0.57, green: 0.39, blue: 0.94)),
        .init(key: "silver", title: "Срібний", detail: "Холодний нейтральний", color: Color(red: 0.64, green: 0.67, blue: 0.74)),
        .init(key: "red", title: "Червоний", detail: "Рубіновий", color: Color(red: 0.90, green: 0.24, blue: 0.24)),
        .init(key: "cyan", title: "Бірюзовий", detail: "Морська хвиля", color: Color(red: 0.12, green: 0.74, blue: 0.76))
    ]
    static let byKey = Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0) })
}
func finamiDesignAccent(_ key: String?) -> Color? {
    guard let key else { return nil }
    return FinamiAccentOption.byKey[key]?.color
}

// Shared by the root tint and the appearance sheet. Legacy overrides remain readable.
func finamiResolvedAccent(_ p: AppearancePreferences) -> Color {
    let preset = FinamiDesign(rawValue: p.design ?? "Dark Classic") ?? .darkClassic
    if let custom = finamiDesignAccent(p.designAccent) { return custom }
    if (p.design == nil && p.theme == "Crimson") || p.theme == "Preset" { return preset.tint }
    return IzanamiTheme.all.first(where: { $0.name == p.theme })?.color ?? preset.tint
}

func finamiDesignSurface(_ design: FinamiDesign, scheme: ColorScheme) -> Color {
    if let palette = FinamiHomePalette.of(design, scheme) { return palette.surface }
    if design.isOriginalNext {
        switch design {
        case .neoClassic: return finamiPaletteColor(scheme == .dark ? 0x342B25 : 0xFFFDF9)
        case .graphitePro: return finamiPaletteColor(scheme == .dark ? 0x1A1C20 : 0xFFFFFF)
        case .softGlass: return finamiPaletteColor(scheme == .dark ? 0x38232F : 0xFFF9F8)
        case .sapphireBlue: return finamiPaletteColor(scheme == .dark ? 0x142B49 : 0xF8FBFF)
        case .obsidianBlack: return finamiPaletteColor(scheme == .dark ? 0x151518 : 0xFFFFFF)
        default: break
        }
    }
    guard scheme == .dark else {
        switch design {
        case .dailyLimit: return finamiPaletteColor(0xF6FAF7)
        case .walletStack: return .white
        case .finamiCrimson: return .white
        case .auroraGlass: return Color(red:0.92,green:0.94,blue:0.99)
        case .bentoFocus: return Color(red:0.92,green:0.97,blue:0.94)
        case .warmSand: return Color(red:0.99,green:0.96,blue:0.91)
        case .nordicWhite: return .white
        default: return Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
    switch design {
    case .dailyLimit: return finamiPaletteColor(0x1A261F)
    case .walletStack: return finamiPaletteColor(0x302C39)
    case .bentoFocus: return Color(red:0.07,green:0.15,blue:0.14)
    case .auroraGlass: return Color(red:0.13,green:0.17,blue:0.28)
    case .finamiCrimson: return Color(red:0.17,green:0.12,blue:0.15)
    case .midnightBlue: return Color(red:0.09,green:0.15,blue:0.25)
    case .amethyst: return Color(red:0.16,green:0.12,blue:0.21)
    case .carbonRed: return Color(red:0.125,green:0.12,blue:0.13)
    case .blackTitanium,.compactPro,.darkClassic,.obsidian,.graphite: return Color(red:0.105,green:0.105,blue:0.115)
    case .liquidGlass: return Color(red:0.14,green:0.20,blue:0.29)
    case .digitalBank: return Color(red:0.12,green:0.15,blue:0.21)
    case .emeraldAnalytics: return Color(red:0.10,green:0.19,blue:0.15)
    default: return Color(uiColor:.secondarySystemGroupedBackground)
    }
}
struct FinamiScreenBackground: View {
    @Environment(\.colorScheme) private var scheme
    var preferences: AppearancePreferences?
    var body: some View {
        let theme = FinamiDesign(rawValue:preferences?.design ?? "Dark Classic") ?? .darkClassic
        if let palette = FinamiHomePalette.of(theme, scheme) {
            palette.background
        } else if theme.isOriginalNext {
            finamiOriginalBackground(theme, scheme: scheme)
        } else if theme == .dailyLimit {
            FinamiSignaturePalette.dailyLimit(scheme).background
        } else if theme == .walletStack {
            FinamiSignaturePalette.wallet(scheme).background
        } else if scheme == .dark {
            switch theme {
            case .bentoFocus: Color(red:0.035,green:0.08,blue:0.075)
            case .auroraGlass: Color(red:0.06,green:0.09,blue:0.17)
            case .finamiCrimson: Color(red:0.09,green:0.06,blue:0.08)
            case .midnightBlue: Color(red:0.035,green:0.055,blue:0.105)
            case .amethyst: Color(red:0.065,green:0.04,blue:0.10)
            case .carbonRed,.blackTitanium,.compactPro: Color.black
            case .liquidGlass,.digitalBank: Color(red:0.055,green:0.08,blue:0.12)
            case .emeraldAnalytics: Color(red:0.04,green:0.09,blue:0.07)
            default: Color(uiColor:.systemGroupedBackground)
            }
        } else {
            switch theme {
            case .auroraGlass: LinearGradient(colors:[Color(red:0.76,green:0.93,blue:0.98),Color(red:0.88,green:0.83,blue:0.98)],startPoint:.topLeading,endPoint:.bottomTrailing)
            case .finamiCrimson: Color(red:0.98,green:0.95,blue:0.96)
            case .bentoFocus: Color(red:0.91,green:0.95,blue:0.93)
            case .warmSand: Color(red:0.92,green:0.89,blue:0.84)
            case .nordicWhite: Color(red:0.94,green:0.95,blue:0.97)
            default: Color(uiColor:.systemGroupedBackground)
            }
        }
    }
}
func finamiScreenBackground(_ preferences: AppearancePreferences?) -> some View { FinamiScreenBackground(preferences:preferences) }

struct FinamiOriginalListSurface: ViewModifier {
    @EnvironmentObject private var s: Store
    @ViewBuilder func body(content: Content) -> some View {
        if let design = FinamiDesign(rawValue: s.db.preferences?.design ?? ""), design.isOriginalNext || design.hasOwnHome {
            content.scrollContentBackground(.hidden).background(finamiScreenBackground(s.db.preferences))
        } else { content }
    }
}

// Reusable picker; all writes are appearance-only.
struct FinamiComponentStylePicker: View {
    @EnvironmentObject private var s: Store
    var component: String
    var title: String
    var accountID: String? = nil
    private var p: AppearancePreferences { s.db.preferences ?? .init() }
    var body: some View {
        Picker(title, selection: Binding(get: {
            if let id = accountID { return FinamiDesignPolicy.validatedStyle(p.individualCardStyles?[id], component: component) ?? "" }
            return p.designStyle(for: component) ?? (FinamiDesignPolicy.componentOptions[component]?.first ?? "")
        }, set: { value in
            s.changeAppearance { prefs in
                if let id = accountID { prefs.setDesignAccountStyle(value.isEmpty ? nil : value, for: id) }
                else {
                    if component == "accounts" { prefs.selectGlobalAccountVariant(value) }
                    else { prefs.setDesignStyle(value.isEmpty ? nil : value, for: component) }
                }
            }
        })) {
            if accountID != nil { Text("Загальний стиль").tag("") }
            ForEach(FinamiDesignPolicy.componentOptions[component] ?? [], id: \.self) { key in
                Text(FinamiDesignPolicy.styleTitle(key)).tag(key)
            }
        }.accessibilityIdentifier("qa.design.style." + component + (accountID.map { "." + $0 } ?? ""))
    }
}
struct FinamiDesignLab: View {
    @EnvironmentObject private var s: Store
    @State private var presetName = ""
    @State private var pendingDelete: String?
    private var p: AppearancePreferences { s.db.preferences ?? .init() }
    private func binding<T>(_ key: WritableKeyPath<AppearancePreferences,T?>, _ fallback:T) -> Binding<T> {
        Binding(get:{p[keyPath:key] ?? fallback},set:{v in s.changeAppearance { $0[keyPath:key]=v }})
    }
    private var design: FinamiDesign { FinamiDesign(rawValue:p.design ?? "Dark Classic") ?? .darkClassic }
    private var preview: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Мої рахунки").font(.headline)
            if p.finamiLayout == "grid" {
                HStack(alignment:.top,spacing:8) { sampleCard("Кредит","Доступно"); sampleCard("Дебет","Власні кошти") }
            } else {
                sampleCard("Кредит","Доступно");sampleCard("Дебет","Власні кошти")
            }
            Label("Найближчі платежі",systemImage:"calendar").font(.subheadline)
        }.padding(12).background { finamiScreenBackground(p).clipShape(RoundedRectangle(cornerRadius:16)) }
    }
    private func sampleCard(_ name:String,_ label:String) -> some View {
        VStack(alignment:.leading,spacing:5) {
            FinamiIconTile(icon:"creditcard.fill",tint:finamiDesignAccent(p.designAccent) ?? design.tint,side:30)
            Text(name).font(.subheadline.weight(.medium)); Text(label).font(.caption).foregroundStyle(.secondary)
            Text("••••").font(.title3.bold()).monospacedDigit()
        }.frame(maxWidth:.infinity,alignment:.leading).padding(10).modifier(FinamiCardStyle(tint:design.tint))
    }
    var body: some View {
        FinamiForm {
            Section("Попередній перегляд · демонстрація") { preview }
            Section("Компонування") {
                Picker("Рахунки",selection:Binding(get:{p.finamiLayout},set:{v in s.changeAppearance { $0.designLayout=v;$0.modernAccountGrid=v == "grid" }})) { Text("Сітка").tag("grid");Text("Список").tag("list");Text("Картки").tag("cards") }
                Picker("Головна",selection:binding(\.designDashboard,"compact")) { Text("Компактна").tag("compact"); Text("Основна").tag("premium");Text("Аналітика").tag("analytics") }
                Toggle("Приховувати порожні блоки",isOn:binding(\.hideEmptyDashboard,false))
                Button("Розгорнути всі блоки головної") { s.changeAppearance { $0.collapsedDashboard=[] } }
                Button("Розгорнути всі групи меню") { s.changeAppearance { $0.collapsedMenu=[] } }
                Button("Розгорнути всі розділи звітів") { s.changeAppearance { $0.collapsedReports=[] } }
                Button("Розгорнути всі розстрочки") { s.changeAppearance { $0.collapsedInstallments=[] } }
                Button("Розгорнути всі підписки") { s.changeAppearance { $0.collapsedSubscriptions=[] } }
            }
            Section("Оформлення компонентів") {
                FinamiComponentStylePicker(component: "operations", title: "Операції")
                FinamiComponentStylePicker(component: "accounts", title: "Картки рахунків")
                Picker("Розмір операцій", selection: Binding(get: { p.designSize(for: "operations") }, set: { value in s.changeAppearance { $0.setDesignSize(value, for: "operations") } })) {
                    ForEach(FinamiDesignPolicy.componentSizes, id: \.self) { Text($0).tag($0) }
                }
                ForEach(["installments", "upcoming", "subscriptions", "calendar", "editor", "reports"], id: \.self) { key in
                    FinamiComponentStylePicker(component: key, title: FinamiDesignPolicy.componentTitle(key))
                    if key != "editor" { FinamiDesignSizePicker(component: key) }
                }
                Picker("Кількість найближчих платежів", selection: binding(\.designUpcomingCount, 3)) { ForEach([1,3,5,10], id: \.self) { Text(String($0)).tag($0) } }
                ForEach(FinamiDesignPolicy.upcomingFields, id: \.self) { key in
                    Toggle(FinamiDesignPolicy.upcomingTitle(key), isOn: Binding(get: { p.designShowsUpcoming(key) }, set: { v in s.changeAppearance { $0.setDesignUpcoming(key, visible: v) } }))
                }
                Toggle("Клавіатура Finami", isOn: binding(\.designEditorKeyboard, false))
                Toggle("Вібровідгук клавіатури Finami", isOn: binding(\.designEditorHaptics, true))
                Toggle("Підтвердження перед збереженням", isOn: binding(\.designEditorConfirm, false))
                Toggle("Останній рахунок для нової ручної операції", isOn: binding(\.designEditorLastAccountEnabled, false))
                ForEach(["categories", "periods", "flow"], id: \.self) { key in
                    Picker("Діаграма · " + FinamiDesignPolicy.chartBlockTitle(key), selection: Binding(get: { p.designChart(key) }, set: { v in s.changeAppearance { $0.setDesignChart(v, block: key) } })) {
                        ForEach(FinamiDesignPolicy.chartOptions[key] ?? [], id: \.self) { Text(FinamiDesignPolicy.chartTitle($0)).tag($0) }
                    }
                }
                Text("Індивідуальний стиль рахунку можна вибрати в меню його картки. Два нові стилі операцій позначено як пробні.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Кольори та картки") {
                FinamiAppearancePicker(kind: .template)
                Text("Загальний шаблон діє на блоки без персонального оформлення. Верхня картка дотримується обраного макета.").font(.caption).foregroundStyle(.secondary)
                FinamiAccentPicker()
                HStack { Text("Радіус карток");Spacer();Text("\(p.designRadius ?? Int(design.corner)) pt").monospacedDigit() }
                Slider(value:Binding(get:{Double(FinamiDesignPolicy.radius(p.designRadius ?? Int(design.corner)))},set:{v in s.changeAppearance { $0.designRadius=Int(v) }}),in:0...30,step:2)
                Button("Радіус за стилем") { s.changeAppearance { $0.designRadius=nil } }
                Toggle("Економний режим ефектів",isOn:binding(\.designLowEffects,false))
                Toggle("Щільні відступи",isOn:binding(\.modernCompactSpacing,true))
                Toggle("Діаграми на огляді",isOn:Binding(get:{p.noCharts == false},set:{v in s.changeAppearance { $0.noCharts = !v }}))
                Picker("Іконки платежів",selection:binding(\.modernPaymentIcons,"black")) { Text("Чорні · золото").tag("black");Text("Кольорові").tag("color") }
            }
            Section("Мої пресети") {
                TextField("Назва пресета",text:$presetName)
                Button("Зберегти поточний стиль") {
                    let name=String(presetName.trimmingCharacters(in:.whitespacesAndNewlines).prefix(60))
                    guard !name.isEmpty else { return }
                    s.changeAppearance { prefs in var saved=prefs.designPresets ?? [:];saved[name]=prefs.finamiStyleSnapshot;prefs.designPresets=saved };presetName=""
                }.disabled(presetName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                ForEach((p.designPresets ?? [:]).keys.sorted(),id:\.self) { name in
                    HStack {
                        Button(name) { if let values=p.designPresets?[name] { s.changeAppearance { prefs in
                            var safe = values
                            safe["design"] = FinamiDesignPolicy.currentDesign(values["design"])
                            prefs.restoreFinamiStyle(safe)
                        } } }.buttonStyle(.borderless)
                        Spacer();Button(role:.destructive) { pendingDelete=name } label:{Image(systemName:"trash").frame(width:44,height:44)}.buttonStyle(.borderless).accessibilityLabel("Видалити пресет " + name)
                    }
                }
                Text("Пресети змінюють лише вигляд. Суми, приватність, порядок рахунків та операції не змінюються.").font(.caption).foregroundStyle(.secondary)
            }
        }.finamiPage().navigationTitle("Розширене оформлення")
        .confirmationDialog("Видалити пресет?",isPresented:Binding(get:{pendingDelete != nil},set:{if !$0 { pendingDelete=nil }}),titleVisibility:.visible) {
            Button("Видалити",role:.destructive) { if let name=pendingDelete { s.changeAppearance { $0.designPresets?.removeValue(forKey:name) } };pendingDelete=nil }
            Button("Скасувати",role:.cancel) { pendingDelete=nil }
        }
    }
}

// Native sheet shared by appearance settings. Selection commits only on an explicit tap.
private struct FinamiAppearanceChoice: Identifiable {
    let id: String
    let title: String
    var detail = ""
    var icon = "circle"
}

enum FinamiAppearanceChoiceKind: String {
    case accent, mode, font, template
    var title: String {
        switch self {
        case .accent: return "Акцент"
        case .mode: return "Режим"
        case .font: return "Шрифт"
        case .template: return "Шаблон карток"
        }
    }
    var hint: String {
        switch self {
        case .accent: return "Вибери колір кнопок та акцентів."
        case .mode: return "Світла або темна тема незалежно від макета."
        case .font: return "Зразки шрифтів на демонстраційних числах."
        case .template: return "Загальний шаблон для карток, які підтримують це налаштування."
        }
    }
    fileprivate var choices: [FinamiAppearanceChoice] {
        switch self {
        case .accent:
            return [.init(id: "preset", title: "За стилем", detail: "Колір обраного дизайну")] + FinamiAccentOption.all.map { .init(id: $0.key, title: $0.title, detail: $0.detail) }
        case .mode:
            return [.init(id: "preset", title: "За дизайном", detail: "Режим обраного стилю", icon: "paintpalette"),
                    .init(id: "system", title: "Системний", detail: "Як у налаштуваннях iPhone", icon: "iphone"),
                    .init(id: "light", title: "Світлий", icon: "sun.max"), .init(id: "dark", title: "Темний", icon: "moon.stars")]
        case .font:
            return [.init(id: "preset", title: "За дизайном"), .init(id: "default", title: "Системний"),
                    .init(id: "rounded", title: "Округлений", detail: "Округлі форми"), .init(id: "serif", title: "Із засічками", detail: "Класичні форми"), .init(id: "monospaced", title: "Моноширинний", detail: "Однакова ширина символів")]
        case .template:
            return FinamiCardTemplate.allCases.map { .init(id: $0.rawValue, title: $0.title) }
        }
    }
    func current(_ p: AppearancePreferences) -> String {
        switch self {
        case .accent: return p.designAccent ?? (p.theme == "Preset" ? "preset" : "legacy")
        case .mode: return p.mode
        case .font: return p.font
        case .template: return p.cardTemplate ?? FinamiCardTemplate.automatic.rawValue
        }
    }
    func apply(_ key: String, to p: inout AppearancePreferences) {
        guard choices.contains(where: { $0.id == key }) else { return }
        switch self {
        case .accent: p.selectFinamiAccent(key)
        case .mode: p.mode = key
        case .font: p.font = key
        case .template: p.cardTemplate = key
        }
    }
}

struct FinamiAppearancePicker: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showing = false
    let kind: FinamiAppearanceChoiceKind
    private var p: AppearancePreferences { s.db.preferences ?? .init() }
    private var design: FinamiDesign { FinamiDesign(rawValue: p.design ?? "Dark Classic") ?? .darkClassic }
    private var selected: String { kind.current(p) }
    private var selectedTitle: String {
        if kind == .accent && selected == "legacy" { return "Попередній акцент" }
        return kind.choices.first(where: { $0.id == selected })?.title ?? selected
    }
    private var identifier: String { "qa.design." + kind.rawValue }
    var body: some View {
        trigger.sheet(isPresented: $showing) { sheetContent }
    }
    private var trigger: some View {
        Button { showing = true } label: {
            HStack(spacing: 8) {
                Text(kind.title).foregroundStyle(.primary)
                Spacer(minLength: 4)
                if kind == .accent { swatch(finamiResolvedAccent(p)) }
                Text(selectedTitle).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind.title)
        .accessibilityValue(selectedTitle)
        .accessibilityIdentifier(identifier)
    }
    private var sheetContent: some View {
        NavigationStack {
            ScrollView { choicesContent }
                .accessibilityIdentifier("qa.design.sheet.scroll")
                .background(finamiScreenBackground(p))
                .finamiPage().navigationTitle(kind.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Скасувати") { showing = false }.accessibilityIdentifier("qa.design.sheet.cancel")
                    }
                }
        }
        .finamiSheetStyle()
    }
    private var choicesContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(kind.hint).font(.subheadline).foregroundStyle(.secondary)
            ForEach(kind.choices) { choice in choiceButton(choice) }
        }.padding()
    }
    private func choiceButton(_ choice: FinamiAppearanceChoice) -> some View {
        let traits: AccessibilityTraits = selected == choice.id ? .isSelected : []
        let rowID: String = identifier + ".option." + choice.id
        return Button(action: { applyChoice(choice.id) }) { choiceRow(choice) }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(choice.title))
            .accessibilityAddTraits(traits)
            .accessibilityIdentifier(rowID)
    }
    private func applyChoice(_ key: String) {
        if s.changeAppearance({ prefs in kind.apply(key, to: &prefs) }) { showing = false }
    }
    private func swatch(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 24, height: 24)
            .overlay { Circle().strokeBorder(Color.primary.opacity(0.16), lineWidth: 1) }
            .accessibilityHidden(true)
    }
    private func choiceRow(_ choice: FinamiAppearanceChoice) -> some View {
        HStack(spacing: 12) {
            sample(choice).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(choice.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                if !choice.detail.isEmpty { Text(choice.detail).font(.caption).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: selected == choice.id ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected == choice.id ? finamiResolvedAccent(p) : Color.secondary)
                .accessibilityHidden(true)
        }
        .padding(12).frame(minHeight: 52)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(selected == choice.id ? finamiResolvedAccent(p) : Color.primary.opacity(0.07), lineWidth: 1).allowsHitTesting(false) }
        .contentShape(Rectangle())
    }
    @ViewBuilder private func sample(_ choice: FinamiAppearanceChoice) -> some View {
        switch kind {
        case .accent:
            swatch(finamiDesignAccent(choice.id) ?? design.tint).frame(width: 54)
        case .mode:
            let dark = choice.id == "dark" || (choice.id == "preset" && design.scheme == .dark)
            if choice.id == "system" {
                Image(systemName: choice.icon).foregroundStyle(.primary).frame(width: 54, height: 36)
            } else {
                Image(systemName: choice.icon).foregroundStyle(dark ? Color.white : Color.black)
                    .frame(width: 54, height: 36).background(dark ? Color(white: 0.15) : Color.white, in: RoundedRectangle(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.35)) }
            }
        case .font:
            Text("Аа 42").font(.system(.subheadline, design: sampleFont(choice.id)).weight(.semibold)).frame(minWidth: 54, minHeight: 36)
        case .template:
            Image(systemName: "creditcard.fill").foregroundStyle(.primary).frame(width: 54, height: 36)
                .modifier(FinamiCardStyle(tint: finamiResolvedAccent(p), template: choice.id))
        }
    }
    private func sampleFont(_ key: String) -> Font.Design {
        switch key {
        case "rounded": return .rounded
        case "serif": return .serif
        case "monospaced": return .monospaced
        case "preset": return design.font
        default: return .default
        }
    }
}

struct FinamiAccentPicker: View {
    var body: some View { FinamiAppearancePicker(kind: .accent) }
}
