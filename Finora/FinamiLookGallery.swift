import SwiftUI

// «Дизайн»: a big preview of the person's own home in the chosen style, the eight styles, «Застосувати», the settings that
// belong to the look, and the choices of input that used to be on the removed page «Finami Design».

/// What "return" restores. Privacy, filters and financial data are never part of a style.
struct FinamiDesignUndo {
    let title: String
    let style: [String: String]
    let simpleHome: Bool?
    let charts: [String: String]?
}

/// The «Світла / Темна / Авто» choice . Stored in the existing `mode`; no new data.
/// «За дизайном» (preset) shows as the theme the design itself uses.
func finamiThemeChoice(_ p: AppearancePreferences, design: FinamiDesign) -> String {
    switch p.mode {
    case "light", "dark", "system": return p.mode
    default: return design.scheme == .dark ? "dark" : design.scheme == .light ? "light" : "system"
    }
}

struct FinamiLookGallery: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.colorScheme) private var scheme
    @State private var chosen: FinamiDesign?
    @State private var undo: FinamiDesignUndo?

    private var prefs: AppearancePreferences { s.db.preferences ?? .init() }
    private var current: FinamiDesign { .shown(prefs.design) }
    private var target: FinamiDesign { chosen ?? current }

    private func step(_ value: Int) {
        let all = FinamiDesign.looks
        guard let index = all.firstIndex(of: target) else { chosen = all.first; return }
        chosen = all[(index + value + all.count) % all.count]
    }
    private func apply() {
        let design = target
        guard FinamiDesign.readyLooks.contains(design), design != current else { return }
        let before = prefs
        let saved = FinamiDesignUndo(title: current.title, style: before.finamiStyleSnapshot, simpleHome: before.simpleHome, charts: before.designReportCharts)
        // Only the skin changes: font, accent, layout and the simple home stay as they were.
        let applied = s.changeAppearance { p in _ = p.chooseLook(design.rawValue) }
        guard applied else { return }
        undo = FinamiDesignPolicy.readyLooks.contains(saved.style["design"] ?? "") ? saved : nil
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
        if restored { undo = nil; chosen = nil }
    }

    // MARK: Preview and styles

    private var previewPreferences: AppearancePreferences {
        var copy = prefs
        copy.design = target.rawValue
        return copy
    }

    /// The real home in the chosen style, with the same data and the same hidden amounts; it cannot be tapped.
    @ViewBuilder private var preview: some View {
        let width: CGFloat = 230, height: CGFloat = 420, scale = width / 390
        let previewScheme: ColorScheme = target.appliedScheme(mode: prefs.mode) ?? scheme
        ZStack(alignment: .top) {
            FinamiLookBackdrop()
            FinamiLookHome().frame(width: 390, height: height / scale, alignment: .top)
        }
        .frame(width: 390, height: height / scale).scaleEffect(scale, anchor: .topLeading).frame(width: width, height: height, alignment: .topLeading)
        .environment(\.finamiTheme, FinamiTheme(design: target, preferences: previewPreferences)).environment(\.colorScheme, previewScheme)
        .allowsHitTesting(false).accessibilityHidden(true)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(look.line, lineWidth: 1) }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 24).onEnded { value in
            if value.translation.width < -40 { step(1) } else if value.translation.width > 40 { step(-1) }
        })
        .frame(maxWidth: .infinity)
        .accessibilityElement().accessibilityLabel("Прев’ю: " + target.title).accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
    }
    private func swatch(_ design: FinamiDesign) -> some View {
        let night = design == .finamiNight
        // A painted skin shows its own page and card in the theme the app will use; «Акцент» and «Нічний» keep their drawn swatches.
        let own = FinamiLookSkin(design).painted ? FinamiStudioTokens.resolve(design.rawValue, dark: (design.appliedScheme(mode: prefs.mode) ?? scheme) == .dark) : nil
        let page: UInt32 = own?.background ?? (night ? 0x0E0F12 : 0x0D1A40), card: UInt32 = own?.surface ?? (night ? 0x1C1D22 : 0x18234C)
        return ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(finamiPaletteColor(page))
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(finamiPaletteColor(card)).padding(8)
            Circle().fill(design.tint).frame(width: 12, height: 12).padding(6)
        }.frame(width: 52, height: 52)
    }
    private var styles: some View {
        VStack(alignment: .leading, spacing: 10) {
            // One list of eight (owner, 2026-12-23): a name and its second version stand one under the other.
            Text("Стилі").font(.caption.weight(.semibold)).foregroundStyle(look.muted).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            styleRow(FinamiDesign.claudeLooks)
            styleRow(FinamiDesign.gptLooks)
        }
    }
    private func styleRow(_ designs: [FinamiDesign]) -> some View {
        HStack(spacing: 6) {
            ForEach(designs, id: \.self) { design in
                let selected = design == target
                Button { chosen = design } label: {
                    VStack(spacing: 5) {
                        swatch(design)
                            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? look.accent : .clear, lineWidth: 2.5).padding(-3) }
                        Text(design.title).font(.footnote.weight(selected ? .semibold : .regular)).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.8)
                        Text(design == current ? "зараз" : " ").font(.caption2).foregroundStyle(look.muted)
                    }.frame(maxWidth: .infinity, minHeight: 88).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(design.title + (design == current ? ", обрано зараз" : ""))
                    .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.look.design.\(design.rawValue)")
            }
        }
    }

    // MARK: Settings of the look

    private func setting(_ title: String, value: String) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(look.ink)
            Spacer(minLength: 8)
            Text(value).foregroundStyle(look.muted)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
        }.font(.subheadline).frame(minHeight: 48).contentShape(Rectangle())
    }
    private var theme: some View {
        let choice = finamiThemeChoice(prefs, design: current)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Тема").font(.subheadline).foregroundStyle(look.ink)
            FinamiLookSegments(options: [(value: "light", title: "Світла"), (value: "dark", title: "Темна"), (value: "system", title: "Авто")],
                               selection: Binding(get: { choice }, set: { value in s.changeAppearance { $0.mode = value } }))
                .accessibilityIdentifier("qa.look.design.theme")
        }.padding(.vertical, 8)
    }
    private var background: some View {
        let stored = prefs.lookBackground.flatMap(FinamiLookBackground.init(rawValue:))
        return Menu {
            Picker("Фон", selection: Binding(get: { stored?.rawValue ?? "" }, set: { value in s.changeAppearance { $0.lookBackground = value.isEmpty ? nil : value } })) {
                Text("За стилем").tag("")
                ForEach(FinamiLookBackground.allCases) { Text($0.title).tag($0.rawValue) }
            }
        } label: { setting("Фон", value: stored?.title ?? "за стилем") }.accessibilityIdentifier("qa.look.design.background")
    }
    private var accent: some View {
        let selected = prefs.designAccent ?? "preset"
        return VStack(alignment: .leading, spacing: 6) {
            Text("Колір акценту").font(.subheadline).foregroundStyle(look.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(["preset"] + FinamiDesignPolicy.accents, id: \.self) { key in
                        let color = key == "preset" ? current.tint : finamiDesignAccent(key) ?? current.tint
                        Button { s.changeAppearance { $0.selectFinamiAccent(key) } } label: {
                            ZStack {
                                Circle().fill(color).frame(width: 28, height: 28)
                                if key == "preset" { Image(systemName: "sparkles").font(.caption2.weight(.bold)).foregroundStyle(.white) }
                                if key == selected { Circle().strokeBorder(look.ink, lineWidth: 2).frame(width: 36, height: 36) }
                            }.frame(width: 44, height: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(key == "preset" ? "Колір стилю" : "Колір " + key).accessibilityAddTraits(key == selected ? .isSelected : [])
                    }
                }
            }
        }.padding(.vertical, 6)
    }
    private var font: some View {
        let fonts = [("preset", "За стилем"), ("default", "Системний"), ("rounded", "Округлений"), ("serif", "Із засічками"), ("monospaced", "Моноширинний")]
        return Menu {
            Picker("Шрифт", selection: Binding(get: { prefs.font }, set: { value in s.changeAppearance { $0.font = value } })) {
                ForEach(fonts, id: \.0) { Text($0.1).tag($0.0) }
            }
        } label: { setting("Шрифт", value: fonts.first { $0.0 == prefs.font }?.1 ?? "За стилем") }.accessibilityIdentifier("qa.look.design.font")
    }
    private func choice(_ title: String, _ key: WritableKeyPath<AppearancePreferences, Bool?>, usual: Bool, id: String) -> some View {
        Toggle(title, isOn: Binding(get: { prefs[keyPath: key] ?? usual }, set: { value in s.changeAppearance { $0[keyPath: key] = value } }))
            .font(.subheadline).foregroundStyle(look.ink).frame(minHeight: 48).accessibilityIdentifier("qa.look.design." + id)
    }
    private var input: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Введення операцій").font(.caption.weight(.semibold)).foregroundStyle(look.muted).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            FinamiLookCard(padding: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    choice("Питати перед збереженням", \.designEditorConfirm, usual: false, id: "confirm")
                    Divider().overlay(look.line)
                    choice("Пропонувати останній рахунок", \.designEditorLastAccountEnabled, usual: false, id: "lastAccount")
                    Divider().overlay(look.line)
                    Label("Системна клавіатура iPhone · калькулятор окремо", systemImage: "keyboard")
                        .font(.footnote).foregroundStyle(look.muted).padding(.vertical, 10)
                }
            }
        }
    }
    private var settings: some View {
        FinamiLookCard(padding: 14) {
            VStack(alignment: .leading, spacing: 0) {
                theme
                Divider().overlay(look.line)
                background
                Divider().overlay(look.line)
                accent
                Divider().overlay(look.line)
                Toggle("Компактні іконки меню", isOn: Binding(get: { prefs.menuCompact ?? false }, set: { value in s.changeAppearance { $0.menuCompact = value } }))
                    .font(.subheadline).foregroundStyle(look.ink).frame(minHeight: 48).accessibilityIdentifier("qa.look.design.smallIcons")
                HStack(spacing: 12) {
                    FinamiLookIcon(symbol: "wallet.pass", mark: .blue, side: prefs.menuCompact == true ? 24 : 30, rounded: true)
                    Text("Рахунки").font(.subheadline).foregroundStyle(look.ink)
                    Spacer()
                    Text("Приклад").font(.caption).foregroundStyle(look.muted)
                }.frame(minHeight: 48).accessibilityElement(children: .combine)
                Group {
                    Divider().overlay(look.line)
                    font
                    Divider().overlay(look.line)
                    Toggle("Діаграми", isOn: Binding(get: { prefs.noCharts != true }, set: { value in s.changeAppearance { $0.noCharts = !value } }))
                        .font(.subheadline).foregroundStyle(look.ink).frame(minHeight: 48).accessibilityIdentifier("qa.look.design.charts")
                    Divider().overlay(look.line)
                    NavigationLink { FinamiHiddenAmountsView() } label: { setting("Приватність сум", value: "") }.buttonStyle(.plain).accessibilityIdentifier("qa.look.design.privacy")
                }
                if let undo {
                    Divider().overlay(look.line)
                    Button("Повернути як було · «\(undo.title)»") { restore(undo) }.font(.subheadline.weight(.semibold)).foregroundStyle(look.accent)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).accessibilityIdentifier("qa.design.undo")
                }
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                preview
                VStack(spacing: 3) {
                    Text(target.title).font(.title3.weight(.bold)).foregroundStyle(look.ink)
                    Text(target.description).font(.footnote).foregroundStyle(look.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity)
                styles
                Text("Натисни стиль або гортай велике прев’ю").font(.footnote).foregroundStyle(look.muted).frame(maxWidth: .infinity)
                Button(target == current ? "Цей стиль уже вибрано" : "Застосувати «\(target.title)»") { apply() }
                    .buttonStyle(FinamiLookButtonStyle(role: .main(.blue), height: 52)).disabled(target == current)
                    .accessibilityIdentifier("qa.look.design.apply")
                settings
                input
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .accessibilityIdentifier("qa.look.design.scroll")
        .finamiPage().navigationTitle("Дизайн").navigationBarTitleDisplayMode(.inline)
    }
}
