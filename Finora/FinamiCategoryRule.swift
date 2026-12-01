import Foundation

func suggestedCategory(_ note: String, kind: Kind, database: Database) -> String {
    suggestedCategory(note, kind: kind, database: database, rules: FinamiMerchantRules(database.merchantRules ?? [:]))
}
func suggestedCategory(_ note: String, kind: Kind, database: Database, rules: FinamiMerchantRules) -> String {
    if kind == .receipt { return finamiIntelligentCategory(note, kind: kind, allowed: database.availableReceiptCategories, rules: rules) }
    let hidden = kind == .income ? database.hiddenIncomeCategories ?? [] : database.hiddenExpenseCategories ?? []
    let allowed = (kind == .income ? database.incomeCategories : database.expenseCategories).filter { !hidden.contains($0) }
    return finamiIntelligentCategory(note, kind: kind, allowed: allowed, rules: rules)
}

func finamiAllowedCategories(_ kind: Kind, database: Database) -> [String] {
    if kind == .receipt { return database.availableReceiptCategories }
    let hidden = kind == .income ? database.hiddenIncomeCategories ?? [] : database.hiddenExpenseCategories ?? []
    return (kind == .income ? database.incomeCategories : database.expenseCategories).filter { !hidden.contains($0) }
}
/// Saved rules and known shops first, then the user's own journal. history is read only when nothing else decides.
func finamiSmartCategory(_ note: String, kind: Kind, database: Database, rules: FinamiMerchantRules, history: () -> FinamiCategoryHistory) -> String {
    let known = suggestedCategory(note, kind: kind, database: database, rules: rules)
    guard known == "Без категорії", kind == .expense || kind == .income else { return known }
    return history().guess(note, kind: kind, allowed: finamiAllowedCategories(kind, database: database))?.category ?? known
}
/// The same rule for work outside the main thread, with one copy of the database and without the caches of Store.
final class FinamiCategoryRule {
    private let database: Database
    private lazy var rules = FinamiMerchantRules(database.merchantRules ?? [:])
    private lazy var history = FinamiCategoryHistory(operations: database.operations)
    init(_ database: Database) { self.database = database }
    func category(_ note: String, kind: Kind) -> String {
        finamiSmartCategory(note, kind: kind, database: database, rules: rules, history: { history })
    }
}
