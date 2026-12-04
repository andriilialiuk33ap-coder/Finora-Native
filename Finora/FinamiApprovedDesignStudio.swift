import SwiftUI

/// A small picture of the real home screen: its colours, main block and dock. All amounts are invented.
struct FinamiDesignThumbnail: View {
    let design: FinamiDesign
    var width: CGFloat = 96
    private let canvas = CGSize(width: 156, height: 316)
    private var scheme: ColorScheme { design.scheme ?? .light }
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

/// A large preview of the chosen design, then the main designs. All others are in a section that can be opened.
struct FinamiDesignGallery: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    // nil until the user taps a design, so opening the screen never offers a change by itself.
    @Binding var chosen: FinamiDesign?
    @Binding var pro: Bool
    private var current: FinamiDesign { FinamiDesign(rawValue: s.db.preferences?.design ?? "Dark Classic") ?? .darkClassic }
    private var shown: FinamiDesign { chosen ?? current }
    // nil follows the design in use, so its check mark is not hidden in a closed section.
    @State private var othersOpen: Bool?
    @State private var previousOpen: Bool?
    private var showsPrevious: Bool { previousOpen ?? (!current.isStudio && current != .darkClassic) }
    private var usesOther: Bool { FinamiDesign.others.contains(current) }
    private var showsOthers: Bool { othersOpen ?? usesOther }
    private var othersDetail: String { usesOther ? "Зараз: " + current.title : "Усього: \(FinamiDesign.others.count)" }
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
            Text(shown.title).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
            Label(shown == current ? "Використовується зараз" : shown.scheme == .dark ? "Темний" : "Світлий", systemImage: shown == current ? "checkmark.circle.fill" : shown.scheme == .dark ? "moon.stars" : "sun.max")
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(caption(shown)).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).accessibilityIdentifier("qa.design.chosen")
    }
    private func option(_ design: FinamiDesign) -> some View {
        let selected = shown == design
        return Button { chosen = design } label: {
            VStack(spacing: 8) {
                FinamiDesignThumbnail(design: design)
                    .overlay(alignment: .topTrailing) {
                        if current == design { Image(systemName: "checkmark.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(Color.white, Color.accentColor).padding(6) }
                    }
                    .padding(4)
                    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2.5) }
                Text(design.title).font(.caption.weight(selected ? .semibold : .regular)).foregroundStyle(.primary)
                    .multilineTextAlignment(.center).lineLimit(2, reservesSpace: true).frame(width: 104)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(design.title).accessibilityValue(current == design ? "Використовується зараз" : "")
            .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.design.option." + design.rawValue)
    }
    private func row(_ designs: [FinamiDesign]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) { ForEach(designs) { option($0) } }
        }
    }
    private var othersToggle: some View {
        Button { othersOpen = !showsOthers } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Інші дизайни").font(.headline)
                    Text(othersDetail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: showsOthers ? "chevron.up" : "chevron.down").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Інші дизайни. " + othersDetail).accessibilityValue(showsOthers ? "Показано" : "Приховано")
            .accessibilityIdentifier("qa.design.others")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Студія дизайну").font(.title3.bold())
                Text("Торкнися дизайну, щоб побачити його. Після кнопки «Застосувати» він змінить усі сторінки Finami.").font(.caption).foregroundStyle(.secondary)
            }
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 16) { FinamiDesignThumbnail(design: shown, width: 150).frame(maxWidth: .infinity); information }
                } else {
                    HStack(alignment: .center, spacing: 18) { FinamiDesignThumbnail(design: shown, width: 150); information }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("1. Finami Clarity").font(.headline).accessibilityAddTraits(.isHeader)
                Text("Тихий преміальний інтерфейс").font(.caption).foregroundStyle(.secondary)
                row(FinamiDesign.clarity)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("2. Finami Finance Studio").font(.headline).accessibilityAddTraits(.isHeader)
                Text("Прогноз, бюджет і фінансові модулі").font(.caption).foregroundStyle(.secondary)
                row(FinamiDesign.financeStudio)
            }
            VStack(alignment: .leading, spacing: 10) {
                Button { previousOpen = !showsPrevious } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Попередні дизайни").font(.headline)
                            Text("8 варіантів B126 · збережено для сумісності").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: showsPrevious ? "chevron.up" : "chevron.down")
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("qa.design.previous").accessibilityValue(showsPrevious ? "Показано" : "Приховано")
                if showsPrevious {
                    Text("Structured Ledger").font(.subheadline.weight(.semibold))
                    row(FinamiDesign.structured)
                    Text("Expressive Flow").font(.subheadline.weight(.semibold))
                    row(FinamiDesign.expressive)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                othersToggle
                if showsOthers { row(FinamiDesign.others) }
            }
            if !shown.hasOwnHome {
                VStack(alignment: .leading, spacing: 6) {
                    Picker("Вміст головної", selection: $pro) {
                        Text("Основне").tag(false)
                        Text("Більше аналітики").tag(true)
                    }.pickerStyle(.segmented).accessibilityIdentifier("qa.design.detail")
                    Text(pro ? "Більше показників, таблиць і лімітів" : "Прості блоки без зайвих показників").font(.caption).foregroundStyle(.secondary)
                }
            }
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
    private var changesDetail: Bool { !target.hasOwnHome && FinamiDesign.approved.contains(target) && pro != (s.db.preferences?.designDashboard == "analytics") }
    private var changed: Bool { target != current || changesDetail }

    private func apply() {
        let design = target, detailed = design.hasOwnHome ? false : pro
        let before = s.db.preferences ?? .init()
        let saved = FinamiDesignUndo(title: current.title, style: before.finamiStyleSnapshot, simpleHome: before.simpleHome, charts: before.designReportCharts)
        let applied = s.changeAppearance { p in
            let previousAccent = p.designAccent
            let previousMode = p.mode
            let previousFont = p.font
            p.applyFinamiDesign(design.rawValue)
            if let previousAccent { p.selectFinamiAccent(previousAccent) }
            if ["preset", "system", "light", "dark"].contains(previousMode) { p.mode = previousMode }
            if design.isOriginalNext && previousMode == "system" { p.mode = "preset" }
            if design.isStudio {
                p.mode = "preset"; p.font = "preset"; p.theme = "Preset"; p.designAccent = nil
                p.setDesignStyle("bankingSplit", for: "accounts")
                p.setDesignStyle("bankingPro", for: "editor")
                p.setDesignStyle("timelineProgressPro", for: "installments")
                p.setDesignStyle("compactList", for: "subscriptions")
                p.setDesignStyle("calendarPro", for: "calendar")
                p.setDesignStyle("financePro", for: "reports")
                p.setDesignChart("Donut", block: "categories")
                p.setDesignChart("Bar Chart", block: "periods")
            }
            if ["preset", "default", "rounded", "serif", "monospaced"].contains(previousFont) { p.font = previousFont }
            if design.isStudio, let previousCharts = before.noCharts { p.noCharts = previousCharts }
            p.simpleHome = false
            p.designDashboard = detailed ? "analytics" : "premium"
            p.setDesignStyle(detailed ? "compactLedger" : "classicPremium", for: "operations")
            if !design.isStudio { p.setDesignStyle(detailed ? "analyticsBento" : "original", for: "reports") }
            p.modernCompactSpacing = detailed
            if design.isOriginalNext {
                p.setDesignStyle("bankingPro", for: "editor")
                p.setDesignStyle("timelineProgressPro", for: "installments")
                p.setDesignStyle("premiumCards", for: "subscriptions")
                p.setDesignStyle(detailed ? "analyticsBento" : "financePro", for: "reports")
                p.setDesignStyle("calendarPro", for: "calendar")
                p.setDesignChart("Donut", block: "categories")
                p.setDesignChart("Bar Chart", block: "periods")
            }
            if design == .darkClassic {
                p.cardTemplate = "За дизайном"
                p.designLowEffects = true
                p.designLayout = "cards"
                p.modernAccountGrid = false
            }
        }
        guard applied else { return }
        undo = saved
        chosen = nil
    }
    private func restore(_ value: FinamiDesignUndo) {
        let restored = s.changeAppearance { p in
            p.restoreFinamiStyle(value.style)
            p.simpleHome = value.simpleHome
            p.designReportCharts = value.charts
        }
        guard restored else { return }
        pro = s.db.preferences?.designDashboard == "analytics"
        undo = nil
        chosen = nil
    }
    var body: some View {
        if changed || undo != nil {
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
