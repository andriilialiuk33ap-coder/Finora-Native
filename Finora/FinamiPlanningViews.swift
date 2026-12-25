import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct CalendarView: View {
  @EnvironmentObject var s: Store
  @Environment(\.finamiMask) private var maskAmounts
  var body: some View {
    ScrollView { VStack(alignment: .leading, spacing: 16) {
        FinamiScreenIntro(title: "Календар", detail: "Переглянь заплановані платежі за днями.", icon: "calendar")
        FinamiCalendarGrid(masked: maskAmounts).padding(14).modifier(FinamiCardStyle(tint: .teal))
        FinamiMonthPayments()
    }.padding() }.background(finamiScreenBackground(s.db.preferences)).finamiPage().navigationTitle("Календар платежів")
  }
}
struct Categories: View {
  @EnvironmentObject var s: Store
  @State private var income: Bool
  @State private var adding = false
  @State private var editing: String? = nil
  @State private var name = ""
  @State private var parent = ""
  @State private var deleting: String? = nil
  @State private var replacement = "Інше"
  @State private var saving = false
  init(income: Bool = false) { _income = State(initialValue: income) }
  private var draft: FinamiEditorDraft<String?> { FinamiEditorDraft(value: editing, fields: [name, parent]) }
  var cats: [String] { income ? s.db.incomeCategories : s.db.expenseCategories }
  var hidden: [String] { income ? s.db.hiddenIncomeCategories ?? [] : s.db.hiddenExpenseCategories ?? [] }
  var body: some View {
    FinamiList {
      FinamiScreenIntro(title: income ? "Категорії доходів" : "Категорії витрат", detail: "Керуй назвами, іконками й порядком. Видалення переносить операції, а не стирає їх.", icon: "tag")
      Picker("Тип", selection: $income) { Text("Витрати").tag(false); Text("Доходи").tag(true) }.pickerStyle(.segmented)
      NavigationLink("Категорії зарахувань") { FinamiReceiptCategoriesView() }
      Button("Додати стандартні категорії") { s.change { d in
          if income { for c in incomeDefaults where !d.incomeCategories.contains(c) { d.incomeCategories.append(c) } }
          else { for c in expenseDefaults where !d.expenseCategories.contains(c) { d.expenseCategories.append(c) } }
      } }
      if cats.isEmpty { Text("Немає категорій. Додай власну або віднови стандартні.").font(.caption).foregroundStyle(.secondary) }
      if income {
        ForEach(cats, id: \.self) { c in categoryRow(c) }
          .onMove { from, to in s.change { $0.incomeCategories.move(fromOffsets: from, toOffset: to) } }
      } else {
        ForEach(FinamiCategoryHierarchy.groups(cats, parents: s.db.categoryParents ?? [:]), id: \.self) { group in
          let children = cats.filter { FinamiCategoryHierarchy.group($0, parents: s.db.categoryParents ?? [:]) == group }
          if children.count == 1 && children.first == group { categoryRow(group) }
          else {
            DisclosureGroup {
              ForEach(children, id: \.self) { categoryRow($0) }
              Button { editing=nil; name=""; parent=group; adding=true } label: { Label("Додати підкатегорію", systemImage: "plus.circle") }
            } label: {
              HStack {
                FinamiIconTile(icon: finamiCategoryDisplayIcon(group,kind:.expense), tint: Color.accentColor, side: 42)
                VStack(alignment: .leading, spacing: 4) {
                  Text(group).font(.headline)
                  Text(children.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(); Text(String(children.count)).font(.caption).foregroundStyle(.secondary)
              }
            }
          }
        }
      }
    }.accessibilityIdentifier("qa.categories.scroll").modifier(FinamiOriginalListSurface()).finamiSaving(saving && !adding).finamiPage().navigationTitle("Категорії").toolbar { EditButton(); Button { editing=nil;name="";parent="";adding=true } label:{Image(systemName:"plus.circle.fill")}.accessibilityLabel("Додати категорію").accessibilityIdentifier("qa.category.add") }
      .sheet(isPresented:$adding) { NavigationStack { FinamiForm { TextField("Іконка та назва",text:$name); NavigationLink { FinamiCategoryIconPicker(name:$name) } label: { Label("Обрати іконку",systemImage:"face.smiling") }.accessibilityIdentifier("qa.category.icons"); if !income { TextField("Батьківська категорія (необов’язково)",text:$parent) }; Button("Зберегти") { save() }.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (cats.contains(name.trimmingCharacters(in:.whitespacesAndNewlines)) && editing != name.trimmingCharacters(in:.whitespacesAndNewlines))) }.finamiPage().navigationTitle(editing == nil ? "Нова категорія" : "Редагування").finamiEditor(draft, saving: saving) { adding = false } } }
      .confirmationDialog("Перенести операції перед видаленням",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}}),titleVisibility:.visible) { ForEach(cats.filter{$0 != deleting},id:\.self) { c in Button("Перенести в «"+c+"»") { if let old=deleting { replace(old,with:c,remove:true) };deleting=nil } }; Button("Скасувати",role:.cancel){deleting=nil} } message:{Text("Операції не видаляються. Бюджет і правила категорії буде перенесено.")}
  }
  private func categoryRow(_ c: String) -> some View {
        HStack {
          FinamiIconTile(icon:finamiCategoryDisplayIcon(c,kind:income ? .income : .expense),tint:Color.accentColor,side:36)
          VStack(alignment:.leading) { Text(c).font(.body.weight(.medium)); if !income, let p=s.db.categoryParents?[c] { Text("Група: " + p).font(.caption).foregroundStyle(.secondary) } }
          Spacer()
          if c != "Інше" && c != "Без категорії" {
            Button { toggle(c) } label: { Image(systemName:hidden.contains(c) ? "eye.slash" : "eye") }.buttonStyle(.borderless).accessibilityLabel(hidden.contains(c) ? "Показати" : "Приховати")
            Menu { Button("Редагувати") { editing=c;name=c;parent=s.db.categoryParents?[c] ?? "";adding=true }; Button("Видалити",role:.destructive) { replacement="Інше";deleting=c } } label: { Image(systemName:"ellipsis.circle").frame(minWidth:44,minHeight:44) }.accessibilityLabel("Дії з категорією " + c)
          }
        }
  }
  func toggle(_ c:String) { s.change { d in var list=income ? d.hiddenIncomeCategories ?? [] : d.hiddenExpenseCategories ?? []; if list.contains(c) { list.removeAll{$0==c} } else { list.append(c) }; if income {d.hiddenIncomeCategories=list} else {d.hiddenExpenseCategories=list} } }
  func save() {
    let c = name.trimmingCharacters(in: .whitespacesAndNewlines)
    var candidate = s.db
    guard FinamiCategoryCore.edit(&candidate, income: income, old: editing, new: c, parent: income ? nil : parent) else { s.error = "Перевір назву категорії та бюджет."; return }
    saving = s.startSaving({ $0 = candidate }) { saved in
      saving = false
      if saved { adding = false }
    }
  }
  func replace(_ old: String, with new: String, remove: Bool) {
    var candidate = s.db
    guard FinamiCategoryCore.edit(&candidate, income: income, old: old, new: new, merge: remove) else { s.error = "Не вдалося перенести категорію. Перевір назву та бюджет."; return }
    saving = s.startSaving({ $0 = candidate }) { _ in saving = false }
  }
}
struct Insights: View {
  @EnvironmentObject var s: Store
  // One rule for the whole screen. Amounts, percentages, comparisons and warnings are all made from several records,
  // so any of them could reveal an amount hidden for a single account or subscription.
  private var masked: Bool { s.aggregatesMasked }
  private var hiddenNote: some View {
    Text("Частину сум приховано. Показники з’являться, коли всі суми будуть видимі.").font(.caption).foregroundStyle(.secondary)
  }
  private func total(_ value: Int64, _ identifier: String) -> some View {
    Text(s.aggregateMoney(value)).font(.title.bold()).accessibilityIdentifier(identifier)
  }
  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        FinamiAssistantPanel()
        Panel {
          Label("Локальний аналіз", systemImage: "sparkles").font(.headline)
          Text("Розрахунки виконуються на телефоні, без ШІ API.").foregroundStyle(.secondary)
        }
        forecastPanel
        cashFlowPanel
        paymentsPanel
        suggestionsPanel
        Panel {
          Text("Найбільші витрати").font(.headline)
          Breakdown(ops: s.doneMonth(Date()))
        }
      }.padding()
    }.finamiPage().navigationTitle("Помічник")
  }
  private var forecastPanel: some View {
    let estimate = masked ? nil : s.spendingForecast()
    return Panel {
      Text("Прогноз витрат місяця").font(.headline)
      total(estimate?.total ?? 0, "qa.insights.forecast")
      if masked { hiddenNote }
      else if let estimate { forecastDetails(estimate) }
      else { Text("Прогноз недоступний.").font(.caption).foregroundStyle(.secondary) }
    }
  }
  @ViewBuilder private func forecastDetails(_ estimate: FinamiSpendingForecast) -> some View {
    if estimate.low < estimate.high {
      LabeledContent("Можливий діапазон", value: s.visibleMoney(estimate.low) + " – " + s.visibleMoney(estimate.high)).font(.subheadline)
    }
    LabeledContent("Уже витрачено", value: s.visibleMoney(estimate.actual)).font(.subheadline)
    LabeledContent("Звичайні витрати до кінця місяця", value: s.visibleMoney(estimate.ordinary)).font(.subheadline)
    if estimate.planned > 0 {
      LabeledContent("Записано на майбутні дати", value: s.visibleMoney(estimate.planned)).font(.subheadline)
      LabeledContent("З них входить у звичайні", value: s.visibleMoney(estimate.overlap)).font(.subheadline)
      Text("Збіг оцінено за категоріями. Нижня межа: усі записані витрати входять у звичайні. Верхня: усі вони додаткові.").font(.caption)
    }
    Text(estimate.explanation + ". Платежі, які є лише в графіках, сюди не входять. Це оцінка, не гарантія.").font(.caption)
  }
  private var cashFlowPanel: some View {
    let now = Date()
    let ops = masked ? [] : s.month(now).filter { $0.date <= now || Calendar.current.isDate($0.date, inSameDayAs: now) }
    let income = s.totals(ops, .income), expense = s.totals(ops, .expense)
    return Panel {
      Text("Доходи мінус витрати · місяць").font(.headline)
      total(income - expense, "qa.insights.cashflow")
      if masked { hiddenNote }
      else {
        if income > 0 {
          Text("Частка невитраченого доходу: \((Double(income - expense) / Double(income) * 100).formatted(.number.precision(.fractionLength(1))))%")
        }
        Text("Це результат обліку, а не баланс рахунків чи прогноз власних коштів.").font(.caption).foregroundStyle(.secondary)
        Text("Витрати минулого місяця: \(s.visibleMoney(s.totals(s.month(shift(Date(), -1)), .expense)))")
        if s.db.budget > 0, let estimate = s.spendingForecast() { Text(budgetText(estimate)) }
      }
    }
  }
  private func budgetText(_ estimate: FinamiSpendingForecast) -> String {
    if estimate.total > s.db.budget { return "За поточного темпу бюджет може бути перевищено." }
    return estimate.high > s.db.budget ? "Прогноз у межах бюджету, але його верхня межа більша за бюджет." : "Прогноз у межах бюджету."
  }
  private var paymentsPanel: some View {
    let hryvnia = s.dueThisMonth(currency: "UAH"), dollars = s.dueThisMonth(currency: "USD")
    let overdue = (hryvnia?.overdueCount ?? 0) + (dollars?.overdueCount ?? 0)
    return Panel {
      Label("Платежі та ризики", systemImage: "calendar.badge.exclamationmark").font(.headline)
      if masked { hiddenNote }
      else if let hryvnia, let dollars { paymentDetails(hryvnia, dollars: dollars) }
      else {
        Text("Не вдалося порахувати всі платежі. Перевір суми й дати графіків.").foregroundStyle(Color.finamiWarning)
        NavigationLink("Знайти причину") { FinamiHealthView() }
      }
      if hryvnia != nil && dollars != nil && overdue > 0 { Text("Прострочені платежі: \(overdue)").foregroundStyle(Color.finamiWarning) }
      NavigationLink("Грошовий потік") { FinamiPlanningView() }
      NavigationLink("Відкрити календар") { CalendarView().environment(\.finamiMask, masked) }
      Text("Платежі — до кінця місяця. Прогноз Грошовий потік — на \(cashSettings.days) дн., з резервом, відомими доходами та звичайними витратами, якщо для них є дані. Це оцінка, не гарантія.").font(.caption).foregroundStyle(.secondary)
    }
  }
  private var cashSettings: ForecastPreferences { s.db.forecast ?? ForecastPreferences() }
  @ViewBuilder private func paymentDetails(_ due: FinamiDueTotals, dollars: FinamiDueTotals) -> some View {
    LabeledContent("До кінця місяця · UAH", value: s.visibleMoney(due.planned))
    LabeledContent("Прострочено · UAH", value: s.visibleMoney(due.overdue))
    if dollars.planned > 0 || dollars.overdue > 0 { Text("Доларові платежі в цих двох сумах не враховано.").font(.caption).foregroundStyle(.secondary) }
    Divider()
    FinamiCashLoader(settings: cashSettings, masked: masked) { plan, updating in cashDetails(plan, updating: updating) }
  }
  /// The same assessment as in Cash Flow. The assistant used to have its own estimate of free money, which counted future
  /// income as available and could disagree with the forecast.
  @ViewBuilder private func cashDetails(_ plan: FinamiCashPlan?, updating: Bool) -> some View {
    if let plan, let state = plan.assessment {
      Group {
        Label(state.title { s.aggregateMoney($0) }, systemImage: state.level.icon)
          .font(.subheadline.weight(.semibold)).foregroundStyle(state.level.color).accessibilityIdentifier("qa.insights.cash")
        Text(updating ? "Оновлюю прогноз…" : state.detail({ s.aggregateMoney($0) }, { cashDay($0) })).font(.caption).foregroundStyle(.secondary)
        if let daily = plan.daily { LabeledContent(daily.title, value: s.aggregateMoney(daily.cautious)).font(.subheadline) }
      }.opacity(updating ? 0.5 : 1)
    } else if updating { Text("Рахую прогноз…").font(.caption).foregroundStyle(.secondary) }
    else if !masked { Text("Прогноз недоступний. Перевір параметри Грошовий потік.").font(.caption).foregroundStyle(Color.finamiWarning) }
  }
  private func cashDay(_ date: Date) -> String { date.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))) }
  private var suggestionsPanel: some View {
    let suggestions = s.recurringSuggestions.count
    // A hidden subscription must not reveal even that its price has changed.
    let increases = s.privateAmounts ? [] : s.recurringPriceChanges.filter { !s.recurringMasked($0) }
    return Panel {
      Label("Розумні підказки", systemImage: "sparkles").font(.headline)
      if suggestions > 0 { Text("Можливі регулярні платежі: \(suggestions)") }
      if !increases.isEmpty { Label("Можливе зростання тарифів: \(increases.count)", systemImage: "exclamationmark.circle").foregroundStyle(Color.finamiWarning) }
      ForEach(Array(increases.prefix(3))) { candidate in
        HStack { Text(candidate.merchant).lineLimit(2); Spacer(); Text(s.visibleMoney(candidate.amount, candidate.currency)).font(.subheadline.bold()) }
      }
      if !increases.isEmpty { NavigationLink("Перевірити тарифи підписок") { SubscriptionsView() } }
      Text("Потребують уточнення: \(s.reviewOperationIDs.count + s.capturePending.count)").font(.subheadline)
      NavigationLink("Виявлення регулярних платежів") { FinamiRecurringSuggestionsView() }
      NavigationLink("Звірити залишки") { FinamiReconciliation() }
      NavigationLink("Уточнити операції") { FinamiReportReviewList(ids: s.reviewOperationIDs, account: nil, maskAmounts: s.privateAmounts, includeInbox: true) }
    }
  }
}
