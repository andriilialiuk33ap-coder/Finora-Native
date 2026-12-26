import SwiftUI

// «Операції» of the new look (mock-up 16) and the window of one operation (decision 17). The list, its filters and every
// saved value stay in Operations; here is only how a row and the window look. The window changes nothing by itself:
// a field opens the usual editor, and a removal goes through the same command with the same confirmation.

extension Store {
    /// Every deletion of one operation goes through here, so each of them can be returned.
    @discardableResult func removeOperation(_ saved: Operation, _ conflicts: FinamiEditConflictGuard<Operation>, completion: @escaping @MainActor (Bool) -> Void) -> Bool {
        let place = db.operations.firstIndex { $0.id == saved.id } ?? 0
        return perform(.removeOperation(saved.id, conflicts)) { removed in
            if removed { self.undoOffer = FinamiUndoOffer(text: "Операцію видалено", command: .restoreOperation(FinamiRemovedOperation(operation: conflicts.opened ?? saved, place: place))) }
            completion(removed)
        }
    }
}

/// «Операцію видалено · Повернути», also after a change of several operations. It names no shop and no sum, so nothing hidden is shown. Its colours are the
/// inverted ones of the system: readable in every design and theme.
struct FinamiUndoBar: View {
    @EnvironmentObject private var s: Store
    let offer: FinamiUndoOffer
    @State private var returning = false
    var body: some View {
        HStack(spacing: 12) {
            Text(offer.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                returning = s.perform(offer.command) { saved in
                    if saved { offer.returned?() }
                    returning = false
                    if s.undoOffer?.id == offer.id { s.undoOffer = nil }
                }
            } label: {
                Text("Повернути").font(.subheadline.weight(.bold)).underline().frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(returning).accessibilityIdentifier("qa.undo.return")
        }
        .foregroundStyle(Color(uiColor: .systemBackground))
        .padding(.horizontal, 16).background(Color.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 12).padding(.vertical, 6)
        .task(id: offer.id) {
            // VoiceOver needs more time to reach the button.
            let speaks = UIAccessibility.isVoiceOverRunning
            if speaks { UIAccessibility.post(notification: .announcement, argument: offer.text + ". Кнопка «Повернути» внизу екрана.") }
            do { try await Task.sleep(nanoseconds: speaks ? 40_000_000_000 : 10_000_000_000) } catch { return }
            if !returning, s.undoOffer?.id == offer.id { s.undoOffer = nil }
        }
    }
}

/// The logo of the shop, otherwise the category in a circle of its own colour. A move between own accounts is quiet.
struct FinamiLookOperationIcon: View {
    @Environment(\.finamiLook) private var look
    @AppStorage("finami.brand.enabled") private var brands = true
    let operation: Operation
    let moved: Bool
    var side: CGFloat = 38
    private var tint: Color {
        if moved { return look.muted }
        return operation.kind == .expense ? finamiCategoryTint(operation.category) : operation.kind.incoming ? look.incomeBar : look.muted
    }
    var body: some View {
        if !moved, brands, FinamiBrand.match(operation.note, merchantsOnly: true) != nil {
            FinamiBrandTile(name: operation.note, icon: finamiOperationIcon(operation), tint: tint, side: side, merchantsOnly: true)
        } else {
            Group {
                if !moved, operation.kind == .expense, let emoji = finamiLeadingEmoji(operation.category) { Text(emoji).font(.system(size: side * 0.48)) }
                else { Image(systemName: moved ? "arrow.left.arrow.right" : finamiOperationIcon(operation)).font(.system(size: side * 0.42, weight: .semibold)).foregroundStyle(look.ink) }
            }.frame(width: side, height: side).background(tint.opacity(look.dark ? 0.34 : 0.22), in: Circle()).accessibilityHidden(true)
        }
    }
}

struct FinamiLookOperationRow: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiMask) private var mask
    @Environment(\.dynamicTypeSize) private var typeSize
    let line: FinamiOperationLine
    /// К3: the category is still open, so it is chosen under the sum. nil: there is nothing to choose.
    var pick: ((String) -> Void)? = nil
    private var o: Operation { line.main }
    private var destination: String { line.other?.account ?? o.destination }
    private var moved: Bool { line.other != nil || o.kind == .transfer }
    private var hidden: Bool { mask || s.operationAmountsMasked(o) }
    private var title: String {
        line.other == nil ? finamiOperationTitle(o, accounts: s.db.accounts) : finamiOwnMoveTitle(from: o.account, to: destination, accounts: s.db.accounts)
    }
    private var detail: String {
        let account = s.accountName(o.account)
        if moved { return destination.isEmpty ? account : account + " → " + s.accountName(destination) }
        let type = pick == nil && o.kind.isReportCategory && !o.category.isEmpty ? o.categoryLabel : o.displayKindTitle
        return type == title ? account : type + " · " + account
    }
    private var sum: String {
        guard !hidden else { return "••••" }
        return (moved ? "" : o.kind.incoming ? "+" : "−") + finamiShortMoney(o.amount)
    }
    private var original: String? {
        guard let amount = o.originalAmount, let code = o.originalCurrency, code != "UAH" else { return nil }
        return hidden ? "••••" : s.visibleMoney(amount, code)
    }
    private var sumColor: Color {
        moved ? look.muted : [.income, .receipt, .refund].contains(o.kind) ? look.positive : look.ink
    }
    private var texts: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline).foregroundStyle(look.ink)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                FinamiLookAccountIcon(account: s.db.accounts.first { $0.id == o.account }, width: 16)
                Text(detail).font(.footnote).foregroundStyle(look.muted)
            }
        }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
    private var amounts: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(sum).font(.subheadline).foregroundStyle(sumColor)
            if let original { Text(original).font(.caption).foregroundStyle(look.muted) }
            if let pick { categoryMenu(pick).padding(.top, 2) }
        }.monospacedDigit().lineLimit(1)
    }
    private func categoryMenu(_ pick: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(finamiAllowedCategories(o.kind, database: s.db).filter { $0 != "Без категорії" }, id: \.self) { name in Button(name) { pick(name) } }
        } label: {
            Text("Обрати категорію").font(.caption).foregroundStyle(look.warning).padding(.horizontal, 8).padding(.vertical, 5)
                .background(look.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle().inset(by: -9))
        }.accessibilityIdentifier("qa.operations.category." + o.id)
    }
    var body: some View {
        HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 11) {
            FinamiLookOperationIcon(operation: o, moved: moved)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { texts; amounts }
            } else { texts; amounts.layoutPriority(1) }
        }.multilineTextAlignment(.leading).padding(.vertical, 9).frame(minHeight: 44).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }
}

