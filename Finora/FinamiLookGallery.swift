import SwiftUI

// «Дизайн» of the new look: a big preview of the person's own home in the chosen style, the four styles, «Застосувати», and
// the settings that belong to the look (theme, background, accent, small icons, brand icons). The eight older styles stay
// reachable under «Попередні вигляди». Claude's four come first, then ChatGPT's four (2026-12-21). Claude's Premium and Hybrid
// are shown but cannot be applied until they are ready.

struct FinamiLookGallery: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.colorScheme) private var scheme
    @State private var chosen: FinamiDesign?
    @State private var undo: FinamiDesignUndo?

    private var prefs: AppearancePreferences { s.db.preferences ?? .init() }
    private var current: FinamiDesign { FinamiDesign(rawValue: prefs.design ?? "") ?? .ivoryLedger }
    private var target: FinamiDesign { chosen ?? (current.isLook ? current : .finamiAccent) }
    private var ready: Bool { FinamiDesign.readyLooks.contains(target) }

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
        Group {
            if ready {
                let previewScheme: ColorScheme = target.scheme ?? (prefs.mode == "dark" ? .dark : prefs.mode == "light" ? .light : scheme)
                ZStack(alignment: .top) {
                    FinamiLookBackdrop()
                    FinamiLookHome(design: target).frame(width: 390, height: height / scale, alignment: .top)
                }
                .frame(width: 390, height: height / scale).scaleEffect(scale, anchor: .topLeading).frame(width: width, height: height, alignment: .topLeading)
                .environment(\.finamiTheme, FinamiTheme(design: target, preferences: previewPreferences)).environment(\.colorScheme, previewScheme)
                .allowsHitTesting(false).accessibilityHidden(true)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "paintbrush.pointed").font(.system(size: 34, weight: .semibold)).foregroundStyle(look.muted)
                    Text("«\(target.title)» ще готується").font(.headline).foregroundStyle(look.ink)
                    Text("Цей стиль з’явиться, коли його закінчать. Поки можна вибрати будь-який інший стиль без позначки «скоро».").font(.footnote).foregroundStyle(look.muted).multilineTextAlignment(.center)
                }.padding(20).frame(width: width, height: height).background(look.row)
            }
        }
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
        // ChatGPT's skins show their own page and card in the current theme; Claude's keep their drawn swatches.
        let gpt = FinamiDesign.gptLooks.contains(design) ? FinamiStudioTokens.resolve(design.rawValue, dark: scheme == .dark || design.scheme == .dark) : nil
        let page: UInt32 = gpt?.background ?? (night ? 0x0E0F12 : 0x0D1A40), card: UInt32 = gpt?.surface ?? (night ? 0x1C1D22 : 0x18234C)
        return ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(finamiPaletteColor(page))
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(finamiPaletteColor(card)).padding(8)
            Circle().fill(design.tint).frame(width: 12, height: 12).padding(6)
        }.frame(width: 52, height: 52)
    }
    /// The name under a swatch: the row already says whose style it is.
    private func name(_ design: FinamiDesign) -> String {
        switch design {
        case .gptAccent: return "Акцент"
        case .gptPremium: return "Premium"
        case .gptHybrid: return "Hybrid"
        case .gptNight: return "Нічний"
        default: return design.title
        }
    }
    private var styles: some View {
        VStack(alignment: .leading, spacing: 10) {
            styleRow("Claude", FinamiDesign.claudeLooks)
            styleRow("ChatGPT", FinamiDesign.gptLooks)
        }
    }
    private func styleRow(_ title: String, _ designs: [FinamiDesign]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(look.muted).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                ForEach(designs, id: \.self) { design in
                    let selected = design == target, ready = FinamiDesign.readyLooks.contains(design)
                    Button { chosen = design } label: {
                        VStack(spacing: 5) {
                            swatch(design).opacity(ready ? 1 : 0.5)
                                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? look.accent : .clear, lineWidth: 2.5).padding(-3) }
                            Text(name(design)).font(.footnote.weight(selected ? .semibold : .regular)).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.8)
                            Text(ready ? (design == current ? "зараз" : " ") : "скоро").font(.caption2).foregroundStyle(look.muted)
                        }.frame(maxWidth: .infinity, minHeight: 88).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(design.title + (ready ? "" : ", ще готується") + (design == current ? ", обрано зараз" : ""))
                        .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.look.design.\(design.rawValue)")
                }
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
    private var settings: some View {
        FinamiLookCard(padding: 14) {
            VStack(alignment: .leading, spacing: 0) {
                theme
                Divider().overlay(look.line)
                background
                Divider().overlay(look.line)
                accent
                Divider().overlay(look.line)
                Toggle("Дрібні іконки", isOn: Binding(get: { prefs.menuCompact ?? false }, set: { value in s.changeAppearance { $0.menuCompact = value } }))
                    .font(.subheadline).foregroundStyle(look.ink).frame(minHeight: 48).accessibilityIdentifier("qa.look.design.smallIcons")
                Divider().overlay(look.line)
                NavigationLink { FinamiBrandSettings() } label: { setting("Іконки брендів", value: "") }.buttonStyle(.plain)
                Divider().overlay(look.line)
                NavigationLink { AppearanceView() } label: { setting("Попередні вигляди", value: "8 стилів") }.buttonStyle(.plain).accessibilityIdentifier("qa.look.design.previous")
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
                Button(target == current ? "Цей стиль уже вибрано" : ready ? "Застосувати «\(target.title)»" : "Ще готується") { apply() }
                    .buttonStyle(FinamiLookButtonStyle(role: .main(.blue), height: 52)).disabled(!ready || target == current)
                    .accessibilityIdentifier("qa.look.design.apply")
                settings
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .finamiPage().navigationTitle("Дизайн").navigationBarTitleDisplayMode(.inline)
    }
}
