import Foundation

let cash = "cash"

enum Kind: String, Codable, CaseIterable, Identifiable {
  case expense, income, transfer, creditDraw, creditRepayment, creditRepaymentIncoming, movementIn, movementOut, refund, unclassifiedCredit, unclassifiedDebit, receipt
  var id: String { rawValue }
  var incoming: Bool { [.income,.creditDraw,.creditRepaymentIncoming,.movementIn,.refund,.unclassifiedCredit,.receipt].contains(self) }
  var needsReview: Bool { self == .unclassifiedCredit || self == .unclassifiedDebit }
  var isReportCategory: Bool { self == .income || self == .expense || self == .refund || self == .receipt }
  var title: String {
    switch self {
    case .expense: return "Витрата"
    case .income: return "Дохід"
    case .receipt: return "Зарахування коштів"
    case .transfer: return "Переказ коштів"
    case .creditDraw: return "Отримання кредиту"
    case .creditRepayment: return "Погашення кредиту"
    case .creditRepaymentIncoming: return "Поповнення кредитної картки"
    case .movementIn: return "Переказ коштів (вхідний)"
    case .movementOut: return "Переказ коштів (вихідний)"
    case .refund: return "Повернення покупки"
    case .unclassifiedCredit: return "Зарахування: уточнити"
    case .unclassifiedDebit: return "Списання: уточнити"
    }
  }
}
// Editor choices are deliberately separate from persisted ledger classifications.
enum FinamiOperationChoice: String, CaseIterable, Identifiable {
  case expense, income, transfer, withdrawal, repayment, refund, reviewCredit, reviewDebit, legacy, receipt
  var id: String { rawValue }
  var title: String {
    switch self {
    case .expense: return "Витрата"
    case .income: return "Дохід"
    case .receipt: return "Зарахування коштів"
    case .transfer: return "Переказ коштів"
    case .withdrawal: return "Зняття готівки"
    case .repayment: return "Погашення кредиту"
    case .refund: return "Повернення покупки"
    case .reviewCredit: return "Зарахування: уточнити"
    case .reviewDebit: return "Списання: уточнити"
    case .legacy: return "Збережений банківський тип"
    }
  }
  static func current(_ kind: Kind, withdrawal: Bool) -> Self {
    switch kind {
    case .expense: return .expense
    case .income: return .income
    case .receipt: return .receipt
    case .transfer, .movementOut: return withdrawal ? .withdrawal : .transfer
    case .movementIn: return .transfer
    case .creditRepayment: return .repayment
    case .refund: return .refund
    case .unclassifiedCredit: return .reviewCredit
    case .unclassifiedDebit: return .reviewDebit
    case .creditDraw, .creditRepaymentIncoming: return .legacy
    }
  }
  static func options(bankIncoming: Bool?, current: Self) -> [Self] {
    var values: [Self]
    switch bankIncoming {
    case true?: values = [.income, .receipt, .transfer, .refund, .reviewCredit]
    case false?: values = [.expense, .transfer, .withdrawal, .repayment, .reviewDebit]
    case nil: values = [.expense, .income, .receipt, .transfer, .withdrawal, .repayment, .refund, .reviewCredit, .reviewDebit]
    }
    if !values.contains(current) { values.append(current) }
    return values
  }
  func ledgerKind(bankIncoming: Bool?, existing: Kind) -> Kind {
    switch self {
    case .expense: return .expense
    case .income: return .income
    case .receipt: return .receipt
    case .transfer:
      if [.transfer, .movementIn, .movementOut].contains(existing) { return existing }
      return bankIncoming.map { $0 ? .movementIn : .movementOut } ?? .transfer
    case .withdrawal: return bankIncoming == nil ? .transfer : .movementOut
    case .repayment: return .creditRepayment
    case .refund: return .refund
    case .reviewCredit: return .unclassifiedCredit
    case .reviewDebit: return .unclassifiedDebit
    case .legacy: return existing
    }
  }
}
// A receipt is a confirmed external inflow, not an own-account transfer.
// Missing treatment is intentionally undecided and never counted as income.
enum FinamiReceiptTreatment: String, Codable, CaseIterable, Identifiable {
  case pending, income, neutral, reimbursement
  var id: String { rawValue }
  var title: String {
    switch self {
    case .pending: return "Визначити пізніше"
    case .income: return "Врахувати в доходах"
    case .neutral: return "Не враховувати в доходах"
    case .reimbursement: return "Компенсувати попередню витрату"
    }
  }
  static let unlinkedChoices: [Self] = [.pending, .income, .neutral]
  static let categories = ["👤 Переказ від іншої людини", "🎁 Подарунок", "👪 Допомога", "🤝 Повернення боргу", "🍽️ Компенсація витрат", "💵 Отримані позикові кошти", "Інші зарахування", "Без категорії"]
  static func suggestion(_ category: String) -> Self {
    switch category {
    case "🎁 Подарунок", "👪 Допомога": return .income
    case "🤝 Повернення боргу": return .neutral
    default: return .pending
    }
  }
}
// Optional appearance data is intentionally independent of ledger balances.
struct AccountCardOptions: Codable, Equatable {
  var style: String? = nil
  var right: String? = nil
  var fields: [String]? = nil
  var photo: Data? = nil
  var pinned: Bool? = nil
  var order: Int? = nil
  var accent: String? = nil
  /// FinamiCardFace raw value; nil follows the general choice.
  var face: String? = nil
  /// The small card of the lists, `FinamiCardMark.stored`; nil is the usual one.
  var mark: String? = nil
}
struct Account: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var name: String
  var opening: Int64 = 0
  var currency: String? = nil
  var accountType: String? = nil
  var bankName: String? = nil
  var lastFour: String? = nil
  var statementIBAN: String? = nil
  var additionalCardMasks: [String]? = nil
  var reconciliationDate: Date? = nil
  var reconciliationNet: Int64? = nil
  var reconciliationEstimated: Bool? = nil
  var creditLimit: Int64? = nil
  var hiddenInAccounts: Bool? = nil
  var hiddenInOverview: Bool? = nil
  var excludedFromTotals: Bool? = nil
  var hideAmounts: Bool? = nil
  var cardOptions: AccountCardOptions? = nil
  var code: String { currency ?? "UAH" }
  var isCredit: Bool { accountType == "credit" }
  var limit: Int64 { isCredit ? max(0,creditLimit ?? 0) : 0 }
  var typeName: String { isCredit ? "Кредитна картка" : accountType == "debit" ? "Дебетова картка" : id == cash || accountType == "cash" ? "Готівка" : "Інший рахунок" }
}
// Original bank legs of a confirmed grouped conversion; not separate ledger movements.
struct FinamiBankPart: Codable, Equatable {
  var key: String
  var date: Date
  var amount: Int64
  var note: String
  var importBatch: String?
  var sourceBank: String?
  var originalAmount: Int64?
  var originalCurrency: String?
  var postingDate: Date?
}
/// The type and the category of a refund before it took those of its purchase.
struct FinamiRefundPrior: Codable, Equatable {
  var kind: Kind
  var category: String
  var reviewed: Bool?
  /// The category that the link has set. Another one was chosen by the person later.
  var linkedCategory: String
}
/// A part of one purchase that belongs to another category. The rest stays in the category of the operation.
struct FinamiSplitPart: Codable, Equatable {
  var category: String
  var amount: Int64
}
struct Operation: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var kind: Kind = .expense
  var amount: Int64 = 0
  var date = Date()
  var category = "Інше"
  var note = ""
  var account = cash
  var destination = ""
  var bankKey: String? = nil
  var destinationBankKey: String? = nil
  var groupedBankParts: [FinamiBankPart]? = nil
  var refundOriginalID: String? = nil
  // What the refund was before it was linked to a purchase. See finamiUnlinkRefund.
  var refundPrior: FinamiRefundPrior? = nil
  var statementIBAN: String? = nil
  var bankPostingDate: Date? = nil
  /// The date of the statement row that confirms an operation recorded before it. The key of a bank with its own numbers has no date.
  var bankRowDate: Date? = nil
  var bankPostingKnown: Bool? = nil
  var creditContractSuffix: String? = nil
  var destinationBankNote: String? = nil
  var mergedImportBatches: [String]? = nil
  var sourceBank: String? = nil
  var originalAmount: Int64? = nil
  var originalCurrency: String? = nil
  var bankFee: Int64? = nil
  // Taken before the money arrived, in the entry currency: originalAmount is the sum before it, amount is what was received.
  var entryFee: Int64? = nil
  var sourceMinor: Int64? = nil
  var destinationMinor: Int64? = nil
  var entryCurrency: String? = nil
  var exchangeRate: String? = nil
  var importBatch: String? = nil
  var bankMCC: Int? = nil
  var bankType: String? = nil
  var classificationReviewed: Bool? = nil
  var captureSource: String? = nil
  // Only event identifiers and their sources, never the notification contents.
  var matchedCaptureSources: [String: String]? = nil
  var scanFingerprint: String? = nil
  var scanImageID: String? = nil
  var tags: [String]? = nil
  // Optional for backward-compatible decoding; the underlying transfer accounting stays unchanged.
  var cashWithdrawal: Bool? = nil
  var receiptTreatment: FinamiReceiptTreatment? = nil
  var receiptExpenseCategory: String? = nil
  // Only sums by category read this. The operation stays one ledger record with one sum. Read it through `splitParts`.
  var split: [FinamiSplitPart]? = nil
  /// Ф3 (2026-12-26): the photo of the receipt, a name in `scanFileHashes`. `scanImageID` is another thing: the record itself came from a screenshot.
  var receiptID: String? = nil
  var isReimbursement: Bool { kind == .receipt && receiptTreatment == .reimbursement && refundOriginalID != nil && receiptExpenseCategory != nil }
  var countsAsIncome: Bool { kind == .income || (kind == .receipt && receiptTreatment == .income) }
  var incomeValue: Int64 { countsAsIncome ? amount : 0 }
  var requiresReview: Bool { kind.needsReview || (kind == .receipt && (receiptTreatment == nil || receiptTreatment == .pending || (receiptTreatment == .reimbursement && !isReimbursement) || category == "Без категорії")) }
  var needsCaptureAttention: Bool { requiresReview || (captureSource != nil && (kind == .expense || kind == .income) && category == "Без категорії") }
  var displayKindTitle: String { cashWithdrawal == true && (kind == .transfer || kind == .movementOut) ? "Зняття готівки" : kind.title }
  var signedNative: Int64 { kind.incoming ? (sourceMinor ?? amount) : -(sourceMinor ?? amount) }
  // Only count an embedded fee separately when it is demonstrably part of a non-expense debit.
  var neutralFee: Int64 {
    guard !kind.incoming, kind != .expense, kind != .transfer, sourceBank == "А-БАНК", originalCurrency == "UAH", let originalAmount, let bankFee, bankFee > 0, originalAmount == amount - bankFee else {return 0}
    return bankFee
  }
  var sourceLabel: String {
    if let captureSource, !captureSource.isEmpty { return captureSource }
    if sourceBank != nil || bankKey != nil || groupedBankParts != nil || destinationBankKey != nil { return "Банківська виписка" }
    if scanImageID != nil || scanFingerprint != nil { return "Сканування" }
    if importBatch != nil { return "Імпорт" }
    return "Ручний / невідоме джерело"
  }
  var expenseValue: Int64 { kind == .expense ? amount : kind == .refund || isReimbursement ? -amount : neutralFee }
  var expenseGroup: String { if isReimbursement { return receiptExpenseCategory ?? "Без категорії" }; return kind == .expense || kind == .refund ? category : "🏦 Комісії" }
  /// The saved parts, or none when they no longer fit the sum: then the purchase is whole again and nothing is lost.
  var splitParts: [FinamiSplitPart] {
    guard kind == .expense, let split, !split.isEmpty else { return [] }
    var rest = amount
    for part in split {
      guard !part.category.isEmpty, part.amount > 0, part.amount < rest else { return [] }
      rest -= part.amount
    }
    return split
  }
  /// Every category of the net expense once. An ordinary operation has exactly one and makes no array for its parts.
  func eachShare(_ body: (String, Int64) -> Void) {
    let whole = expenseValue
    guard whole != 0 else { return }
    let parts = split == nil ? [] : splitParts
    guard !parts.isEmpty else { body(expenseGroup, whole); return }
    body(category, parts.reduce(whole) { $0 - $1.amount })
    for part in parts { body(part.category, part.amount) }
  }
  var shares: [FinamiSplitPart] {
    var result: [FinamiSplitPart] = []
    eachShare { category, amount in
      if let index = result.firstIndex(where: { $0.category == category }) { result[index].amount += amount } else { result.append(.init(category: category, amount: amount)) }
    }
    return result
  }
  func share(of name: String) -> Int64 {
    if split == nil { return expenseGroup == name ? expenseValue : 0 }
    var result: Int64 = 0
    eachShare { if $0 == name { result += $1 } }
    return result
  }
  /// The shares of a part of the expense, such as what left own money. The main category is counted first.
  func shares(upTo limit: Int64) -> [FinamiSplitPart] {
    var left = limit
    return shares.compactMap { share in
      let amount = min(share.amount, left)
      guard amount > 0 else { return nil }
      left -= amount
      return .init(category: share.category, amount: amount)
    }
  }
  /// What the editor saves: parts that no longer fit go, and a part of the new main category joins it.
  var splitSettled: [FinamiSplitPart]? {
    let rest = splitParts.filter { $0.category != category }
    return rest.isEmpty ? nil : rest
  }
  /// «Продукти + ще 2» for a row.
  var categoryLabel: String { let parts = splitParts; return parts.isEmpty ? category : category + " + ще \(parts.count)" }
  /// All the categories for an export; the sums only when the export shows sums.
  func categoryText(_ money: ((Int64) -> String)?) -> String {
    splitParts.isEmpty ? category : shares.map { share in share.category + (money.map { " " + $0(share.amount) } ?? "") }.joined(separator: " + ")
  }
}

