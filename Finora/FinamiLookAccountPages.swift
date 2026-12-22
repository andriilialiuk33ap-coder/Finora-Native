import SwiftUI

// «Рахунки» and «Видимість рахунків» of the new look (owner's choice 7А and 6В, 2026-12-22). The totals, the eyes and the
// commands are those of the pages of the earlier styles in FinamiAccountViews and FinamiAccountVisibility.

// MARK: - Accounts

struct FinamiLookAccountsPage: View {
    /// One account in one card. A credit card with money of its own is in both, each time with its own sum.
    private struct Chosen: Identifiable {
        let account: Account
        let own: Bool
        var id: String { (own ? "own." : "credit.") + account.id }
    }
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var edit: Account?
    @State private var chosen: Chosen?
    @State private var visibility = false
    @State private var reorder = false
    @State private var configure = false
    @State private var reasons = false

    private var prefs: AppearancePreferences { s.db.preferences ?? .init() }
    private var mode: Binding<String> {
        Binding(get: { prefs.accountsMode ?? "all" }, set: { value in s.changeAppearance { $0.accountsMode = value } })
    }
    private func hidden(_ own: Bool) -> Bool {
        s.privacyPolicy.masksBalanceTotals || (own ? prefs.accountsHideOwn == true : prefs.accountsHideCredit == true)
    }
    private func rowHidden(_ a: Account, _ own: Bool) -> Bool {
        s.accountMasked(a.id) || a.hideAmounts == true || (own ? prefs.accountsHideOwn == true : prefs.accountsHideCredit == true)
    }
    private func total(_ value: Int64, own: Bool) -> String {
        hidden(own) ? "••••" : (own ? s.allTotalsNeedRate : s.creditTotalsNeedRate) ? Store.needsRateText : finamiShortMoney(value)
    }

    // MARK: Rows

