import SwiftUI

enum FinamiConceptExtraAction: String, Identifiable {
    case transfer, installment, subscription, goal, debt, reminder
    var id: String { rawValue }
}

/// The bar of tabs with a centred "+" that groups creation and capture in one menu. «Рахунки» open from Home and «Ще».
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
    private var design: FinamiDesign { .shown(s.db.preferences?.design) }
    private var tabs: [(String, String)] {
        [(homeTitle,"house"),("Операції","list.bullet.rectangle"),("Рахунки","wallet.pass"),("Звіти","chart.bar.xaxis"),("Ще","ellipsis")]
    }
    private func select(_ index: Int) {
        if selection == index { onReselect(index) } else { selection = index }
    }
    private func studioTab(_ index: Int, _ palette: FinamiHomePalette) -> some View {
        let selected = selection == index
        return Button { select(index) } label: {
            VStack(spacing: 3) {
                Image(systemName: tabs[index].1).font(.system(size: 19, weight: selected ? .semibold : .regular))
                if !typeSize.isAccessibilitySize { Text(tabs[index].0).font(.caption2).lineLimit(1).minimumScaleFactor(0.65) }
            }
            // Only colour marks the tab.
            .foregroundStyle(selected ? accent : palette.muted)
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(tabs[index].0).accessibilityAddTraits(selected ? .isSelected : []).accessibilityIdentifier("qa.tab.\(index)")
    }
    private func studioDock(_ palette: FinamiHomePalette) -> some View {
        HStack(spacing: 0) {
            studioTab(0, palette); studioTab(1, palette)
            Button { showingActions = true } label: {
                ZStack {
                    Circle().fill(look.filled.fill)
                    Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(look.filled.ink)
                }.frame(width: 48, height: 48)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Додати операцію").accessibilityIdentifier("qa.concept.add")
            studioTab(3, palette); studioTab(4, palette)
        }
        .modifier(FinamiStudioDockSurface())
    }
    var body: some View {
        studioDock(FinamiHomePalette.of(design, scheme))
            .sheet(isPresented: $showingActions, onDismiss: performPendingAction) {
                NavigationStack {
                    ScrollView {
                        // 2026-12-10 (approved mock-up): one grouped card with thin dividers, as in iOS settings; lower rows.
                        VStack(spacing: 0) {
                            actionRow(0, "Ввести вручну", "Витрата, дохід або переказ", "square.and.pencil", "manual")
                            actionRow(1, "Голосовий запис", "Продиктувати операцію", "mic.fill", "voice")
                            actionRow(2, "Імпорт зі скриншота", "Розпізнавання через OCR", "doc.viewfinder", "scan")
                            actionRow(3, "Переказ між рахунками", "Власними коштами", "arrow.left.arrow.right", "transfer")
                            actionRow(4, "Створити розстрочку", "Оплата частинами", "calendar", "installment")
                            actionRow(5, "Додати підписку", "Регулярний платіж", "repeat", "subscription")
                            actionRow(6, "Фінансова ціль", "Накопичення на мету", "target", "goal")
                            actionRow(7, "Записати борг", "Мені винні або я винен", "person.2", "debt")
                            actionRow(8, "Створити нагадування", "Сповіщення у вибраний день", "bell", "reminder")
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
}

/// A rounded bar in the dock colour of the look, on the end colour of its page. It reserves layout space, never overlays content.
struct FinamiStudioDockSurface: ViewModifier {
    @Environment(\.finamiLook) private var finamiLook
    func body(content: Content) -> some View {
        content.padding(.horizontal, 6).padding(.vertical, 4)
            .background(finamiLook.dock, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(finamiLook.line).allowsHitTesting(false) }
            .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
            .background(finamiLook.pageEnd, ignoresSafeAreaEdges: .bottom)
    }
}
