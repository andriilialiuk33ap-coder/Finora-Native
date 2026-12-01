import SwiftUI

extension View {
    /// Keeps the day correct at midnight, after a change of the time zone and when the app becomes active again.
    func finamiDay(_ day: Binding<Date>) -> some View { modifier(FinamiDayModifier(day: day)) }
}
private struct FinamiDayModifier: ViewModifier {
    @Binding var day: Date
    @Environment(\.scenePhase) private var phase
    private func update() {
        let today = Calendar.current.startOfDay(for: Date())
        if day != today { day = today }
    }
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in update() }
            .onChange(of: phase) { value in if value == .active { update() } }
    }
}

/// The forecast for the home block and the assistant. It is the same as on the Cash Flow screen and is calculated outside
/// the main thread. Hidden amounts are not calculated at all.
struct FinamiCashLoader<Content: View>: View {
    @EnvironmentObject private var s: Store
    private let settings: ForecastPreferences
    private let masked: Bool
    private let content: (FinamiCashPlan?, Bool) -> Content
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var shown: Shown?

    private struct Request: Equatable {
        let revision: UInt64
        let day: Date
        // nil: the amounts are hidden.
        let settings: ForecastPreferences?
    }
    private struct Shown {
        let request: Request
        let plan: FinamiCashPlan
    }
    /// content gets the last plan and true while a newer one is being calculated. The block has to mark it as old.
    init(settings: ForecastPreferences, masked: Bool, @ViewBuilder content: @escaping (FinamiCashPlan?, Bool) -> Content) {
        self.settings = settings
        self.masked = masked
        self.content = content
    }
    private var request: Request {
        Request(revision: s.financialRevision, day: day, settings: masked || s.aggregatesMasked ? nil : settings)
    }
    private func update(_ request: Request) async {
        guard let settings = request.settings else { shown = nil; return }
        if shown?.request == request { return }
        guard let answer = await s.calculateCash(settings), !Task.isCancelled else { return }
        shown = Shown(request: request, plan: answer.plan)
    }
    var body: some View {
        let current = request
        let visible = current.settings == nil ? nil : shown
        // One container, so the task below runs once.
        VStack(alignment: .leading, spacing: 8) {
            content(visible?.plan, current.settings != nil && visible?.request != current)
        }
        .task(id: current) { await update(current) }
        .finamiDay($day)
    }
}
