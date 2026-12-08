import SwiftUI

/// A small picture of the real home screen: its colours, main block and dock. All amounts are invented.
struct FinamiDesignThumbnail: View {
    let design: FinamiDesign
    var width: CGFloat = 96
    /// The theme chosen on the «Дизайн» page; nil keeps the design's own one.
    var forcedScheme: ColorScheme? = nil
    private let canvas = CGSize(width: 156, height: 316)
    private var scheme: ColorScheme { forcedScheme ?? design.scheme ?? .light }
    private var ink: Color { scheme == .dark ? .white : finamiPaletteColor(0x1B1D22) }
    private var surface: Color { finamiDesignSurface(design, scheme: scheme) }
    private var preferences: AppearancePreferences {
        var value = AppearancePreferences()
        value.design = design.rawValue
        return value
    }
    private func bar(_ width: CGFloat, _ color: Color, height: CGFloat = 5) -> some View {
        Capsule().fill(color).frame(width: width, height: height)
    }
    private func line(_ color: Color, _ width: CGFloat) -> some View {
        HStack { bar(width, color.opacity(0.55)); Spacer(minLength: 0); bar(24, color.opacity(0.8)) }
    }

    private var dailyLimit: some View {
        let palette = FinamiSignaturePalette.dailyLimit(scheme)
        return VStack(alignment: .leading, spacing: 12) {
            bar(56, palette.muted.opacity(0.7))
            VStack(alignment: .leading, spacing: 5) {
                bar(78, palette.ink.opacity(0.8))
                Text("1 000 ₴").font(.system(size: 31, weight: .semibold)).foregroundStyle(design.tint)
                bar(104, palette.muted.opacity(0.6), height: 4)
            }
            FinamiBudgetBar(spent: 0.59, elapsed: 0.6, fill: design.tint, track: palette.track, mark: palette.ink).scaleEffect(y: 0.6)
            line(palette.ink, 62)
            line(palette.ink, 48)
            bar(52, palette.ink.opacity(0.8)).padding(.top, 4)
            line(palette.ink, 44)
            line(palette.ink, 34)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                HStack(spacing: 8) {
                    Capsule().fill(palette.active).frame(width: 34, height: 18)
                    ForEach(0..<4, id: \.self) { _ in Circle().fill(palette.dockInk.opacity(0.8)).frame(width: 6, height: 6) }
                }.padding(4).frame(maxWidth: .infinity, alignment: .leading).background(palette.dock, in: Capsule())
                Circle().fill(design.tint).frame(width: 25, height: 25)
            }
        }.padding(12).padding(.top, 8).background(palette.background)
    }
    private var wallet: some View {
        let palette = FinamiSignaturePalette.wallet(scheme)
        let cards: [UInt32] = [0xE8B445, 0x245C4E, 0xA8432A]
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                bar(50, palette.muted.opacity(0.7))
                Text("84 650 ₴").font(.system(size: 19, weight: .bold)).foregroundStyle(palette.ink)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(12).padding(.top, 8)
            VStack(spacing: -12) {
                ForEach(cards, id: \.self) { card in
                    RoundedRectangle(cornerRadius: 10).fill(finamiPaletteColor(card)).frame(height: 40)
                        .overlay(alignment: .top) { HStack { bar(36, .white.opacity(0.8)); Spacer(); bar(24, .white.opacity(0.8)) }.padding(10) }
                }
                VStack(alignment: .leading, spacing: 6) {
                    bar(54, .white.opacity(0.8))
                    Text("62 300 ₴").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                    HStack(spacing: 4) { ForEach(0..<3, id: \.self) { index in RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(index == 0 ? 1 : 0.2)).frame(height: 16) } }
                }.padding(10).padding(.bottom, 12).background(finamiPaletteColor(0x5B2E5E), in: RoundedRectangle(cornerRadius: 10))
            }.padding(.horizontal, 6)
            VStack(spacing: 9) {
                line(.white, 60)
                line(.white, 44)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 6).fill(index == 2 ? palette.active : palette.dockInk.opacity(0.35)).frame(width: index == 2 ? 26 : 8, height: index == 2 ? 20 : 8).frame(maxWidth: .infinity)
                    }
                }
            }.padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.dock, in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14)).padding(.top, -12)
        }.background { VStack(spacing: 0) { palette.background; palette.dock } }
    }
    private var heroFill: AnyShapeStyle {
        if design == .finamiCrimson { return AnyShapeStyle(LinearGradient(colors: [Color.black.opacity(0.75), design.tint], startPoint: .topLeading, endPoint: .bottomTrailing)) }
        return AnyShapeStyle(surface)
    }
    private var dock: some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                Group {
                    if design.usesConceptLayout && index == 2 {
                        Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(ink)
                            .frame(width: 22, height: 22).background(design.tint.opacity(0.28), in: Circle()).overlay { Circle().strokeBorder(design.tint, lineWidth: 1) }
                    } else {
                        RoundedRectangle(cornerRadius: 3).fill(index == 0 ? design.tint : ink.opacity(0.35)).frame(width: 12, height: 10)
                    }
                }.frame(maxWidth: .infinity)
            }
        }.frame(height: 32).background(surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(design.tint.opacity(0.25), lineWidth: 1) }
    }
    private var modular: some View {
        let radius = min(14, design.corner * 0.55)
        let heroInk: Color = design == .finamiCrimson ? .white : ink
        return VStack(alignment: .leading, spacing: 8) {
            bar(52, ink.opacity(0.8), height: 7).padding(.top, 8)
            VStack(alignment: .leading, spacing: 6) {
                bar(44, heroInk.opacity(0.6))
                Text("84 650 ₴").font(.system(size: 20, weight: .bold)).foregroundStyle(heroInk)
                bar(70, design == .finamiCrimson ? Color.white.opacity(0.8) : design.tint)
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(heroFill, in: RoundedRectangle(cornerRadius: radius))
                .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(design.tint.opacity(0.45), lineWidth: 1) }
            if design == .bentoFocus || design == .sapphireBlue {
                HStack(spacing: 8) { ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: radius).fill(surface).frame(height: 44).overlay { bar(30, design.tint) } } }
            }
            VStack(spacing: 11) { line(ink, 56); line(ink, 42); line(ink, 50) }
                .padding(10).background(surface, in: RoundedRectangle(cornerRadius: radius))
                .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(design.tint.opacity(0.18), lineWidth: 1) }
            Spacer(minLength: 0)
            dock
        }.padding(10).background { FinamiScreenBackground(preferences: preferences) }
    }
    var body: some View {
        let scale = width / canvas.width
        Group {
            if design.isStudio, let palette = FinamiHomePalette.of(design, scheme) { FinamiStudioThumbnail(design: design, palette: palette) }
            else if let palette = FinamiHomePalette.of(design, scheme) { FinamiHomeThumbnail(design: design, palette: palette) }
            else if design == .dailyLimit { dailyLimit } else if design == .walletStack { wallet } else { modular }
        }
        .frame(width: canvas.width, height: canvas.height)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color.primary.opacity(0.16), lineWidth: 1) }
        .environment(\.colorScheme, scheme)
        // The picture keeps its proportions with any text size.
        .environment(\.dynamicTypeSize, .large)
        .scaleEffect(scale)
        .frame(width: width, height: canvas.height * scale)
        .accessibilityHidden(true)
    }
}

