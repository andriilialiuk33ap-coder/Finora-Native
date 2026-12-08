import SwiftUI

// Shared parts of the «Потік» and «Модулі» home screens: colours, data, rows and small controls.

// MARK: - Colours

/// Flat colours. Every text colour has a contrast of at least 4.5:1 on its background in both modes.
struct FinamiHomePalette {
    struct Fill {
        let color: Color
        let ink: Color
    }
    let background: Color
    let surface: Color
    let ink: Color
    let muted: Color
    let line: Color
    let track: Color
    let fills: [Fill]

    // background, surface, ink, muted, line, track. Then pairs of a fill and its text.
    private init(_ base: [UInt32], _ pairs: [(UInt32, UInt32)]) {
        background = finamiPaletteColor(base[0])
        surface = finamiPaletteColor(base[1])
        ink = finamiPaletteColor(base[2])
        muted = finamiPaletteColor(base[3])
        line = finamiPaletteColor(base[4])
        track = finamiPaletteColor(base[5])
        fills = pairs.map { Fill(color: finamiPaletteColor($0.0), ink: finamiPaletteColor($0.1)) }
    }
    func fill(_ index: Int) -> Fill { fills[index % fills.count] }

    /// nil: the design has no home screen of this kind.
    static func of(_ design: FinamiDesign, _ scheme: ColorScheme) -> Self? {
        let dark = scheme == .dark
        if let tokens = FinamiStudioTokens.resolve(design.rawValue, dark: dark) {
            return Self([tokens.background, tokens.surface, tokens.ink, tokens.muted, tokens.line, tokens.track],
                        [(tokens.accent, tokens.onAccent), (tokens.soft, tokens.onSoft)])
        }
        switch design {
        case .gridPrecision:
            if dark { return Self([0x0B1220, 0x141C2E, 0xF1F5F9, 0xA3B1C6, 0x26324A, 0x26324A], [(0x60A5FA, 0x0B1220), (0x1E3A5F, 0xBFDBFE)]) }
            return Self([0xF3F6FB, 0xFFFFFF, 0x0F172A, 0x5B6577, 0xE2E8F0, 0xE2E8F0], [(0x2563EB, 0xFFFFFF), (0xDBEAFE, 0x1E40AF)])
        case .ledgerCompact:
            if dark { return Self([0x0A1412, 0x13201D, 0xECFDF5, 0xA7C4BC, 0x24362F, 0x24362F], [(0x2DD4BF, 0x042F2E), (0x134E4A, 0x99F6E4)]) }
            return Self([0xFFFFFF, 0xF8FAFC, 0x0F172A, 0x5B6577, 0xE5E7EB, 0xE5E7EB], [(0x0F766E, 0xFFFFFF), (0xCCFBEF, 0x115E59)])
        case .titaniumMono:
            if dark { return Self([0x0B0B0C, 0x17181A, 0xF4F4F5, 0xA1A1AA, 0x2A2B2E, 0x2A2B2E], [(0xE4E4E7, 0x18181B), (0x27272A, 0xE4E4E7)]) }
            return Self([0xF4F4F5, 0xFFFFFF, 0x18181B, 0x5F6672, 0xE4E4E7, 0xE4E4E7], [(0x27272A, 0xFFFFFF), (0xE4E4E7, 0x27272A)])
        case .studioCrisp:
            if dark { return Self([0x0E0E10, 0x1A1A1D, 0xF4F4F5, 0xA1A1AA, 0x2C2C30, 0x2C2C30], [(0xF4F4F5, 0x18181B), (0x2C2C30, 0xE4E4E7)]) }
            return Self([0xF4F4F5, 0xFFFFFF, 0x111111, 0x5F6672, 0xE5E7EB, 0xE5E7EB], [(0x18181B, 0xFFFFFF), (0xE4E4E7, 0x27272A)])
        case .crimsonPulse:
            if dark { return Self([0x1A0B10, 0x2A1219, 0xFDF2F4, 0xD9AEB9, 0x4A1E2A, 0x4A1E2A], [(0xE11D48, 0xFFFFFF), (0x5A1424, 0xFDA4AF)]) }
            return Self([0xFFF1F3, 0xFFFFFF, 0x2A0A13, 0x7A4B57, 0xF5D0D8, 0xF5D0D8], [(0xE11D48, 0xFFFFFF), (0xFFE4E9, 0x9F1239)])
        case .auroraSurface:
            if dark { return Self([0x0B1730, 0x13233F, 0xEAF2FF, 0xA5B6D3, 0x23385C, 0x23385C], [(0x38BDF8, 0x06263B), (0x0E3A55, 0x7DD3FC)]) }
            return Self([0xEEF6FD, 0xFFFFFF, 0x0B1730, 0x4E5E78, 0xD6E6F5, 0xD6E6F5], [(0x0284C7, 0xFFFFFF), (0xE0F2FE, 0x075985)])
        case .bentoAnalytics:
            if dark { return Self([0x0B1210, 0x15201C, 0xECFDF5, 0xA7C4BC, 0x24362F, 0x1F3B31], [(0x34D399, 0x04130D), (0x134E3A, 0xA7F3D0)]) }
            return Self([0xF6F8F7, 0xFFFFFF, 0x0F172A, 0x5B6577, 0xE5E7EB, 0xD1FAE5], [(0x10B981, 0x04130D), (0xD1FAE5, 0x065F46)])
        case .bankClassic:
            if dark { return Self([0x0B1020, 0x151C30, 0xEEF2FF, 0xA9B4CC, 0x27314B, 0x27314B], [(0x3B5BDB, 0xFFFFFF), (0x1E2A4F, 0xC7D2FE)]) }
            return Self([0xF1F3F8, 0xFFFFFF, 0x0F172A, 0x5B6577, 0xE2E8F0, 0xE2E8F0], [(0x1E3A8A, 0xFFFFFF), (0xDBEAFE, 0x1E3A8A)])
        case .testMain:
            if dark { return Self([0x0B1220, 0x141C2E, 0xF1F5F9, 0xA3B1C6, 0x26324A, 0x26324A], [(0x60A5FA, 0x0B1220)]) }
            return Self([0xF5F7FB, 0xFFFFFF, 0x0F172A, 0x556274, 0xE2E8F0, 0xDCE4EF], [(0x2563EB, 0xFFFFFF)])
        case .horizon:
            if dark { return Self([0x0B1424, 0x14213A, 0xEDF3FF, 0xAABBD6, 0x2A3B5A, 0x1D3357], [(0x8DB8FF, 0x0B1424)]) }
            return Self([0xF2F6FC, 0xFFFFFF, 0x10213D, 0x4A5B78, 0xDFE7F3, 0xD3E2FA], [(0x1B56C0, 0xFFFFFF)])
        case .monthRoute:
            if dark { return Self([0x120E20, 0x1E1833, 0xF3EFFF, 0xB9B0D4, 0x3A3158, 0x8F7BD6], [(0xC0AEFF, 0x1B1238)]) }
            return Self([0xFFFFFF, 0xF6F3FD, 0x211A38, 0x5D5672, 0xE5E0F3, 0x8A75D1], [(0x4B31A6, 0xFFFFFF)])
        case .monthStack:
            if dark { return Self([0x0A1C1B, 0x142B29, 0xE9F7F5, 0xA3C4C0, 0x2B4744, 0x2B4744], [(0xF4B942, 0x0D2E2C), (0x7FD6CC, 0x0A1C1B), (0x3F9F96, 0x0A1C1B), (0xB9DDD8, 0x0A1C1B)]) }
            return Self([0xE9F3F2, 0xFFFFFF, 0x0D2E2C, 0x3F5F5C, 0xBAD5D2, 0xD5E6E4], [(0xF4B942, 0x0D2E2C), (0x0D5F5A, 0xFFFFFF), (0x35978F, 0x0A1C1B), (0x93CBC5, 0x0D2E2C)])
        case .accountBars:
            if dark { return Self([0x14171C, 0x1F242C, 0xF3F5F8, 0xB4BDCA, 0x3A424F, 0x3A424F], [(0xFF9D6B, 0x24120A), (0xD9794A, 0x24120A), (0xF6C9AC, 0x24120A)]) }
            return Self([0xF1F3F6, 0xFFFFFF, 0x1C2026, 0x505864, 0xCBD1DA, 0xCBD1DA], [(0xB33A0E, 0xFFFFFF), (0xEE8348, 0x1C2026), (0xF6BF98, 0x1C2026)])
        case .mosaic:
            if dark { return Self([0x0C1222, 0x1A2440, 0xF2F6FF, 0xB8C4E0, 0x34415F, 0x7688B8], [(0x8CD4FF, 0x071A2B), (0xFFC79D, 0x32170A)]) }
            return Self([0xE6EDF5, 0xFFFFFF, 0x0C1B2E, 0x4A5B73, 0xC9D6E4, 0x748AAB], [(0x9ADBFF, 0x071A2B), (0xFFC79D, 0x32170A)])
        case .heatMap:
            if dark { return Self([0x160E16, 0x241722, 0xFFF1F5, 0xD3B9CB, 0x553A4C, 0x553A4C], [(0x3A2233, 0xFFF1F5), (0x6B2F4D, 0xFFF1F5), (0xA9446A, 0xFFFFFF), (0xE0668A, 0x160E16), (0xFFB3C4, 0x160E16)]) }
            return Self([0xFBF1F4, 0xFFFFFF, 0x2A1420, 0x6B4B5C, 0xE3C9D4, 0xE3C9D4], [(0xFBDDE6, 0x2A1420), (0xF3A9BF, 0x2A1420), (0xDB6F91, 0x2A1420), (0xA9446A, 0xFFFFFF), (0x6B1F45, 0xFFFFFF)])
        case .levels:
            if dark { return Self([0x0B1F24, 0x183A41, 0xEFFBFA, 0xA9C8CC, 0x2F535A, 0x183A41], [(0x5EEAD4, 0x06221F), (0xFBBF24, 0x2A1B00), (0x93C5FD, 0x0A2038)]) }
            return Self([0xE6F3F2, 0xFFFFFF, 0x0A2E2B, 0x44605E, 0xC4DAD8, 0xD0E3E1], [(0x5EEAD4, 0x06221F), (0xFBBF24, 0x2A1B00), (0x93C5FD, 0x0A2038)])
        case .nowAndLater:
            if dark { return Self([0x0F1320, 0x1A2030, 0xFFFFFF, 0xB9C1D6, 0x3B445C, 0x9E8AD9], [(0xCDBDFF, 0x1B1238)]) }
            return Self([0xE9EBF4, 0xFFFFFF, 0x151A2B, 0x4F5872, 0xD3D7E5, 0x9E8AD9], [(0xCDBDFF, 0x1B1238)])
        default: return nil
        }
    }
}

