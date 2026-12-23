import SwiftUI

// «Ще» of the new look: search, pinned tiles and groups. The list of places is in FinamiLookCore; this file only draws it
// and knows which screen each place opens. Short sections open as windows over «Ще», large ones as pages (decision 17).

extension FinamiLookPlace {
    /// Opens over the current screen. Everything else is a page.
    var isWindow: Bool { [.subscriptions, .installments, .debts, .goals, .budgets, .accounts].contains(self) }
    /// The names that tests and shortcuts already use for these destinations.
    var identifier: String {
        switch self {
        case .calendar: return "qa.calendar.open"
        case .reminders: return "qa.reminders.open"
        case .commitments: return "qa.commitments.open"
        case .recurring: return "qa.recurring.open"
        case .forecast: return "qa.planning.open"
        case .credits: return "qa.more.credits"
        case .inbox: return "qa.studio.inbox"
        case .statements: return "qa.statements.open"
        case .importHub: return "qa.smart.hub"
        case .reconcile: return "qa.quick.reconcile"
        case .exchange: return "qa.next.usdt"
        case .design: return "qa.quick.design"
        case .categories: return "qa.quick.categories"
        case .homeBlocks: return "qa.more.dashboard.settings"
        case .health: return "qa.health.open"
        case .quality: return "qa.quality.open"
        case .review: return "qa.next.review"
        case .insights: return "qa.next.insights"
        case .assistant: return "qa.assistant.open"
        case .diagnostics: return "qa.smart.diagnostics"
        default: return "qa.look.open." + rawValue
        }
    }
}

// MARK: - Where a place leads

struct FinamiLookPlacePage: View {
    @EnvironmentObject private var s: Store
    let place: FinamiLookPlace
    var body: some View {
        switch place {
        case .calendar, .reminders, .commitments, .recurring, .currency, .credits, .exchange, .forecast, .envelopes: money
        case .inbox, .statements, .importHub, .reconcile, .applePay, .checks, .health, .quality, .review, .insights, .assistant, .diagnostics: data
        case .design, .homeBlocks, .categories, .brands, .widgets, .accountSettings, .currencySettings, .settings, .help: settings
        case .subscriptions, .installments, .debts, .goals, .budgets, .accounts: FinamiLookWindowContent(place: place)
        }
    }
    @ViewBuilder private var money: some View {
        switch place {
        case .calendar: FinamiLookCalendar()
        case .reminders: ReminderList()
        case .commitments: FinamiCommitmentsView()
        case .recurring: Obligations(kind: .recurring)
        case .currency: CurrencyCalculator()
        case .credits: FinamiCreditCenter()
        case .exchange: FinamiExchangeDiaryView()
        case .forecast: FinamiPlanningView()
        default: FinamiEnvelopesView()
        }
    }
    @ViewBuilder private var data: some View {
        switch place {
        case .inbox: FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true)
        case .statements: BankCenter()
        case .importHub: FinamiImportHub()
        case .reconcile: FinamiReconciliation()
        case .applePay: AutomationCenter()
        case .insights: FinamiNextInsightsView()
        case .assistant: Insights()
        default: FinamiLookChecks(opened: place)
        }
    }
    @ViewBuilder private var settings: some View {
        switch place {
        case .design: FinamiLookGallery()
        case .homeBlocks: FinamiLookHomeEditor()
        case .categories: Categories()
        case .brands: FinamiBrandSettings()
        case .widgets: FinamiWidgetsSettings()
        case .accountSettings: FinamiAccountSettings()
        case .currencySettings: CurrencySettings()
        case .settings: Settings()
        default: FinamiHelp()
        }
    }
}
/// «Перевірка даних»: four checks that used to be four rows of «Ще». Each tab is the same page as before.
private struct FinamiLookChecks: View {
    @Environment(\.finamiLook) private var look
    @State private var tab: FinamiLookPlace
    init(opened: FinamiLookPlace) { _tab = State(initialValue: FinamiLookPlace.checkTabs.contains(opened) ? opened : .health) }
    @ViewBuilder private var page: some View {
        switch tab {
        case .quality: FinamiAuditView()
        case .review: FinamiNextReviewView()
        case .diagnostics: FinamiDiagnostics()
        default: FinamiHealthView()
        }
    }
    var body: some View {
        page.safeAreaInset(edge: .top, spacing: 0) {
            FinamiLookSegments(options: [(FinamiLookPlace.health, "Стан"), (.quality, "Якість"), (.review, "Операції"), (.diagnostics, "Діагностика")], selection: $tab, identifier: "qa.look.checks")
                .padding(.horizontal, 16).padding(.vertical, 6).background(look.sheet)
        }
    }
}
/// The windows of «Ще» and of the home.
struct FinamiLookWindowContent: View {
    let place: FinamiLookPlace
    var body: some View {
        switch place {
        case .subscriptions: FinamiLookSubscriptions()
        case .installments: FinamiLookInstallments()
        case .debts: FinamiLookDebts()
        case .goals: FinamiLookGoals()
        case .budgets: FinamiLookBudgets()
        case .homeBlocks: FinamiLookHomeEditor()
        default: FinamiLookAccounts()
        }
    }
}
private struct FinamiLookWindowModifier: ViewModifier {
    @EnvironmentObject private var s: Store
    @Binding var place: FinamiLookPlace?
    func body(content: Content) -> some View {
        content.sheet(item: $place) { FinamiLookWindowContent(place: $0).environmentObject(s) }
    }
}
extension View {
    func finamiLookWindow(_ place: Binding<FinamiLookPlace?>) -> some View { modifier(FinamiLookWindowModifier(place: place)) }
    func finamiLookAdd(_ item: Binding<FinamiLookNew?>) -> some View { modifier(FinamiLookAddModifier(item: item)) }
}