/// What "return" restores. Privacy, filters and financial data are never part of a style.
struct FinamiDesignUndo {
    let title: String
    let style: [String: String]
    let simpleHome: Bool?
    let charts: [String: String]?
}

/// The «Світла / Темна / Авто» choice for all eight styles (T1). Stored in the existing `mode`; no new data.
/// «За дизайном» (preset) shows as the theme the design itself uses.
func finamiThemeChoice(_ p: AppearancePreferences, design: FinamiDesign) -> String {
    switch p.mode {
    case "light", "dark", "system": return p.mode
    default: return design.scheme == .dark ? "dark" : design.scheme == .light ? "light" : "system"
    }
}

/// P3: a card per family with its four styles side by side, then the chosen style and the theme switch.
struct FinamiDesignGallery: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var systemScheme
    // nil until the user taps a design, so opening the screen never offers a change by itself.
    @Binding var chosen: FinamiDesign?
    @Binding var pro: Bool
    private var current: FinamiDesign { FinamiDesign(rawValue: s.db.preferences?.design ?? "Dark Classic") ?? .darkClassic }
    private var shown: FinamiDesign { chosen ?? (current.isStudio ? current : (current.replacement ?? .ivoryLedger)) }
    private func caption(_ design: FinamiDesign) -> String {
        switch design {
        case .gridPrecision, .ledgerCompact, .titaniumMono, .studioCrisp: return "1. Structured Ledger: чітка сітка, у центрі цифри. " + design.description + ". Дизайн змінює всі сторінки."
        case .crimsonPulse, .auroraSurface, .bentoAnalytics, .bankClassic: return "2. Expressive Flow: виразні картки й аналітика. " + design.description + ". Дизайн змінює всі сторінки."
        case .testMain: return "Ясний: перше, що видно, скільки можна витратити сьогодні. Далі швидкі дії, найближчі платежі й сьогоднішні операції. Це тест основного дизайну: його ввімкнено, лише якщо ти його застосуєш."
        case .dailyLimit: return "Перше, що видно: скільки ще можна витратити сьогодні. Далі заплановані платежі та сьогоднішні операції. Потрібен місячний бюджет."
        case .walletStack: return "Рахунки лежать стопкою. Торкнися картки, щоб побачити її залишок, операції та швидкі дії."
        case .horizon: return "Лінія показує, як змінювалися власні кошти і що залишиться після платежів до кінця місяця."
        case .monthRoute: return "Доходи, сьогоднішній день і майбутні платежі йдуть один за одним. Біля них видно залишок."
        case .monthStack: return "Колонка показує, скільки отримано, на що витрачено і що залишилося. Доходи можна ввімкнути на головній."
        case .accountBars: return "Що більше грошей на рахунку, то довша смуга. Кредит показано окремо."
        case .mosaic: return "Кошти, бюджет, кредит, витрати за день і платежі в блоках різного розміру."
        case .heatMap: return "Колір дня показує витрати. Торкнися дня, щоб побачити його операції або заплановані платежі."
        case .levels: return "Три колонки: залишок бюджету, вільний кредит і найближча ціль. Показано лише те, що є у твоїх даних."
        case .nowAndLater: return "Ліворуч сьогоднішній день, праворуч кінець місяця після платежів. Щоденні витрати не враховано."
        case .darkClassic: return "Звичний вигляд Finami без змін."
        case .finamiCrimson: return "Контрастний світлий стиль із малиновим акцентом."
        case .auroraGlass: return "Скляні поверхні та м’які світлі переходи."
        case .bentoFocus: return "Модульні блоки й смарагдовий акцент."
        default: return design.description
        }
    }
    @ViewBuilder private var information: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Активний стиль: " + current.title).font(.headline).fixedSize(horizontal: false, vertical: true)
            if shown != current { Text("Обрано: " + shown.title + " · ще не застосовано").font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
            Label(shown == current ? "Використовується зараз" : shown.scheme == .dark ? "Темний" : shown.scheme == .light ? "Світлий" : "Як у системі", systemImage: shown == current ? "checkmark.circle.fill" : shown.scheme == .dark ? "moon.stars" : shown.scheme == .light ? "sun.max" : "circle.lefthalf.filled")
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(caption(shown)).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).accessibilityIdentifier("qa.design.chosen")
    }
    private var preferences: AppearancePreferences { s.db.preferences ?? .init() }
    private var theme: Binding<String> {
        Binding(get: { finamiThemeChoice(preferences, design: shown) }, set: { value in
            guard ["light", "dark", "system"].contains(value) else { return }
            s.changeAppearance { $0.mode = value }
        })
    }
    /// The thumbnails show the theme picked below; «За дизайном» keeps each design's own.
    private var thumbnailScheme: ColorScheme? {
        switch preferences.mode {
        case "light": return .light
        case "dark": return .dark
        case "system": return systemScheme
        default: return nil
        }
    }
    private var themeSwitch: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Тема").font(.subheadline.weight(.semibold))
            Picker("Тема", selection: theme) {
                Label("Світла", systemImage: "sun.max").tag("light")
                Label("Темна", systemImage: "moon.stars").tag("dark")
                Label("Авто", systemImage: "circle.lefthalf.filled").tag("system")
            }.pickerStyle(.segmented).accessibilityIdentifier("qa.design.theme")
            Text("Діє для всіх восьми стилів. «Авто» — як у налаштуваннях iPhone.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func option(_ design: FinamiDesign) -> some View {
        let selected = shown == design
        // Four 62 pt pictures with the card padding still fit a 375 pt screen inside a grouped form.
        let width: CGFloat = typeSize >= .xxLarge ? 96 : 62
        return Button { chosen = design } label: {
            VStack(spacing: 6) {
                FinamiDesignThumbnail(design: design, width: width, forcedScheme: thumbnailScheme)
                    .overlay(alignment: .topTrailing) {
                        if current == design { Image(systemName: "checkmark.circle.fill").font(.footnote).symbolRenderingMode(.palette).foregroundStyle(Color.white, Color.accentColor).padding(3) }
                    }
                    .padding(3)
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2).allowsHitTesting(false) }
                Text(design.title).font(.caption2.weight(selected ? .semibold : .regular)).foregroundStyle(.primary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(design.title).accessibilityValue(current == design ? "Використовується зараз" : "")
            .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.design.option." + design.rawValue)
    }
    /// Four styles side by side and never scrolled sideways, so every option stays on screen for VoiceOver and the UI tests.
    /// Large text gets two columns.
    private func row(_ designs: [FinamiDesign]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize >= .xxLarge ? 2 : 4), spacing: 12) {
            ForEach(designs) { option($0) }
        }
    }
    private func family<Options: View>(_ title: String, _ detail: String, @ViewBuilder options: () -> Options) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Text(detail).font(.caption).foregroundStyle(.secondary)
            options()
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                FinamiScreenIntro(title: "Обери свій стиль", detail: "Вісім дизайнів у двох напрямах. Зміна оформлення не змінює фінансові записи.", icon: "paintpalette")
                Text("Мініатюри — схеми стандартних макетів, не скриншоти з твоїми даними. «Застосувати» відновить стандартні кольори, форму та стиль обраного дизайну, а обрана тема лишиться. Видимість блоків і фінансові дані не змінюються.").font(.caption).foregroundStyle(.secondary)
            }
            family("Finami Clarity", "Спокійний iOS: чіткі картки та журнал") { row(FinamiDesign.clarity) }
            family("Finami Finance Studio", "Необанк: аналітика, прогноз, бюджет") { row(FinamiDesign.financeStudio) }
            VStack(alignment: .leading, spacing: 14) {
                information
                themeSwitch
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }.padding(.vertical, 6)
    }
}

