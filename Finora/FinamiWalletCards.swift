import SwiftUI
import UIKit

// December 2026 redesign, cards (docs/FINAMI-REDESIGN-2026-12-UK.md):
// card M1 «Сітка + кільце» in the styles «Сяйво» (N1) and «Папір» (N4), and the W2 stack «Смужки з сумами».
// Pure helpers first, then views. Nothing here writes to the database.

// MARK: Colour helpers

extension Color {
    /// Mixes two colours in sRGB. `amount` 0 keeps this colour, 1 gives `other`. A colour UIKit cannot read stays as it is.
    func finamiMixed(with other: Color, _ amount: CGFloat) -> Color {
        let t = min(max(amount, 0), 1)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return self }
        return Color(red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t), blue: Double(b1 + (b2 - b1) * t), opacity: Double(a1 + (a2 - a1) * t))
    }
    /// WCAG relative luminance, nil when UIKit cannot read the colour.
    var finamiLuminance: CGFloat? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        func channel(_ c: CGFloat) -> CGFloat {
            let v = min(max(c, 0), 1)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}

/// WCAG contrast ratio from 1 to 21. An unreadable colour counts as 1, so callers fall back to the safe ink.
func finamiContrast(_ a: Color, _ b: Color) -> CGFloat {
    guard let la = a.finamiLuminance, let lb = b.finamiLuminance else { return 1 }
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}

// MARK: Credit figures

/// The three numbers of a credit card. `usedFraction` is nil when the amounts are hidden, so the ring cannot reveal a share.
struct FinamiCreditFigures: Equatable {
    let available: Int64
    let used: Int64
    let limit: Int64
    let hidden: Bool
    var usedFraction: Double? {
        guard !hidden, limit > 0 else { return nil }
        return min(max(Double(used) / Double(limit), 0), 1)
    }
}

@MainActor extension Store {
    /// nil for an account without a credit limit. Hidden by the block, the eye of the app, the account or the credit switch.
    func creditFigures(_ account: Account, masked: Bool) -> FinamiCreditFigures? {
        guard account.isCredit, account.limit > 0 else { return nil }
        // Same sources as the card's main figure, through the Store privacy helper.
        let hidden = masked || accountMasked(account.id) || account.hideAmounts == true || db.preferences?.accountsHideCredit == true
        return FinamiCreditFigures(available: unusedCredit(account), used: debt(account), limit: account.limit, hidden: hidden)
    }
}

/// The corner of every card follows the chosen style, or the radius set by hand.
@MainActor func finamiCardCorner(_ preferences: AppearancePreferences?) -> CGFloat {
    if let radius = preferences?.designRadius { return CGFloat(FinamiDesignPolicy.radius(radius)) }
    return FinamiDesign(rawValue: preferences?.design ?? "")?.corner ?? 18
}

// MARK: Views

/// The share of the credit limit in use. With hidden amounts only the empty track is drawn.
struct FinamiLimitRing: View {
    let fraction: Double?
    let fill: Color
    let track: Color
    let ink: Color
    var size: CGFloat = 54
    private var percent: Int? { fraction.map { Int(($0 * 100).rounded()) } }
    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: 5)
            if let fraction {
                Circle().trim(from: 0, to: fraction).stroke(fill, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            if let percent { Text("\(percent)%").font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(ink) }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(percent.map { "Використано \($0)% ліміту" } ?? "Ліміт приховано")
    }
}

