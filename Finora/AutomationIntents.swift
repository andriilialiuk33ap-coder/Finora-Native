import AppIntents
import Foundation
import UserNotifications

// Every Wallet parameter is optional. With "Run Immediately" Shortcuts cannot ask for a missing value,
// so a required one would end the run before perform() and leave no trace of the payment.
// Names and types stay the same, so existing shortcuts keep their settings.
struct CaptureWalletIntent: AppIntent {
    static var title: LocalizedStringResource = "Finami: Apple Pay"
    static var description: IntentDescription? = IntentDescription("Capture a Wallet payment / Записати оплату Wallet")
    static var openAppWhenRun: Bool = false
    @Parameter(title:"Amount / Сума") var amount: Double?
    @Parameter(title:"Merchant / Продавець") var merchant: String?
    @Parameter(title:"Account code / Код рахунку") var account: String?
    @Parameter(title:"Currency / Валюта") var currency: String?
    static var parameterSummary: some ParameterSummary {
        Summary("Apple Pay: \(\.$amount) \(\.$currency), \(\.$merchant), \(\.$account)")
    }
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let complete = try finamiQueueWallet(amount: amount.map { String($0) }, merchant: merchant, account: account, currency: currency)
        return .result(dialog: finamiWalletDialog(complete))
    }
}
private func finamiWalletDialog(_ complete: Bool) -> IntentDialog {
    if complete { return "Payment captured. Open Finami to process it. / Оплату отримано. Відкрийте Finami для обробки." }
    return "Payment captured without an amount. Enter it in the Finami inbox. / Оплату отримано без суми. Вкажіть її у Вхідних Finami."
}
// Returns false when the payment was saved without a usable amount.
private func finamiQueueWallet(amount: String?, merchant: String?, account: String?, currency: String?) throws -> Bool {
    let defaults = UserDefaults.standard
    let now = Date().timeIntervalSince1970
    func record(_ status: FinamiWalletAttemptStatus) {
        defaults.set(status.rawValue, forKey: "finami.lastWalletStatus")
        try? FinamiWalletJournal.append(status, in: FinamiWalletJournal.folder())
    }
    defaults.set(now, forKey: "finami.lastWalletAttempt")
    let event = finamiWalletPayment(amount: amount, merchant: merchant, account: account, currency: currency)
    do { try CaptureInbox.enqueue(event, in: CaptureInbox.folder()) }
    catch { record(.storageError); throw error }
    let complete = event.amountMissing != true
    defaults.set(now, forKey: "finami.lastWalletCapture")
    record(.queuedStatus(event: event, amount: amount, currency: currency))
    if !complete { finamiAskForWalletAmount() }
    FinamiCaptureBackground.schedule()
    return complete
}
// Uses an already granted permission only and never asks for one. Contains no payment details.
private func finamiAskForWalletAmount() {
    let content = UNMutableNotificationContent()
    content.title = "Finami"
    content.body = "Оплата Apple Pay чекає на суму. Вкажи її у Вхідних операціях."
    content.sound = .default
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "finami-wallet-amount", content: content, trigger: nil)) { _ in }
}
// Wallet gives Shortcuts the amount as text in the iPhone's region format, such as "125,50 ₴".
// Text accepts any variable, so the conversion to a number can no longer fail before perform().
struct CaptureWalletTextIntent: AppIntent {
    static var title: LocalizedStringResource = "Finami: Apple Pay · надійний запис"
    static var description: IntentDescription? = IntentDescription("Приймає суму текстом разом із валютою. Оплату без суми або продавця збереже у Вхідних. Не передавайте повний номер картки.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Сума") var amount: String?
    @Parameter(title: "Продавець") var merchant: String?
    @Parameter(title: "Картка") var card: String?
    @Parameter(title: "Код рахунку (необов’язково)") var account: String?
    @Parameter(title: "Валюта (необов’язково)") var currency: String?
    static var parameterSummary: some ParameterSummary {
        Summary("Записати Apple Pay: \(\.$amount), \(\.$merchant), \(\.$card)") {
            \.$account
            \.$currency
        }
    }
    func perform() async throws -> some IntentResult {
        // An explicit account code wins; otherwise the card name is matched with its saved binding.
        let code = bankClean(account ?? "")
        let target = code.isEmpty || code.lowercased() == "auto" ? card.flatMap { finamiWalletAliasKey($0) } : code
        _ = try finamiQueueWallet(amount: finamiWalletTextField(amount), merchant: merchant, account: target, currency: currency)
        return .result()
    }
}
// A separate action keeps all existing per-account shortcuts compatible.
struct CaptureWalletAliasIntent: AppIntent {
    static var title: LocalizedStringResource = "Finami: Apple Pay · прив’язка картки"
    static var description: IntentDescription? = IntentDescription("Передайте унікальну назву або маску картки, прив’язану в Finami. Не передавайте повний номер картки.")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Сума") var amount: Double?
    @Parameter(title: "Продавець") var merchant: String?
    @Parameter(title: "Валюта") var currency: String?
    @Parameter(title: "Ключ картки") var cardKey: String?
    static var parameterSummary: some ParameterSummary {
        Summary("Apple Pay: \(\.$amount) \(\.$currency), \(\.$merchant), картка \(\.$cardKey)")
    }
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // Unknown or missing key is intentionally queued for manual routing.
        let key = cardKey.flatMap { finamiWalletAliasKey($0) } ?? "wallet:unresolved"
        let complete = try finamiQueueWallet(amount: amount.map { String($0) }, merchant: merchant, account: key, currency: currency)
        return .result(dialog: finamiWalletDialog(complete))
    }
}
struct CaptureMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "Finami: Bank message"
    static var description: IntentDescription? = IntentDescription("Recognize a bank payment message / Розпізнати банківське повідомлення")
    static var openAppWhenRun: Bool = false
    @Parameter(title:"Message text / Текст повідомлення") var message: String
    @Parameter(title:"Account code / Код рахунку") var account: String
    static var parameterSummary: some ParameterSummary {
        Summary("Bank message: \(\.$message), \(\.$account)")
    }
    func perform() async throws -> some IntentResult & ProvidesDialog {
        do {
            let event = try captureMessage(message,account:account)
            try CaptureInbox.enqueue(event,in:CaptureInbox.folder())
        } catch {
            try? FinamiNotificationJournal.append(FinamiNotificationStatus(error: error), in: FinamiNotificationJournal.folder())
            throw error
        }
        try? FinamiNotificationJournal.append(.queued, in: FinamiNotificationJournal.folder())
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "finami.lastBankNotification")
        FinamiCaptureBackground.schedule()
        return .result(dialog:"Message captured. Open Finami to review. / Повідомлення отримано. Відкрийте Finami для перевірки.")
    }
}