/// Stays visible while the list scrolls, so a design can be applied without searching for the button.
struct FinamiDesignApplyBar: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Binding var chosen: FinamiDesign?
    @Binding var pro: Bool
    @Binding var undo: FinamiDesignUndo?
    private var current: FinamiDesign { FinamiDesign(rawValue: s.db.preferences?.design ?? "Dark Classic") ?? .darkClassic }
    private var target: FinamiDesign { chosen ?? current }
    private var changed: Bool { target.isStudio && target != current }

    private func apply() {
        let design = target
        guard design.isStudio else { return }
        let before = s.db.preferences ?? .init()
        let saved = FinamiDesignUndo(title: current.title, style: before.finamiStyleSnapshot, simpleHome: before.simpleHome, charts: before.designReportCharts)
        let keepTheme = design != current && before.mode != "preset"
        let applied = s.changeAppearance { p in
            p.selectStudioLayout(design.rawValue)
            p.applyStudioBlueprint(design.rawValue)
            // Redesign 2026-12 (T1): switching to another style keeps the theme picked on this page.
            // «Відновити вигляд за дизайном» on the same style still resets it with the rest.
            if keepTheme { p.mode = before.mode }
        }
        guard applied else { return }
        undo = FinamiDesignPolicy.activeDesigns.contains(saved.style["design"] ?? "") ? saved : nil
        chosen = nil
    }
    private func restore(_ value: FinamiDesignUndo) {
        let restored = s.changeAppearance { p in
            var safe = value.style
            safe["design"] = FinamiDesignPolicy.currentDesign(safe["design"])
            p.restoreFinamiStyle(safe)
            p.simpleHome = value.simpleHome
            p.designReportCharts = value.charts
        }
        guard restored else { return }
        pro = s.db.preferences?.designDashboard == "analytics"
        undo = nil
        chosen = nil
    }
    var body: some View {
        if changed || undo != nil || current.isStudio {
            VStack(spacing: 4) {
                if changed {
                    Button(action: apply) {
                        Text("Застосувати «" + target.title + "»").font(.headline).foregroundStyle(Color.white)
                            .multilineTextAlignment(.center).padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, minHeight: 50).background(Color(red: 0.11, green: 0.40, blue: 0.27), in: Capsule())
                    }.buttonStyle(.plain).accessibilityIdentifier("qa.design.apply")
                } else if let undo {
                    HStack {
                        Label("Застосовано", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.medium))
                        Spacer(minLength: 8)
                        Button("Повернути «" + undo.title + "»") { restore(undo) }.font(.subheadline.weight(.semibold)).frame(minHeight: 44).accessibilityIdentifier("qa.design.undo")
                    }
                } else if current.isStudio {
                    Button(action: apply) {
                        Label("Відновити вигляд за дизайном", systemImage: "paintbrush.pointed")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.bordered).accessibilityIdentifier("qa.design.blueprint")
                    Text("Змінює оформлення, не дані та не видимість блоків.").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity).background(.bar)
        }
    }
}

struct FinamiApprovedDesignStudio: View {
    @EnvironmentObject private var s: Store
    @State private var chosen: FinamiDesign?
    @State private var pro = false
    @State private var undo: FinamiDesignUndo?
    @State private var initialized = false

    var body: some View {
        ScrollView { FinamiDesignGallery(chosen: $chosen, pro: $pro).padding() }
            .safeAreaInset(edge: .bottom, spacing: 0) { FinamiDesignApplyBar(chosen: $chosen, pro: $pro, undo: $undo) }
            .finamiPage().navigationTitle("Finami Studio")
            .onAppear {
                guard !initialized else { return }
                initialized = true
                pro = s.db.preferences?.designDashboard == "analytics"
            }
    }
}