/// Card M1: the account's numbers in a grid, with a ring of the used limit on the right for credit cards.
struct FinamiGridCardFace: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    let account: Account
    let figure: FinamiAccountFigure?
    let face: FinamiCardFace
    let masked: Bool
    private var preferences: AppearancePreferences { s.db.preferences ?? .init() }
    private var fields: Set<String> { Set(account.cardOptions?.fields ?? preferences.homeAccountFields ?? ["own", "limit", "used", "available", "currency", "type"]) }
    private var dot: Color { finamiBankCardColor(account) ?? finamiResolvedAccent(preferences) }
    private func money(_ amount: Int64, hidden: Bool) -> String { hidden ? "••••" : s.visibleMoney(amount, account.code) }
    /// A caption over a value. `color` paints the value only; everything else keeps the card's ink.
    private func cell(_ title: String, _ value: String, ink: Color, color: Color? = nil, big: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).foregroundStyle(ink.opacity(0.85)).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            Text(value).font(big ? .headline : .subheadline.weight(.medium)).monospacedDigit().foregroundStyle(color ?? ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    var body: some View {
        let shown = face.resolved(scheme)
        let paint = FinamiCardPaint.make(shown, account: account, preferences: preferences, scheme: scheme)
        let corner = finamiCardCorner(s.db.preferences)
        let credit = s.creditFigures(account, masked: masked || figure?.hidden == true)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(dot).frame(width: 9, height: 9).overlay(Circle().strokeBorder(paint.ink.opacity(0.45), lineWidth: 1)).accessibilityHidden(true)
                Text(account.name + (account.isCredit && fields.contains("type") ? " · кредитна" : ""))
                    .font(.subheadline.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                Spacer(minLength: 4)
                if let four = account.lastFour { Text("•••• " + four).font(.caption).monospacedDigit().opacity(0.85) }
            }
            Spacer(minLength: 12)
            if let credit {
                creditGrid(credit, paint)
            } else if let figure {
                HStack(alignment: .bottom, spacing: 10) {
                    cell(figure.title, money(figure.amount, hidden: figure.hidden), ink: paint.ink, color: paint.accent, big: true)
                    if fields.contains("currency") { cell("Валюта", account.code, ink: paint.ink) }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? nil : 150, alignment: .leading)
        .foregroundStyle(paint.ink)
        .background { FinamiCardBackground(paint: paint) }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay { if let border = paint.border { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(border, lineWidth: 1) } }
        .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("qa.account.face." + account.id)
    }
    @ViewBuilder private func creditGrid(_ credit: FinamiCreditFigures, _ paint: FinamiCardPaint) -> some View {
        let numbers = VStack(alignment: .leading, spacing: 6) {
            if fields.contains("available") { cell("Доступно", money(credit.available, hidden: credit.hidden), ink: paint.ink, color: paint.accent, big: true) }
            HStack(alignment: .top, spacing: 10) {
                if fields.contains("used") { cell("Використано", money(credit.used, hidden: credit.hidden), ink: paint.ink) }
                if fields.contains("limit") { cell("Ліміт", money(credit.limit, hidden: credit.hidden), ink: paint.ink) }
            }
        }
        if fields.contains("used") || fields.contains("limit") {
            // The ring steps aside when the numbers need the whole width (narrow tiles, large text).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 10) {
                    numbers
                    FinamiLimitRing(fraction: credit.usedFraction, fill: paint.ring, track: paint.track, ink: paint.ink)
                }
                numbers
            }
        } else { numbers }
    }
}

/// Fill of a card face: a gradient when the face has one, otherwise the flat fill.
struct FinamiCardBackground: View {
    let paint: FinamiCardPaint
    var body: some View {
        if let colors = paint.gradient {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing).accessibilityHidden(true)
        } else {
            paint.fill.accessibilityHidden(true)
        }
    }
}

/// W2 «Смужки з сумами»: the other accounts as strips with their amount, the chosen one as a whole card in front.
/// Tapping a strip brings that card forward; tapping the front card opens the account.
struct FinamiWalletStack: View {
    @EnvironmentObject private var s: Store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let accounts: [Account]
    let figure: (Account) -> FinamiAccountFigure?
    let masked: Bool
    let open: (Account) -> Void
    @State private var frontID: String?
    /// A removed or hidden front account falls back to the first one instead of leaving an empty stack.
    private var front: Account? { accounts.first { $0.id == frontID } ?? accounts.first }
    private var corner: CGFloat { finamiCardCorner(s.db.preferences) }
    /// The part of a strip the next one covers; the visible part keeps a 44 pt target.
    private var overlap: CGFloat { max(corner, 12) }
    var body: some View {
        if let front {
            VStack(spacing: -overlap) {
                ForEach(accounts.filter { $0.id != front.id }) { item in strip(item) }
                Button { open(front) } label: {
                    FinamiAccountFaceCard(account: front, figure: figure(front), subtitle: "", face: FinamiCardFace.resolve(front, preferences: s.db.preferences), masked: masked)
                }.buttonStyle(.plain)
                    .accessibilityHint("Відкриває рахунок")
                    .accessibilityIdentifier("qa.studio.wallet.front")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("qa.studio.wallet")
            .onChange(of: accounts.map(\.id)) { ids in
                if let frontID, !ids.contains(frontID) { self.frontID = nil }
            }
        }
    }
    private func strip(_ item: Account) -> some View {
        let face = FinamiCardFace.resolve(item, preferences: s.db.preferences).resolved(scheme)
        let paint = FinamiCardPaint.make(face, account: item, preferences: s.db.preferences ?? .init(), scheme: scheme)
        let value = figure(item)
        let amount = value.map { $0.hidden ? "••••" : s.visibleMoney($0.amount, item.code) }
        return Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.86)) { frontID = item.id }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(finamiBankCardColor(item) ?? finamiResolvedAccent(s.db.preferences ?? .init())).frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(paint.ink.opacity(0.45), lineWidth: 1)).accessibilityHidden(true)
                Text(item.name).lineLimit(1)
                Spacer(minLength: 8)
                if let amount { Text(amount).monospacedDigit().lineLimit(1) }
            }
            .font(.caption.weight(.medium)).foregroundStyle(paint.ink)
            .padding(.horizontal, 14).padding(.top, 13)
            .frame(maxWidth: .infinity, minHeight: 44 + overlap, alignment: .topLeading)
            .background { FinamiCardBackground(paint: paint) }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay { if let border = paint.border { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(border, lineWidth: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name + (amount.map { ", " + $0 } ?? ""))
        .accessibilityHint("Показує картку цього рахунку")
        .accessibilityIdentifier("qa.studio.wallet.strip." + item.id)
    }
}