// On iOS 27 the user selects a bank notification trigger in Shortcuts and passes its text.
// The existing safe message parser and deduplication are reused, without persisting raw notifications.
struct CaptureBankNotificationIntent: AppIntent {
    static var title: LocalizedStringResource = "Finami: сповіщення банку"
    static var description: IntentDescription? = IntentDescription("Записати операцію з тексту банківського сповіщення, переданого Командами")
    static var openAppWhenRun: Bool = false
    @Parameter(title: "Текст сповіщення") var message: String?
    @Parameter(title: "Заголовок сповіщення (необов’язково)") var notificationTitle: String?
    @Parameter(title: "Код рахунку Finami або auto") var account: String?
    @Parameter(title: "Банк (необов’язково)") var bank: String?
    static var parameterSummary: some ParameterSummary {
        Summary("Записати сповіщення \(\.$message) на рахунок \(\.$account)") {
            \.$notificationTitle
            \.$bank
        }
    }
    func perform() async throws -> some IntentResult {
        let status = finamiHandleNotification(title: notificationTitle, body: message, account: account, bank: bank) { event in
            try CaptureInbox.enqueue(event, in: CaptureInbox.folder())
        }
        let defaults = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        defaults.set(status.rawValue, forKey: "finami.lastNotificationStatus")
        defaults.set(now, forKey: "finami.lastNotificationAttempt")
        // Time and status only. The latest status alone hid every skipped notification before it.
        try? FinamiNotificationJournal.append(status, in: FinamiNotificationJournal.folder())
        if status.accepted { defaults.set(now, forKey: "finami.lastBankNotification"); FinamiCaptureBackground.schedule() }
        // No dialog or thrown parse error for an unattended automation.
        return .result()
    }
}

// Tests only action discovery, parameter processing and communication; never enqueues a payment.
struct FinamiShortcutCheckIntent: AppIntent {
    static var title: LocalizedStringResource = "Finami: перевірка зв’язку"
    static var description: IntentDescription? = IntentDescription("Перевірка без запису фінансової операції")
    static var openAppWhenRun: Bool = false
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard finamiNotificationSelfTest() else { return .result(dialog: "Локальний тест розпізнавання не пройдено. Фінансові дані не змінено.") }
        _ = try captureWallet(amount: 1.25, merchant: "Test", account: "diagnostic", currency: "UAH")
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "finami.lastShortcutCheck")
        return .result(dialog: "Finami відповідає. Фінансові дані не змінено.")
    }
}
struct FinamiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CaptureBankNotificationIntent(), phrases: ["Record bank notification with \(.applicationName)"], shortTitle: "Сповіщення банку", systemImageName: "bell.badge")
        AppShortcut(intent: CaptureWalletTextIntent(), phrases: ["Record Apple Pay with \(.applicationName)"], shortTitle: "Apple Pay · надійно", systemImageName: "wallet.pass")
        AppShortcut(intent: CaptureWalletIntent(), phrases: ["Record Wallet payment with \(.applicationName)"], shortTitle: "Apple Pay", systemImageName: "creditcard")
        AppShortcut(intent: CaptureWalletAliasIntent(), phrases: ["Record linked card payment with \(.applicationName)"], shortTitle: "Apple Pay · картка", systemImageName: "creditcard.fill")
        AppShortcut(intent: CaptureMessageIntent(), phrases: ["Record bank message with \(.applicationName)"], shortTitle: "Банківське SMS", systemImageName: "message")
        AppShortcut(intent: FinamiShortcutCheckIntent(), phrases: ["Check \(.applicationName)"], shortTitle: "Перевірка зв’язку", systemImageName: "checkmark.shield")
    }
}
