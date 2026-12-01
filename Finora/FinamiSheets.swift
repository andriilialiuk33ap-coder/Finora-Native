import SwiftUI

// One set of rules for every bottom sheet and editor, so they open, close and protect changes in the same way.

private struct FinamiSheetStyle: ViewModifier {
    let large: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    func body(content: Content) -> some View {
        let detents: Set<PresentationDetent> = large || typeSize.isAccessibilitySize ? [.large] : [.medium, .large]
        return content.presentationDetents(detents).presentationDragIndicator(.visible)
    }
}

/// Compared with the state when the editor opened. Text fields are kept as text, so unfinished input counts too.
struct FinamiEditorDraft<Value: Equatable>: Equatable {
    let value: Value
    let fields: [String]
}

// onChange gives its action the new value, while other captured values can still be old. So both travel together.
private struct FinamiEditorState<Draft: Equatable>: Equatable {
    let ready: Bool
    let draft: Draft
}
private struct FinamiEditorGuard<Draft: Equatable>: ViewModifier {
    let draft: Draft
    // An editor fills in balances, rates or the last account before it is ready. Those are not the user's changes.
    // It becomes ready in the same update, before any touch, so no change by the user can become part of the start.
    let ready: Bool
    let saving: Bool
    let pushed: Bool
    let close: () -> Void
    @State private var initial: Draft?
    @State private var confirm = false
    private var changed: Bool { initial.map { $0 != draft } ?? false }
    func body(content: Content) -> some View {
        content
            // A pushed editor has no sheet to block, so its own button replaces the back button and the back swipe.
            .navigationBarBackButtonHidden(pushed)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати") { if changed { confirm = true } else { close() } }.disabled(saving)
                }
            }
            // A swipe can no longer throw changes away without a question.
            .interactiveDismissDisabled(saving || changed)
            .onAppear { if ready && initial == nil { initial = draft } }
            .onChange(of: FinamiEditorState(ready: ready, draft: draft)) { state in
                if state.ready && initial == nil { initial = state.draft }
            }
            .confirmationDialog("Відхилити зміни?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Відхилити зміни", role: .destructive, action: close)
                Button("Продовжити редагування", role: .cancel) {}
            } message: { Text("Незбережені зміни буде втрачено.") }
    }
}

/// Every screen that saves has Store in its environment.
private struct FinamiSavingStatus: View {
    @EnvironmentObject private var s: Store
    var body: some View { ProgressView(s.waitingSaves > 0 ? "Збереження… У черзі ще: \(s.waitingSaves)" : "Збереження…") }
}

extension View {
    /// Heights and the drag indicator of short sheets. Large text always gets the full height.
    func finamiSheetStyle(large: Bool = false) -> some View { modifier(FinamiSheetStyle(large: large)) }

    /// A complete screen inside a sheet: its own navigation bar and one close button in the usual place.
    func finamiInSheet(_ title: String = "Готово", close: @escaping () -> Void) -> some View {
        NavigationStack {
            self.toolbar { ToolbarItem(placement: .cancellationAction) { Button(title, action: close) } }
        }
    }

    /// The data being saved is already fixed, so its fields and the back button wait for the result.
    func finamiSaving(_ saving: Bool) -> some View {
        disabled(saving).navigationBarBackButtonHidden(saving).overlay {
            if saving { FinamiSavingStatus().padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)) }
        }
    }

    /// Adds "Скасувати" and asks before unsaved changes are discarded. Pass the editor's own dismiss action.
    /// An editor that fills in values when it opens must pass ready and set it together with the last of them.
    func finamiEditor<Draft: Equatable>(_ draft: Draft, ready: Bool = true, saving: Bool = false, pushed: Bool = false, close: @escaping () -> Void) -> some View {
        modifier(FinamiEditorGuard(draft: draft, ready: ready, saving: saving, pushed: pushed, close: close))
    }
}
