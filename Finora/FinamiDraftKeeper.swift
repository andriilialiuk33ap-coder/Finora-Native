import SwiftUI

/// Keeps what was typed into a new operation when iOS closes Finami in the background, and offers it in the next new operation.
struct FinamiDraftKeeper: ViewModifier {
    @EnvironmentObject private var s: Store
    let fields: FinamiEditorDraft<Operation>
    let ready: Bool
    let enabled: Bool
    let make: () -> FinamiOperationDraft
    let restore: (FinamiOperationDraft) -> Void
    @State private var initial: FinamiEditorDraft<Operation>?
    @State private var found: FinamiOperationDraft?
    private func begin(_ fields: FinamiEditorDraft<Operation>) {
        guard initial == nil else { return }
        initial = fields
        if enabled { found = s.operationDraft() }
    }
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                // Hidden after the first change, so it never replaces something typed now.
                if let found, initial == fields { banner(found) }
            }
            .onAppear { if ready { begin(fields) } }
            .onChange(of: FinamiEditorState(ready: ready, draft: fields)) { state in if state.ready { begin(state.draft) } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                guard enabled, let initial else { return }
                if initial == fields { s.dropDraft(fields.value.id) } else { s.keepDraft(make()) }
            }
    }
    private func banner(_ draft: FinamiOperationDraft) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Є незбережена операція від " + draft.saved.formatted(FinamiDateText.dayTime)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 20) {
                Button("Відновити") { found = nil; restore(draft) }.frame(minHeight: 44).accessibilityIdentifier("qa.editor.draft.restore")
                Button("Видалити", role: .destructive) { found = nil; s.dropDraft(draft.operation.id) }.frame(minHeight: 44).accessibilityIdentifier("qa.editor.draft.drop")
            }.buttonStyle(.borderless)
        }.padding(.horizontal, 16).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading).background(.bar)
    }
}