// MARK: - «＋»

/// A new record. The existing editors check and save it.
enum FinamiLookNew: Identifiable {
    case subscription, installment, owed, owe, goal, recurring, reminder, account
    /// Not one record but a question first.
    case debtChoice, paymentChoice
    var id: String { String(describing: self) }
    var isChoice: Bool { if case .debtChoice = self { return true }; if case .paymentChoice = self { return true }; return false }
    /// nil: the section has nothing to add from here.
    static func of(_ place: FinamiLookPlace) -> FinamiLookNew? {
        switch place {
        case .calendar: return .paymentChoice
        case .subscriptions: return .subscription
        case .installments: return .installment
        case .reminders: return .reminder
        case .recurring: return .recurring
        case .accounts: return .account
        case .debts: return .debtChoice
        case .goals: return .goal
        default: return nil
        }
    }
}
private struct FinamiLookAddModifier: ViewModifier {
    @EnvironmentObject private var s: Store
    @Binding var item: FinamiLookNew?
    private func shows(_ test: @escaping (FinamiLookNew) -> Bool) -> Binding<Bool> {
        Binding(get: { item.map(test) ?? false }, set: { if !$0, item.map(test) == true { item = nil } })
    }
    /// The dialog closes by itself after a choice, so the editor opens in the next update.
    private func next(_ value: FinamiLookNew) { Task { @MainActor in item = value } }
    @ViewBuilder private func editor(_ value: FinamiLookNew) -> some View {
        switch value {
        case .subscription: SubscriptionEditor(.new(SubscriptionRecord()))
        case .installment: ObligationEditor(.new(Obligation(kind: .installment)))
        case .owed: ObligationEditor(.new(Obligation(kind: .owed)))
        case .owe: ObligationEditor(.new(Obligation(kind: .owe)))
        case .goal: ObligationEditor(.new(Obligation(kind: .goal)))
        case .recurring: ObligationEditor(.new(Obligation(kind: .recurring)))
        case .reminder: NavigationStack { ReminderEditor(.new(PersonalReminder(date: Date().addingTimeInterval(3600)))) }
        case .account: AccountEditor(.new(Account(name: "")))
        case .debtChoice, .paymentChoice: EmptyView()
        }
    }
    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { item.flatMap { $0.isChoice ? nil : $0 } }, set: { if $0 == nil, item?.isChoice == false { item = nil } })) { editor($0).environmentObject(s) }
            .confirmationDialog("Новий борг", isPresented: shows { if case .debtChoice = $0 { return true }; return false }, titleVisibility: .visible) {
                Button("Мені винні") { next(.owed) }
                Button("Я винен") { next(.owe) }
                Button("Скасувати", role: .cancel) {}
            }
            .confirmationDialog("Що додати?", isPresented: shows { if case .paymentChoice = $0 { return true }; return false }, titleVisibility: .visible) {
                Button("Підписка") { next(.subscription) }
                Button("Розстрочка") { next(.installment) }
                Button("Регулярний платіж") { next(.recurring) }
                Button("Нагадування") { next(.reminder) }
                Button("Скасувати", role: .cancel) {}
            }
    }
}

