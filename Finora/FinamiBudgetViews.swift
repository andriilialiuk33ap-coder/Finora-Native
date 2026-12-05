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
  @State private var today = Calendar.current.startOfDay(for: Date())
  var body: some View {
    let month = s.month(today)
    FinamiList {
      Section("Загальний бюджет") {
        Button {
          cat = ""
          amount = amountText(s.db.budget)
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
        ForEach(s.db.expenseCategories.sorted { a, b in
          let aLimited = (s.db.limits[a] ?? 0) > 0, bLimited = (s.db.limits[b] ?? 0) > 0
          return aLimited == bLimited ? a.localizedStandardCompare(b) == .orderedAscending : aLimited
        }, id: \.self) { c in
          Button {
            cat = c
            amount = amountText(s.db.limits[c] ?? 0)
            editing = true
          } label: {
            BudgetRow(
              name: c, usage: FinamiBudgetUsage.calculate(month, now: today, category: c),
              limit: s.db.limits[c] ?? 0)
          }.buttonStyle(.plain)
        }
      }
    }.modifier(FinamiOriginalListSurface()).finamiDay($today).finamiPage().navigationTitle("Бюджети").alert(cat.isEmpty ? "Місячний ліміт" : cat, isPresented: $editing)
    {
      TextField("Сума, ₴ (0 = без ліміту)", text: $amount).keyboardType(.decimalPad)
      Button("Скасувати", role: .cancel) {}
      Button("Зберегти") {
        guard let v = cents(amount), v >= 0 else {
          s.error = "Некоректна сума"
          return
        }
        s.change { d in if cat.isEmpty { d.budget = v } else { d.limits[cat] = v } }
      }
    }
  }
}
struct BudgetRow: View {
  @EnvironmentObject var s: Store
  var name: String
  var usage: FinamiBudgetUsage
  var limit: Int64
  private var used: Int64 { usage.actual }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(name)
        Spacer()
        Text(s.privacyPolicy.masksAggregates ? "••••" : s.visibleMoney(used)).font(.subheadline.bold())
      }
      if limit > 0 {
        if !s.privacyPolicy.masksAggregates { ProgressView(value: max(0,min(1, Double(used) / Double(limit)))).tint(used > limit ? .red : finoraAccent) }
        HStack {
            Text("Ліміт: " + (s.privacyPolicy.masksAggregates ? "••••" : s.visibleMoney(limit)))
            Spacer(minLength: 6)
            Text(s.privacyPolicy.masksAggregates ? "Залишок: ••••" : (used > limit ? "Перевищено: " + s.visibleMoney(used - limit) : "Залишок: " + s.visibleMoney(limit - used)))
        }.font(.caption).foregroundStyle(.secondary)
      } else {
        Text("Без ліміту").font(.caption).foregroundStyle(.secondary)
      }
      if !s.privacyPolicy.masksAggregates && usage.planned != 0 {
        LabeledContent("Записано на майбутні дати", value: s.visibleMoney(usage.planned)).font(.caption)
        if limit > 0 {
          let remaining = usage.remainingAfterPlanned(limit: limit)
          LabeledContent(remaining < 0 ? "Не вистачить з планом" : "Залишок з планом", value: s.visibleMoney(abs(remaining))).font(.caption).foregroundStyle(remaining < 0 ? Color.orange : Color.secondary)
        }
      }
    }.padding(.vertical, 4)
  }
}
