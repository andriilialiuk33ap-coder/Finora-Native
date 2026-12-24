import SwiftUI

/// The main amount of an account card, with the same field settings and privacy rules in every design.
/// Operations dated after today (owner-approved 4, 2026-12-09): how many and what they will change, nil when unknown.
struct FinamiPlanned: Equatable {
    let count: Int
    let change: Int64?
    /// The operations themselves, so their privacy is checked when the sum is shown.
    var operations: [Operation] = []
}
struct FinamiAccountFigure {
    let title: String
    let amount: Int64
    let hidden: Bool
}
@MainActor extension Store {
    func accountFigure(_ account: Account, mode: String = "all", masked: Bool) -> FinamiAccountFigure? {
        let fields = Set(account.cardOptions?.fields ?? db.preferences?.homeAccountFields ?? ["own", "limit", "used", "available", "currency", "type"])
        guard let field = FinamiDesignPolicy.primaryField(fields: fields, credit: account.isCredit, mode: mode) else { return nil }
        let hidden = masked || privateAmounts || account.hideAmounts == true || (field == "own" ? db.preferences?.accountsHideOwn == true : db.preferences?.accountsHideCredit == true)
        switch field {
        case "limit": return .init(title: "Кредитний ліміт", amount: account.limit, hidden: hidden)
        case "used": return .init(title: "Використано", amount: debt(account), hidden: hidden)
        case "available": return .init(title: "Доступний кредит", amount: unusedCredit(account), hidden: hidden)
        default: return .init(title: account.isCredit ? "Власні кошти" : "Баланс", amount: account.isCredit ? ownFunds(account) : todayBalance(account), hidden: hidden)
        }
    }
}
struct FinamiConceptAccountRow: View {
    @EnvironmentObject private var s: Store
    let account: Account
    let design: FinamiDesign
    let masked: Bool
    var mode = "all"
    var compact = false
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    private var fields: Set<String> {
        Set(account.cardOptions?.fields ?? s.db.preferences?.homeAccountFields ?? ["own", "limit", "used", "available", "currency", "type"])
    }
    private var figure: FinamiAccountFigure? { s.accountFigure(account, mode: mode, masked: masked) }
    // Joined from the parts that exist, so a hidden type no longer leaves a separator at the start.
    private var subtitle: String {
        [fields.contains("type") ? account.typeName : nil, account.lastFour.map { "•• " + $0 } ?? (fields.contains("currency") ? account.code : nil)].compactMap { $0 }.joined(separator: " · ")
    }
    @ViewBuilder var body: some View {
        if design.isStudio && !compact {
            // Home, Accounts and every list that shows a Studio row read the same face, so a choice applies everywhere at once.
            let face = FinamiCardFace.resolve(account, preferences: s.db.preferences)
            if face == .row { FinamiStudioAccountRow(account: account, figure: figure, subtitle: subtitle, accent: accent) }
            else { FinamiAccountFaceCard(account: account, figure: figure, subtitle: subtitle, face: face, masked: masked) }
        } else if compact {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: account.accountType == "cash" || account.id == cash ? "banknote" : "creditcard.fill").foregroundStyle(accent)
                    Text(account.name).font(.caption.weight(.semibold)).lineLimit(2)
                }
                if let figure {
                    Text(figure.hidden ? "••••" : s.visibleMoney(figure.amount, account.code)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    Text(figure.title).font(.caption2).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
        } else {
        let cardTint = design.isOriginalNext ? accountTint(account, fallback: accent) : accent
        HStack(spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 7).fill(LinearGradient(colors: [cardTint.opacity(0.85), cardTint.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: account.accountType == "cash" || account.id == cash ? "banknote" : "creditcard.fill").font(.caption).foregroundStyle(.white).padding(6)
            }.frame(width: 43, height: 29).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(account.name).font(.subheadline.weight(.semibold))
                if !subtitle.isEmpty { Text(subtitle).font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            if let figure {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(figure.hidden ? "••••" : s.visibleMoney(figure.amount, account.code)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    Text(figure.title).font(.caption2).foregroundStyle(.secondary)
                }.layoutPriority(1)
            }
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
        }.frame(minHeight: 48).contentShape(Rectangle())
        }
    }
}
struct FinamiConceptAccountDetails: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    let account: Account
    let date: Date
    let masked: Bool
    var mode = "all"
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    FinamiHomeAccountCard(accountID: account.id, date: date, fallbackTint: .teal, mode: mode, onAccountsScreen: true)
                    if s.usesNewLook {
                        NavigationLink { FinamiCardMarkPage(accountID: account.id) } label: {
                            HStack(spacing: 12) {
                                FinamiLookAccountIcon(account: s.db.accounts.first { $0.id == account.id })
                                Text("Іконка картки").frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityHidden(true)
                            }.font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("qa.card.open")
                    }
                    FinamiInlineAccountHistory(accountID: account.id, blockMasked: masked || (FinamiDesignPolicy.masksAccountType(credit: account.isCredit, hideOwn: s.db.preferences?.accountsHideOwn, hideCredit: s.db.preferences?.accountsHideCredit)))
                }.environment(\.finamiMask, masked).padding()
            }.finamiPage().navigationTitle("Деталі рахунку").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}
