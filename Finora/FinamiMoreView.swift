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
private struct FinamiStudioMenu: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    private var accent: Color { finamiResolvedAccent(s.db.preferences ?? .init()) }
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize || typeSize >= .xxLarge ? 1 : min(2, FinamiDesignPolicy.interfaceProfile(s.db.preferences?.design).menuColumns)) }
    private var design: FinamiDesign { FinamiDesign(rawValue: s.db.preferences?.design ?? "") ?? .ivoryLedger }
    private func tile(_ title: String, _ icon: String) -> some View {
        Group {
            if design == .inkBalance || typeSize.isAccessibilitySize {
                HStack(spacing: 12) {
                    Image(systemName: icon).font(.title3.weight(.medium)).foregroundStyle(accent).frame(width: 30).accessibilityHidden(true)
                    Text(title).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }.frame(minHeight: 52)
            } else if design.isFinanceStudio {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: icon).font(.title3.weight(.medium)).foregroundStyle(accent).accessibilityHidden(true)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    Text(title).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: icon).font(.title2.weight(.medium)).foregroundStyle(accent).accessibilityHidden(true)
                    Text(title).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background { FinamiSurfaceShape(cornerRadius: design.corner) }
            .overlay { RoundedRectangle(cornerRadius: design.corner).strokeBorder(accent.opacity(0.18), lineWidth: 1).allowsHitTesting(false) }
            .contentShape(Rectangle())
    }
    private func link<Destination: View>(_ title: String, _ icon: String, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink { destination() } label: { FinamiMenuLabel(title: title, icon: icon, color: accent).frame(minHeight: 44) }.buttonStyle(.plain)
    }
    private var primary: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            NavigationLink { FinamiCreditCenter() } label: { tile("Кредити", "building.columns.fill") }
            NavigationLink { Obligations(kind: .recurring) } label: { tile("Регулярні платежі", "repeat") }.accessibilityIdentifier("qa.recurring.open")
            NavigationLink { FinamiCommitmentsView() } label: { tile("Майбутні платежі", "calendar.badge.clock") }.accessibilityIdentifier("qa.commitments.open")
            NavigationLink { FinamiReportReviewList(ids: [], account: nil, maskAmounts: s.privateAmounts, inboxOnly: true) } label: { tile("Вхідні операції", "tray.and.arrow.down") }.accessibilityIdentifier("qa.studio.inbox")
            NavigationLink { FinamiImportHub() } label: { tile("Виписки та імпорт", "doc.text") }.accessibilityIdentifier("qa.smart.hub")
            NavigationLink { Insights() } label: { tile("Фінансовий помічник", "sparkles") }.accessibilityIdentifier("qa.assistant.open")
            NavigationLink { ReminderList() } label: { tile("Нагадування", "bell.badge") }.accessibilityIdentifier("qa.reminders.open")
            NavigationLink { Budgets() } label: { tile("Бюджети", "chart.pie") }
        }.buttonStyle(.plain)
    }
    private var planning: some View {
        FinamiMenuGroup("Фінанси та планування") {
            link("Рахунки", "wallet.pass") { Accounts() }
            link("Підписки", "repeat") { SubscriptionsView() }
            link("Грошовий потік · прогноз", "chart.line.uptrend.xyaxis") { FinamiPlanningView() }.accessibilityIdentifier("qa.planning.open")
            link("Календар платежів", "calendar") { CalendarView() }.accessibilityIdentifier("qa.calendar.open")
            link("Ліміти категорій", "envelope") { FinamiEnvelopesView() }
            ForEach(ObligationKind.allCases.filter { $0 != .recurring }) { kind in
                link(kind.title, "list.bullet.rectangle") { Obligations(kind: kind) }
            }
        }
    }
    private var banks: some View {
        FinamiMenuGroup("Банки та звірка") {
            link("Звірка рахунків", "checkmark.shield") { FinamiReconciliation() }.accessibilityIdentifier("qa.quick.reconcile")
            link("Автоматизація · Apple Pay / SMS", "bolt") { AutomationCenter() }
            link("Валюти та курси", "dollarsign.circle") { CurrencySettings() }
            link("Конвертер валют", "arrow.left.arrow.right") { CurrencyCalculator() }
            link("Журнал USDT", "arrow.left.arrow.right") { FinamiExchangeDiaryView() }.accessibilityIdentifier("qa.next.usdt")
        }
    }
    private var appearance: some View {
        FinamiMenuGroup("Оформлення та налаштування") {
            link("Brand Icons", "square.grid.2x2") { FinamiBrandSettings() }
            link("Категорії", "tag") { Categories() }.accessibilityIdentifier("qa.quick.categories")
            link("Віджети iPhone", "rectangle.3.group") { FinamiWidgetsSettings() }
            link("Блоки огляду", "square.grid.2x2") { DashboardSettings() }.accessibilityIdentifier("qa.more.dashboard.settings")
            link("Налаштування рахунків", "wallet.pass") { FinamiAccountSettings() }
            Toggle(isOn: Binding(get: { s.db.preferences?.menuCompact ?? false }, set: { value in s.changeAppearance { $0.menuCompact = value } })) { Label("Компактні ілюстрації", systemImage: "square.grid.2x2") }.frame(minHeight: 44)
            link("Захист та резервні копії", "lock.shield") { Settings() }
        }
    }
    private var health: some View {
        FinamiMenuGroup("Діагностика та допомога") {
            link("Стан даних та застосунку", "heart.text.square") { FinamiHealthView() }.accessibilityIdentifier("qa.health.open")
            link("Якість фінансових даних", "checkmark.shield") { FinamiAuditView() }.accessibilityIdentifier("qa.quality.open")
            link("Центр перевірки операцій", "checkmark.circle") { FinamiNextReviewView() }.accessibilityIdentifier("qa.next.review")
            link("Фінансові підсумки", "chart.bar.xaxis") { FinamiNextInsightsView() }.accessibilityIdentifier("qa.next.insights")
            link("Діагностика Finami", "stethoscope") { FinamiDiagnostics() }.accessibilityIdentifier("qa.smart.diagnostics")
            link("Допомога та інструкції", "book") { FinamiHelp() }
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FinamiScreenIntro(title: "Фінансовий центр", detail: "Finami · " + FinamiBuildInfo.version, icon: "square.grid.2x2")
                VStack(spacing: 8) {
                    link("Пошук Finami", "magnifyingglass") { FinamiGlobalSearch() }.accessibilityIdentifier("qa.search.open")
                    Divider()
                    link("Finami Design", "paintpalette") { AppearanceView() }.accessibilityIdentifier("qa.quick.design")
                    Text("Обраний дизайн: " + design.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    Text("Дизайни, шаблони й кольорові стилі").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }.padding(12).modifier(FinamiCardStyle(tint: accent))
                Text("Швидкий доступ").font(.headline)
                primary; planning; banks; appearance; health
                Text("Finami · " + FinamiBuildInfo.version).font(.footnote).foregroundStyle(.secondary)
            }.padding(16)
        }.accessibilityIdentifier("qa.more.scroll").finamiPage().navigationTitle("Ще")
            .toolbar {
                NavigationLink { Settings() } label: { Image(systemName: "gearshape") }.accessibilityLabel("Налаштування")
            }
    }
}
