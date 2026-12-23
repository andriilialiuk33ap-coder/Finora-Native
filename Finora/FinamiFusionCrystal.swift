import SwiftUI
import UIKit

/// A single presentation of the existing five TabView destinations.
struct FinamiFusionCrystal: View {
    @Binding var selection: Int
    let homeTitle: String
    let accent: Color
    var lowEffects = false
    var onReselect: (Int) -> Void = { _ in }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.scenePhase) private var phase
    private var opaque: Bool { reduceTransparency || lowEffects || ProcessInfo.processInfo.isLowPowerModeEnabled || phase != .active }
    private var tabs: [(String, String)] {
        [(homeTitle, "house"), ("Операції", "arrow.left.arrow.right"), ("Рахунки", "wallet.pass"), ("Звіти", "chart.bar.xaxis"), ("Ще", "ellipsis")]
    }
    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs.indices, id: \.self) { index in tile(index) }
        }
        .padding(6)
        .background {
            let shape = RoundedRectangle(cornerRadius: FinamiDesignPolicy.navigationCorner, style: .continuous)
            if opaque { shape.fill(Color(uiColor: .secondarySystemBackground)) }
            else { shape.fill(.regularMaterial) }
        }
        .overlay { RoundedRectangle(cornerRadius: FinamiDesignPolicy.navigationCorner).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1).allowsHitTesting(false) }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Нижня навігація")
    }
    private func tile(_ index: Int) -> some View {
        let selected = selection == index
        let tint = selected || index == 2 ? accent : Color.secondary
        let label = tabs[index].0
        let shape = RoundedRectangle(cornerRadius: FinamiDesignPolicy.navigationTileCorner, style: .continuous)
        return Button {
            guard selection != index else { onReselect(index); return }
            if reduceMotion || opaque { selection = index }
            else { withAnimation(.easeInOut(duration: 0.16)) { selection = index } }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tabs[index].1)
                    .font(.system(size: index == 2 ? 23 : 20, weight: .medium))
                    .frame(height: 25)
                    .foregroundStyle(tint)
                Text(label)
                    .font(.caption2.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .lineLimit(dynamicType.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                Capsule().fill(selected ? accent : .clear).frame(width: 13, height: 3)
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 1)
            .frame(maxWidth: .infinity, minHeight: dynamicType.isAccessibilitySize ? FinamiDesignPolicy.navigationAccessibleHeight : FinamiDesignPolicy.navigationTileHeight)
            .background(shape.fill(selected ? accent.opacity(scheme == .dark ? 0.20 : 0.12) : Color.primary.opacity(0.045)))
            .overlay { shape.strokeBorder(selected ? accent : Color.primary.opacity(0.13), lineWidth: 1).allowsHitTesting(false) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("qa.tab.\(index)")
    }
}

enum FinamiConceptExtraAction: String, Identifiable {
    case transfer, installment, subscription, goal, debt, reminder
    var id: String { rawValue }
}

private struct FinamiDashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

/// Groups creation and capture in one menu. Most designs have two tabs on each side of a centred "+" and open
/// Reports from the home screen and from «Ще». «Ліміт дня», «Гаманець» and «Модулі» have all five tabs of their mockups.
struct FinamiConceptNavigation: View {
    @Binding var selection: Int
    // Owned by Root: a home screen with its own "+" opens the same sheet.
    @Binding var showingActions: Bool
    let homeTitle: String
    let accent: Color
    let onAdd: () -> Void
    let onVoice: () -> Void
    let onScan: () -> Void
    let onExtra: (FinamiConceptExtraAction) -> Void
    let onReselect: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.finamiLook) private var look
    @State private var pendingAction: Int? = nil
    private var design: FinamiDesign { FinamiDesign(rawValue: s.db.preferences?.design ?? "") ?? .darkClassic }
    private var surface: Color { finamiDesignSurface(design, scheme: scheme) }
    private var tabs: [(String, String)] {
        [(homeTitle,"house"),("Операції","list.bullet.rectangle"),("Рахунки","wallet.pass"),("Звіти","chart.bar.xaxis"),("Ще","ellipsis")]
    }
    private func select(_ index: Int) {
        if selection == index { onReselect(index) } else { selection = index }
    }
    // Five equal slots put the "+" exactly in the middle.
    private var centredDock: some View {
        HStack(spacing: 2) {
            tab(0); tab(1)
            Button { showingActions = true } label: {
                Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(Color.primary)
                    .frame(width: 48, height: 48).background(accent.opacity(0.24), in: Circle())
                    .overlay { Circle().strokeBorder(accent, lineWidth: 1.5) }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            tab(2); tab(4)
        }.padding(.horizontal, 8).padding(.vertical, 6)
            .background(surface, in: RoundedRectangle(cornerRadius: 23))
            .overlay { RoundedRectangle(cornerRadius: 23).strokeBorder(accent.opacity(0.20), lineWidth: 1).allowsHitTesting(false) }
            .padding(.horizontal, 8).padding(.bottom, 3)
    }
    // «Ліміт дня»: a dark pill that names the current tab, and a separate "+".
    private func dailyPill(_ palette: FinamiSignaturePalette, titled: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { index in
                let selected = selection == index
                Button { select(index) } label: {
                    Group {
                        if selected && titled { Text(tabs[index].0).font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize().padding(.horizontal, 13) }
                        else { Image(systemName: tabs[index].1).font(.system(size: 19, weight: selected ? .semibold : .regular)) }
                    }
                    .frame(minWidth: 44, maxWidth: selected ? nil : .infinity, minHeight: 48)
                    .foregroundStyle(selected ? palette.activeInk : palette.dockInk)
                    .background { if selected { Capsule().fill(palette.active) } }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(tabs[index].0)
                    .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
            }
        }.padding(6).background(palette.dock, in: Capsule())
    }
    private var dailyDock: some View {
        let palette = FinamiSignaturePalette.dailyLimit(scheme)
        return HStack(spacing: 10) {
            // A long title or a narrow screen falls back to icons instead of shrinking the touch targets.
            ViewThatFits(in: .horizontal) {
                dailyPill(palette, titled: true)
                dailyPill(palette, titled: false)
            }.frame(maxWidth: .infinity)
            Button { showingActions = true } label: {
                Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(finamiOnAccent(s.db.preferences, scheme: scheme))
                    .frame(width: 56, height: 56).background(accent, in: Circle()).contentShape(Circle())
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
        }.padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
            .background(palette.background, ignoresSafeAreaEdges: .bottom)
    }
    // «Гаманець»: the dock continues the dark pocket of the home screen, with Home in the middle.
    private var walletDock: some View {
        let palette = FinamiSignaturePalette.wallet(scheme)
        return HStack(spacing: 2) {
            ForEach([3, 1, 0, 2, 4], id: \.self) { index in
                let selected = selection == index
                Button { select(index) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tabs[index].1).font(.system(size: 19, weight: selected ? .semibold : .regular)).frame(height: 22)
                        Text(tabs[index].0).font(.caption2.weight(selected ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(selected ? palette.activeInk : palette.dockInk)
                    .background { if selected { RoundedRectangle(cornerRadius: 16).fill(palette.active) } }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(tabs[index].0)
                    .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
            }
        }.padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 4)
            .overlay(alignment: .top) { FinamiDashedLine().stroke(palette.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1).padding(.horizontal, 22).allowsHitTesting(false) }
            .background(palette.dock, ignoresSafeAreaEdges: .bottom)
    }
    // «Потік»: a full-width bar with the "+" exactly in the middle.
    private func flowTab(_ index: Int, _ palette: FinamiHomePalette) -> some View {
        let selected = selection == index
        return Button { select(index) } label: {
            VStack(spacing: 4) {
                Image(systemName: tabs[index].1).font(.system(size: 20, weight: selected ? .semibold : .regular)).frame(height: 24)
                Text(tabs[index].0).font(.caption2.weight(selected ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.65)
            }
            .foregroundStyle(selected ? palette.ink : palette.muted)
            .frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(tabs[index].0)
            .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
    }
    private func flowDock(_ palette: FinamiHomePalette) -> some View {
        HStack(spacing: 0) {
            flowTab(0, palette)
            flowTab(1, palette)
            Button { showingActions = true } label: {
                Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(finamiOnAccent(s.db.preferences, scheme: scheme))
                    .frame(width: 56, height: 56).background(accent, in: Circle())
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            flowTab(2, palette)
            flowTab(4, palette)
        }.padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 4)
            .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1).allowsHitTesting(false) }
            .background(palette.surface, ignoresSafeAreaEdges: .bottom)
    }
    // Build 126: five titled tabs in a rounded bar, the chosen one in a chip, as in the owner's references.
    private func referenceTabs(_ palette: FinamiHomePalette, titled: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(tabs.indices, id: \.self) { index in
                let selected = selection == index
                Button { select(index) } label: {
                    Group {
                        if titled { Text(tabs[index].0).font(.caption.weight(selected ? .semibold : .regular)).lineLimit(1).fixedSize() }
                        else { Image(systemName: tabs[index].1).font(.system(size: 18, weight: selected ? .semibold : .regular)) }
                    }
                    .foregroundStyle(selected ? palette.fill(1).ink : palette.muted)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                    .background { if selected { RoundedRectangle(cornerRadius: 12).fill(palette.fill(1).color) } }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(tabs[index].0)
                    .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
            }
        }
    }
    private func referenceDock(_ palette: FinamiHomePalette) -> some View {
        ViewThatFits(in: .horizontal) {
            referenceTabs(palette, titled: true)
            referenceTabs(palette, titled: false)
        }
        .padding(6)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(palette.line, lineWidth: 1).allowsHitTesting(false) }
        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
        .background(palette.background, ignoresSafeAreaEdges: .bottom)
    }
    // «Модулі»: a wide button above five tabs.
    private func moduleTabs(_ palette: FinamiHomePalette, titled: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { index in
                let selected = selection == index
                Button { select(index) } label: {
                    Group {
                        if titled { Text(tabs[index].0).font(.footnote.weight(selected ? .semibold : .medium)).lineLimit(1).fixedSize().padding(.horizontal, 4) }
                        else { Image(systemName: tabs[index].1).font(.system(size: 19, weight: selected ? .semibold : .regular)) }
                    }
                    .foregroundStyle(selected ? palette.ink : palette.muted)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                    .background { if selected { RoundedRectangle(cornerRadius: 12).fill(palette.line) } }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(tabs[index].0)
                    .accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
            }
        }
    }
    private func moduleDock(_ palette: FinamiHomePalette) -> some View {
        VStack(spacing: 6) {
            Button { showingActions = true } label: {
                Label("Додати операцію", systemImage: "plus").font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(finamiOnAccent(s.db.preferences, scheme: scheme))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(accent, in: RoundedRectangle(cornerRadius: 16)).contentShape(RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            // A long title or large text falls back to icons instead of cutting the titles.
            ViewThatFits(in: .horizontal) {
                moduleTabs(palette, titled: true)
                moduleTabs(palette, titled: false)
            }
        }.padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 4)
            .background(palette.background, ignoresSafeAreaEdges: .bottom)
    }
    private func studioTab(_ index: Int, _ palette: FinamiHomePalette) -> some View {
        let selected = selection == index
        return Button { select(index) } label: {
            VStack(spacing: 3) {
                Image(systemName: tabs[index].1).font(.system(size: 19, weight: selected ? .semibold : .regular))
                if !typeSize.isAccessibilitySize { Text(tabs[index].0).font(.caption2).lineLimit(1).minimumScaleFactor(0.65) }
            }
            // A: the system tab bar, only colour marks the tab. B: the chosen tab in full ink with a dot under it.
            .foregroundStyle(selected ? (design.isFinanceStudio ? palette.ink : accent) : palette.muted)
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48)
                .overlay(alignment: .bottom) {
                    if selected && design.isFinanceStudio { Circle().fill(accent).frame(width: 4, height: 4).offset(y: 1).accessibilityHidden(true) }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(tabs[index].0).accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
    }
    private func studioDock(_ palette: FinamiHomePalette) -> some View {
        HStack(spacing: 0) {
            // Both interfaces: the round add button in the middle; «Рахунки» opens from the header of the home.
            studioTab(0, palette); studioTab(1, palette)
            Button { showingActions = true } label: {
                ZStack {
                    Circle().fill(design.isLook ? look.filled.fill : accent)
                    Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(design.isLook ? look.filled.ink : finamiOnAccent(s.db.preferences, scheme: scheme))
                }.frame(width: 48, height: 48)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            studioTab(3, palette); studioTab(4, palette)
        }
        .modifier(FinamiStudioDockSurface(palette: palette, floating: design.isFinanceStudio || design.isLook, corner: design.isLook ? 18 : design.corner, look: design.isLook))
    }
    @ViewBuilder private var dock: some View {
        if let palette = FinamiHomePalette.of(design, scheme) {
            if design.isStudio { studioDock(palette) } else if design.isReference { referenceDock(palette) } else if design.isModuleHome { moduleDock(palette) } else { flowDock(palette) }
        } else {
            switch design {
            case .dailyLimit: dailyDock
            case .walletStack: walletDock
            default: centredDock
            }
        }
    }
    var body: some View {
        dock
            .sheet(isPresented: $showingActions, onDismiss: performPendingAction) {
                NavigationStack {
                    ScrollView {
                        // 2026-12-10 (approved mock-up): one grouped card with thin dividers, as in iOS settings; lower rows.
                        VStack(spacing: 0) {
                            actionRow(0, "Ввести вручну", "Витрата, дохід або переказ", "square.and.pencil", "manual")
                            actionRow(1, "Голосовий запис", "Продиктувати операцію", "mic.fill", "voice")
                            actionRow(2, "Імпорт зі скриншота", "Розпізнавання через OCR", "doc.viewfinder", "scan")
                            if design.isOriginalNext || design.hasOwnHome {
                                actionRow(3, "Переказ між рахунками", "Власними коштами", "arrow.left.arrow.right", "transfer")
                                actionRow(4, "Створити розстрочку", "Оплата частинами", "calendar", "installment")
                                actionRow(5, "Додати підписку", "Регулярний платіж", "repeat", "subscription")
                                actionRow(6, "Фінансова ціль", "Накопичення на мету", "target", "goal")
                                actionRow(7, "Записати борг", "Мені винні або я винен", "person.2", "debt")
                                actionRow(8, "Створити нагадування", "Сповіщення у вибраний день", "bell", "reminder")
                            }
                        }.modifier(FinamiConceptPanel(design: design)).padding()
                    }.background(finamiScreenBackground(s.db.preferences))
                        .finamiPage().navigationTitle("Швидка дія").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { pendingAction = nil; showingActions = false } } }
                }.finamiSheetStyle()
            }
            .onChange(of: phase) { value in if value == .background { pendingAction = nil; showingActions = false } }
            .accessibilityElement(children: .contain).accessibilityLabel("Нижня навігація")
    }
    private func actionRow(_ index: Int, _ title: String, _ detail: String, _ icon: String, _ key: String) -> some View {
        Button { pendingAction = index; showingActions = false } label: {
            VStack(spacing: 0) {
                if index > 0 { Divider().padding(.leading, 46) }
                HStack(spacing: 12) {
                    FinamiIconTile(icon: icon, tint: accent, side: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                        Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }.padding(.vertical, 8).frame(minHeight: 48).contentShape(Rectangle())
            }
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityIdentifier("qa.concept.add." + key)
    }
    private func performPendingAction() {
        let action = pendingAction; pendingAction = nil
        guard phase == .active else { return }
        switch action { case 0: onAdd(); case 1: onVoice(); case 2: onScan(); case 3: onExtra(.transfer); case 4: onExtra(.installment); case 5: onExtra(.subscription); case 6: onExtra(.goal); case 7: onExtra(.debt); case 8: onExtra(.reminder); default: break }
    }
    private func tab(_ index: Int) -> some View {
        Button { select(index) } label: {
            VStack(spacing: 5) {
                // Symbols have different heights. The same box keeps all titles on one line.
                Image(systemName: tabs[index].1).font(.system(size: 19, weight: selection == index ? .semibold : .regular)).frame(height: 22)
                Text(tabs[index].0).font(.caption2).lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.65)
            }.foregroundStyle(selection == index ? accent : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(tabs[index].0)
            .accessibilityAddTraits(selection == index ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
    }
}

/// The surface of the 2 × 4 dock. A «Рідний iOS»: a full-width bar with a hairline, like the system tab bar.
/// B «Необанк»: a rounded bar that floats above the page background. Both reserve layout space, never overlay content.
struct FinamiStudioDockSurface: ViewModifier {
    let palette: FinamiHomePalette
    let floating: Bool
    let corner: CGFloat
    /// The new look: its own dock colour on the end colour of its page.
    var look = false
    @Environment(\.finamiLook) private var finamiLook
    @ViewBuilder func body(content: Content) -> some View {
        if look {
            content.padding(.horizontal, 6).padding(.vertical, 4)
                .background(finamiLook.dock, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(finamiLook.line).allowsHitTesting(false) }
                .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
                .background(finamiLook.pageEnd, ignoresSafeAreaEdges: .bottom)
        } else if floating {
            content.padding(.horizontal, 6).padding(.vertical, 4)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: min(corner + 6, 30), style: .continuous))
                .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
                .background(palette.background, ignoresSafeAreaEdges: .bottom)
        } else {
            content.padding(.horizontal, 8).padding(.vertical, 2)
                .background(palette.surface, ignoresSafeAreaEdges: .bottom)
                .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 0.5).allowsHitTesting(false) }
        }
    }
}
