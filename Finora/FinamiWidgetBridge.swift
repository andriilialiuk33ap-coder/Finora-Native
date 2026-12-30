import SwiftUI
import WidgetKit

@MainActor enum FinamiWidgetBridge {
    static func update(store: Store, enabled: Bool, locked: Bool) {
        guard let url = FinamiWidgetSnapshot.url() else { return }
        let availability = FinamiWidgetAvailability.evaluate(hasContainer: true, locked: locked, privateAmounts: store.privateAmounts, storageHealthy: store.storageHealthy, loading: store.loading)
        guard enabled, availability == .ready else { invalidate(url); return }
        guard let snapshot = Self.snapshot(of: store) else { invalidate(url); return }
        if let old = FinamiWidgetSnapshot.read(), old.ownUAH == snapshot.ownUAH, old.ownMasked == snapshot.ownMasked, old.dueAmount == snapshot.dueAmount, old.dueCurrency == snapshot.dueCurrency, old.dueDate == snapshot.dueDate, old.appearance == snapshot.appearance, old.accent == snapshot.accent, Date().timeIntervalSince(old.updated) < 3600 { return }
        do {
            try JSONEncoder().encode(snapshot).write(to: url, options: [.atomic, .completeFileProtection])
            WidgetCenter.shared.reloadAllTimelines()
        } catch { invalidate(url) /* Widgets are optional. Never block the ledger. */ }
    }
  // WIDGET_SNAPSHOT_BEGIN (Tests/check-sync.sh compares it with the screens)
    /// What the widget shows. nil: there is nothing safe to show.
    static func snapshot(of store: Store, now: Date = Date()) -> FinamiWidgetSnapshot? {
        // 2026-12-09 · S1 (owner-approved): the same sum as «Власні кошти» on Home — the included accounts at the end of
        // today, USD at the current rate. When Home hides it, or the rate is missing, the widget shows «••••», never a smaller sum.
        let ownMasked = store.privacyPolicy.masksBalanceTotals
            || (store.currentRate == nil && store.includedAccounts.contains { $0.code == "USD" })
        let own: Int64 = ownMasked ? 0 : store.ownFundsToday(now)
        guard own >= 0 else { return nil }
        // Skip hidden contracts as well as hidden subscriptions, including after a ledger restart.
        let hiddenSubscriptions = store.db.preferences?.designHiddenSubscriptions ?? []
        // The nearest unpaid date, as in «Що оплатити». A subscription without a sum made the whole widget empty: the reader
        // refuses a payment of zero.
        let payment = store.upcomingPayments.filter { item in
            item.amount > 0 && !store.paymentMasked(item.id) && FinamiWidgetPrivacyPolicy.showsPayment(subscription: item.subscription, id: item.id, hiddenSubscriptions: hiddenSubscriptions)
        }.min { $0.firstDate < $1.firstDate }
        // A bank schedule can have another sum on that date.
        let sum = payment.flatMap { item in item.confirmedSchedule?.filter { $0.date == item.firstDate && $0.amount > 0 }.first?.amount ?? item.amount }
        let prefs = store.db.preferences ?? .init()
        return FinamiWidgetSnapshot(ownUAH: own, dueAmount: sum, dueCurrency: payment?.currency, dueDate: payment?.firstDate, updated: now, appearance: prefs.design, accent: prefs.designAccent, ownMasked: ownMasked ? true : nil)
    }
  // WIDGET_SNAPSHOT_END
    private static func invalidate(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do { try FileManager.default.removeItem(at: url) } catch {
            // A failed removal must not retain a valid payload if invalidation is possible.
            try? Data().write(to: url, options: [.atomic, .completeFileProtection])
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
struct FinamiWidgetsSettings: View {
    @EnvironmentObject private var s: Store
    @AppStorage("finami.widgets.shareAmounts") private var share = false
    @AppStorage("lockEnabled") private var lockEnabled = false
    private var availability: FinamiWidgetAvailability {
        .evaluate(hasContainer: FinamiWidgetSnapshot.url() != nil, locked: lockEnabled, privateAmounts: s.privateAmounts, storageHealthy: s.storageHealthy, loading: s.loading)
    }
    var body: some View {
        FinamiForm {
            Section("Віджети iPhone") {
                Label("Швидкі дії · додати витрату", systemImage: "plus.circle")
                Label("Найближчий платіж", systemImage: "calendar")
                Label("Власні кошти · UAH", systemImage: "wallet.pass")
                Text("Затисни головний екран iPhone → Додати віджет → Finami. Доступність залежить від підпису IPA та підтримки розширень.").font(.caption)
            }
            Section("Приватність") {
                Label(availability == .ready ? "Суми можна показувати" : "Доступні швидкі дії без сум",
                      systemImage: availability == .ready ? "checkmark.shield" : "lock.shield")
                    .font(.headline)
                // Always allow revocation, including while a previous preference is paused.
                Toggle("Дозволити суми у віджетах", isOn: $share)
                    .disabled(!share && availability != .ready)
                    .accessibilityIdentifier("qa.widgets.share")
                LabeledContent("Спільний контейнер", value: FinamiWidgetSnapshot.url() == nil ? "Недоступний" : "Доступний")
                LabeledContent("Показ сум", value: share ? (availability == .ready ? "Дозволено" : "Призупинено") : "Вимкнено")
                Text(availability.explanation).font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("qa.widgets.availability")
                Text("Віджети не є захищеним екраном Finami. За зміни приватності фінансова копія видаляється; iOS може оновити вже намальований віджет із затримкою. Не вмикай показ сум, якщо потрібна абсолютна приватність.").font(.caption)
            }
        }.finamiPage().navigationTitle("Віджети").onChange(of: share) { value in FinamiWidgetBridge.update(store:s,enabled:value,locked:lockEnabled) }
    }
}
