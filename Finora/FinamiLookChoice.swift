import SwiftUI

// 2026-12-23 (owner, idea 2, variant 2б): a long press chooses an operation, a tap adds the next one. The sum is above
// the list, «Скасувати» and «Дії» are under it. What a change may touch is decided in FinamiCommands.swift.

extension FinamiOperationLine: FinamiChosenIDs {
    var chosenIDs: [String] { [main.id] + (other.map { [$0.id] } ?? []) }
}

/// What the bar «Повернути» offers after a change of one or several operations.
struct FinamiUndoOffer: Identifiable {
    let id = UUID()
    let text: String
    let command: FinamiCommand
    /// What follows once the return is on the disk.
    var returned: (@MainActor () -> Void)? = nil
}
extension Store {
    private func answer(_ done: String, _ skipped: Int) -> String { done + (skipped == 0 ? "" : ". Пропущено: \(skipped)") }
    func change(_ plan: FinamiBulkChange, completion: @escaping @MainActor (Bool) -> Void) {
        guard !plan.after.isEmpty else {
            error = plan.skipped == 0 ? "У вибраних операціях це вже так. Нічого не змінено." : "Ці операції не можна змінити разом. Відкрий потрібну та зміни її окремо."
            return completion(false)
        }
        let started = perform(.changeOperations(before: plan.before, after: plan.after)) { saved in
            if saved { self.undoOffer = FinamiUndoOffer(text: self.answer("Змінено: " + finamiOperationCount(plan.after.count), plan.skipped), command: .changeOperations(before: plan.after, after: plan.before)) }
            completion(saved)
        }
        if !started { completion(false) }
    }
    func remove(_ rows: [Operation], completion: @escaping @MainActor (Bool) -> Void) {
        let removable = finamiRemovable(rows, in: db), chosen = Set(removable.map(\.id))
        guard !removable.isEmpty else { return completion(false) }
        let places = db.operations.enumerated().filter { chosen.contains($0.element.id) }.map { FinamiRemovedOperation(operation: $0.element, place: $0.offset) }
        let started = perform(.removeOperations(removable)) { saved in
            if saved { self.undoOffer = FinamiUndoOffer(text: self.answer("Видалено: " + finamiOperationCount(removable.count), rows.count - removable.count), command: .restoreOperations(places)) }
            completion(saved)
        }
        if !started { completion(false) }
    }
}

/// The large sum over the list.
struct FinamiLookChoiceSum: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let rows: [Operation]
    private var hidden: Bool { s.privacyPolicy.masksAggregates || rows.contains(where: s.operationAmountsMasked) }
    private var totals: FinamiOperationTotals? { FinamiOperationTotals(rows) }
    private var sum: String? {
        guard !rows.isEmpty else { return nil }
        guard !hidden else { return "••••" }
        guard let totals else { return "—" }
        if totals.expense != 0 { return (totals.expense > 0 ? "−" : "+") + finamiShortMoney(abs(totals.expense)) }
        return totals.income == 0 ? nil : "+" + finamiShortMoney(totals.income)
    }
    private var detail: String {
        guard !rows.isEmpty else { return "Торкнись потрібних операцій" }
        var parts = [finamiOperationCount(rows.count)]
        if !hidden, let totals {
            if totals.expense != 0 && totals.income != 0 { parts.append("доходи +" + finamiShortMoney(totals.income)) }
            else if totals.expense > 0 { parts.append("витрати") } else if totals.expense < 0 { parts.append("повернення") }
            else if totals.income > 0 { parts.append("доходи") } else { parts.append("без витрат і доходів") }
        }
        return parts.joined(separator: " · ")
    }
    var body: some View {
        FinamiLookCard(.balance) {
            VStack(spacing: 2) {
                if let sum { Text(sum).font(.title.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6) }
                Text(detail).font(.subheadline).foregroundStyle(look.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity)
        }.background(look.sheet, in: RoundedRectangle(cornerRadius: look.corner, style: .continuous))
            .accessibilityElement(children: .combine).accessibilityIdentifier("qa.operations.choice.sum")
    }
}
/// «Скасувати» and «Дії».
struct FinamiLookChoiceBar: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let rows: [Operation]
    let cancel: () -> Void
    /// Receipts have more to choose than a category, so they keep their own page.
    let receipts: () -> Void
    @State private var saving = false
    @State private var confirm = false

    private var kinds: [Kind] { [Kind.expense, .income].filter { kind in rows.contains { $0.kind == kind } } }
    private var accounts: [Account] {
        let used = Set(rows.filter { $0.kind != .transfer }.map(\.account))
        let codes = Set(s.db.accounts.filter { used.contains($0.id) }.map(\.code))
        return s.db.accounts.filter { codes.contains($0.code) && used != [$0.id] }
    }
    private func finish(_ saved: Bool) { saving = false; if saved { cancel() } }
    private func apply(_ plan: FinamiBulkChange) { saving = true; s.change(plan, completion: finish) }
    private var removable: Int { finamiRemovable(rows, in: s.db).count }
    private var warning: String {
        let left = rows.count - removable
        return "Залишки рахунків зміняться. Одразу після цього дію можна повернути." + (left == 0 ? "" : " Не буде видалено: \(left), бо вони пов’язані з платежем, поверненням або звіркою.")
    }
    var body: some View {
        HStack(spacing: 10) {
            Button("Скасувати", action: cancel).buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.operations.choice.cancel")
            Menu {
                ForEach(kinds) { kind in
                    Menu {
                        ForEach(FinamiCategoryCore.allowed(kind, in: s.db), id: \.self) { name in
                            Button(name) { apply(.category(name, kind: kind, rows, in: s.db)) }
                        }
                    } label: { Label(kinds.count == 1 ? "Категорія" : kind == .expense ? "Категорія витрат" : "Категорія доходів", systemImage: "tag") }
                }
                if !accounts.isEmpty {
                    Menu {
                        ForEach(accounts) { account in Button(account.name) { apply(.account(account, rows, in: s.db)) } }
                    } label: { Label("Рахунок", systemImage: "creditcard") }
                }
                Button(action: receipts) { Label("Уточнити зарахування", systemImage: "checklist") }
                if !rows.isEmpty { Button(role: .destructive) { confirm = true } label: { Label("Видалити", systemImage: "trash") } }
            } label: {
                // A menu does not take the style of a button on every iOS, so the same face is drawn here.
                let paint = look.action(.green)
                Text(saving ? "Зберігаю…" : "Дії").font(.subheadline.weight(.semibold)).foregroundStyle(paint.ink).frame(maxWidth: .infinity, minHeight: 44)
                    .background(paint.fill, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle())
            }.accessibilityIdentifier("qa.operations.choice.actions")
        }.disabled(saving).padding(10).background(look.sheet, in: RoundedRectangle(cornerRadius: look.corner, style: .continuous))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .confirmationDialog(removable == 0 ? "Ці операції не можна видалити разом" : "Видалити \(finamiOperationCount(removable))?", isPresented: $confirm, titleVisibility: .visible) {
                if removable > 0 { Button("Видалити", role: .destructive) { saving = true; s.remove(rows, completion: finish) } }
                Button("Скасувати", role: .cancel) {}
            } message: { Text(warning) }
    }
}
/// The sum over the list and the buttons under it, only while operations are being chosen.
struct FinamiLookChoiceFrame: ViewModifier {
    let active: Bool
    let rows: [Operation]
    let cancel: () -> Void
    let receipts: () -> Void
    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) { if active { FinamiLookChoiceSum(rows: rows).padding(.horizontal, 12).padding(.top, 6) } }
            .safeAreaInset(edge: .bottom, spacing: 0) { if active { FinamiLookChoiceBar(rows: rows, cancel: cancel, receipts: receipts) } }
    }
}

