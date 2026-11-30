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
    case transfer, installment, subscription, goal
    var id: String { rawValue }
}

/// Retains every existing destination and groups creation and capture in one menu.
struct FinamiConceptNavigation: View {
    @Binding var selection: Int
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
    @State private var showingActions = false
    @State private var pendingAction: Int? = nil
    private var design: FinamiDesign { FinamiDesign(rawValue: s.db.preferences?.design ?? "") ?? .darkClassic }
    private var surface: Color { finamiDesignSurface(design, scheme: scheme) }
    private var tabs: [(String, String)] {
        [(homeTitle,"house"),("Операції","list.bullet.rectangle"),("Рахунки","wallet.pass"),("Звіти","chart.bar.xaxis"),("Ще","ellipsis")]
    }
    var body: some View {
        HStack(spacing: 2) {
            tab(0); tab(1)
            Button { showingActions = true } label: {
                Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(Color.primary)
                    .frame(width: 44, height: 44).background(accent.opacity(0.24), in: Circle())
                    .overlay { Circle().strokeBorder(accent, lineWidth: 1.5) }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            tab(2); tab(3); tab(4)
        }.padding(.horizontal, 8).padding(.vertical, 6)
            .background(surface, in: RoundedRectangle(cornerRadius: 23))
            .overlay { RoundedRectangle(cornerRadius: 23).strokeBorder(accent.opacity(0.20), lineWidth: 1).allowsHitTesting(false) }
            .padding(.horizontal, 8).padding(.bottom, 3)
            .sheet(isPresented: $showingActions, onDismiss: performPendingAction) {
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 10) {
                            actionRow(0, "Ввести вручну", "Витрата, дохід або переказ", "square.and.pencil", "manual")
                            actionRow(1, "Голосовий запис", "Продиктувати операцію", "mic.fill", "voice")
                            actionRow(2, "Імпорт зі скриншота", "Розпізнавання через OCR", "doc.viewfinder", "scan")
                            if design.isOriginalNext {
                                actionRow(3, "Переказ між рахунками", "Власними коштами", "arrow.left.arrow.right", "transfer")
                                actionRow(4, "Створити розстрочку", "Оплата частинами", "calendar", "installment")
                                actionRow(5, "Додати підписку", "Регулярний платіж", "repeat", "subscription")
                                actionRow(6, "Фінансова ціль", "Накопичення на мету", "target", "goal")
                            }
                        }.padding()
                    }.background(finamiScreenBackground(s.db.preferences))
                        .navigationTitle("Швидка дія").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { pendingAction = nil; showingActions = false } } }
                }.presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large]).presentationDragIndicator(.visible)
            }
            .onChange(of: phase) { value in if value == .background { pendingAction = nil; showingActions = false } }
            .accessibilityElement(children: .contain).accessibilityLabel("Нижня навігація")
    }
    private func actionRow(_ index: Int, _ title: String, _ detail: String, _ icon: String, _ key: String) -> some View {
        Button { pendingAction = index; showingActions = false } label: {
            HStack(spacing: 12) {
                FinamiIconTile(icon: icon, tint: accent, side: 42)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }.frame(minHeight: 44).modifier(FinamiConceptPanel(design: design))
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityIdentifier("qa.concept.add." + key)
    }
    private func performPendingAction() {
        let action = pendingAction; pendingAction = nil
        guard phase == .active else { return }
        switch action { case 0: onAdd(); case 1: onVoice(); case 2: onScan(); case 3: onExtra(.transfer); case 4: onExtra(.installment); case 5: onExtra(.subscription); case 6: onExtra(.goal); default: break }
    }
    private func tab(_ index: Int) -> some View {
        Button {
            if selection == index { onReselect(index) } else { selection = index }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: tabs[index].1).font(.system(size: 19, weight: selection == index ? .semibold : .regular))
                Text(tabs[index].0).font(.caption2).lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.65)
            }.foregroundStyle(selection == index ? accent : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(tabs[index].0)
            .accessibilityAddTraits(selection == index ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
    }
}
