import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct More: View {
  @EnvironmentObject var s: Store
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var menuSettings=false
  func obligationIcon(_ kind: ObligationKind) -> String {
    switch kind { case .installment: return "creditcard.fill"; case .owe: return "arrow.up.right"; case .owed: return "arrow.down.left"; case .recurring: return "repeat"; case .goal: return "target" }
  }
  func obligationColor(_ kind: ObligationKind) -> Color {
    switch kind { case .installment: return .blue; case .owe: return .orange; case .owed: return .green; case .recurring: return .purple; case .goal: return .teal }
  }
  var body: some View {
    if FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.isStudio == true {
      FinamiStudioMenu()
    } else { legacy }
  }
  private var legacy: some View {
    // This is a small, fixed menu; keep navigation links mounted when returning from a destination.
    ScrollView { VStack(alignment: .leading, spacing: (s.db.preferences ?? .init()).finamiSpacing) {
      VStack(alignment: .leading, spacing: 6) {
        Text("Finami").font(.title.bold())
        Text("Особисті фінанси.").font(.subheadline).foregroundStyle(.secondary)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(18).modifier(FinamiCardStyle(tint: .teal))
      NavigationLink { FinamiGlobalSearch() } label: { FinamiMenuLabel(title:"Пошук Finami",icon:"magnifyingglass",color:.teal) }.buttonStyle(.plain).accessibilityIdentifier("qa.search.open")
      if FinamiDesign(rawValue: s.db.preferences?.design ?? "")?.reportsInMenu == true {
        NavigationLink { if s.privateAmounts { FinamiPrivacyNotice() } else { Reports() } } label: { FinamiMenuLabel(title:"Звіти",icon:"chart.bar.xaxis",color:.indigo) }.buttonStyle(.plain).accessibilityIdentifier("qa.more.reports")
      }
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .center, spacing: 8) {
        NavigationLink { Categories() } label: { FinamiQuickMenuTile(title:"Категорії", icon:"tag.fill") }.accessibilityIdentifier("qa.quick.categories")
        NavigationLink { AppearanceView() } label: { FinamiQuickMenuTile(title:"Finami Design", icon:"paintpalette.fill") }.accessibilityIdentifier("qa.quick.design")
        NavigationLink { CalendarView() } label: { FinamiQuickMenuTile(title:"Платежі", icon:"calendar") }
        NavigationLink { FinamiReconciliation() } label: { FinamiQuickMenuTile(title:"Звірка рахунків", icon:"checkmark.circle") }.accessibilityIdentifier("qa.quick.reconcile")
      }.buttonStyle(.plain)
      FinamiMenuGroup("Finami Next") {
        NavigationLink { FinamiHealthView() } label: { FinamiMenuLabel(title:"Перевірка стану",icon:"heart.text.square.fill",color:.green) }.accessibilityIdentifier("qa.health.open")
        NavigationLink { FinamiAuditView() } label: { FinamiMenuLabel(title:"Якість фінансових даних",icon:"checkmark.shield.fill",color:.teal) }.accessibilityIdentifier("qa.quality.open")
        NavigationLink { FinamiNextReviewView() } label: { FinamiMenuLabel(title:"Центр перевірки операцій",icon:"checkmark.shield",color:.orange) }.accessibilityIdentifier("qa.next.review")
        NavigationLink { FinamiNextInsightsView() } label: { FinamiMenuLabel(title:"Фінансові підсумки",icon:"chart.bar.xaxis",color:.teal) }.accessibilityIdentifier("qa.next.insights")
        NavigationLink { FinamiExchangeDiaryView() } label: { FinamiMenuLabel(title:"Журнал USDT",icon:"arrow.left.arrow.right",color:.green) }.accessibilityIdentifier("qa.next.usdt")
        }
      FinamiMenuGroup("Планування") {
        NavigationLink { FinamiBrandSettings() } label: { FinamiMenuLabel(title: "Brand Icons", icon: "photo.on.rectangle", color: .purple) }
        NavigationLink { FinamiPlanningView() } label: { FinamiMenuLabel(title: "Грошовий потік", icon: "chart.line.uptrend.xyaxis", color: .teal) }.accessibilityIdentifier("qa.planning.open")
        NavigationLink { FinamiCreditCenter() } label: { FinamiMenuLabel(title: "Кредити", icon: "creditcard.fill", color: .orange) }
        NavigationLink { FinamiEnvelopesView() } label: { FinamiMenuLabel(title: "Ліміти категорій", icon: "envelope.fill", color: .green) }
        NavigationLink { SubscriptionsView() } label: { FinamiMenuLabel(title: "Підписки", icon: "repeat", color: .purple) }
        NavigationLink { FinamiCommitmentsView() } label: { FinamiMenuLabel(title: "Майбутні платежі", icon: "calendar.badge.clock", color: .orange) }.accessibilityIdentifier("qa.commitments.open")
        NavigationLink { Obligations(kind: .recurring) } label: { FinamiMenuLabel(title: "Регулярні платежі", icon: "repeat", color: .purple) }.accessibilityIdentifier("qa.recurring.open")
        NavigationLink { ReminderList() } label: { FinamiMenuLabel(title: "Нагадування", icon: "bell.badge.fill", color: .red) }.accessibilityIdentifier("qa.reminders.open")
        NavigationLink { CurrencySettings() } label: { FinamiMenuLabel(title: "Валюти та курси", icon: "dollarsign.circle.fill", color: .green) }
        NavigationLink { CurrencyCalculator() } label: { FinamiMenuLabel(title: "Конвертер валют", icon: "dollarsign.arrow.circlepath", color: .cyan) }
        NavigationLink {
          Budgets()
        } label: {
          FinamiMenuLabel(title: "Бюджети", icon: "chart.pie.fill", color: .indigo)
        }
        ForEach(ObligationKind.allCases.filter { $0 != .recurring }) { k in
          NavigationLink {
            Obligations(kind: k)
          } label: {
            FinamiMenuLabel(title: k.title, icon: obligationIcon(k), color: obligationColor(k))
          }
        }
        NavigationLink {
          CalendarView()
        } label: {
          FinamiMenuLabel(title: "Календар платежів", icon: "calendar", color: .cyan)
        }.accessibilityIdentifier("qa.calendar.open")
        NavigationLink {
          Insights()
        } label: {
          FinamiMenuLabel(title: "Фінансовий помічник", icon: "sparkles", color: .purple)
        }.accessibilityIdentifier("qa.assistant.open")
      }
      FinamiMenuGroup("Банки") {
        NavigationLink { BankCenter() } label: { FinamiMenuLabel(title: "Імпорт виписок PDF / Excel", icon: "doc.badge.plus", color: .red) }.accessibilityIdentifier("qa.statements.open")
      NavigationLink { FinamiImportHub() } label: { FinamiMenuLabel(title: "Імпорт, експорт та перевірка", icon: "tray.full.fill", color: .indigo) }.accessibilityIdentifier("qa.smart.hub")
        NavigationLink { AutomationCenter() } label: { FinamiMenuLabel(title: "Автоматизація · Apple Pay / SMS", icon: "bolt.fill", color: .orange) }
      }
      FinamiMenuGroup("Система") {
        NavigationLink { FinamiWidgetsSettings() } label: { FinamiMenuLabel(title: "Віджети iPhone", icon: "square.grid.2x2", color: .teal) }
        NavigationLink { FinamiDiagnostics() } label: { FinamiMenuLabel(title: "Діагностика Finami", icon: "checkmark.shield.fill", color: .green) }.accessibilityIdentifier("qa.smart.diagnostics")
        NavigationLink { FinamiHelp() } label: { FinamiMenuLabel(title: "Допомога та інструкції", icon: "book.fill", color: .blue) }
        NavigationLink { DashboardSettings() } label: { FinamiMenuLabel(title: "Блоки огляду", icon: "square.grid.2x2.fill", color: .orange) }.accessibilityIdentifier("qa.more.dashboard.settings")
        NavigationLink {
          Settings()
        } label: {
          FinamiMenuLabel(title: "Захист та резервні копії", icon: "lock.shield.fill", color: .green)
        }
      }
      VStack(alignment: .leading) {
        Text("Finami · " + FinamiBuildInfo.version + " · " + FinamiBuildInfo.edition + "\nБез реклами, серверів та платних API.").font(.footnote)
          .foregroundStyle(.secondary)
      }
    }.padding() }.accessibilityIdentifier("qa.more.scroll").background(finamiScreenBackground(s.db.preferences)).finamiPage().navigationTitle("Ще").toolbar{Button{menuSettings=true} label:{Image(systemName:"slider.horizontal.3")}.accessibilityLabel("Налаштування меню")}.sheet(isPresented:$menuSettings){FinamiForm{Toggle("Компактні ілюстрації",isOn:Binding(get:{s.db.preferences?.menuCompact ?? false},set:{v in s.changeAppearance { p in p.menuCompact=v }}));NavigationLink("Студія дизайну"){AppearanceView()};NavigationLink("Блоки головної"){DashboardSettings()};NavigationLink("Рахунки"){FinamiAccountSettings()}}.finamiPage().navigationTitle("Налаштування меню").finamiInSheet{menuSettings=false}}
  }
}

