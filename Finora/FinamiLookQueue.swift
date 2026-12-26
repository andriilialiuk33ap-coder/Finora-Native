import SwiftUI

// «Черга справ» (ЧС1, owner, 2026-12-23): everything that waits for a person, by kind, with a number.

extension Store {
    /// Compares the whole journal, so it runs outside the main thread and only after a change.
    func refreshSimilar() async {
        let stamp = [financialRevision, UInt64(db.separatePairs?.count ?? 0)]
        guard similarStamp != stamp else { return }
        let operations = db.operations, separate = Set(db.separatePairs ?? [])
        let count = await Task.detached(priority: .utility) { finamiReviewPairs(operations, separate: separate).count }.value
        guard !Task.isCancelled, stamp == [financialRevision, UInt64(db.separatePairs?.count ?? 0)] else { return }
        similarStamp = stamp
        if similarCount != count { similarCount = count }
    }
    /// «Це повтор»: one record stays. «Повернути» gives both back.
    func mergeRepeat(_ first: Operation, _ second: Operation, prefer: String? = nil, completion: @escaping @MainActor () -> Void) {
        guard let plan = FinamiMergedRepeat(first, second, prefer: prefer, in: db) else { return }
        let place = db.operations.firstIndex { $0.id == plan.dropped.id } ?? 0
        perform(.mergeRepeat(first, second, prefer: prefer)) { saved in
            guard saved else { return }
            self.undoOffer = FinamiUndoOffer(text: "Повтор прибрано", command: .splitRepeat(merged: plan.merged, kept: plan.kept, dropped: FinamiRemovedOperation(operation: plan.dropped, place: place)), returned: completion)
            completion()
        }
    }
    /// «Це різні операції»: no record changes, only the question goes away.
    func markSeparate(_ pairs: [FinamiReviewPair], completion: @escaping @MainActor () -> Void) {
        perform(.separatePairs(pairs, different: true)) { saved in
            guard saved else { return }
            self.undoOffer = FinamiUndoOffer(text: "Записано: різні операції", command: .separatePairs(pairs, different: false), returned: completion)
            completion()
        }
    }
}
extension View {
    /// Keeps the number of possible duplicates current while the screen is shown.
    func finamiSimilarCount(_ s: Store) -> some View {
        task(id: [s.financialRevision, UInt64(s.db.separatePairs?.count ?? 0)]) { await s.refreshSimilar() }
    }
}

extension FinamiLookAttention.Row {
    func title(_ count: Int) -> String {
        switch self {
        case .overdue: return count == 1 ? "Прострочений платіж" : "Прострочені платежі"
        case .incoming: return "Нові події"
        case .review: return "Що це за гроші?"
        case .uncategorized: return "Без категорії"
        case .duplicates: return "Можливі дублікати"
        }
    }
    var symbol: String {
        switch self {
        case .overdue: return "clock"
        case .incoming: return "tray.and.arrow.down"
        case .review: return "questionmark"
        case .uncategorized: return "tag"
        case .duplicates: return "doc.on.doc"
        }
    }
    var mark: FinamiLook.Mark {
        switch self {
        case .overdue: return .red
        case .incoming: return .blue
        case .review: return .violet
        case .uncategorized, .duplicates: return .orange
        }
    }
    var id: String {
        switch self {
        case .overdue: return "overdue"
        case .incoming: return "incoming"
        case .review: return "review"
        case .uncategorized: return "uncategorized"
        case .duplicates: return "duplicates"
        }
    }
}
/// The list behind a row. It shows exactly what the row counted.
struct FinamiLookTaskPage: View {
    @EnvironmentObject private var s: Store
    let row: FinamiLookAttention.Row
    var body: some View {
        switch row {
        case .overdue: FinamiLookCalendar()
        case .incoming: FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true, eventsOnly: true)
        case .review: FinamiReportReviewList(ids: s.reviewOperationIDs, account: nil, maskAmounts: s.privateAmounts)
        case .uncategorized:
            let review = Set(s.reviewOperationIDs)
            FinamiReportReviewList(ids: s.attentionOperationIDs.filter { !review.contains($0) }, account: nil, maskAmounts: s.privateAmounts, uncategorized: true)
        case .duplicates: FinamiNextReviewView()
        }
    }
}
struct FinamiLookTaskLink<Destination: View>: View {
    @Environment(\.finamiLook) private var look
    let title: String, count: Int, symbol: String, mark: FinamiLook.Mark, id: String
    @ViewBuilder let destination: () -> Destination
    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 10) {
                FinamiLookIcon(symbol: symbol, mark: mark, side: 30)
                Text(title).font(.subheadline).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                FinamiLookCounter(count: count, mark: mark)
            }.foregroundStyle(look.ink).padding(.horizontal, 10).padding(.vertical, 7).frame(minHeight: 44)
                .background(look.row, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("qa.look.attention." + id)
    }
}
extension FinamiLookTaskLink where Destination == FinamiLookTaskPage {
    init(_ row: FinamiLookAttention.Row, _ state: FinamiLookAttention) {
        self.init(title: row.title(state.count(row)), count: state.count(row), symbol: row.symbol, mark: row.mark, id: row.id) { FinamiLookTaskPage(row: row) }
    }
}
struct FinamiLookQueue: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    var body: some View {
        let state = s.lookAttention()
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if state.isEmpty { FinamiLookEmpty(text: "Усе розібрано. Нових справ немає.") }
                ForEach(state.rows, id: \.self) { row in FinamiLookTaskLink(row, state) }
                if let warning = s.captureWarning { Text(warning).font(.footnote).foregroundStyle(look.muted) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }.finamiPage().navigationTitle("Черга справ").accessibilityIdentifier("qa.look.queue")
            .onAppear { s.refreshCaptures(auto: false) }.finamiSimilarCount(s)
    }
}