/// The window of one operation: what it is, where it belongs and what can be done with it.
struct FinamiLookOperationWindow: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.finamiLook) private var look
    @Environment(\.finamiMask) private var mask
    let line: FinamiOperationLine
    /// Closes this window and opens the editor.
    let edit: (FinamiEdit<Operation>) -> Void
    @State private var confirm = false
    @State private var removing = false
    @State private var splitting: Operation?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The record after «Розділити» or a photo of the receipt in this window; without it a removal would call the user's own change a foreign one.
    @State private var divided: Operation?

    private func live(_ operation: Operation) -> Operation? { s.db.operations.first { $0.id == operation.id } }
    private func hidden(_ o: Operation) -> Bool { mask || s.operationAmountsMasked(o) }

    var body: some View {
        FinamiLookWindow("Операція") {
            if let o = live(line.main) {
                head(o)
                fields(o)
                if let second = line.other.flatMap(live) { pair(second) } else { actions(o) }
            } else {
                FinamiLookEmpty(text: "Запис змінено або видалено.", icon: "tray")
            }
        }
        .finamiSaving(removing)
        .sheet(item: $splitting) { FinamiSplitWindow($0) { divided = $0 }.environment(\.finamiMask, mask).environmentObject(s) }
        .confirmationDialog("Видалити запис?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Видалити", role: .destructive) { remove() }
            Button("Скасувати", role: .cancel) {}
        }
    }
    private func head(_ o: Operation) -> some View {
        let moved = line.other != nil || o.kind == .transfer
        let title = line.other.map { finamiOwnMoveTitle(from: o.account, to: $0.account, accounts: s.db.accounts) } ?? finamiOperationTitle(o, accounts: s.db.accounts)
        let large = typeSize.isAccessibilitySize
        return VStack(spacing: 6) {
            FinamiLookOperationIcon(operation: o, moved: moved, side: 52)
            Text(hidden(o) ? "••••" : (moved ? "" : o.kind.incoming ? "+" : "−") + finamiShortMoney(o.amount))
                .font(.largeTitle.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(look.ink)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(look.ink)
            Text(o.date.formatted(FinamiDateText.dayTime)).font(.footnote).foregroundStyle(look.muted)
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, line.other == nil && !large ? 58 : 0).padding(.bottom, 6).accessibilityElement(children: .combine)
            // Large type needs the whole width, so the receipt goes under the sum.
            .overlay(alignment: .topTrailing) { if line.other == nil && !large { receipt(o) } }
            .padding(.bottom, line.other == nil && large ? 96 : 0)
            .overlay(alignment: .bottom) { if line.other == nil && large { receipt(o) } }
    }
    private func receipt(_ o: Operation) -> some View {
        FinamiLookReceiptTile(operation: o, hidden: hidden(o)) { divided = $0 }
    }
    private func field(_ label: String, _ value: String, _ o: Operation, _ id: String, last: Bool = false) -> some View {
        Button { edit(.saved(o)) } label: { FinamiLookField(label: label, value: value, last: last) }
            .buttonStyle(.plain).accessibilityHint("Відкриває редактор").accessibilityIdentifier("qa.look.operation." + id)
    }
    private func fields(_ o: Operation) -> some View {
        let note = o.note.trimmingCharacters(in: .whitespacesAndNewlines), target = line.other?.account ?? o.destination
        let linked = s.paymentLookup.record(for: o.id) != nil
        return FinamiLookCard {
            VStack(alignment: .leading, spacing: 0) {
                FinamiLookField(label: "Тип", value: o.displayKindTitle, chevron: false)
                if o.kind.isReportCategory { field("Категорія", o.category.isEmpty ? "Без категорії" : o.category, o, "category") }
                if !o.splitParts.isEmpty {
                    ForEach(o.shares, id: \.category) { share in
                        FinamiLookField(label: "↳ " + share.category, value: hidden(o) ? "••••" : finamiShortMoney(share.amount), chevron: false)
                    }
                }
                field(target.isEmpty ? "Рахунок" : "Звідки", s.accountName(o.account), o, "account")
                if !target.isEmpty { field("Куди", s.accountName(target), o, "destination") }
                if linked || finamiPaymentDebitKind(o.kind) { field("Платіж", linked ? "Пов’язано" : "Пов’язати", o, "payment") }
                if let amount = o.originalAmount, let code = o.originalCurrency, code != "UAH" {
                    FinamiLookField(label: "Оригінальна сума", value: hidden(o) ? "••••" : s.visibleMoney(amount, code), chevron: false)
                }
                if let fee = o.entryFee, fee > 0 { FinamiLookField(label: "Комісія", value: hidden(o) ? "••••" : s.visibleMoney(fee, o.entryCurrency ?? "UAH"), chevron: false) }
                if let fee = o.bankFee, fee > 0 { FinamiLookField(label: "Комісія у виписці", value: hidden(o) ? "••••" : s.visibleMoney(fee), chevron: false) }
                FinamiLookField(label: "Джерело", value: o.sourceLabel, chevron: false)
                field("Примітка", note.isEmpty ? "Додати" : note, o, "note", last: true)
            }
        }
    }
    /// Two bank records shown as one line stay two records: each is opened and removed on its own.
    private func pair(_ second: Operation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FinamiLookNote(text: "Це один переказ із двох виписок. В обліку лишаються два записи, у доходи й витрати вони не входять.")
            FinamiLookButtons {
                Button("Списання: " + s.accountName(line.main.account)) { if let first = live(line.main) { edit(.saved(first)) } }.buttonStyle(FinamiLookButtonStyle())
                    .accessibilityIdentifier("qa.look.operation.first")
                Button("Зарахування: " + s.accountName(second.account)) { edit(.saved(second)) }.buttonStyle(FinamiLookButtonStyle())
                    .accessibilityIdentifier("qa.look.operation.second")
            }
        }
    }
    private func face(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 5) { Image(systemName: symbol).font(.body.weight(.semibold)); Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.7) }
    }
    @ViewBuilder private func actions(_ o: Operation) -> some View {
        let copy = FinamiRepeatDraft.make(o, accounts: s.db.accounts, masked: hidden(o))
        let locked = s.paymentLookup.record(for: o.id) != nil || o.groupedBankParts != nil
        FinamiLookButtons {
            Button { edit(.saved(o)) } label: { face("Змінити", "pencil") }.buttonStyle(FinamiLookButtonStyle(height: 58)).accessibilityIdentifier("qa.look.operation.edit")
            // A hidden sum cannot be divided, and only a purchase has categories to divide between.
            if o.kind == .expense {
                Button { splitting = o } label: { face("Розділити", "arrow.triangle.branch") }.buttonStyle(FinamiLookButtonStyle(height: 58))
                    .disabled(hidden(o) || removing).accessibilityIdentifier("qa.look.operation.split")
            }
            if let copy {
                Button { edit(.new(copy)) } label: { face("Копія", "doc.on.doc") }.buttonStyle(FinamiLookButtonStyle(height: 58)).accessibilityIdentifier("qa.look.operation.copy")
            }
            Button(role: .destructive) { confirm = true } label: { face("Видалити", "trash") }.buttonStyle(FinamiLookButtonStyle(role: .danger, height: 58))
                .disabled(locked || removing).accessibilityIdentifier("qa.look.operation.remove")
        }
        // The four buttons are the row of the mock-up; a fifth one would not fit beside them.
        if let copy {
            Menu {
                ForEach([1, 7, 14, 30], id: \.self) { days in
                    if let day = Calendar.current.date(byAdding: .day, value: days, to: copy.date) {
                        Button(day.formatted(FinamiDateText.dayTime)) { var dated = copy; dated.date = day; edit(.new(dated)) }
                    }
                }
            } label: {
                // A menu does not take the style of a button on every iOS, so the same face is drawn here.
                Label("Повторити іншого дня", systemImage: "calendar.badge.plus").font(.subheadline.weight(.semibold)).foregroundStyle(look.ink).padding(.horizontal, 10).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 44).background(look.control, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle())
            }.accessibilityIdentifier("qa.look.operation.repeat")
        }
        if locked {
            FinamiLookNote(text: o.groupedBankParts != nil ? "Видалити не можна: спершу скасуй групову звірку." : "Видалити не можна: ця операція вже оновила графік платежу. Скасувати оплату можна в редакторі.")
        }
    }
    private func remove() {
        guard !removing, let saved = live(line.main), saved == divided ?? line.main else { s.error = FinamiEditConflict.changed.localizedDescription; return }
        removing = s.removeOperation(saved, FinamiEditConflictGuard(saved: saved)) { removed in
            removing = false
            if removed { dismiss() }
        }
    }
}

