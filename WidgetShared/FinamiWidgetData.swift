import Foundation

struct FinamiWidgetSnapshot: Codable, Equatable {
    static let group = "group.ua.finora.personal"
    static let filename = "finami-widget-summary.json"
    static let validity: TimeInterval = 86400
    var expiresAt: Date { updated.addingTimeInterval(Self.validity) }
    let ownUAH: Int64
    let dueAmount: Int64?
    let dueCurrency: String?
    let dueDate: Date?
    let updated: Date
    var schemaVersion: Int? = 1
    // Optional visual metadata; old snapshots decode without a migration.
    var appearance: String? = nil
    var accent: String? = nil
    /// 2026-12-09 · S1: true when Home hides «Власні кошти» (a private account, a hidden subscription) or the USD rate is
    /// missing; the widget then shows «••••» instead of a smaller sum. ownUAH is 0 then. Old snapshots decode as nil.
    var ownMasked: Bool? = nil
    static func url() -> URL? {
        #if os(iOS)
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent(filename)
        #else
        return nil
        #endif
    }
    static func read(now: Date = Date()) -> Self? {
        guard let url = url(), let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 16_384, let data = try? Data(contentsOf: url) else { return nil }
        return decode(data,now:now)
    }
    static func decode(_ data: Data, now: Date) -> Self? {
        guard data.count <= 16_384, let snapshot = try? JSONDecoder().decode(Self.self, from: data), now.timeIntervalSince(snapshot.updated) >= -60, now.timeIntervalSince(snapshot.updated) < Self.validity, snapshot.ownUAH >= 0, (snapshot.schemaVersion ?? 1) == 1 else { return nil }
        if let amount = snapshot.dueAmount {
            guard amount > 0, let code = snapshot.dueCurrency, ["UAH","USD"].contains(code), snapshot.dueDate != nil else { return nil }
        } else if snapshot.dueDate != nil || snapshot.dueCurrency != nil { return nil }
        return snapshot
    }
}

/// Hide the complete next-payment payload when the user hides that subscription.
enum FinamiWidgetPrivacyPolicy {
    static func showsPayment(subscription: Bool, id: String, hiddenSubscriptions: [String]) -> Bool {
        !subscription || !hiddenSubscriptions.contains(id)
    }
}

/// Both settings and writer use the same rules. A missing entitlement is not a user preference.
enum FinamiWidgetAvailability: Equatable {
    case ready, noContainer, locked, privateAmounts, storageUnavailable
    static func evaluate(hasContainer: Bool, locked: Bool, privateAmounts: Bool, storageHealthy: Bool, loading: Bool) -> Self {
        if !hasContainer { return .noContainer }
        if locked { return .locked }
        if privateAmounts { return .privateAmounts }
        if !storageHealthy || loading { return .storageUnavailable }
        return .ready
    }
    var explanation: String {
        switch self {
        case .ready: return "Спільний контейнер доступний. Суми показуються лише з твоєї згоди."
        case .noContainer: return "Цей підпис IPA не надає спільного App Groups контейнера. Віджети працюють як швидкі переходи. Для сум потрібна одна й та сама дозволена група в підписі застосунку й віджета."
        case .locked: return "Увімкнено Face ID / код-пароль Finami. Для захисту віджети не отримують фінансові дані."
        case .privateAmounts: return "Увімкнено загальне приховування сум. Показ у віджетах призупинено."
        case .storageUnavailable: return "База завантажується або потребує перевірки. Суми поки недоступні."
        }
    }
}