// MARK: - Data

/// Own money on the days before and after today. Nothing in it is calculated for hidden amounts.
struct FinamiTimeline {
    var plan: FinamiHomePlan? = nil
    // The end of every day until today.
    var history: FinamiOwnHistory? = nil
    var masked = false
    var updating = false
    // At least one payment date cannot be calculated.
    var failed: Bool { plan == nil && !masked && !updating }
}

@MainActor extension Store {
    var homeAccounts: [Account] { finamiOrderedAccounts(db.accounts).filter { $0.hiddenInOverview != true } }
    /// The journal is read outside the main thread. nil: cancelled, hidden or already old.
    func ownHistory(_ month: FinamiHomeMonth) async -> FinamiOwnHistory? {
        guard !Task.isCancelled, !aggregatesMasked else { return nil }
        let revision = financialRevision, ledger = ledgerCopy, accounts = includedAccounts, rate = currentRate, moments = month.ends()
        let task = Task.detached(priority: .userInitiated) {
            finamiOwnHistory(ledger: ledger, accounts: accounts, moments: moments, rate: rate, isCancelled: { Task.isCancelled })
        }
        let value = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        guard !Task.isCancelled, revision == financialRevision, !aggregatesMasked else { return nil }
        return value
    }
}

/// Uses Cash Flow until the end of the month, so dates, missed payments and payments that are already in the journal
/// follow the same rules. An old result is never shown as a new one.
struct FinamiTimelineLoader<Content: View>: View {
    @EnvironmentObject private var s: Store
    private let month: FinamiHomeMonth
    private let needsHistory: Bool
    private let content: (FinamiTimeline) -> Content
    @State private var shown: Shown?