// MARK: - The small card of an account

/// І1 (owner, 2026-12-23): the colour and the pattern of the card that all lists show. Each tap is saved at once.
struct FinamiCardMarkPage: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let accountID: String
    private var account: Account? { s.db.accounts.first { $0.id == accountID } }
    private func save(_ value: String?) {
        s.change { d in
            guard let index = d.accounts.firstIndex(where: { $0.id == accountID }) else { return }
            var options = d.accounts[index].cardOptions ?? .init()
            options.mark = value
            d.accounts[index].cardOptions = options
        }
    }
    private func tile<Face: View>(_ title: String, chosen: Bool, id: String, action: @escaping () -> Void, @ViewBuilder face: () -> Face) -> some View {
        Button(action: action) {
            face().frame(maxWidth: .infinity, minHeight: 60).background(look.row, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(chosen ? look.accent : look.line, lineWidth: chosen ? 2 : 1) }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier(id)
    }
    var body: some View {
        ScrollView {
            if let a = account {
                let stored = a.cardOptions?.mark, mark = FinamiCardMark.resolve(stored: stored, id: a.id, credit: a.isCredit)
                let columns = [GridItem(.adaptive(minimum: 72), spacing: 8)]
                VStack(alignment: .leading, spacing: 12) {
                    FinamiLookCard {
                        VStack(spacing: 8) {
                            FinamiLookAccountIcon(account: a, width: 120)
                            Text(a.name).font(.headline)
                        }.frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    FinamiLookCard {
                        VStack(alignment: .leading, spacing: 10) {
                            FinamiLookHeading(title: "Візерунок")
                            LazyVGrid(columns: columns, spacing: 8) {
                                ForEach(FinamiCardMark.Pattern.allCases) { pattern in
                                    let next = FinamiCardMark(tint: mark.tint, pattern: pattern)
                                    tile(pattern.title, chosen: stored != nil && mark.pattern == pattern, id: "qa.card.pattern." + pattern.rawValue) { save(next.stored) } face: {
                                        FinamiLookAccountIcon(account: a, width: 48, sample: next)
                                    }
                                }
                            }
                            FinamiLookHeading(title: "Колір")
                            LazyVGrid(columns: columns, spacing: 8) {
                                ForEach(FinamiCardMark.Tint.allCases) { tint in
                                    let next = FinamiCardMark(tint: tint, pattern: mark.pattern)
                                    tile(tint.title, chosen: stored != nil && mark.tint == tint, id: "qa.card.tint." + tint.rawValue) { save(next.stored) } face: {
                                        FinamiLookAccountIcon(account: a, width: 48, sample: next)
                                    }
                                }
                            }
                        }
                    }
                    if stored != nil {
                        Button("Повернути звичайну картку") { save(nil) }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.card.reset")
                    }
                }.foregroundStyle(look.ink).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
            } else { FinamiLookEmpty(text: "Рахунок не знайдено.", icon: "wallet.pass") }
        }.finamiPage().navigationTitle("Іконка картки").navigationBarTitleDisplayMode(.inline)
    }
}