// MARK: - «Розділити»

/// One purchase in several categories. Only the parts change: the sum, the account, the date and the bank identity of the
/// record stay, so the balance and the search for duplicates see the same operation.
struct FinamiSplitWindow: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.finamiMask) private var mask
    private let saved: Operation
    private let done: (Operation) -> Void
    @State private var draft: FinamiSplitDraft
    @State private var saving = false
    init(_ operation: Operation, done: @escaping (Operation) -> Void) { saved = operation; self.done = done; _draft = State(initialValue: FinamiSplitDraft(operation)) }

    private var hidden: Bool { mask || s.operationAmountsMasked(saved) }
    private var mainTitle: String { saved.category.isEmpty ? "Без категорії" : saved.category }
    private var categories: [String] {
        let off = Set(s.db.hiddenExpenseCategories ?? [])
        return s.db.expenseCategories.filter { !off.contains($0) && $0 != saved.category && $0 != "Без категорії" }
    }
    private func save() {
        guard !saving, !hidden, let parts = draft.parts(finamiTypedMinor) else { return }
        var next = saved
        next.split = parts.isEmpty ? nil : parts
        let record = next
        guard record != saved else { dismiss(); return }
        saving = s.perform(.saveOperation(record, currencies: [:], learn: false, FinamiEditConflictGuard(saved: saved))) { stored in
            saving = false
            if stored { done(record); dismiss() }
        }
    }
    @ViewBuilder private var total: some View {
        LabeledContent("Уся сума", value: s.visibleMoney(saved.amount))
        LabeledContent(mainTitle, value: draft.rest(finamiTypedMinor).map { s.visibleMoney($0) } ?? "—").accessibilityIdentifier("qa.split.rest")
    }
    /// Found by its id every time: a field that is still open after its part was removed changes nothing.
    private func text(_ id: UUID) -> Binding<String> {
        Binding(get: { draft.rows.first { $0.id == id }?.text ?? "" }, set: { value in
            if let index = draft.rows.firstIndex(where: { $0.id == id }) { draft.rows[index].text = value }
        })
    }
    private func choose(_ category: String, for id: UUID) {
        if let index = draft.rows.firstIndex(where: { $0.id == id }) { draft.rows[index].category = category }
    }
    private func part(_ row: FinamiSplitDraft.Row) -> some View {
        let id = row.id, name = row.category
        return Section {
            FinamiGroupedCategoryPicker(categories: categories.contains(name) ? categories : [name] + categories, parents: s.db.categoryParents ?? [:],
                                        selection: name, choose: { choose($0, for: id) }, identifier: "qa.split.category")
            FinamiField("Сума, UAH", text: text(id), keyboard: .decimalPad)
            Button("Прибрати частину", role: .destructive) { draft.rows.removeAll { $0.id == id } }.buttonStyle(.borderless).frame(minHeight: 44)
        }
    }
    var body: some View {
        NavigationStack {
            FinamiForm {
                if hidden {
                    Section { Text("Суми приховано. Покажи їх, щоб розділити операцію.") }
                } else {
                    Section { total } footer: { Text("У головній категорії лишається решта. Залишок рахунку не зміниться.") }
                    ForEach(draft.rows) { part($0) }
                    Section {
                        if let next = draft.next(categories) {
                            Button("Додати частину") { draft.rows.append(.init(category: next, text: "")) }.accessibilityIdentifier("qa.split.add")
                        }
                        if let problem = draft.problem(finamiTypedMinor) { Text(problem).font(.footnote).foregroundStyle(Color.finamiWarning).accessibilityIdentifier("qa.split.problem") }
                    }
                }
            }
            .finamiSaving(saving).finamiPage().navigationTitle("Розділити").navigationBarTitleDisplayMode(.inline)
            .finamiSave(hidden ? "••••" : draft.rest(finamiTypedMinor).map { s.visibleMoney($0) } ?? "—", "Решта: " + mainTitle, ready: !hidden && draft.problem(finamiTypedMinor) == nil,
                        missing: hidden ? "Покажи суми" : draft.problem(finamiTypedMinor), saving: saving, identifier: "qa.split.save") { save() }
            .finamiEditor(draft, saving: saving) { dismiss() }
        }
    }
}