    private struct Request: Equatable {
        let revision: UInt64
        let month: FinamiHomeMonth
        let active: Bool
    }
    private struct Shown {
        let request: Request
        let history: FinamiOwnHistory
    }
    init(month: FinamiHomeMonth, needsHistory: Bool = false, @ViewBuilder content: @escaping (FinamiTimeline) -> Content) {
        self.month = month
        self.needsHistory = needsHistory
        self.content = content
    }
    private var request: Request { Request(revision: s.financialRevision, month: month, active: needsHistory && !s.aggregatesMasked) }
    private func update(_ request: Request) async {
        guard request.active else { shown = nil; return }
        if shown?.request == request { return }
        guard let value = await s.ownHistory(request.month), !Task.isCancelled else { return }
        shown = Shown(request: request, history: value)
    }
    private func timeline(_ plan: FinamiCashPlan?, _ old: Bool, _ history: FinamiOwnHistory?) -> FinamiTimeline {
        if s.aggregatesMasked { return FinamiTimeline(masked: true) }
        // Around midnight, the plan can belong to another day for a moment.
        guard let plan, !old, plan.today == month.today || plan.snapshot.flow == nil else { return FinamiTimeline(updating: true) }
        return FinamiTimeline(plan: FinamiHomePlan(plan, month: month), history: history)
    }
    var body: some View {
        let current = request
        // Read here and not in the closure below. The closure runs inside FinamiCashLoader and needs the history only
        // after the forecast. If the history was ready first, nothing had read it yet, so this view was not updated and
        // the closure kept an empty one.
        let history = current.active && shown?.request == current ? shown?.history : nil
        FinamiCashLoader(settings: finamiMonthScenario(month), masked: false) { plan, old in
            content(timeline(plan, old, history))
        }
        .task(id: current) { await update(current) }
    }
}
