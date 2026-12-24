import SwiftUI

/// The dismissed rises. Only random identifiers, on this iPhone.
enum FinamiDismissedRises {
    static let key = "finami.priceRise.dismissed"
    static func list(_ stored: String) -> [String] { stored.split(separator: "\n").map(String.init) }
    static func adding(_ id: String, to stored: String) -> String { (list(stored).filter { $0 != id } + [id]).suffix(50).joined(separator: "\n") }
}
/// 2026-12-23 (owner, idea 1): «Музика подорожчала» on Home. Hidden sums leave no card, because it is about a sum.
struct FinamiLookPriceRises: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    let now: Date
    let hidden: Bool
    @AppStorage(FinamiDismissedRises.key) private var dismissed = ""
    @State private var saving = false
    @State private var checkout: FinamiPayment?

    private var rows: [FinamiPriceRise] {
        guard !hidden else { return [] }
        let closed = Set(FinamiDismissedRises.list(dismissed))
        return s.priceRises(now).filter { !closed.contains($0.id) && !s.paymentMasked($0.subscription) && !s.accountMasked($0.operation.account) && !s.operationAmountsMasked($0.operation) }
    }
    private func answer(_ rise: FinamiPriceRise, _ price: FinamiPriceAnswer) {
        guard !saving, let payment = s.lookPayment(rise.subscription, subscription: true) else { return }
        saving = s.perform(.confirmPayment(rise.request(payment, price: price))) { _ in saving = false }
    }
    private func card(_ rise: FinamiPriceRise) -> some View {
        FinamiLookCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    FinamiLookIcon(symbol: "arrow.up.right", mark: .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rise.name + ": нова ціна?").font(.subheadline.weight(.semibold))
                        Text(finamiExactMoney(rise.old, rise.currency) + " → " + finamiExactMoney(rise.new, rise.currency)).font(.title3.weight(.bold)).monospacedDigit()
                            .accessibilityLabel("Було " + finamiExactMoney(rise.old, rise.currency) + ", списано " + finamiExactMoney(rise.new, rise.currency))
                        if let yearly = rise.yearly { Text("За рік це +" + finamiExactMoney(yearly, rise.currency)).font(.footnote).foregroundStyle(look.muted) }
                    }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Button { dismissed = FinamiDismissedRises.adding(rise.id, to: dismissed) } label: { FinamiLookRound(symbol: "xmark", side: 30) }
                        .buttonStyle(.plain).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        .accessibilityLabel("Не показувати").accessibilityIdentifier("qa.look.rise.close")
                }
                if rise.needsSheet {
                    Button("Перевірити оплату") { checkout = s.lookPayment(rise.subscription, subscription: true) }
                        .buttonStyle(FinamiLookButtonStyle(role: .main(.violet))).accessibilityIdentifier("qa.look.rise.check")
                } else {
                    FinamiLookButtons {
                        Button(FinamiPriceAnswer.always.rawValue) { answer(rise, .always) }.buttonStyle(FinamiLookButtonStyle(role: .main(.violet))).accessibilityIdentifier("qa.look.rise.always")
                        Button(FinamiPriceAnswer.once.rawValue) { answer(rise, .once) }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.look.rise.once")
                    }.disabled(saving)
                    Text("Списання буде зараховано як оплату підписки.").font(.footnote).foregroundStyle(look.muted)
                }
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("qa.look.rise")
    }
    var body: some View {
        let shown = rows
        if !shown.isEmpty {
            VStack(spacing: 14) { ForEach(shown) { card($0) } }
                .sheet(item: $checkout) { FinamiPaymentCheckout(payment: $0, onComplete: { checkout = nil }).environmentObject(s) }
        }
    }
}
