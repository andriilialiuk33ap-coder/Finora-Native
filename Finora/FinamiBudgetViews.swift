import Charts
import Combine
import UIKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct Budgets: View {
  @EnvironmentObject var s: Store
  @State private var cat = ""
  @State private var amount = ""
  @State private var editing = false
  @State private var onlyLimited = false
  @State private var today = Calendar.current.startOfDay(for: Date())
  private var masked: Bool { s.privacyPolicy.masksAggregates }
  var body: some View {
    let month = s.month(today), limits = s.monthLimits(today)
    FinamiList {
      FinamiScreenIntro(title: "Бюджет місяця", detail: "Фактичні витрати та заплановані операції — окремі показники. Натисни ліміт, щоб змінити його.", icon: "chart.pie")
      Section("Загальний бюджет") {
        Button {
          cat = ""
          amount = masked ? "" : amountText(s.db.budget)
          editing = true
        } label: {
          HStack {
            Text("Місячний ліміт")
            Spacer()
            Text(s.privacyPolicy.masksAggregates ? "••••" : s.visibleMoney(s.db.budget))
          }
        }
        BudgetRow(name: "Витрачено", usage: FinamiBudgetUsage.calculate(month, now: today), limit: s.db.budget)
        Text("Враховано чисті витрати до кінця сьогоднішнього дня. Майбутні записані операції показано окремо; платежі лише у графіку дивись у прогнозі.")
          .font(.caption).foregroundStyle(.secondary)
      }
      Section("Категорії") {
        Picker("Показати", selection: $onlyLimited) { Text("Усі").tag(false); Text("З лімітом").tag(true) }.pickerStyle(.segmented).accessibilityIdentifier("qa.budgets.limitFilter")
        if onlyLimited && !s.db.expenseCategories.contains(where: { (s.db.limits[$0] ?? 0) > 0 }) {
          Text("Ліміти ще не встановлено. Перемкнись на «Усі», щоб додати їх.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(s.db.expenseCategories.filter { !onlyLimited || (s.db.limits[$0] ?? 0) > 0 }.sorted { a, b in
          let aLimited = (s.db.limits[a] ?? 0) > 0, bLimited = (s.db.limits[b] ?? 0) > 0
          return aLimited == bLimited ? a.localizedStandardCompare(b) == .orderedAscending : aLimited
        }, id: \.self) { c in
          Button {
            cat = c
            amount = masked ? "" : amountText(s.db.limits[c] ?? 0)
            editing = true
          } label: {
            BudgetRow(
              name: c, usage: FinamiBudgetUsage.calculate(month, now: today, category: c),
              limit: limits[c]?.total ?? 0)
          }.buttonStyle(.plain)
        }
      }
    }.modifier(FinamiOriginalListSurface()).finamiDay($today).finamiPage().navigationTitle("Бюджети").alert(cat.isEmpty ? "Місячний ліміт" : cat, isPresented: $editing)
    {
      TextField(masked ? "Нова сума, ₴ (0 = без ліміту)" : "Сума, ₴ (0 = без ліміту)", text: $amount).keyboardType(.decimalPad)
      Button("Скасувати", role: .cancel) {}
      Button("Зберегти") {
        // With hidden amounts the field opens empty: nothing typed leaves the limit as it was.
        if masked && amount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        guard let v = cents(amount), v >= 0 else {
          s.error = "Некоректна сума"
          return
        }
        s.change { d in if cat.isEmpty { d.budget = v } else { d.limits[cat] = v } }
      }
    } message: {
      if masked { Text("Суми приховано. Порожнє поле залишить ліміт як був.") }
    }
  }
}
struct BudgetRow: View {
  @EnvironmentObject var s: Store
  var name: String
  var usage: FinamiBudgetUsage
  var limit: Int64
  private var used: Int64 { usage.actual }
  private var limitLabel: some View {
    Text("Ліміт: " + (s.privacyPolicy.masksAggregates ? "••••" : s.visibleMoney(limit))).fixedSize(horizontal: false, vertical: true)
  }
  private var remainingLabel: some View {
    Text(s.privacyPolicy.masksAggregates ? "Залишок: ••••" : (used > limit ? "Перевищено: " + s.visibleMoney(used - limit) : "Залишок: " + s.visibleMoney(limit - used))).fixedSize(horizontal: false, vertical: true)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      ViewThatFits(in: .horizontal) {
        HStack { Text(name).font(.headline); Spacer(minLength: 10); Text(s.privacyPolicy.masksAggregates ? "••••" : s.visibleMoney(used)).font(.title3.weight(.semibold)).monospacedDigit().fixedSize(horizontal: true, vertical: false) }
        VStack(alignment: .leading, spacing: 4) { Text(name).font(.headline); Text(s.privacyPolicy.masksAggregates ? "••••" : s.visibleMoney(used)).font(.title3.weight(.semibold)).monospacedDigit() }
      }
      if limit > 0 {
        if !s.privacyPolicy.masksAggregates {
          let fraction = max(0, min(1, Double(used) / Double(limit)))
          ProgressView(value: fraction).tint(used > limit ? .red : finoraAccent)
            .accessibilityLabel("Використано місячний ліміт")
          if usage.planned > 0 {
            let plannedFraction = max(0, min(1, (Double(used) + Double(usage.planned)) / Double(limit)))
            VStack(alignment: .leading, spacing: 4) {
              Text("З урахуванням запланованого").font(.caption).foregroundStyle(.secondary)
              ProgressView(value: plannedFraction).tint(.orange).accessibilityLabel("Ліміт з урахуванням плану")
            }
          }
        }
        ViewThatFits(in: .horizontal) {
            HStack { limitLabel; Spacer(minLength: 6); remainingLabel }
            VStack(alignment: .leading, spacing: 4) { limitLabel; remainingLabel }
        }.font(.caption).foregroundStyle(.secondary)
      } else {
        Text("Без ліміту").font(.caption).foregroundStyle(.secondary)
      }
      if !s.privacyPolicy.masksAggregates && usage.planned != 0 {
        FinamiAdaptiveAmountLine(title: "Записано на майбутні дати", amount: s.visibleMoney(usage.planned))
        if limit > 0 {
          let remaining = usage.remainingAfterPlanned(limit: limit)
          FinamiAdaptiveAmountLine(title: remaining < 0 ? "Не вистачить з планом" : "Залишок з планом", amount: s.visibleMoney(abs(remaining))).foregroundStyle(remaining < 0 ? Color.finamiWarning : Color.secondary)
        }
      }
    }.padding(.vertical, 4)
  }
}
