import SwiftUI

/// СК1 (owner, 2026-12-23): «Що це за гроші?» is a list that drops down. The answer can be changed at any time, and the list
/// itself is the person's own: a new answer can be added here, the rest is edited in the usual pages of categories.
struct FinamiIncomingMenu: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let selected: FinamiIncomingChoice?
    /// Offered when the direction itself was not read.
    var outgoing: (() -> Void)? = nil
    let choose: (FinamiIncomingChoice) -> Void
    @State private var adding = false
    @State private var name = ""
    @State private var editing: Page?
    private enum Page: String, Identifiable { case income, receipts; var id: String { rawValue } }
    private var choices: FinamiIncomingChoices {
        finamiIncomingChoices(income: s.db.incomeCategories, hidden: s.db.hiddenIncomeCategories ?? [], receipts: s.db.availableReceiptCategories)
    }
    var body: some View {
        let list = choices
        Menu {
            Section("Дохід") { ForEach(list.income) { item($0) } }
            Section("Інші надходження") { ForEach(list.receipts) { item($0) } }
            Section { ForEach(list.other) { item($0) } }
            if let outgoing { Section { Button("Це списання, а не надходження", action: outgoing) } }
            Section {
                Button { name = ""; adding = true } label: { Label("Додати свій варіант…", systemImage: "plus") }
                Menu("Змінити список") {
                    Button("Доходи") { editing = .income }
                    Button("Інші надходження") { editing = .receipts }
                }
            }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Що це за гроші?").font(.footnote).foregroundStyle(look.muted)
                    Text(selected?.title ?? "Вибери зі списку").font(.body.weight(.semibold)).foregroundStyle(selected == nil ? look.warning : look.ink).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
        }.accessibilityIdentifier("qa.incoming.choice")
            .alert("Свій варіант доходу", isPresented: $adding) {
                TextField("Назва", text: $name)
                Button("Додати", action: add)
                Button("Скасувати", role: .cancel) {}
            } message: { Text("Він з’явиться в списку й у категоріях доходів.") }
            .sheet(item: $editing) { target in
                Group {
                    if target == .income { Categories(income: true) } else { FinamiReceiptCategoriesView() }
                }.finamiInSheet { editing = nil }.environmentObject(s)
            }
    }
    @ViewBuilder private func item(_ choice: FinamiIncomingChoice) -> some View {
        Button { choose(choice) } label: {
            if choice == selected { Label(choice.title, systemImage: "checkmark") } else { Text(choice.title) }
        }
    }
    private func add() {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        if !s.db.incomeCategories.contains(title) {
            var candidate = s.db
            guard FinamiCategoryCore.edit(&candidate, income: true, old: nil, new: title) else { s.error = "Перевір назву."; return }
            s.startSaving({ $0 = candidate }) { saved in if saved { choose(FinamiIncomingChoice(kind: .income, category: title)) } }
            return
        }
        choose(FinamiIncomingChoice(kind: .income, category: title))
    }
}
