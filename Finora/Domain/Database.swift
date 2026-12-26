import Foundation

let expenseDefaults = [
  "🛒 Продукти", "🍽️ Ресторани", "☕ Кава", "🚗 Транспорт", "⛽ Паливо", "🚕 Таксі", "🏠 Дім",
  "🧾 Комунальні", "🔑 Оренда", "🛠️ Ремонт", "👕 Одяг", "💇 Краса", "💊 Здоров’я", "🏋️ Спорт", "🎬 Розваги",
  "📺 Підписки", "💻 Техніка", "📱 Зв’язок", "✈️ Подорожі", "📚 Освіта", "🐾 Тварини", "👶 Діти",
  "🎁 Подарунки", "💳 Розстрочка", "🛡️ Страхування", "🏦 Комісії", "📦 Доставка", "❤️ Благодійність",
  "🏪 Побут", "🅿️ Паркування", "🚆 Поїздки", "🦷 Стоматологія", "🧴 Гігієна", "🎮 Ігри", "🍕 Доставка їжі", "📦 Маркетплейси", "🧰 Робочі витрати", "🪴 Сад", "🧾 Податки", "🏥 Лікування", "Без категорії", "Інше",
]
let incomeDefaults = [
  "💼 Зарплата", "💻 Підробіток", "🏢 Бізнес", "🎁 Подарунок", "↩️ Повернення", "💵 Кешбек", "📈 Відсотки",
  "Без категорії", "Інше",
]
/// How the user resolved one kind of incoming event. The key is a hash; the message itself is never stored.
struct FinamiCaptureLesson: Codable, Equatable {
  var kind: Kind
  var category: String?
  var account: String?
  var confirmations: Int
  var updated: Date
  // "Clarify" is not an answer, and a transfer needs a second account that a lesson does not have.
  func isValid(key: String) -> Bool {
    key.range(of: #"^(?:message|wallet):[0-9a-f]{64}$"#, options: .regularExpression) != nil
      && !kind.needsReview && kind != .transfer && (1...999).contains(confirmations)
      && updated.timeIntervalSinceReferenceDate.isFinite
      && (category.map { !$0.isEmpty && $0.count <= 120 } ?? true) && (account.map { !$0.isEmpty && $0.count <= 128 } ?? true)
  }
}
/// Hints must never block access to financial data. A damaged or foreign backup therefore still opens:
/// entries that are unreadable or invalid are left out while reading, and only the newest ones are kept.
struct FinamiCaptureLessons: Codable, Equatable {
  static let limit = 500
  private struct Entry: Decodable {
    let lesson: FinamiCaptureLesson?
    init(from decoder: Decoder) throws { lesson = try? FinamiCaptureLesson(from: decoder) }
  }
  private(set) var items: [String: FinamiCaptureLesson]

  init(_ items: [String: FinamiCaptureLesson] = [:]) {
    let valid = items.filter { $0.value.isValid(key: $0.key) }
    guard valid.count > Self.limit else { self.items = valid; return }
    let newest = valid.sorted { $0.value.updated == $1.value.updated ? $0.key < $1.key : $0.value.updated > $1.value.updated }
    self.items = Dictionary(uniqueKeysWithValues: newest.prefix(Self.limit).map { ($0.key, $0.value) })
  }
  init(from decoder: Decoder) throws {
    let entries = (try? decoder.singleValueContainer().decode([String: Entry].self)) ?? [:]
    self.init(entries.compactMapValues(\.lesson))
  }
  // The same plain dictionary as in Build 108.
  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(items)
  }
  mutating func remove(_ keys: [String]) { for key in keys { items[key] = nil } }
  /// A renamed or merged category keeps what was learned for it.
  mutating func rename(_ old: String, to name: String, kinds: Set<Kind>) {
    self = FinamiCaptureLessons(items.mapValues { lesson in
      guard lesson.category == old, kinds.contains(lesson.kind) else { return lesson }
      var next = lesson; next.category = name; return next
    })
  }
  var isValid: Bool { items.count <= Self.limit && items.allSatisfy { $0.value.isValid(key: $0.key) } }
}
struct Database: Codable {
  var accounts = [Account(id: cash, name: "Готівка")]
  var operations: [Operation] = []
  var obligations: [Obligation] = []
  var expenseCategories = expenseDefaults
  var incomeCategories = incomeDefaults
  var receiptCategories: [String]? = nil
  var availableReceiptCategories: [String] { receiptCategories ?? FinamiReceiptTreatment.categories }
  var budget: Int64 = 0
  var limits: [String: Int64] = [:]
  var dashboard: [DashboardItem]? = nil
  var preferences: AppearancePreferences? = nil
  var appearanceRevision: String? = nil
  var subscriptions: [SubscriptionRecord]? = nil
  var reminders: [PersonalReminder]? = nil
  var forecast: ForecastPreferences? = nil
  var merchantRules: [String: String]? = nil
  var dismissedRecurringSuggestions: [String]? = nil
  var currencyPreferences: CurrencyPreferences? = nil
  var capturePreferences: CapturePreferences? = nil
  var captureHandled: [String]? = nil
  var balanceObservations: [String: FinamiBalanceObservation]? = nil
  var captureMessageFingerprints: [String]? = nil
  var captureLessons: FinamiCaptureLessons? = nil
  var hiddenExpenseCategories: [String]? = nil
  var hiddenIncomeCategories: [String]? = nil
  var categoryParents: [String: String]? = nil
  var paymentPhotos: [String: Data]? = nil
  var paidRecords: [FinamiPaidRecord]? = nil
  var scanImages: [String: Data]? = nil
  var scanFileHashes: [String: String]? = nil
  var reconciliationUndo: Data? = nil
  var exchangeDiary: [FinamiExchangeRecord]? = nil
  var partnerGroups: [FinamiPartnerGroup]? = nil
  var removedInstallments: [Obligation]? = nil
  /// I5 (2026-12-09, owner-approved): imports taken out of «Історія імпорту». Their operations, bank keys and batch ids stay,
  /// so a repeated import still finds them and nothing is recorded twice. Older copies decode it as nil.
  var closedImportBatches: [String]? = nil
  /// 2026-12-22, owner's decision: bank keys of operations deleted by hand, by account. The next import holds such a row back
  /// until it is turned on. One key per deletion; a statement removed as a whole leaves none. Older copies decode it as nil.
  var removedBankKeys: [String: [String]]? = nil
  /// 2026-12-23 (ЧС1): similar operations that a person called different, as `FinamiReviewPair.key`. Older copies decode it as nil.
  var separatePairs: [String]? = nil
  /// 2026-12-26: names of one shop in a message and in a statement, «own|bank», with the operations for which a person answered
  /// «Одна покупка». Older copies decode it as nil.
  var shopPairs: [String: [String]]? = nil
  /// №7: categories whose unspent limit is added to the next month. nil: none, as before.
  var limitCarry: [String]? = nil
  mutating func carryLimit(_ category: String, _ on: Bool) {
    let rest = (limitCarry ?? []).filter { $0 != category }, all = on ? rest + [category] : rest
    limitCarry = all.isEmpty ? nil : all
  }
}
struct Legacy: Decodable {
  struct Entry: Decodable {
    var amt: Decimal
    var ts: Double
    var cat: String?
    var note: String?
  }
  var items: [Entry]
  var incomes: [Entry]
  var budget: Decimal?
}
