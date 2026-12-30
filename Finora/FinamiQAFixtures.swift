import Foundation

#if DEBUG && targetEnvironment(simulator)
/// Synthetic data only. Never compiled into the release app.
enum FinamiQAFixtures {
    static func reset(file: URL, settingsFile: URL) throws {
        let manager = FileManager.default
        if ProcessInfo.processInfo.arguments.contains("--finami-qa"), ProcessInfo.processInfo.arguments.contains("--finami-qa-reset") {
          if manager.fileExists(atPath:file.path) { try manager.removeItem(at:file) }
          try? manager.removeItem(at:settingsFile)
          for name in ["FinamiUnfinishedSaves.json", "FinamiReminderSync.json", "FinamiOperationDraft.json", "FinamiUnfinishedSaves.json.damaged", "FinamiReminderSync.json.damaged"] {
            try? manager.removeItem(at: file.deletingLastPathComponent().appendingPathComponent(name))
          }
          UserDefaults.standard.removeObject(forKey: "finami.wallet.selected")
          UserDefaults.standard.removeObject(forKey: FinamiExportStamp.key)
          // C1: UI tests start on the current month.
          UserDefaults.standard.removeObject(forKey: FinamiFocusMonth.key)
          // Only synthetic QA paths are cleared.
          try? manager.removeItem(at: FinamiScanStorage.files(for: file).folder)
          try? manager.removeItem(at: FinamiLocalSnapshots.folder(for: file))
          // Clean only the synthetic queue entry, never a real captured payment.
          if let folder = try? CaptureInbox.folder() {
            try? manager.removeItem(at: folder.appendingPathComponent("00000000-0000-4000-8000-000000000068.json"))
          }
        }
    }
    // Store calls this only after validation and refund-link synchronization.
    // A selection in @AppStorage alone does not write the synthetic ledger.
    /// Noon of calendar days, so a launch at another minute has the same rows, also around the change of the clock.
    static func shiftDay(_ days: Int) -> Date {
        let cal = Calendar.current, day = cal.date(byAdding: .day, value: days, to: Date()) ?? Date()
        return cal.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
    }
    /// The statement of «--finami-qa-shift-fixture».
    static func shiftedRows() -> [BankRow] {
        (0..<7).map { BankRow(source: "QA Bank", date: shiftDay($0 - 9), signed: -43120, note: "QA Silpo 123") }
    }
    // Persist the initial fixture so a launch without --finami-qa-reset can reopen it.
    static func persistIfMissing(_ loaded: Database, file: URL, arguments: [String] = ProcessInfo.processInfo.arguments) throws {
        guard arguments.contains("--finami-qa"),
              file.deletingLastPathComponent().lastPathComponent == "FinamiUITestData",
              !FileManager.default.fileExists(atPath: file.path) else { return }
        try FinamiDiskWriteGate.withLock(file: file) {
            guard !FileManager.default.fileExists(atPath: file.path) else { return }
            try JSONEncoder().encode(loaded).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
    static func populate(_ loaded: inout Database, file: URL) throws {
        let manager = FileManager.default
        if ProcessInfo.processInfo.arguments.contains("--finami-qa"), !manager.fileExists(atPath:file.path) {
          if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--finami-qa-concept"), ProcessInfo.processInfo.arguments.indices.contains(index + 1) {
            // «finamiAccent» is the look of the tests; the others are names of removed designs, which open «Акцент».
            let variants = ["finamiAccent": "Finami Accent", "horizon": "Horizon", "bento": "Bento Focus", "ivoryLedger": "Ivory Ledger", "wallet": "Wallet Stack"]
            let args = ProcessInfo.processInfo.arguments
            if let name = variants[args[index + 1]] {
                var p = AppearancePreferences()
                p.selectStudioLayout("Finami Accent")
                p.mode = "preset"; p.font = "preset"; p.designReportCharts = nil
                p.modernCompactSpacing = false
                p.setDesignStyle("minimal", for: "editor")
                p.setDesignStyle("paymentTimeline", for: "upcoming")
                p.design = name
                p.designDashboard = args.contains("--finami-qa-pro") ? "analytics" : "premium"
                p.showIncome = true; p.showExpenses = true; p.hideAmounts = false; p.noCharts = false
                p.accountsMode = "all"; p.qualityQuickActions = args.contains("--finami-qa-action-center")
                // 9: a hidden subscription hides operation totals, but no longer the sums of account balances.
                if args.contains("--finami-qa-hidden-concept-subscription") { p.designHiddenSubscriptions = ["qa-concept-sub"] }
                loaded.preferences = p
                loaded.dashboard = DashboardItem.defaults.map { item in
                    var value = item
                    value.enabled = [.ownFunds, .accounts, .cashflow, .budget, .forecast, .categories, .obligations, .subscriptions, .recent].contains(item.kind)
                        || (item.kind == .attention && p.qualityQuickActions == true)
                    return value
                }
                loaded.accounts = [Account(id: "qa-concept-card", name: "Демо картка", opening: 8000000, accountType: "debit", lastFour: "1234"), Account(id: "qa-concept-cash", name: "Готівка", opening: 465000, accountType: "cash")]
                if args.contains("--finami-qa-credit-account") { loaded.accounts.append(Account(id: "qa-concept-credit", name: "Демо кредитка", opening: -230000, accountType: "credit", creditLimit: 2000000)) }
                loaded.operations = [Operation(kind: .expense, amount: 17900, category: "📺 Підписки", note: "YouTube Premium", account: "qa-concept-card"), Operation(kind: .expense, amount: 13400, category: "🚕 Таксі", note: "Таксі", account: "qa-concept-card"), Operation(kind: .expense, amount: 84200, category: "🛒 Продукти", note: "Продукти", account: "qa-concept-card"), Operation(kind: .income, amount: 200000, category: "💼 Зарплата", account: "qa-concept-card")]
                if args.contains("--finami-qa-hidden-account") { loaded.accounts[1].hiddenInOverview = true }
                if args.contains("--finami-qa-masked-account") { loaded.accounts[1].hideAmounts = true }
                loaded.limits = ["🛒 Продукти": 100000, "🚕 Таксі": 20000, "📺 Підписки": 20000]
                loaded.obligations = [Obligation(id: "qa-concept-loan", kind: .installment, name: "Ноутбук · демо", target: 1200000, paid: 600000, monthly: 100000, due: Date().addingTimeInterval(3 * 86400))]
                loaded.subscriptions = [SubscriptionRecord(id: "qa-concept-sub", name: "YouTube Premium", amount: 17900, next: Date().addingTimeInterval(5 * 86400))]
                if args.contains("--finami-qa-health-fixture") {
                    // A weekly payment since 1800 has more dates than one answer may contain.
                    let old = Calendar(identifier: .gregorian).date(from: DateComponents(year: 1800, month: 1, day: 1)) ?? Date()
                    loaded.subscriptions?.append(SubscriptionRecord(id: "qa-health-old", name: "QA old date", amount: 100, period: .week, next: old))
                }
                if args.contains("--finami-qa-cash-fixture") {
                    // Two months of ordinary spending, and an income recorded with a later date that is not available yet.
                    let cal = Calendar.current
                    loaded.operations += (1...70).compactMap { offset in
                        cal.date(byAdding: .day, value: -offset, to: Date()).map { Operation(kind: .expense, amount: 30000, date: $0, category: "🛒 Продукти", note: "QA Shop", account: "qa-concept-cash") }
                    }
                    loaded.accounts[1].opening += 70 * 30000
                    if let later = cal.date(byAdding: .day, value: 10, to: Date()) {
                        loaded.operations.append(Operation(id: "qa-cash-later", kind: .income, amount: 5000000, date: later, category: "💼 Зарплата", note: "QA Later income", account: "qa-concept-card"))
                    }
                }
                // More than the budget and the income, so the titles about it are really tested.
                if args.contains("--finami-qa-overspent") {
                    loaded.operations.append(Operation(kind: .expense, amount: 500000, category: "🏠 Дім", note: "QA Repair", account: "qa-concept-card"))
                }
                // Due today, so it is always in this month. There is no exchange rate.
                if args.contains("--finami-qa-dollar-payment") {
                    loaded.subscriptions?.append(SubscriptionRecord(id: "qa-dollar-sub", name: "QA Dollars", amount: 2000, currency: "USD", next: Date()))
                }
                loaded.budget = 180000
                loaded.dashboard = [.ownFunds, .accounts, .subscriptions, .installments, .categories, .recent, .cashflow, .budget, .statistics, .fees, .savings].map { DashboardItem(kind: $0, enabled: true, size: .medium) }
            }
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-hidden-subscription-fixture") {
            let r = SubscriptionRecord(id: "qa-private-subscription", name: "QA Private Subscription", amount: 123456)
            loaded.subscriptions = [r]
            loaded.paidRecords = [FinamiPaidRecord(id: "qa-private-history", paymentID: r.id, scheduledDate: Date(), paidDate: Date(), amount: 654321, currency: "UAH")]
            var p = AppearancePreferences()
            p.designHiddenSubscriptions = [r.id]
            loaded.preferences = p
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-recurring-fixture") {
            loaded.accounts.append(Account(id:"qa-recurring",name:"QA subscription card",opening:100000))
            let cal = Calendar.current
            loaded.operations = [-2,-1,0].map { offset in
                Operation(kind:.expense,amount:10000,date:cal.date(byAdding:.month,value:offset,to:Date().addingTimeInterval(-86400)) ?? Date(),category:"📺 Підписки",note:"QA Streaming",account:"qa-recurring")
            }
          }
          let matchPurchase = ProcessInfo.processInfo.arguments.contains("--finami-qa-match-fixture")
          if matchPurchase || ProcessInfo.processInfo.arguments.contains("--finami-qa-repeat-fixture") {
            loaded.accounts.append(Account(id: "qa-match-card", name: "QA Match", opening: 50000))
            loaded.operations = [Operation(id: "qa-first-expense", kind: .expense, amount: 2500,
                                           category: "☕ Кава", note: "QA Coffee", account: "qa-match-card")]
            if matchPurchase {
              let event = CapturedPayment(id: "00000000-0000-4000-8000-000000000068", account: "qa-match-card",
                  currency: "UAH", minor: 2500, merchant: "QA Coffee", source: "Apple Pay", incoming: false, clearPurchase: true)
              try CaptureInbox.enqueue(event, in: CaptureInbox.folder())
            }
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-inbox-fixture") {
            loaded.accounts.append(Account(id: "qa-inbox-card", name: "QA Inbox Card"))
            let event = CapturedPayment(id: "00000000-0000-4000-8000-000000000068", account: "qa-inbox-card", currency: "UAH", minor: 12345, merchant: "QA Inbox Shop", source: "Apple Pay", incoming: false, clearPurchase: true)
            try CaptureInbox.enqueue(event, in: CaptureInbox.folder())
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-inbox-saved-category-fixture") {
            loaded.accounts.append(Account(id: "qa-saved-category-card", name: "QA Saved Capture Card", opening: 100000))
            var operation = Operation(id: "qa-saved-inbox-category", kind: .expense, amount: 12345,
                                      category: "Без категорії", note: "QA Saved Inbox Shop", account: "qa-saved-category-card")
            operation.captureSource = "Apple Pay"
            operation.sourceMinor = operation.amount
            operation.entryCurrency = "UAH"
            operation.originalAmount = operation.amount
            operation.originalCurrency = "UAH"
            loaded.operations = [operation]
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-home-review-fixture") {
            loaded.accounts.append(Account(id:"qa-review-account",name:"QA Review"))
            loaded.operations = [
              Operation(id:"qa-review-in",kind:.unclassifiedCredit,amount:10000,note:"QA Unclassified credit",account:"qa-review-account"),
              Operation(id:"qa-review-out",kind:.unclassifiedDebit,amount:5000,note:"QA Unclassified debit",account:"qa-review-account"),
              Operation(id:"qa-reviewed",kind:.income,amount:20000,note:"QA Already classified",account:"qa-review-account"),
              Operation(id:"qa-review-previous",kind:.unclassifiedDebit,amount:3000,date:Calendar.current.date(byAdding:.month,value:-1,to:Date()) ?? Date(),note:"QA Previous month",account:"qa-review-account")
            ]
            loaded.dashboard = [.init(kind:.review,enabled:true,size:.medium)]
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-reports-fixture") {
            loaded.accounts.append(Account(id:"qa-pumb",name:"QA Pumb"))
            loaded.accounts.append(Account(id:"qa-otp",name:"QA OTP"))
            loaded.operations = [Operation(kind:.expense,amount:30000,account:"qa-pumb"),Operation(kind:.income,amount:100000,account:"qa-pumb"),Operation(kind:.expense,amount:10000,account:"qa-otp"),Operation(kind:.income,amount:20000,account:"qa-otp")]
            var p = AppearancePreferences(); p.reportsShowComparison=false; p.reportsShowCategories=false; p.reportsShowChart=false; loaded.preferences=p
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-design-fixture") {
            loaded.accounts = [Account(id:"qa-design-credit",name:"QA Credit Card",opening:-10000,accountType:"credit",creditLimit:100000),Account(id:"qa-design-debit",name:"QA Debit",opening:50000,accountType:"debit")]
            var p=AppearancePreferences();p.modernAccountGrid=true;p.designLayout="grid";p.accountsMode="all";loaded.preferences=p
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-home-accounts-fixture") {
            loaded.accounts = [Account(id:"qa-home-account",name:"QA Home Account",opening:50000,accountType:"debit")]
            var p = AppearancePreferences(); p.modernAccountGrid = true; p.designLayout = "grid"; loaded.preferences = p
            loaded.dashboard = [.init(kind:.accounts,enabled:true,size:.medium)]
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-upcoming-fixture") {
            loaded.obligations = (1...6).map { i in Obligation(id: "qa-upcoming-" + String(i), kind: .installment, name: "QA payment " + String(i), target: 100000, monthly: 10000, due: Date().addingTimeInterval(Double(i) * 86400)) }
            loaded.dashboard = [.init(kind: .obligations, enabled: true, size: .large)]
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-shift-fixture") {
            // Seven purchases of seven days. The bank dated them a day later, and six rows are saved with the purchase of the next day.
            loaded.accounts.append(Account(id: "qa-shift-card", name: "QA Shift", opening: 1_000_000))
            let rows = shiftedRows()
            loaded.operations = rows.indices.map { i in
              var o = Operation(id: "qa-shift-\(i)", kind: .expense, amount: 43120, date: shiftDay(i - 10), category: "Продукти", note: "QA Silpo", account: "qa-shift-card")
              if i > 0 { o.bankKey = rows[i - 1].key }
              return o
            }
          }
          if ProcessInfo.processInfo.arguments.contains("--finami-qa-payment-fixture") || ProcessInfo.processInfo.arguments.contains("--finami-qa-link-fixture") {
            loaded.accounts.append(Account(id:"qa-card",name:"QA Card",opening:100000))
            loaded.obligations.append(Obligation(id:"qa-loan",kind:.installment,name:"QA installment",target:30000,paid:10000,monthly:10000,due:Date().addingTimeInterval(-86400)))
            if ProcessInfo.processInfo.arguments.contains("--finami-qa-link-fixture") { loaded.operations.append(Operation(kind:.creditRepayment,amount:10000,note:"QA existing debit",account:"qa-card")) }
          }
        }
    }
}
#endif