/// «2 грудня 2026 р.», for messages.
func finamiFullDate(_ date: Date) -> String {
    date.formatted(Date.FormatStyle(locale: Locale(identifier: "uk_UA")).day().month(.wide).year())
}
extension Operation {
  /// The amount in the currency of the purchase. nil: the bank named another currency without its amount, so the hryvnia sum
  /// must not be shown as dollars.
  var originalMinor: Int64? { (originalCurrency ?? "UAH").uppercased() == "UAH" ? originalAmount ?? amount : originalAmount }
}
/// The amount of the shop in its own currency, when an account in another currency was charged. nil: the bank did not say.
struct FinamiForeignAmount: Hashable {
  let amount: Int64
  let currency: String
  /// account: the currency of the account. Banks write the amount with a minus too.
  init?(_ operation: Operation, account: String) {
    guard let amount = operation.originalAmount, amount != 0, amount != .min, let currency = operation.originalCurrency?.uppercased(), currency != account else { return nil }
    self.amount = abs(amount)
    self.currency = currency
  }
}
/// The start of tomorrow. Operations from then on are planned: they are not spent or received yet.
func finamiPlannedFrom(_ now: Date, calendar: Calendar = .current) -> Date {
  let today = calendar.startOfDay(for: now)
  return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
}
/// The first refund or compensation whose link to its purchase is not valid.
private func finamiBrokenRefund(_ operations: [Operation], accountCodes: [String: String]?) -> Operation? {
    if let lost = operations.first(where: { $0.kind == .receipt && $0.receiptTreatment == .reimbursement && $0.refundOriginalID == nil }) { return lost }
    let linked = operations.filter { $0.refundOriginalID != nil }
    if linked.isEmpty { return nil }
    let lookup = Dictionary(operations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var sums: [String: Int64] = [:]
    for o in linked {
        guard let id = o.refundOriginalID, let original = lookup[id], original.kind == .expense, original.date <= o.date, o.signedNative > 0 else { return o }
        if o.kind == .receipt {
            guard o.receiptTreatment == .reimbursement, finamiCanCompensate(o, original),
                  accountCodes.map({ $0[o.account] == "UAH" && $0[original.account] == "UAH" }) ?? true else { return o }
        } else {
            guard o.kind == .refund, original.account == o.account else { return o }
        }
        let (sum, overflow) = (sums[id] ?? 0).addingReportingOverflow(o.signedNative)
        guard !overflow, sum <= -original.signedNative else { return o }
        sums[id] = sum
    }
    return nil
}
/// Why a purchase cannot be deleted or changed: which refund holds it and what to do. Without amounts, because it is
/// shown even when they are hidden. nil: every link is valid. The amounts must already be checked.
func finamiRefundConflict(_ operations: [Operation], accountCodes: [String: String]? = nil) -> String? {
    guard let o = finamiBrokenRefund(operations, accountCodes: accountCodes) else { return nil }
    let name = o.note.isEmpty ? o.kind.title : o.note
    let link = "«\(name)» (\(finamiFullDate(o.date)))"
    if o.kind == .receipt {
        return "Зміну не збережено: з покупкою пов’язано компенсацію \(link). Спочатку відкрий це надходження й зміни «У звітах» або вибери іншу витрату."
    }
    return "Зміну не збережено: з покупкою пов’язано повернення \(link). Спочатку відв’яжи його: «Звірка повернень покупок» у майстрі звірки."
}

// Shared ledger invariants, used by validation on load, save and restore.
func finamiValidGroupedBankParts(_ o:Operation)->Bool {
    guard let parts=o.groupedBankParts else{return true}
    guard o.kind == .transfer, o.account != o.destination, o.destinationBankKey == nil, !parts.isEmpty,Set(parts.map(\.key)).count==parts.count,parts.allSatisfy({!$0.key.isEmpty && $0.key != o.bankKey && $0.date.timeIntervalSinceReferenceDate.isFinite && $0.amount>0 && $0.amount<=1_000_000_000_000}) else{return false}
    var sum:Int64=0
    for p in parts {let (value,overflow)=sum.addingReportingOverflow(p.amount);guard !overflow,value<=1_000_000_000_000 else{return false};sum=value}
    return sum==(o.destinationMinor ?? o.amount)
}

// A compensation is a distinct incoming operation, not a new debit or bank refund.
func finamiCanCompensate(_ receipt: Operation, _ original: Operation) -> Bool {
    receipt.kind == .receipt && original.kind == .expense && receipt.id != original.id && original.date <= receipt.date &&
    (receipt.entryCurrency ?? receipt.originalCurrency ?? "UAH") == "UAH" && (original.entryCurrency ?? original.originalCurrency ?? "UAH") == "UAH" &&
    receipt.amount > 0 && receipt.signedNative == receipt.amount && original.amount > 0 && original.signedNative == -original.amount && receipt.amount <= original.amount
}
func finamiSynchronizeRefundLinks(_ operations:inout [Operation], accountCodes: [String:String]? = nil, validateOnly: Bool = false)->Bool {
    // Validate the whole candidate before propagating derived category names.
    guard finamiBrokenRefund(operations, accountCodes: accountCodes) == nil else { return false }
    let linked=operations.indices.filter{operations[$0].refundOriginalID != nil}
    if linked.isEmpty || validateOnly { return true }
    let lookup=Dictionary(operations.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
    for i in linked {
        if let id=operations[i].refundOriginalID,let original=lookup[id] {
            // A refund for one part of a split purchase stays with that part.
            let parts = original.splitParts
            if operations[i].kind == .receipt {
                if !parts.contains(where: { $0.category == operations[i].receiptExpenseCategory }) { operations[i].receiptExpenseCategory = original.category }
            } else if !parts.contains(where: { $0.category == operations[i].category }) { operations[i].category=original.category }
        }
    }
    return true
}