// MARK: - The menu

extension Store {
    var lookMenu: FinamiLookMenuLayout {
        .init(pins: db.preferences?.lookMenuPins, hidden: db.preferences?.lookMenuHidden, toggled: db.preferences?.lookMenuToggled)
    }
    func changeLookMenu(_ update: (inout FinamiLookMenuLayout) -> Void) {
        var next = lookMenu
        update(&next)
        guard next != lookMenu else { return }
        changeAppearance {
            $0.lookMenuPins = next.pins == FinamiLookMenuLayout.standardPins ? nil : next.storedPins
            $0.lookMenuHidden = next.hidden.isEmpty ? nil : next.storedHidden
            $0.lookMenuToggled = next.toggled.isEmpty ? nil : next.storedToggled
        }
    }
    /// The short live value at the end of a row. Sums follow the same masks as the section itself; counts stay visible.
    func lookMenuValue(_ place: FinamiLookPlace, now: Date = Date()) -> String? {
        let hiddenSubscriptions = Set(db.preferences?.designHiddenSubscriptions ?? [])
        func count(_ value: Int) -> String? { value > 0 ? String(value) : nil }
        func sum(_ rows: [Obligation], _ value: (Obligation) -> Int64, suffix: String = "", signed: Bool = false) -> String? {
            guard !rows.isEmpty else { return nil }
            if rows.contains(where: { paymentMasked($0.id) }) { return "••••" + suffix }
            return finamiSafeSum(rows.map(value)).map { (signed && $0 > 0 ? "+" : "") + finamiShortMoney($0) + suffix }
        }
        switch place {
        case .calendar: return lookPlanned(now).flatMap { count($0.count) }.map { $0 + " цього міс." }
        case .subscriptions:
            let active = (db.subscriptions ?? []).filter(\.active)
            guard !active.isEmpty else { return nil }
            if privateAmounts || active.contains(where: { hiddenSubscriptions.contains($0.id) }) { return "••••/міс" }
            return SubscriptionRecord.monthlyUAH(active, hidden: hiddenSubscriptions).map { finamiShortMoney($0) + "/міс" } ?? count(active.count)
        case .installments: return sum(db.obligations.filter { $0.kind == .installment && $0.remaining > 0 }, \.lookMonthly, suffix: "/міс")
        case .reminders: return count(reminderNextDates(now: now).count)
        case .recurring: return count(db.obligations.filter { $0.kind == .recurring && $0.remaining > 0 }.count)
        case .accounts: return count(db.accounts.count)
        case .debts: return sum(db.obligations.filter { ($0.kind == .owed || $0.kind == .owe) && $0.remaining > 0 }, { $0.kind == .owed ? $0.remaining : -$0.remaining }, signed: true)
        case .currency: return currentRate.map { "$ " + $0.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "uk_UA"))) }
        case .budgets:
            guard db.budget > 0 else { return nil }
            return aggregatesMasked ? "••••" : finamiPercent(FinamiBudgetUsage.calculate(month(now), now: now).actual, of: db.budget).map { "\($0)%" }
        case .goals: return count(db.obligations.filter { $0.kind == .goal && $0.remaining > 0 }.count)
        case .inbox: return count(attentionCount)
        default: return nil
        }
    }
}
extension Obligation {
    /// What a contract costs every month: the agreed sum, or the next charge when there is none.
    var lookMonthly: Int64 { monthly > 0 && !finamiRoundingTail(remaining - min(monthly, remaining), monthly: monthly) ? min(monthly, remaining) : monthly > 0 ? remaining : nextCharge }
}

