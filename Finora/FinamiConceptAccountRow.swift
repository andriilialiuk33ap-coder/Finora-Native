import SwiftUI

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
    private var field: String? { FinamiDesignPolicy.primaryField(fields: fields, credit: account.isCredit, mode: mode) }
    private var hide: Bool {
        masked || s.privateAmounts || account.hideAmounts == true || (field == "own" ? s.db.preferences?.accountsHideOwn == true : s.db.preferences?.accountsHideCredit == true)
    }
    private var metric: (String, Int64) {
        switch field {
        case "limit": return ("Кредитний ліміт", account.limit)
        case "used": return ("Використано", s.debt(account))
        case "available": return ("Доступний кредит", s.unusedCredit(account))
        default: return account.isCredit ? ("Власні кошти", s.ownFunds(account)) : ("Баланс", s.nativeBalance(account))
        }
    }
    @ViewBuilder var body: some View {
        if compact {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: account.accountType == "cash" || account.id == cash ? "banknote" : "creditcard.fill").foregroundStyle(accent)
                    Text(account.name).font(.caption.weight(.semibold)).lineLimit(2)
                }
                if field != nil {
                    Text(hide ? "••••" : s.visibleMoney(metric.1, account.code)).font(.subheadline.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.65)
                    Text(metric.0).font(.caption2).foregroundStyle(.secondary)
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
                Text((fields.contains("type") ? account.typeName : "") + (account.lastFour.map { " · •• " + $0 } ?? (fields.contains("currency") ? " · " + account.code : ""))).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if field != nil {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(hide ? "••••" : s.visibleMoney(metric.1, account.code)).font(.subheadline.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.7)
                    Text(metric.0).font(.caption2).foregroundStyle(.secondary)
                }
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
                    FinamiInlineAccountHistory(accountID: account.id, blockMasked: masked)
                }.environment(\.finamiMask, masked).padding()
            }.navigationTitle("Деталі рахунку").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}
