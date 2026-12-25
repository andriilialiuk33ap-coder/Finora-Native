import SwiftUI

// «Вибрати» of «Вхідні операції» (ВО1). What one answer may touch is decided in FinamiInboxBulk.swift.

/// «1 подію», «2 події», «5 подій».
func finamiEventCount(_ n: Int) -> String { "\(n) " + finamiUkrainianCount(n, "подію", "події", "подій") }

extension Store {
    private func leaveQueue(_ ids: Set<String>) {
        do { for event in capturePending where ids.contains(event.id) { try CaptureInbox.remove(event, in: CaptureInbox.folder()) } }
        // The next check removes a handled event once more.
        catch { captureWarning = error.localizedDescription }
        capturePending.removeAll { ids.contains($0.id) }
    }
    /// text: what the person sees when something was left out.
    func answerInbox(_ choice: FinamiIncomingChoice, events: [CapturedPayment], saved rows: [Operation], completion: @escaping @MainActor (_ saved: Bool, _ text: String) -> Void) {
        let waiting = Set(events.map(\.id)), database = db, rate = currentRate
        guard captureAnswering.isDisjoint(with: waiting) else { return completion(false, "Нічого не змінено.") }
        // A long journal is searched outside the main thread. The command is checked again with the newest data when it is saved.
        captureAnswering.formUnion(waiting)
        Task { @MainActor in
            let plan = await Task.detached(priority: .userInitiated) { FinamiInboxPlan(choice, events: events, saved: rows, in: database, rate: rate) }.value
            self.captureAnswering.subtract(waiting)
            self.saveInbox(plan, completion: completion)
        }
    }
    private func saveInbox(_ plan: FinamiInboxPlan, completion: @escaping @MainActor (_ saved: Bool, _ text: String) -> Void) {
        let left = plan.skipped == 0 ? "" : "Пропущено: \(plan.skipped). Відкрий їх окремо: бракує суми чи рахунку, це можливий дублікат або інший напрям."
        let ids = Set(plan.answers.map(\.event.id))
        guard let command = plan.command, captureAnswering.isDisjoint(with: ids) else { return completion(false, left.isEmpty ? "Нічого не змінено." : left) }
        captureAnswering.formUnion(ids)
        let started = perform(command) { saved in
            self.captureAnswering.subtract(ids)
            if saved { self.leaveQueue(ids) }
            completion(saved, saved ? "Збережено: \(plan.done). " + left : "")
        }
        if !started { captureAnswering.subtract(ids); completion(false, "") }
    }
    func dismissInbox(_ events: [CapturedPayment], saved rows: [Operation], completion: @escaping @MainActor (Bool) -> Void) {
        let ids = Set(events.map(\.id)), removable = finamiRemovable(rows, in: db), chosen = Set(removable.map(\.id))
        guard let command = finamiDismissInbox(events, saved: removable), captureAnswering.isDisjoint(with: ids) else { return completion(false) }
        let files: [CapturedPayment]
        // The events exactly as they arrived. Without them nothing is put away, because it could not be returned.
        do { files = events.isEmpty ? [] : try CaptureInbox.scan(in: CaptureInbox.folder()).events.filter { ids.contains($0.id) } }
        catch { self.error = error.localizedDescription; return completion(false) }
        guard Set(files.map(\.id)) == ids else { error = "Черга змінилася. Онови її та вибери події ще раз."; return completion(false) }
        let places = db.operations.enumerated().filter { chosen.contains($0.element.id) }.map { FinamiRemovedOperation(operation: $0.element, place: $0.offset) }
        let back = FinamiReturnedInbox(events: events, saved: places, in: db)
        captureAnswering.formUnion(ids)
        let started = perform(command) { saved in
            self.captureAnswering.subtract(ids)
            if saved {
                self.leaveQueue(ids)
                self.undoOffer = FinamiUndoOffer(text: "Видалено: \(ids.count + removable.count)", command: .returnInbox(back), returned: {
                    do { for file in files { try CaptureInbox.enqueue(file, in: CaptureInbox.folder()) } }
                    catch { self.error = error.localizedDescription }
                    self.refreshCaptures(auto: false)
                })
            }
            completion(saved)
        }
        if !started { captureAnswering.subtract(ids); completion(false) }
    }
}