    private func detail(_ a: Account, own: Bool, masked: Bool) -> String {
        var parts: [String] = []
        if let digits = a.lastFour { parts.append("•• " + digits) }
        if a.isCredit && own { parts.append("власні на кредитці") }
        if !own { parts.append(masked ? "борг ••••" : s.debt(a) > 0 ? "борг " + finamiShortMoney(s.debt(a), a.code) : "боргу немає") }
        if a.excludedFromTotals == true { parts.append("не враховується в сумах") }
        if a.hiddenInAccounts == true { parts.append("прихований") }
        return parts.joined(separator: " · ")
    }
    private func row(_ a: Account, own: Bool) -> some View {
        let masked = rowHidden(a, own)
        let value = own ? (a.isCredit ? s.ownFunds(a) : s.todayBalance(a)) : s.unusedCredit(a)
        // The balance is as of today; operations dated later are listed here so they are not lost.
        let planned = own == !a.isCredit ? s.plannedText(s.plannedAfterToday(a), masked: masked, code: a.code) : nil
        return Button { chosen = Chosen(account: a, own: own) } label: {
            VStack(alignment: .leading, spacing: 2) {
                FinamiLookLine(a.name, detail: detail(a, own: own, masked: masked), value: masked ? "••••" : finamiShortMoney(value, a.code)) { FinamiLookAccountIcon(account: a) }
                if let planned {
                    Label(planned, systemImage: "calendar.badge.clock").font(.footnote).monospacedDigit().foregroundStyle(look.muted).accessibilityIdentifier("qa.studio.account.planned." + a.id)
                }
            }.frame(minHeight: 56).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("qa.studio.account." + (own ? "" : "credit.") + a.id)
    }
    @ViewBuilder private func rows(_ accounts: [Account], own: Bool) -> some View {
        if accounts.isEmpty { FinamiLookEmpty(text: own ? "Рахунків із власними коштами не показано." : "Кредитних рахунків не показано.", icon: "wallet.pass") }
        ForEach(accounts) { a in
            if a.id != accounts.first?.id { Divider().overlay(look.line) }
            row(a, own: own)
        }
    }

    // MARK: Cards

    private func eye(_ own: Bool) -> some View {
        let hidden = self.hidden(own)
        return Button {
            // Hidden by an account, a subscription or the eye of the app: this switch alone cannot show it, so it says why.
            if s.aggregatesMasked { reasons = true }
            else { s.changeAppearance { p in if own { p.accountsHideOwn = !(p.accountsHideOwn ?? false) } else { p.accountsHideCredit = !(p.accountsHideCredit ?? false) } } }
        } label: { FinamiLookRound(symbol: hidden ? "eye.slash" : "eye", side: 34) }
            .buttonStyle(.plain).accessibilityIdentifier("qa.accounts." + (own ? "own" : "credit") + ".eye")
            .accessibilityLabel((hidden ? "Показати " : "Приховати ") + (own ? "власний баланс" : "кредитний баланс"))
    }
    private func figure(_ title: String, _ value: String, own: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.footnote).foregroundStyle(look.muted)
                Text(value).font(.largeTitle.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                .accessibilityIdentifier(own ? "qa.accounts.own.total" : "qa.accounts.credit.total")
            eye(own)
        }
    }
    private func ownCard(_ accounts: [Account]) -> some View {
        FinamiLookCard(padding: 18) {
            VStack(alignment: .leading, spacing: 6) {
                figure("Власні кошти", total(s.ownFundsToday(today), own: true), own: true)
                if let minus = s.otherMinusText(masked: hidden(true)) { Text(minus).font(.footnote).foregroundStyle(look.muted).fixedSize(horizontal: false, vertical: true) }
                rows(accounts, own: true)
            }
        }
    }
    private func creditCard(_ accounts: [Account]) -> some View {
        let used = prefs.accountsShowUsed ?? true, limit = prefs.accountsShowLimit ?? true
        // A filled bar would give the share of a hidden sum away.
        let share = hidden(false) || s.creditTotalsNeedRate ? 0 : finamiShare(s.totalCreditUsed, of: s.totalCreditLimit)
        return FinamiLookCard(padding: 18) {
            VStack(alignment: .leading, spacing: 6) {
                if prefs.accountsShowAvailable ?? true { figure("Доступний кредит", total(s.totalAvailableCredit, own: false), own: false) }
                else { HStack { FinamiLookHeading(title: "Кредитні рахунки"); eye(false) } }
                if used { FinamiLookBar(share: share).accessibilityHidden(true) }
                if used || limit {
                    FinamiLookPair(limit ? "Ліміт " + total(s.totalCreditLimit, own: false) : "", color: look.muted) {
                        Text(used ? "Використано " + total(s.totalCreditUsed, own: false) : "").monospacedDigit()
                    }.font(.footnote)
                }
                rows(accounts, own: false)
            }
        }
    }
    private var tools: some View {
        let hiddenCount = s.db.accounts.filter { $0.hiddenInAccounts == true }.count
        return FinamiLookCard {
            VStack(alignment: .leading, spacing: 0) {
                tool(hiddenCount > 0 ? "Видимість рахунків · сховано \(hiddenCount)" : "Видимість рахунків", "eye", "qa.accounts.visibility") { visibility = true }
                tool("Порядок рахунків", "arrow.up.arrow.down", "qa.accounts.order") { reorder = true }
                FinamiLookLink(title: "Звірити зі скриншота", symbol: "doc.viewfinder") { FinamiScanView(initialMode: .balance) }
                FinamiLookLink(title: "Перевірити старі імпортовані операції", symbol: "clock.arrow.circlepath") { CreditImportCorrection() }
                tool("Налаштування рахунків", "slider.horizontal.3", "qa.accounts.settings") { configure = true }
            }
        }
    }
    private func tool(_ title: String, _ symbol: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 24).accessibilityHidden(true)
                Text(title).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            }.font(.subheadline).foregroundStyle(look.ink).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    // MARK: Page

    private var page: some View {
        let accounts = finamiOrderedAccounts(s.db.accounts).filter { prefs.accountsShowHidden == true || $0.hiddenInAccounts != true }
        let own = accounts.filter { !$0.isCredit || s.ownFunds($0) > 0 }, credit = accounts.filter(\.isCredit)
        let mode = self.mode.wrappedValue
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                FinamiLookSegments(options: [("all", "Усі"), ("own", "Власні"), ("credit", "Кредитні")], selection: self.mode, identifier: "qa.accounts.mode")
                if mode != "credit" { ownCard(own) }
                if mode == "credit" || (mode == "all" && s.db.accounts.contains(where: \.isCredit)) { creditCard(credit) }
                tools
            }.foregroundStyle(look.ink).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .finamiPage().navigationTitle("Рахунки")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { edit = Account(name: "", accountType: "debit") } label: { Image(systemName: "plus.circle.fill") }.accessibilityLabel("Додати рахунок")
            }
        }
    }
    var body: some View {
        page.finamiDay($today).finamiHiddenAmounts($reasons)
            .sheet(item: $chosen) { item in FinamiConceptAccountDetails(account: item.account, date: Date(), masked: false, mode: item.own ? "own" : "credit") }
            .sheet(item: $edit) { AccountEditor(.new($0)) }
            .sheet(isPresented: $configure) { NavigationStack { FinamiAccountSettings() } }
            .sheet(isPresented: $reorder) { NavigationStack { FinamiOrderEditor(target: .accounts) } }
            .sheet(isPresented: $visibility) { FinamiAccountVisibilityView().finamiInSheet { visibility = false } }
    }
}

