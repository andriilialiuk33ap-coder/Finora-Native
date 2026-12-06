import Foundation

// Shared limits for persisted data and standalone financial previews. An absolute
// magnitude budget bounds every partial sum, in every order, including subtraction
// around reconciliation anchors. Never clamp a financial value to Int64 extrema.
enum FinamiLedgerBounds {
  static let amountLimit: Int64 = 1_000_000_000_000
  static let aggregateLimit = Int64.max / 512

  struct Envelope {
    private var used: Int64 = 0
    mutating func include(_ value: Int64, signed: Bool = false) -> Bool {
      guard value >= (signed ? -FinamiLedgerBounds.amountLimit : 0),
            value <= FinamiLedgerBounds.amountLimit else { return false }
      let magnitude = value < 0 ? -value : value
      let (next, overflow) = used.addingReportingOverflow(magnitude)
      guard !overflow, next <= FinamiLedgerBounds.aggregateLimit else { return false }
      used = next
      return true
    }
  }

  // Arithmetic check only, not a replacement for full database/link validation.
  static func supports(operations: [Operation], accounts: [Account]) -> Bool {
    var envelope = Envelope()
    for a in accounts {
      guard envelope.include(a.opening, signed: true),
            envelope.include(a.reconciliationNet ?? 0, signed: true),
            envelope.include(a.creditLimit ?? 0) else { return false }
    }
    for o in operations {
      guard o.amount > 0, (o.sourceMinor ?? o.amount) > 0, (o.destinationMinor ?? o.amount) > 0,
            envelope.include(o.amount), envelope.include(o.sourceMinor ?? 0),
            envelope.include(o.destinationMinor ?? 0), envelope.include(o.bankFee ?? 0, signed: true),
            envelope.include(o.originalAmount ?? 0, signed: true),
            finamiValidGroupedBankParts(o) else { return false }
      for p in o.groupedBankParts ?? [] {
        guard envelope.include(p.amount), envelope.include(p.originalAmount ?? 0, signed: true) else { return false }
      }
    }
    return true
  }
}

