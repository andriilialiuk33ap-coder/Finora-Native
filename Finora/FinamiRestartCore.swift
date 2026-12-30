import Foundation

/// Build from a new ledger so new import metadata cannot accidentally survive a restart.
enum FinamiRestartMode: String, CaseIterable, Identifiable {
    case ledger, full
    var id: String { rawValue }
    var title: String { self == .ledger ? "Почати облік заново" : "Повне скидання бази" }
    func make(from old: Database) -> Database {
        var result = Database()
        guard self == .ledger else { return result }
        result.obligations = old.obligations
        result.removedInstallments = old.removedInstallments
        result.subscriptions = old.subscriptions
        result.reminders = old.reminders
        result.paymentPhotos = old.paymentPhotos
        result.paidRecords = old.paidRecords?.map {
            var paid = $0
            paid.accountID = nil
            paid.operationID = nil
            paid.chargedAmount = nil
            paid.chargedCurrency = nil
            paid.differentFrom = nil
            return paid
        }
        result.expenseCategories = old.expenseCategories
        result.incomeCategories = old.incomeCategories
        result.receiptCategories = old.receiptCategories
        result.hiddenExpenseCategories = old.hiddenExpenseCategories
        result.hiddenIncomeCategories = old.hiddenIncomeCategories
        result.categoryParents = old.categoryParents
        result.budget = old.budget
        result.limits = old.limits
        result.limitCarry = old.limitCarry
        result.merchantRules = old.merchantRules
        result.forecast = old.forecast
        result.dismissedRecurringSuggestions = old.dismissedRecurringSuggestions
        // Keep category and direction hints. Never route a new event to a deleted account.
        if let lessons = old.captureLessons {
            result.captureLessons = FinamiCaptureLessons(lessons.items.mapValues { lesson in
                var hint = lesson
                hint.account = nil
                return hint
            })
        }
        // shopPairs is proof by bank-linked operation IDs, not an independent category rule.
        // The journal and those IDs are erased together. Do not invent replacements.
        result.currencyPreferences = old.currencyPreferences
        result.preferences = old.preferences
        // Preserve local payment privacy before the account and operation links disappear.
        // Global masking is independent and must not turn into permanent per-payment masks.
        let hiddenAccounts = Set(old.accounts.filter { $0.hideAmounts == true }.map(\.id))
        let existing = Set(old.preferences?.designHiddenSubscriptions ?? [])
        // Freeze the original links. A newly masked contract must not mask the
        // next contract through a different debit in a legacy backup.
        let linked = Set((old.paidRecords ?? []).lazy.filter { existing.contains($0.paymentID) }.compactMap(\.operationID))
        if !hiddenAccounts.isEmpty || !linked.isEmpty {
            let policy = FinamiPrivacyPolicy(global: false, maskedAccounts: hiddenAccounts,
                                             maskedOperations: linked, hiddenSubscriptions: !existing.isEmpty)
            let visibleOperations: Set<String> = hiddenAccounts.isEmpty ? [] :
                Set(old.operations.lazy.filter { !policy.masks($0) }.map(\.id))
            var hidden = existing
            for record in old.paidRecords ?? [] {
                if record.accountID.map(hiddenAccounts.contains) == true ||
                    record.operationID.map({ linked.contains($0) || (!hiddenAccounts.isEmpty && !visibleOperations.contains($0)) }) == true {
                    hidden.insert(record.paymentID)
                }
            }
            if hidden != existing {
                var preferences = result.preferences ?? AppearancePreferences()
                preferences.designHiddenSubscriptions = hidden.sorted()
                result.preferences = preferences
            }
        }
        result.preferences?.reportsAccount = nil
        result.preferences?.reportsAccountFields = nil
        result.preferences?.designEditorLastAccount = nil
        result.dashboard = old.dashboard
        // Keep contract images, not the source documents of the deleted ledger.
        let contracts = old.obligations + (old.removedInstallments ?? [])
        var keep = Set(contracts.compactMap(\.scanImageID))
        for contract in contracts {
            if let fingerprint = contract.scanFingerprint { keep.insert(fingerprint) }
            keep.formUnion(contract.scanSourceIDs ?? [])
        }
        result.scanImages = old.scanImages?.filter { keep.contains($0.key) }
        result.scanFileHashes = old.scanFileHashes?.filter { keep.contains($0.key) }
        return result
    }
}

enum FinamiSnapshotGuard {
    private static func hasData(_ db: Database) -> Bool {
        db.accounts.contains { $0.opening != 0 } || !db.operations.isEmpty || !db.obligations.isEmpty || db.removedInstallments?.isEmpty == false ||
            db.subscriptions?.isEmpty == false || db.paidRecords?.isEmpty == false
    }

    static func permits(_ item: URL, in folder: URL, current: [URL], readable: (Database) -> Bool) -> Bool {
        let root = folder.standardizedFileURL
        guard current.contains(item), item.isFileURL, item.pathExtension == "json",
              item.deletingLastPathComponent().standardizedFileURL.path == root.path,
              (try? root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
              let flags = try? item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              flags.isRegularFile == true, flags.isSymbolicLink == false else { return false }
        // An unreadable target could still contain data. Do not discard it for an empty ledger.
        let target = (try? Data(contentsOf: item)).flatMap { try? JSONDecoder().decode(Database.self, from: $0) }
        let needsData = target.map(hasData) ?? true
        return current.contains { other in
            guard other != item, other.pathExtension == "json",
                  other.deletingLastPathComponent().standardizedFileURL.path == root.path,
                  let otherFlags = try? other.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  otherFlags.isSymbolicLink == false, otherFlags.isRegularFile == true,
                  let bytes = try? Data(contentsOf: other),
                  let decoded = try? JSONDecoder().decode(Database.self, from: bytes),
                  !decoded.accounts.isEmpty, !needsData || hasData(decoded) else { return false }
            do { try FinamiDatabaseSafety.validate(decoded); return readable(decoded) } catch { return false }
        }
    }
}