struct FinamiLookMenu: View {
    @EnvironmentObject private var s: Store
    @Environment(\.finamiLook) private var look
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var search = ""
    @State private var editing = false
    @State private var window: FinamiLookPlace?
    @State private var adding: FinamiLookNew?
    @State private var showHidden = false
    @FocusState private var searching: Bool

    private var compactIcons: Bool { s.db.preferences?.menuCompact ?? false }
    private func mark(_ group: String) -> FinamiLook.Mark {
        switch group {
        case "Гроші": return .green
        case "План": return .orange
        case "Дані", "Вигляд": return .blue
        default: return .violet
        }
    }
    private static let marks: [FinamiLookPlace: String] = Dictionary(
        (FinamiLookPlaceGroup.menu + FinamiLookPlaceGroup.settings).flatMap { group in group.places.map { ($0, group.title) } }, uniquingKeysWith: { first, _ in first })

    private func open<Label: View>(_ place: FinamiLookPlace, @ViewBuilder label: () -> Label) -> some View {
        Group {
            if place.isWindow { Button { window = place } label: { label() } }
            else { NavigationLink { FinamiLookPlacePage(place: place) } label: { label() } }
        }.buttonStyle(.plain).accessibilityIdentifier(place.identifier)
    }

    // MARK: Header and search