// Derived, in-memory ledger index. Never persisted or used as a source of truth.
struct FinamiLedgerIndex {
  private var deltas: [String: Int64] = [:]
  private var histories: [String: [Operation]] = [:]
  private var anchors: [String: Date] = [:]
  private var anchoredDeltas: [String: Int64] = [:]
  // The latest date of every account, also of bank parts.
  private var latest: [String: Date] = [:]
  // For Store data that already passed FinamiDatabaseSafety. For an unvalidated
  // proposal use checking:accounts: and query only those checked accounts.
  init?(checking operations: [Operation], accounts: [Account]) {
    guard FinamiLedgerBounds.supports(operations: operations, accounts: accounts) else { return nil }
    self.init(operations: operations, accounts: accounts)
  }
  init(operations: [Operation], accounts:[Account] = []) {
    for a in accounts { if let date=a.reconciliationDate,a.reconciliationNet != nil {anchors[a.id]=date} }
    for o in operations {
      record(o, account: o.account)
      if o.kind == .transfer, o.destination != o.account {
        record(o, account: o.destination)
      }
    }
  }
  // Current and historical positions use exactly the same native movement rules.
  private mutating func record(_ o: Operation, account: String) {
    histories[account, default: []].append(o)
    var last = o.date
    for part in o.groupedBankParts ?? [] { last = max(last, part.date) }
    if last > (latest[account] ?? .distantPast) { latest[account] = last }
    deltas[account, default: 0] += Self.movement(o, account: account, after: nil, until: nil)
    if let anchor = anchors[account] {
      anchoredDeltas[account, default: 0] += Self.movement(o, account: account, after: anchor, until: nil)
    }
  }
  // Bank legs retain their actual timestamps for historical balances. Cash Flow uses the same rule for one day.
  static func movement(_ o:Operation,account:String,after:Date?,until:Date?)->Int64 {
    func includes(_ date:Date)->Bool {(after.map{date>$0} ?? true) && (until.map{date<=$0} ?? true)}
    var value:Int64=0
    if o.account==account,includes(o.date){value += o.signedNative}
    if o.kind == .transfer,o.destination==account {
      if let parts=o.groupedBankParts {for p in parts where includes(p.date) {value += p.amount}}
      else if includes(o.date){value += o.destinationMinor ?? o.amount}
    }
    return value
  }
  func balance(_ a: Account) -> Int64 {
    if let date=a.reconciliationDate,let net=a.reconciliationNet {
      if anchors[a.id]==date {return net+(anchoredDeltas[a.id] ?? 0)}
      return net+history(a.id).reduce(0){$0+Self.movement($1,account:a.id,after:date,until:nil)}
    }
    return a.opening + (deltas[a.id] ?? 0)
  }
  func balanceAt(_ a:Account,date:Date)->Int64 {
    let rows=history(a.id)
    if let anchor=a.reconciliationDate,let net=a.reconciliationNet {
      var delta: Int64 = 0
      if date>=anchor {
        for o in rows { delta += Self.movement(o,account:a.id,after:anchor,until:date) }
        return net + delta
      }
      for o in rows { delta += Self.movement(o,account:a.id,after:date,until:anchor) }
      return net - delta
    }
    var delta: Int64 = 0
    for o in rows { delta += Self.movement(o,account:a.id,after:nil,until:date) }
    return a.opening + delta
  }
  /// The same as balanceAt. Usually nothing is dated after today, and then the history is not read again. Without later
  /// operations the balance cannot change, so this is also true before a control balance with a later date.
  func balanceUntil(_ a: Account, date: Date) -> Int64 {
    if let last = latest[a.id], last > date { return balanceAt(a, date: date) }
    return balance(a)
  }
  func history(_ id: String) -> [Operation] { histories[id] ?? [] }
}
// Native currency amounts, matching the existing ledger convention. Transfers
// appear in activity but never inflate income or spending.
struct AccountActivity {
  let accountID: String
  let history: [Operation]
  let income: Int64
  let spending: Int64
  let count: Int
  init?(checkingAccount account: Account, operations: [Operation], month: Date, calendar: Calendar = .current) {
    guard FinamiLedgerBounds.supports(operations: operations, accounts: [account]) else { return nil }
    self.init(account: account, operations: operations, month: month, calendar: calendar)
  }
  // Store passes already validated history. Count transfers but do not classify
  // their principal as income/spending; preserve native units and fee rules.
  init(account: Account, operations: [Operation], month: Date, calendar: Calendar = .current) {
    accountID = account.id
    history = operations.filter { $0.account == account.id || ($0.kind == .transfer && $0.destination == account.id) }.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    var periodCount = 0
    var periodIncome: Int64 = 0
    var periodSpending: Int64 = 0
    for o in history where calendar.isDate(o.date, equalTo: month, toGranularity: .month) {
      periodCount += 1
      guard o.account == account.id else { continue }
      let native = o.sourceMinor ?? o.amount
      if o.countsAsIncome { periodIncome += native }
      if o.kind == .expense { periodSpending += native }
      else if o.kind == .refund || o.isReimbursement { periodSpending -= native }
      else if account.code == "UAH" { periodSpending += o.neutralFee }
    }
    count = periodCount
    income = periodIncome
    spending = periodSpending
  }
  func signed(_ o: Operation) -> Int64 {
    if o.kind == .transfer && o.destination == accountID { return o.destinationMinor ?? o.amount }
    return o.signedNative
  }
}
func finamiOrderedAccounts(_ accounts: [Account]) -> [Account] {
  accounts.enumerated().sorted { lhs, rhs in
    let l = lhs.element.cardOptions, r = rhs.element.cardOptions
    let lp = l?.pinned == true, rp = r?.pinned == true
    if lp != rp { return lp }
    let lo = l?.order ?? Int.max, ro = r?.order ?? Int.max
    if lo != ro { return lo < ro }
    return lhs.offset < rhs.offset
  }.map(\.element)
}