/// The answers to «Що це за гроші?» inside a menu.
struct FinamiReceivedChoices: View {
    @EnvironmentObject private var s: Store
    /// «Визначу пізніше».
    let later: Bool
    let apply: (FinamiIncomingChoice) -> Void
    var body: some View {
        let list = finamiIncomingChoices(income: s.db.incomeCategories, hidden: s.db.hiddenIncomeCategories ?? [], receipts: s.db.availableReceiptCategories)
        Section("Дохід") { ForEach(list.income) { choice in Button(choice.title) { apply(choice) } } }
        Section("Інші надходження") { ForEach(list.receipts) { choice in Button(choice.title) { apply(choice) } } }
        Section { ForEach(list.other.filter { later || !$0.kind.needsReview }) { choice in Button(choice.title) { apply(choice) } } }
    }
}

/// «В категорію» and «Видалити» under the list.
struct FinamiInboxChoiceBar: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let events: [CapturedPayment]
    let saved: [Operation]
    let done: (String) -> Void
    @State private var saving = false
    @State private var confirm = false
    private var count: Int { events.count + saved.count }
    private var outgoing: Bool { events.contains { $0.directionUnknown == true || !$0.incoming } || saved.contains { !$0.kind.incoming } }
    private var incoming: Bool { events.contains { $0.directionUnknown == true || $0.incoming } || saved.contains { $0.kind.incoming } }
    private func apply(_ choice: FinamiIncomingChoice) {
        saving = true
        s.answerInbox(choice, events: events, saved: saved) { _, text in saving = false; done(text) }
    }
    @ViewBuilder private var spending: some View {
        ForEach(FinamiCategoryCore.allowed(.expense, in: s.db), id: \.self) { name in Button(name) { apply(.init(kind: .expense, category: name)) } }
    }
    private var received: some View { FinamiReceivedChoices(later: false, apply: apply) }
    private var warning: String {
        (events.isEmpty ? "" : "Події зникнуть із черги, залишки рахунків через них не зміняться. ")
            + (saved.isEmpty ? "" : "Збережені операції (\(finamiRemovable(saved, in: s.db).count)) буде видалено, і залишки рахунків зміняться. ") + "Одразу після цього дію можна повернути."
    }
    var body: some View {
        HStack(spacing: 10) {
            Button("Видалити", role: .destructive) { confirm = true }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.inbox.choice.delete")
            Menu {
                if outgoing && incoming {
                    Menu("Категорія витрат") { spending }
                    Menu("Що це за гроші?") { received }
                } else if incoming { received } else { spending }
            } label: {
                let paint = look.action(.green)
                Text(saving ? "Зберігаю…" : "В категорію").font(.subheadline.weight(.semibold)).foregroundStyle(paint.ink).frame(maxWidth: .infinity, minHeight: 44)
                    .background(paint.fill, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle())
            }.accessibilityIdentifier("qa.inbox.choice.category")
        }.disabled(saving || count == 0).padding(10).background(look.sheet, in: RoundedRectangle(cornerRadius: look.corner, style: .continuous))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .confirmationDialog("Видалити вибране (\(count))?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Видалити", role: .destructive) { saving = true; s.dismissInbox(events, saved: saved) { removed in saving = false; if removed { done("") } } }
                Button("Скасувати", role: .cancel) {}
            } message: { Text(warning) }
    }
}
/// A row while several are being chosen: a tap marks it instead of opening it.
struct FinamiInboxChoiceRow<Row: View>: View {
    @Environment(\.finamiLook) private var look
    let id: String
    @Binding var chosen: Set<String>
    @ViewBuilder let row: () -> Row
    var body: some View {
        let on = chosen.contains(id)
        Button { if on { chosen.remove(id) } else { chosen.insert(id) } } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? look.positive : look.muted).accessibilityHidden(true)
                row()
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("qa.inbox.choose." + id)
    }
}