    private var header: some View {
        HStack(spacing: 8) {
            Text("Ще").font(.largeTitle.weight(.bold)).foregroundStyle(look.ink).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            Button { editing.toggle() } label: { FinamiLookRound(symbol: editing ? "checkmark" : "pencil", mark: editing ? .blue : nil) }
                .accessibilityLabel(editing ? "Завершити зміну" : "Змінити «Ще»").accessibilityIdentifier("qa.look.more.edit")
            NavigationLink { FinamiLookSettings() } label: { FinamiLookRound(symbol: "gearshape") }
                .accessibilityLabel("Налаштування").accessibilityIdentifier("qa.look.settings")
        }.buttonStyle(.plain)
    }
    private var searchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(look.muted).accessibilityHidden(true)
            TextField("", text: $search, prompt: Text("Знайти розділ або дію").foregroundColor(look.muted)).focused($searching)
                .foregroundStyle(look.ink).submitLabel(.done).autocorrectionDisabled().accessibilityLabel("Знайти розділ або дію").accessibilityIdentifier("qa.look.search")
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(look.muted).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Очистити пошук")
            }
        }.padding(.leading, 13).padding(.trailing, search.isEmpty ? 13 : 2).frame(minHeight: 44)
            .background(look.control, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    private var results: some View {
        let places = finamiLookSearch(search)
        return FinamiLookCard(padding: 6) {
            VStack(spacing: 0) {
                if places.isEmpty { FinamiLookEmpty(text: "Такого розділу немає. Спробуй пошук серед записів.", icon: "magnifyingglass").padding(.horizontal, 8) }
                ForEach(places) { row($0, group: Self.marks[$0.menuPlace] ?? "", addable: false) }
                NavigationLink { FinamiGlobalSearch() } label: {
                    HStack(spacing: 12) {
                        FinamiLookIcon(symbol: "doc.text.magnifyingglass", mark: .blue, side: 30, rounded: true)
                        Text("Шукати серед операцій і записів").font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
                    }.padding(.horizontal, 8).frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("qa.search.open")
            }
        }
    }

    // MARK: Pinned tiles

    private func tile(_ place: FinamiLookPlace) -> some View {
        let inbox = place == .inbox ? s.attentionCount : 0
        return VStack(spacing: 6) {
            FinamiLookIcon(symbol: place.icon, mark: mark(Self.marks[place.menuPlace] ?? ""), side: 46, rounded: true)
                .overlay(alignment: .topTrailing) { if inbox > 0 && !editing { FinamiLookCounter(count: inbox, mark: .red).scaleEffect(0.85).offset(x: 14, y: -9) } }
            Text(place.short).font(.caption).foregroundStyle(look.ink).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity, minHeight: 72, alignment: .top).contentShape(Rectangle())
            .accessibilityElement(children: .ignore).accessibilityLabel(place.short + (inbox > 0 ? ", \(inbox)" : ""))
    }
    private var pins: some View {
        let menu = s.lookMenu
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Мої").font(.headline).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(editing ? "стрілки переставляють" : "утримуй рядок, щоб закріпити").font(.footnote).foregroundStyle(look.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: typeSize.isAccessibilitySize ? 2 : editing ? 4 : 5), spacing: 12) {
                ForEach(menu.pins) { place in
                    if editing {
                        VStack(spacing: 0) {
                            tile(place)
                            HStack(spacing: 0) {
                                Button { s.changeLookMenu { $0.movePin(place, by: -1) } } label: { Image(systemName: "chevron.left").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                                    .disabled(place == menu.pins.first).accessibilityLabel("\(place.short): лівіше")
                                Button { s.changeLookMenu { $0.togglePin(place) } } label: { Image(systemName: "minus.circle.fill").foregroundStyle(look.danger).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                                    .accessibilityLabel("Відкріпити \(place.short)")
                                Button { s.changeLookMenu { $0.movePin(place, by: 1) } } label: { Image(systemName: "chevron.right").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                                    .disabled(place == menu.pins.last).accessibilityLabel("\(place.short): правіше")
                            }.font(.footnote.weight(.semibold)).foregroundStyle(look.ink).buttonStyle(.plain)
                        }
                    } else {
                        open(place) { tile(place) }
                            .contextMenu { Button { s.changeLookMenu { $0.togglePin(place) } } label: { Label("Відкріпити", systemImage: "pin.slash") } }
                    }
                }
                if !editing && menu.canPin {
                    Button { editing = true } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(look.muted).frame(width: 46, height: 46)
                                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(look.muted.opacity(0.6), style: .init(lineWidth: 1.5, dash: [4, 4])) }
                            Text("Додати").font(.caption).foregroundStyle(look.muted)
                        }.frame(maxWidth: .infinity, minHeight: 72, alignment: .top).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Додати розділ у «Мої»")
                }
            }
        }
    }

    // MARK: Rows

    private func rowFace(_ place: FinamiLookPlace, group: String) -> some View {
        let value = editing ? nil : s.lookMenuValue(place)
        return HStack(spacing: 12) {
            FinamiLookIcon(symbol: place.icon, mark: mark(group), side: compactIcons ? 24 : 30, rounded: true)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) { Text(place.title); if let value { Text(value).font(.footnote).foregroundStyle(look.muted) } }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(place.title).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if let value { Text(value).font(.footnote).monospacedDigit().foregroundStyle(look.muted).lineLimit(1).layoutPriority(1) }
            }
        }.font(.subheadline).foregroundStyle(look.ink).padding(.leading, 8).frame(minHeight: compactIcons ? 44 : 48).contentShape(Rectangle())
    }
    @ViewBuilder private func row(_ place: FinamiLookPlace, group: String, addable: Bool = true) -> some View {
        let menu = s.lookMenu, pinned = menu.pins.contains(place)
        HStack(spacing: 0) {
            if editing {
                rowFace(place, group: group)
                Button { s.changeLookMenu { $0.togglePin(place) } } label: { Image(systemName: pinned ? "pin.slash" : "pin").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .disabled(!pinned && !menu.canPin).accessibilityLabel((pinned ? "Відкріпити " : "Закріпити ") + place.title)
                Button { s.changeLookMenu { $0.toggleHidden(place) } } label: { Image(systemName: menu.hidden.contains(place) ? "eye.slash" : "eye").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel((menu.hidden.contains(place) ? "Показати " : "Сховати ") + place.title).accessibilityIdentifier("qa.look.more.hide." + place.rawValue)
            } else {
                open(place) { rowFace(place, group: group) }
                    .contextMenu {
                        Button { s.changeLookMenu { $0.togglePin(place) } } label: { Label(pinned ? "Відкріпити" : "Закріпити в «Мої»", systemImage: pinned ? "pin.slash" : "pin") }.disabled(!pinned && !menu.canPin)
                        Button { s.changeLookMenu { $0.toggleHidden(place) } } label: { Label("Сховати рядок", systemImage: "eye.slash") }
                    }
                if addable, let new = FinamiLookNew.of(place) {
                    Button { adding = new } label: { FinamiLookRound(symbol: "plus", side: 28) }.accessibilityLabel("Додати: " + place.title)
                } else {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).frame(width: 44).accessibilityHidden(true)
                }
            }
        }.buttonStyle(.plain).foregroundStyle(look.ink)
    }
    @ViewBuilder private func group(_ group: FinamiLookPlaceGroup) -> some View {
        let menu = s.lookMenu, places = editing ? group.places : menu.visible(group), isOpen = editing || menu.isOpen(group)
        if !places.isEmpty {
            FinamiLookCard(padding: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Button { s.changeLookMenu { $0.toggle(group) } } label: {
                        HStack(alignment: .center, spacing: 8) {
                            Circle().fill(look.mark(mark(group.title)).fill).frame(width: 9, height: 9).accessibilityHidden(true)
                            Text(group.title).font(.subheadline.weight(.semibold))
                            if isOpen { Spacer(minLength: 0) }
                            else { Text(places.prefix(4).map(\.short).joined(separator: ", ")).font(.footnote).foregroundStyle(look.muted).lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing) }
                            if !editing { Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(look.muted).frame(width: 28).accessibilityHidden(true) }
                        }.padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(editing).accessibilityValue(isOpen ? "Розгорнуто" : "Згорнуто").accessibilityAddTraits(.isHeader)
                    if isOpen { ForEach(places) { row($0, group: group.title) } }
                }
            }
        }
    }
    @ViewBuilder private var hiddenPlaces: some View {
        let hidden = s.lookMenu.hidden
        if !hidden.isEmpty && !editing {
            FinamiLookCard(padding: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Button { showHidden.toggle() } label: {
                        HStack { Text("Сховані · \(hidden.count)").font(.subheadline); Spacer(); Image(systemName: showHidden ? "chevron.up" : "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(look.muted).frame(width: 28) }
                            .padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityValue(showHidden ? "Розгорнуто" : "Згорнуто")
                    if showHidden { ForEach(hidden) { row($0, group: Self.marks[$0.menuPlace] ?? "") } }
                }
            }
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                searchField
                if !search.trimmingCharacters(in: .whitespaces).isEmpty { results }
                else {
                    pins
                    ForEach(FinamiLookPlaceGroup.menu) { group($0) }
                    hiddenPlaces
                    NavigationLink { FinamiHelp() } label: {
                        HStack { Text("Допомога").font(.subheadline); Spacer(); Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted) }
                            .foregroundStyle(look.ink).padding(.horizontal, 14).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Text("Finami · " + FinamiBuildInfo.version).font(.footnote).foregroundStyle(look.muted).padding(.horizontal, 14)
                }
            }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .accessibilityIdentifier("qa.more.scroll")
        .toolbar(.hidden, for: .navigationBar)
        .finamiPage().navigationTitle("Ще")
        .finamiLookWindow($window).finamiLookAdd($adding)
    }
}

/// Behind the gear: looks, records and the settings of the app.
struct FinamiLookSettings: View {
    @Environment(\.finamiLook) private var look
    @State private var blocks: FinamiLookPlace?
    private func face(_ place: FinamiLookPlace) -> some View {
        HStack(spacing: 12) {
            FinamiLookIcon(symbol: place.icon, mark: .violet, side: 30, rounded: true)
            Text(place.title).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
        }.foregroundStyle(look.ink).padding(.horizontal, 8).frame(minHeight: 48).contentShape(Rectangle())
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(FinamiLookPlaceGroup.settings) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.title).font(.subheadline.weight(.semibold)).foregroundStyle(look.muted).padding(.leading, 6).accessibilityAddTraits(.isHeader)
                        FinamiLookCard(padding: 6) {
                            VStack(spacing: 0) {
                                ForEach(group.places) { place in
                                    if place == .homeBlocks { Button { blocks = place } label: { face(place) }.accessibilityIdentifier(place.identifier) }
                                    else { NavigationLink { FinamiLookPlacePage(place: place) } label: { face(place) }.accessibilityIdentifier(place.identifier) }
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(16)
        }.finamiPage().navigationTitle("Налаштування").finamiLookWindow($blocks)
    }
}