// The new studio navigation keeps every legacy destination but removes duplicate entry points.
// 2026-12-09 · «Ще» B, «Інструменти» (owner-approved): search first, a «Часто» row of recently opened tools, two big
// cards (credits and payments) and coloured grids of four. Every destination and identifier of the previous menu is kept.
private struct FinamiStudioMenu: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Keys of the last opened tools, newest first, comma separated. Unknown keys are ignored, so the value never breaks the menu.
    @AppStorage("finami.tools.recent") private var recent = ""
    private var large: Bool { typeSize.isAccessibilitySize || typeSize >= .xxLarge }
    /// The two big cards: one column for large text, otherwise up to two as the interface profile allows.
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 8), count: large ? 1 : max(1, min(2, FinamiDesignPolicy.interfaceProfile(s.db.preferences?.design).menuColumns))) }
    /// The section grids: four in a row, two for larger text, one row per tool at accessibility sizes.
    private var grid: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : large ? 2 : 4) }
    private var design: FinamiDesign { FinamiDesign(rawValue: s.db.preferences?.design ?? "") ?? .ivoryLedger }

    private static let frequentItems: [String: (title: String, icon: String, tint: Color)] = [
        "inbox": ("Вхідні", "tray.and.arrow.down", .orange),
        "budgets": ("Бюджети", "chart.pie", .green),
        "reconcile": ("Звірка", "checkmark.shield", .teal),
        "rates": ("Курси", "dollarsign.circle", .blue),
        "reminders": ("Нагадування", "bell.badge", .red),
        "assistant": ("Помічник", "sparkles", .purple),
        "import": ("Імпорт і експорт", "tray.full", .indigo),
        "statements": ("Виписки", "doc.badge.plus", .red),
        "recurring": ("Регулярні", "repeat", .pink),
        "planning": ("Прогноз", "chart.line.uptrend.xyaxis", .blue),
        "calendar": ("Календар", "calendar", .red),
        "categories": ("Категорії", "tag", .purple),
        "accounts": ("Рахунки", "wallet.pass", .teal)
    ]
    private static let defaultFrequent = ["statements", "inbox", "budgets", "reconcile"]
    /// Up to four tools: the last opened first, then the defaults.
    private var frequentKeys: [String] {
        var keys: [String] = []
        for key in recent.split(separator: ",").map(String.init) + Self.defaultFrequent where Self.frequentItems[key] != nil && !keys.contains(key) {
            keys.append(key)
        }
        return Array(keys.prefix(4))
    }
    /// Called when a tool's page appears (an explicit lifecycle event, never while drawing the menu).
    private func remember(_ key: String) {
        guard Self.frequentItems[key] != nil else { return }
        let next = ([key] + recent.split(separator: ",").map(String.init).filter { $0 != key && Self.frequentItems[$0] != nil }).prefix(8).joined(separator: ",")
        if next != recent { recent = next }
    }
    @ViewBuilder private func frequentDestination(_ key: String) -> some View {
        switch key {
        case "inbox": FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true)
        case "budgets": Budgets()
        case "reconcile": FinamiReconciliation()
        case "rates": CurrencySettings()
        case "reminders": ReminderList()
        case "assistant": Insights()
        case "import": FinamiImportHub()
        case "statements": BankCenter()
        case "recurring": Obligations(kind: .recurring)
        case "planning": FinamiPlanningView()
        case "calendar": CalendarView()
        case "categories": Categories()
        case "accounts": Accounts()
        default: EmptyView()
        }
    }

    private func iconSquare(_ icon: String, _ tint: Color, side: CGFloat) -> some View {
        // Finance Studio fills the square with the colour; the calm interfaces tint it.
        Image(systemName: icon).font(.system(size: side * 0.42, weight: .semibold))
            .foregroundStyle(design.isFinanceStudio ? Color.white : tint)
            .frame(width: side, height: side)
            .background(design.isFinanceStudio ? tint : tint.opacity(0.15), in: RoundedRectangle(cornerRadius: min(design.corner, side * 0.3), style: .continuous))
            .accessibilityHidden(true)
    }
    private func tile(_ title: String, _ icon: String, _ tint: Color) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                HStack(spacing: 12) {
                    iconSquare(icon, tint, side: 36)
                    Text(title).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }.frame(minHeight: 52)
            } else {
                VStack(spacing: 6) {
                    iconSquare(icon, tint, side: 48)
                    Text(title).font(.caption.weight(.medium)).multilineTextAlignment(.center)
                        .lineLimit(large ? nil : 2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, minHeight: 84, alignment: .top)
            }
        }.contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    private func item<Destination: View>(_ key: String?, _ title: String, _ icon: String, _ tint: Color, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink { destination().onAppear { if let key { remember(key) } } } label: { tile(title, icon, tint) }.buttonStyle(.plain)
    }
    private func section<Content: View>(_ title: String, _ tint: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(columns: grid, spacing: 12) { content() }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: design.corner, style: .continuous))
    }

    private var searchRow: some View {
        NavigationLink { FinamiGlobalSearch() } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                Text("Пошук Finami").foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }.padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }.buttonStyle(.plain).accessibilityIdentifier("qa.search.open")
    }
    private var frequent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Часто").font(.headline).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(frequentKeys, id: \.self) { key in
                        if let info = Self.frequentItems[key] {
                            NavigationLink { frequentDestination(key).onAppear { remember(key) } } label: {
                                HStack(spacing: 8) {
                                    iconSquare(info.icon, info.tint, side: 28)
                                    Text(info.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                }.padding(.leading, 6).padding(.trailing, 12).frame(minHeight: 44)
                                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                            }.buttonStyle(.plain).accessibilityIdentifier("qa.more.frequent." + key)
                        }
                    }
                }
            }
        }
    }
    private func bigCard(_ title: String, _ icon: String, _ colors: [Color], detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).font(.title2.weight(.semibold)).accessibilityHidden(true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
            Text(title).font(.headline)
            Text(detail).font(.caption).fixedSize(horizontal: false, vertical: true)
        }.foregroundStyle(.white).padding(14).frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: design.corner, style: .continuous))
            .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
    private var bigCards: some View {
        let payments = s.upcomingPayments.count
        return LazyVGrid(columns: columns, spacing: 8) {
            NavigationLink { FinamiCreditCenter() } label: {
                bigCard("Кредити", "building.columns.fill", [Color(red: 0.25, green: 0.23, blue: 0.72), Color(red: 0.42, green: 0.30, blue: 0.86)], detail: "Кредити, розстрочки й ліміти")
            }.buttonStyle(.plain).accessibilityIdentifier("qa.more.credits")
            NavigationLink { FinamiCommitmentsView() } label: {
                bigCard("Платежі", "calendar.badge.clock", [Color(red: 0.80, green: 0.33, blue: 0.0), Color(red: 0.90, green: 0.45, blue: 0.08)], detail: payments == 0 ? "Найближчих немає" : "Найближчих: \(payments)")
            }.buttonStyle(.plain).accessibilityIdentifier("qa.commitments.open")
        }
    }
    private var daily: some View {
        section("Щодня", .green) {
            item("inbox", "Вхідні операції", "tray.and.arrow.down", .orange) { FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true) }.accessibilityIdentifier("qa.studio.inbox")
            // 2026-12-09: the statement import opens in one tap; it was two screens deep behind «Виписки та імпорт».
            item("statements", "Імпорт виписок PDF / Excel", "doc.badge.plus", .red) { BankCenter() }.accessibilityIdentifier("qa.statements.open")
            item("import", "Імпорт, експорт та історія", "tray.full", .indigo) { FinamiImportHub() }.accessibilityIdentifier("qa.smart.hub")
            NavigationLink { ReminderList().onAppear { remember("reminders") } } label: { tile("Нагадування", "bell.badge", .red) }.buttonStyle(.plain).accessibilityIdentifier("qa.reminders.open")
            NavigationLink { Budgets().onAppear { remember("budgets") } } label: { tile("Бюджети", "chart.pie", .green) }.buttonStyle(.plain)
            item("recurring", "Регулярні платежі", "repeat", .pink) { Obligations(kind: .recurring) }.accessibilityIdentifier("qa.recurring.open")
            item("assistant", "Фінансовий помічник", "sparkles", .purple) { Insights() }.accessibilityIdentifier("qa.assistant.open")
        }
    }
    private var planning: some View {
        section("Планування", .blue) {
            item("accounts", "Рахунки", "wallet.pass", .teal) { Accounts() }
            item(nil, "Підписки", "repeat", .pink) { SubscriptionsView() }
            item("planning", "Грошовий потік · прогноз", "chart.line.uptrend.xyaxis", .blue) { FinamiPlanningView() }.accessibilityIdentifier("qa.planning.open")
            item("calendar", "Календар платежів", "calendar", .red) { CalendarView() }.accessibilityIdentifier("qa.calendar.open")
            item(nil, "Ліміти категорій", "envelope", .orange) { FinamiEnvelopesView() }
            ForEach(ObligationKind.allCases.filter { $0 != .recurring }) { kind in
                item(nil, kind.title, "list.bullet.rectangle", .indigo) { Obligations(kind: kind) }
            }
        }
    }
    private var banks: some View {
        section("Банки", .teal) {
            item("reconcile", "Звірка рахунків", "checkmark.shield", .teal) { FinamiReconciliation() }.accessibilityIdentifier("qa.quick.reconcile")
            item(nil, "Автоматизація · Apple Pay / SMS", "bolt", .yellow) { AutomationCenter() }
            item("rates", "Валюти та курси", "dollarsign.circle", .blue) { CurrencySettings() }
            item(nil, "Конвертер валют", "arrow.left.arrow.right", .green) { CurrencyCalculator() }
            item(nil, "Журнал USDT", "arrow.left.arrow.right", .mint) { FinamiExchangeDiaryView() }.accessibilityIdentifier("qa.next.usdt")
        }
    }
    private var appearance: some View {
        VStack(alignment: .leading, spacing: 10) {
            section("Налаштування", .purple) {
                item(nil, "Finami Design", "paintpalette", .purple) { AppearanceView() }.accessibilityIdentifier("qa.quick.design")
                item(nil, "Brand Icons", "square.grid.2x2", .indigo) { FinamiBrandSettings() }
                item("categories", "Категорії", "tag", .purple) { Categories() }.accessibilityIdentifier("qa.quick.categories")
                item(nil, "Віджети iPhone", "rectangle.3.group", .blue) { FinamiWidgetsSettings() }
                item(nil, "Блоки огляду", "square.grid.2x2", .teal) { DashboardSettings() }.accessibilityIdentifier("qa.more.dashboard.settings")
                item(nil, "Налаштування рахунків", "wallet.pass", .green) { FinamiAccountSettings() }
                item(nil, "Захист та резервні копії", "lock.shield", .gray) { Settings() }
            }
            Text("Обраний дизайн: " + design.title).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: Binding(get: { s.db.preferences?.menuCompact ?? false }, set: { value in s.changeAppearance { $0.menuCompact = value } })) { Label("Компактні ілюстрації", systemImage: "square.grid.2x2") }.frame(minHeight: 44)
        }
    }
    private var health: some View {
        section("Діагностика", .pink) {
            item(nil, "Стан даних та застосунку", "heart.text.square", .red) { FinamiHealthView() }.accessibilityIdentifier("qa.health.open")
            item(nil, "Якість фінансових даних", "checkmark.shield", .green) { FinamiAuditView() }.accessibilityIdentifier("qa.quality.open")
            item(nil, "Центр перевірки операцій", "checkmark.circle", .blue) { FinamiNextReviewView() }.accessibilityIdentifier("qa.next.review")
            item(nil, "Фінансові підсумки", "chart.bar.xaxis", .orange) { FinamiNextInsightsView() }.accessibilityIdentifier("qa.next.insights")
            item(nil, "Діагностика Finami", "stethoscope", .teal) { FinamiDiagnostics() }.accessibilityIdentifier("qa.smart.diagnostics")
            item(nil, "Допомога та інструкції", "book", .gray) { FinamiHelp() }
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // 2026-12-09: «Фінансовий центр» is now «Інструменти».
                FinamiScreenIntro(title: "Інструменти", detail: "Finami · " + FinamiBuildInfo.version, icon: "square.grid.2x2")
                searchRow
                frequent
                bigCards
                daily; planning; banks; appearance; health
                Text("Finami · " + FinamiBuildInfo.version).font(.footnote).foregroundStyle(.secondary)
            }.padding(16)
        }.accessibilityIdentifier("qa.more.scroll").finamiPage().navigationTitle("Ще")
            .toolbar {
                NavigationLink { Settings() } label: { Image(systemName: "gearshape") }.accessibilityLabel("Налаштування")
            }
    }
}

// A menu tile of «Ще» (moved from the removed simplified home, 2026-12-09).
struct FinamiQuickMenuTile: View {
    var title:String
    var icon:String
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            FinamiIconTile(icon:icon,tint:finoraAccent,side:36)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
        }.frame(maxWidth:.infinity,minHeight:84,alignment:.leading).padding(12).modifier(FinamiCardStyle(tint:finoraAccent))
    }
}