// MARK: - Visibility

struct FinamiLookAccountVisibility: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    /// true: Home; false: the page «Рахунки».
    @State private var home = true
    private var path: WritableKeyPath<Account, Bool?> { home ? \.hiddenInOverview : \.hiddenInAccounts }
    private var hasHidden: Bool { s.db.accounts.contains { $0.hiddenInOverview == true || $0.hiddenInAccounts == true } }

    private func visible(_ id: String) -> Binding<Bool> {
        let path = self.path
        return Binding(get: { s.db.accounts.first { $0.id == id }?[keyPath: path] != true }, set: { shown in
            s.change { d in if let index = d.accounts.firstIndex(where: { $0.id == id }) { d.accounts[index][keyPath: path] = !shown } }
        })
    }
    private func row(_ a: Account) -> some View {
        let detail = [a.typeName, a.lastFour.map { "•• " + $0 }, a.excludedFromTotals == true ? "не враховується в сумах" : nil].compactMap { $0 }.joined(separator: " · ")
        return Toggle(isOn: visible(a.id)) {
            HStack(spacing: 12) {
                FinamiLookAccountIcon(account: a)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.name).font(.subheadline)
                    Text(detail).font(.footnote).foregroundStyle(look.muted)
                }.fixedSize(horizontal: false, vertical: true)
            }
        }.frame(minHeight: 52).accessibilityIdentifier((home ? "qa.visibility.home." : "qa.visibility.accounts.") + a.id)
    }
    var body: some View {
        let accounts = finamiOrderedAccounts(s.db.accounts)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                FinamiLookSegments(options: [(true, "На Головній"), (false, "У Рахунках")], selection: $home, identifier: "qa.visibility.place")
                FinamiLookCard {
                    VStack(alignment: .leading, spacing: 4) {
                        if accounts.isEmpty { FinamiLookEmpty(text: "Рахунків ще немає.", icon: "wallet.pass") }
                        ForEach(accounts) { a in
                            if a.id != accounts.first?.id { Divider().overlay(look.line) }
                            row(a)
                        }
                    }
                }
                if hasHidden {
                    Button("Показати всі рахунки") {
                        s.change { d in for index in d.accounts.indices { d.accounts[index].hiddenInOverview = false; d.accounts[index].hiddenInAccounts = false } }
                    }.buttonStyle(FinamiLookButtonStyle()).accessibilityIdentifier("qa.visibility.all")
                }
                FinamiLookCard(padding: 12) {
                    FinamiLookLink(title: "Змінити порядок рахунків", symbol: "arrow.up.arrow.down") { FinamiOrderEditor(target: .accounts, closeButton: false) }
                }
                FinamiLookNote(text: "Операції, баланс і загальні суми не змінюються. Віджет показує ту саму суму власних коштів, що й Головна: туди входять усі рахунки, які враховано в загальних сумах.")
            }.foregroundStyle(look.ink).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }.finamiPage().navigationTitle("Видимість рахунків")
    }
}
