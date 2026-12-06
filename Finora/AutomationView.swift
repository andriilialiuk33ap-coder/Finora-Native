import SwiftUI
import UIKit
import AppIntents
import UserNotifications

@MainActor extension Store {
    func routedCapture(_ e: CapturedPayment) -> CapturedPayment {
        FinamiCaptureBatch.routed(e, in: db, accounts: FinamiCaptureBatch.accounts(db))
    }
    func captureRepeat(_ e: CapturedPayment) -> Bool {
        captureRepeatedMessage(e,handled:db.captureMessageFingerprints ?? [])
    }
    func captureMatch(_ e: CapturedPayment) -> Bool { captureRepeat(e) || !captureIndex.candidates(e).isEmpty }
    // All similar operations, the most likely first. A person can call the purchase a different one only for operations
    // that are on the screen, so none of them is left out.
    func captureReviewCandidates(_ e: CapturedPayment) -> [Operation] {
        let merchant = finamiMerchantKey(e.merchant)
        let candidates = captureIndex.candidates(e).map { operation in
            (operation: operation, sameMerchant: !merchant.isEmpty && finamiMerchantKey(operation.note) == merchant, distance: abs(operation.date.timeIntervalSince(e.date)))
        }
        return candidates.sorted { lhs, rhs in
            if lhs.sameMerchant != rhs.sameMerchant { return lhs.sameMerchant }
            if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
            return lhs.operation.id < rhs.operation.id
        }.map(\.operation)
    }
    func capturedOperation(_ e: CapturedPayment, kind: Kind) -> Operation? {
        FinamiCaptureBatch.operation(e, kind: kind, in: db, rate: currentRate, category: { smartCategory($0, kind: $1) })
    }
    func refreshCaptures(auto: Bool = true, inbox: URL? = nil) {
        // The background check is already working with this queue and will update the list itself.
        guard storageHealthy, !loading, !captureRefreshInProgress else { return }
        do {
            let dir = try (inbox ?? CaptureInbox.folder())
            let batch = FinamiCaptureBatch(try CaptureInbox.scan(in: dir), database: db, auto: auto, rate: currentRate, category: { smartCategory($0, kind: $1) })
            // Store.change retains all existing validation, snapshots and atomic persistence.
            finishCaptureBatch(batch, in: dir, saved: batch.accepted.isEmpty || change({ $0 = batch.staged }))
        } catch {
            if captureWarning != error.localizedDescription { captureWarning = error.localizedDescription }
        }
    }
    // The timer reads files, prepares the batch, checks and saves it outside the UI actor. A scan or a batch prepared before
    // a database change is never applied. The next check starts again, and the events stay in the queue until then.
    func refreshCapturesInBackground(inbox: URL? = nil, force: Bool = false) async {
        guard storageHealthy, !loading, !Task.isCancelled, !captureRefreshInProgress else { return }
        captureRefreshInProgress = true
        defer { captureRefreshInProgress = false }
        let revision = databaseVersion, database = db, rate = currentRate
        // Both belong to exactly this database. After a failed save, the same queue can only fail again, so the timer waits.
        // A new payment, a saved change or opening Automation still tries again at once.
        let failed = force ? nil : captureRetry.flatMap { $0.version == revision && Date() < $0.after ? $0.queue : nil }
        let idle = force ? nil : captureIdle.flatMap { $0.version == revision ? $0 : nil }
        do {
            let (dir, scan, prepared) = try await Task.detached(priority: .utility) { () throws -> (URL, CaptureInbox.Scan, FinamiCaptureBatch?) in
                let dir = try (inbox ?? CaptureInbox.folder())
                let scan = try CaptureInbox.scan(in: dir)
                if let failed, failed == scan.events.map(\.id) { return (dir, scan, nil) }
                if let idle, idle.events == scan.events, idle.unreadable == scan.unreadable { return (dir, scan, nil) }
                let rule = FinamiCategoryRule(database)
                return (dir, scan, FinamiCaptureBatch(scan, database: database, auto: true, rate: rate, category: { rule.category($0, kind: $1) }))
            }.value
            guard !Task.isCancelled, storageHealthy, !loading, revision == databaseVersion else { return }
            guard let batch = prepared else {
                if let idle, idle.events == scan.events { showCaptures(idle.pending, warnings: idle.warnings) }
                return
            }
            var saved = true
            if !batch.accepted.isEmpty {
                switch await saveAutomatically(batch.staged, expectedVersion: revision) {
                case .saved: break
                case .failed: saved = false
                // A busy writer can postpone even a current batch. Keep it visible, without publishing
                // uncommitted operations or removing queue files. Never publish a stale or cancelled scan.
                case .postponed:
                    guard !Task.isCancelled, storageHealthy, !loading, revision == databaseVersion else { return }
                    showCaptures(batch.pending + batch.accepted, warnings: batch.warnings + ["Запис відкладено: сховище зайняте. Події залишилися у черзі."])
                    return
                }
            }
            // Also after a cancellation: the saved events must leave the queue.
            finishCaptureBatch(batch, in: dir, saved: saved)
            let nothing = batch.accepted.isEmpty && batch.finished.isEmpty
            captureIdle = nothing ? FinamiCaptureIdle(events: scan.events, unreadable: scan.unreadable, version: revision, pending: batch.pending, warnings: batch.warnings) : nil
        } catch {
            guard !Task.isCancelled else { return }
            if captureWarning != error.localizedDescription { captureWarning = error.localizedDescription }
        }
    }
    private func removeCaptured(_ e: CapturedPayment, in dir: URL, warnings: inout [String]) {
        do { try CaptureInbox.remove(e, in: dir) }
        catch { warnings.append("Не вдалося очистити оброблений запис черги. Буде повторено.") }
    }
    private func finishCaptureBatch(_ batch: FinamiCaptureBatch, in dir: URL, saved: Bool) {
            var pending = batch.pending, warnings = batch.warnings
            for e in batch.finished { removeCaptured(e, in: dir, warnings: &warnings) }
            if !batch.accepted.isEmpty {
                if saved {
                    captureRetry = nil
                    for e in batch.accepted { removeCaptured(e, in: dir, warnings: &warnings) }
                } else {
                    // A failed save shows an alert, and the timer runs every few seconds.
                    captureRetry = (batch.queue, databaseVersion, Date().addingTimeInterval(600))
                    pending.append(contentsOf: batch.accepted)
                    warnings.append("Пакет не збережено. Операції залишилися у черзі.")
                }
            }
            showCaptures(pending, warnings: warnings)
    }
    private func showCaptures(_ events: [CapturedPayment], warnings: [String]) {
        let pending = events.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        if capturePending != pending { capturePending = pending }
        let warning = warnings.isEmpty ? nil : Array(Set(warnings)).sorted().joined(separator: "\n")
        if captureWarning != warning { captureWarning = warning }
    }
    // MARK: Answers given earlier

    func captureSuggestion(_ e: CapturedPayment) -> FinamiCaptureLearning.Suggestion? {
        FinamiCaptureLearning.suggestion(for: e, lessons: db.captureLessons?.items ?? [:], accounts: db.accounts, categories: { self.allowedCategories($0) })
    }
    private func suggestedCapture(_ e: CapturedPayment) -> FinamiCaptureState.Ready? {
        FinamiCaptureBatch.suggested(e, in: db, rate: currentRate, category: { smartCategory($0, kind: $1) })
    }
    // The list may be older than the journal, lessons, accounts or categories. The command checks it once more when its
    // turn comes, so only what would be suggested then is saved.
    @discardableResult func confirmSuggestion(_ shown: FinamiCaptureState.Ready, inbox: URL? = nil, completion: @escaping @MainActor (Bool) -> Void = { _ in }) -> Bool {
        guard let live = capturePending.first(where: { $0.id == shown.event.id }), suggestedCapture(live) == shown else {
            captureWarning = "Підказка змінилася. Відкрий подію та перевір її."
            return false
        }
        let answer = FinamiCaptureAnswer(event: shown.event, operation: shown.operation, remember: true, suggestion: (received: live, shown: shown))
        return answerCapture(answer, inbox: inbox, completion: completion)
    }
    // One ledger index for the whole list. Building it for every row made a long inbox slow.
    func captureStates() -> [String: FinamiCaptureState] {
        guard !capturePending.isEmpty else { return [:] }
        let index = captureIndex
        let handled = db.captureMessageFingerprints ?? []
        func blocked(_ e: CapturedPayment) -> Bool { captureRepeatedMessage(e, handled: handled) || !index.candidates(e).isEmpty }
        var states: [String: FinamiCaptureState] = [:]
        for e in capturePending {
            var state = FinamiCaptureState(repeated: captureRepeatedMessage(e, handled: handled), duplicate: blocked(e))
            // The completed event has another account or direction, so it is compared with the journal again.
            if !state.duplicate, let ready = suggestedCapture(e), !blocked(ready.event) { state.ready = ready }
            states[e.id] = state
        }
        return states
    }
    /// The answer of a person. Duplicates are checked with the newest data, and the event leaves the queue only after
    /// the answer is on the disk. false: nothing has started, for example after a second tap.
    @discardableResult func answerCapture(_ answer: FinamiCaptureAnswer, inbox: URL? = nil, completion: @escaping @MainActor (Bool) -> Void = { _ in }) -> Bool {
        let id = answer.event.id
        guard !captureAnswering.contains(id) else { return false }
        captureAnswering.insert(id)
        let started = perform(.answerCapture(answer), completion: { saved in
            self.captureAnswering.remove(id)
            if saved {
                do { try CaptureInbox.remove(answer.event, in: inbox ?? CaptureInbox.folder()) }
                catch { self.captureWarning = error.localizedDescription }
                self.capturePending.removeAll { $0.id == id }
            }
            completion(saved)
        })
        if !started { captureAnswering.remove(id) }
        return started
    }
}

struct AutomationCenter: View {
    @EnvironmentObject var s: Store
    @Environment(\.openURL) var openURL
    @State private var account=""
    @State private var copied=false
    @State private var sample="Оплата 125,50 UAH; Магазин: ATБ; Баланс 1000 UAH"
    @State private var testResult=""
    @AppStorage("finami.lastShortcutCheck") private var lastShortcutCheck: Double = 0
    @AppStorage("finami.lastWalletCapture") private var lastWalletCapture: Double = 0
    @AppStorage("finami.lastWalletAttempt") private var lastWalletAttempt: Double = 0
    @AppStorage("finami.lastWalletStatus") private var lastWalletStatus = ""
    @State private var walletKey = ""
    @State private var walletBindingMessage = ""
    @AppStorage("finami.lastBankNotification") private var lastBankNotification: Double = 0
    @AppStorage("finami.lastNotificationAttempt") private var lastNotificationAttempt: Double = 0
    @AppStorage("finami.lastNotificationStatus") private var lastNotificationStatus = ""
    @State private var openFailed = false
    @State private var checkTime: Double = 0
    @AppStorage("finami.lastBackgroundCapture") private var lastBackgroundCapture: Double = 0
    @AppStorage("finami.backgroundCaptureSchedule") private var backgroundSchedule = ""
    @AppStorage("finami.notificationShortcutLink") private var notificationShortcutLink = ""
    @AppStorage("finami.walletShortcutLink") private var walletShortcutLink = ""
    @State private var templateEditor = false
    private func importShortcut(_ link: String) {
        guard let url = finamiSharedShortcutURL(link) else { templateEditor = true; return }
        openURL(url) { accepted in if !accepted { openFailed = true } }
    }
    private func launchShortcuts() {
        guard let url = URL(string: "shortcuts://") else { return }
        openURL(url) { accepted in if !accepted { openFailed = true } }
    }
    private func stamp(_ value: Double) -> String { value > 0 ? Date(timeIntervalSince1970: value).formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "uk_UA"))) : "Ще не зафіксовано" }
    private var chosen: Account? {s.db.accounts.first{$0.id==account}}
    private func setting(_ key: WritableKeyPath<CapturePreferences,Bool>) -> Binding<Bool> {
        Binding(get:{(s.db.capturePreferences ?? .init())[keyPath:key]},set:{v in
            if s.change({d in var p=d.capturePreferences ?? .init();p[keyPath:key]=v;d.capturePreferences=p}) {s.refreshCaptures()}
        })
    }
    var body: some View {
        FinamiList {
        FinamiScreenIntro(title: "Автоматичний облік", detail: "Прив’яжи картку, перевір формати повідомлень і налаштуй Команди.", icon: "bolt")
            templateSection
            setupSection
            walletBindingSection
            connectionSection
            autoSection
            guideSection
            testSection
        }.finamiPage().navigationTitle("Автоматизація")
            .onAppear {if account.isEmpty {account=s.db.accounts.first(where:{$0.id != cash})?.id ?? s.db.accounts.first?.id ?? ""};s.refreshCaptures()}
            .alert("Не вдалося відкрити Команди", isPresented: $openFailed) { Button("Гаразд", role: .cancel) {} } message: { Text("Відкрий системний застосунок Команди вручну.") }
    }
    private var walletBindingSection: some View {
        Section("Apple Pay · універсальна команда") {
            Text("Дії «Apple Pay · надійний запис» і «Apple Pay · прив’язка картки» впізнають картку за її назвою в Командах. Введи сюди ту саму назву й вибери рахунок. Якщо назви однакові, вкажи в дії «надійний запис» код рахунку. Стара дія з кодом рахунку теж працює. Не вводь повний номер картки.").font(.caption)
            TextField("Унікальний ключ картки", text: $walletKey).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Прив’язати до вибраного рахунку") {
                guard let key = finamiWalletAliasKey(walletKey), let chosen else {return}
                var prefs = s.db.capturePreferences ?? .init()
                var bindings = prefs.walletBindings ?? [:]
                guard bindings[key] == nil || bindings[key] == chosen.id else {
                    walletBindingMessage = "Ключ уже належить іншому рахунку. Видали стару прив’язку або обери інший ключ."; return
                }
                bindings[key] = chosen.id; prefs.walletBindings = bindings
                if s.change({$0.capturePreferences = prefs}) { walletKey = ""; walletBindingMessage = "Прив’язку збережено"; s.refreshCaptures() }
            }.disabled(chosen == nil || finamiWalletAliasKey(walletKey) == nil)
            if !walletBindingMessage.isEmpty { Text(walletBindingMessage).font(.caption) }
            ForEach(s.db.accounts) { a in
                let count = (s.db.capturePreferences?.walletBindings ?? [:]).values.filter { $0 == a.id }.count
                if count > 0 {
                    HStack { Text(a.name); Spacer(); Text("\(count)").foregroundStyle(.secondary)
                        Button(role: .destructive) {
                            s.change { d in var prefs = d.capturePreferences ?? .init(); prefs.walletBindings = (prefs.walletBindings ?? [:]).filter { $0.value != a.id }; d.capturePreferences = prefs }
                            s.refreshCaptures(auto: false)
                        } label: { Image(systemName: "trash").accessibilityLabel("Видалити прив’язки рахунку") }.buttonStyle(.borderless)
                    }
                }
            }
            Text("Ключ зберігається як хеш; невідома картка потрапляє у Вхідні без автоматичного запису. Для двох однакових назв Wallet рекомендовано окремі команди з кодами рахунків.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var setupSection: some View {
        Section("Рахунок та ручне налаштування (за потреби)") {
            Picker("Рахунок",selection:$account) {
                Text("Вибрати").tag("")
                ForEach(s.db.accounts){a in Text(a.name+" · "+a.code).tag(a.id)}
            }
            if let chosen {
                LabeledContent("Валюта",value:chosen.code)
                Button {UIPasteboard.general.string=chosen.id;copied=true} label:{Label(copied ? "Код скопійовано":"Копіювати код рахунку",systemImage:"doc.on.doc")}
                Text(chosen.id).font(.caption2.monospaced()).textSelection(.enabled)
            }
            Text("Для сповіщень можна вказати auto та назву банку в дії Finami. Заповни останні 4 цифри картки в Рахунках; неоднозначні збіги залишаться у вхідних.").font(.caption)
            Text("Спочатку створіть рахунок у вкладці Рахунки. Для кожної картки налаштуйте окрему автоматизацію. Код рахунку — внутрішній ID, не номер картки.").font(.caption)
            Button { if let chosen { UIPasteboard.general.string = chosen.id; copied = true }; launchShortcuts() } label: { Label("Відкрити Команди для налаштування", systemImage: "bolt.fill") }.disabled(chosen == nil)
            Text("Шукай готові дії в Команди → Програми → Finami. Ця кнопка не встановлює персональну автоматизацію. Тригер та його параметри потрібно один раз налаштувати вручну.").font(.caption).foregroundStyle(.secondary)
        }.onChange(of:account){_ in copied=false}
    }
    private var templateSection: some View {
        Section("Додати в Команди") {
            Label("Витрати зі сповіщень банку", systemImage: "bell.badge")
            Text("ПУМБ, ОТП, Приват24 · обери банк у системній автоматизації. Формат ПУМБ перевірено на текстових прикладах; ОТП і Приват потребують зразків.").font(.caption)
            Button { importShortcut(finamiBankShortcutURL(notificationShortcutLink)?.absoluteString ?? "") } label: {
                Label("Додати в Команди · сповіщення", systemImage: "plus.circle.fill")
            }.buttonStyle(.borderless).accessibilityIdentifier("qa.automation.import.bank")
            Button { importShortcut(walletShortcutLink) } label: {
                Label(finamiSharedShortcutURL(walletShortcutLink) == nil ? "Налаштувати шаблон · Apple Pay" : "Додати в Команди · Apple Pay", systemImage: "plus.circle.fill")
            }.buttonStyle(.borderless).accessibilityIdentifier("qa.automation.import.wallet")
            Text("1. Імпортуй шаблон. 2. Підтвердь банк і тригер у Командах. 3. Перевір отримання реальної операції. Рахунок auto використовує банк і маску картки. Не додавай ту саму команду повторно.").font(.caption)
            if finamiSharedShortcutURL(walletShortcutLink) == nil {
                Text("Для Apple Pay окремого імпортованого шаблону ще немає. Скористайся готовою дією Finami нижче або додай власне посилання.").font(.caption).foregroundStyle(.secondary)
            }
            ShortcutsLink()
            Button { templateEditor = true } label: { Label("Посилання на власні шаблони", systemImage: "link") }.buttonStyle(.borderless)
        }.sheet(isPresented: $templateEditor) {
            NavigationStack {
                FinamiForm {
                    Section("Експортовані команди Finami") {
                        TextField("Сповіщення банку · iCloud URL", text: $notificationShortcutLink).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        if !notificationShortcutLink.isEmpty && finamiSharedShortcutURL(notificationShortcutLink) == nil { Text("Некоректне власне посилання. Використовується стандартний шаблон Finami.").foregroundStyle(.orange) }
                        if notificationShortcutLink.isEmpty { Text("Використовується стандартний шаблон Finami.").font(.caption).foregroundStyle(.secondary) }
                        Button("Відновити стандартний шаблон сповіщень") { notificationShortcutLink = "" }
                        TextField("Apple Pay · iCloud URL", text: $walletShortcutLink).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        if !walletShortcutLink.isEmpty && finamiSharedShortcutURL(walletShortcutLink) == nil { Text("Некоректне посилання iCloud").foregroundStyle(.orange) }
                        Text("Створи команду з дією Finami, потім у Командах → Поділитися → Копіювати посилання iCloud. Не використовуй шаблон іншого застосунку: він викликає чужу дію.").font(.caption)
                    }
                    Section("Перший запуск") { ShortcutsLink(); Text("Налаштуй тригер, передай текст сповіщення або параметри Apple Pay, вибери рахунок та увімкни автоматизацію. Перевірка зв’язку не підтверджує встановлення тригера.").font(.caption) }
                }.finamiPage().navigationTitle("Шаблони команд").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { templateEditor = false } } }
            }
        }
    }
    @ViewBuilder private var connectionSection: some View {
        Section("Швидкий доступ до планування") {
            Text("У Командах створи дію «Відкрити URL» з адресою finami-widget://planning. Вона відкриває прогноз після розблокування Finami.").font(.caption)
            Button("Копіювати адресу") {UIPasteboard.general.string="finami-widget://planning"}
        }
        Section("Перевірка зв’язку та сповіщень") {
            LabeledContent("Тест дії Команд", value: stamp(lastShortcutCheck))
            LabeledContent("Останній прийом Apple Pay", value: stamp(lastWalletCapture))
            LabeledContent("Останній виклик Apple Pay", value: stamp(lastWalletAttempt))
            Text(FinamiWalletAttemptStatus.display(lastWalletStatus)).font(.caption)
            Text("Якщо стара дія Apple Pay не передає суму, заміни лише дію на «Apple Pay · надійний запис»: Сума → Amount, Продавець → Merchant, Код рахунку → той самий код. Валюту UAH можна вказати окремо для гривневих оплат. Не залишай дві дії в одному тригері.").font(.caption).foregroundStyle(.secondary)
            NavigationLink("Журнал викликів Apple Pay") { FinamiAttemptJournalView.wallet }
            LabeledContent("Очікують перевірки", value: String(s.capturePending.count))
            if let warning = s.captureWarning { Text(warning).font(.caption).foregroundStyle(.orange) }
            Button("Повторити обробку вхідних") { Task { await s.refreshCapturesInBackground(force: true) } }
                .disabled(s.captureRefreshInProgress).accessibilityIdentifier("qa.automation.retry")
            Text("Повтор обробляє лише збережені події за чинними правилами. Якщо останній виклик Apple Pay не оновився, перевір тригер у Командах; Finami не може отримати платежі, які Команди не передали.").font(.caption).foregroundStyle(.secondary)
            LabeledContent("Остання фонова обробка", value: stamp(lastBackgroundCapture))
            if !backgroundSchedule.isEmpty { Text(backgroundSchedule == "requested" ? "Фонове оновлення запитано. Час запуску визначає iOS." : "Фонове оновлення недоступне або запит відхилено. Черга збережена.").font(.caption).foregroundStyle(.secondary) }
            Button("Запросити фонове оновлення") { FinamiCaptureBackground.schedule() }
            LabeledContent("Остання прийнята операція банку", value: stamp(lastBankNotification))
            LabeledContent("Останній виклик сповіщення", value: stamp(lastNotificationAttempt))
            Text(FinamiNotificationStatus.display(lastNotificationStatus)).font(.caption).accessibilityIdentifier("qa.automation.notificationStatus")
            NavigationLink("Журнал банківських сповіщень") { FinamiAttemptJournalView.notifications }
            Text("Ручний запуск ▶ без справжнього сповіщення не створює операцію. Неплатіжні повідомлення пропускаються без діалогів; тут видно причину. Якщо немає типу операції, передай заголовок окремо. Для auto вкажи банк і маску картки.").font(.caption)
            Button { launchShortcuts() } label: { Label("Відкрити Команди для тесту", systemImage: "checkmark.shield") }
            Text("У Командах знайди Finami → Перевірка зв’язку і запусти її. Повернись сюди: час тесту має оновитися. Цей тест не додає витрату і не підтверджує роботу Wallet-тригера.").font(.caption)
            Button("Перевірити локальний обробник") {
                do { _ = try captureWallet(amount: 1.25, merchant: "Test", account: account, currency: chosen?.code ?? "UAH"); checkTime = Date().timeIntervalSince1970 }
                catch { testResult = error.localizedDescription }
            }.disabled(chosen == nil)
            if checkTime > 0 { Text("Локальний тест: " + stamp(checkTime) + " · без запису").font(.caption).foregroundStyle(.secondary) }
            Text("Після налаштування тригера перевір наступний реальний платіж у Вхідних операціях. Відсутність часу не доводить, що автоматизації немає; Finami не може читати список системних автоматизацій.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var autoSection: some View {
        Section("2. Автоматичне збереження") {
            Toggle("Apple Pay без підтвердження",isOn:setting(\.walletAuto))
            Toggle("Однозначні покупки з SMS / сповіщень",isOn:setting(\.messageAuto))
            Toggle("Сповіщати про збережені операції", isOn: Binding(get: { s.db.capturePreferences?.notifySaved ?? false }, set: { value in
                s.change { d in var p = d.capturePreferences ?? .init(); p.notifySaved = value; d.capturePreferences = p }
                if value { Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert,.sound]) } }
            }))
            NavigationLink { FinamiLearnedAnswersView() } label: { LabeledContent("Навчені відповіді", value: String(s.db.captureLessons?.items.count ?? 0)) }.accessibilityIdentifier("qa.automation.lessons")
            Text("Автоматично записуються лише завершені покупки з повністю зрозумілим текстом. Нове формулювання, заперечення або майбутній час залишають подію у Вхідних. Навчені відповіді тільки підказують і нічого не записують самі.").font(.caption)
            Text("Спочатку обидва вимкнені. Перевірте одну реальну покупку, потім увімкніть потрібний режим. Події зберігаються Командами без відкриття Finami. Обробка виконується при доступному фоновому запуску iOS або при наступному відкритті після розблокування. Невідомий магазин отримує категорію «Без категорії». Повторні повідомлення ніколи не додаються автоматично, навіть після перезапуску. Схожі платежі, доларові суми та неоднозначні рухи залишаються на перевірку. Не вмикайте одночасно кілька джерел для однієї картки без звірки.").font(.caption)
        }
    }
    private var guideSection: some View {
        Section("Покрокові інструкції") {
            NavigationLink {AutomationGuide(title:"Apple Pay / Wallet",steps:AutomationGuide.wallet)} label:{IzanamiLabel(title:"Apple Pay — налаштувати",icon:"wallet.pass.fill",color:.blue)}
            NavigationLink {AutomationGuide(title:"SMS / повідомлення",steps:AutomationGuide.messages)} label:{IzanamiLabel(title:"Фізична картка та SMS",icon:"message.fill",color:.green)}
            NavigationLink {AutomationGuide(title:"Сповіщення банку",steps:AutomationGuide.notifications)} label:{IzanamiLabel(title:"Сповіщення (якщо підтримує iOS)",icon:"bell.badge.fill",color:.orange)}
            NavigationLink {AutomationGuide(title:"Банки та звірка",steps:AutomationGuide.banks)} label:{IzanamiLabel(title:"Інші оплати та виписки",icon:"building.columns.fill",color:.purple)}
            if let url = URL(string: "https://support.apple.com/en-euro/guide/shortcuts/apd65c67538a/ios") { Link("Офіційна довідка Apple про Wallet", destination: url) }
        }
    }
    private var testSection: some View {
        Section("Тест розпізнавання без запису") {
            Button("Перевірити формат ПУМБ") {
                testResult = finamiNotificationSelfTest() ? "Тест пройдено: 20,00 ₴, покупка, банк і маска визначені. Баланс не змінено." : "Тест не пройдено. Баланс не змінено."
            }.accessibilityIdentifier("qa.automation.testPUMB")
            TextField("Знеособлений приклад SMS",text:$sample,axis:.vertical)
            Button("Перевірити текст") {
                do {
                    let e = try captureMessage(sample, account: account)
                    let direction = e.directionUnknown == true ? "Напрям не вказано" : e.incoming ? "Зарахування" : "Списання"
                    testResult = [currencyMoney(e.minor, e.currency), direction, e.clearPurchase ? "Покупка" : "Потрібна перевірка"].joined(separator: " · ")
                }
                catch {testResult=error.localizedDescription}
            }.disabled(account.isEmpty)
            if !testResult.isEmpty {Text(testResult).font(.caption)}
            Text("Тест нічого не записує. Не вводьте PIN, CVV, пароль або код підтвердження.").font(.caption)
        }
    }
}

struct CaptureReview: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    let event: CapturedPayment
    @State private var kind: Kind = .expense
    @State private var accountID = ""
    @State private var category = ""
    @State private var remember = true
    @State private var rememberAnswer = true
    @State private var bindCard = true
    @State private var prepared = false
    @State private var enteredAmount = ""
    @State private var chosenIncoming: Bool?
    private var needsAmount: Bool { event.amountMissing == true }
    private var needsDirection: Bool { event.directionUnknown == true }
    private var incoming: Bool { needsDirection ? chosenIncoming ?? false : event.incoming }
    private var enteredMinor: Int64? {
        guard let value = bankMinor(enteredAmount), value > 0, value <= 1_000_000_000_000 else { return nil }
        return value
    }
    private var complete: Bool { (!needsAmount || enteredMinor != nil) && (!needsDirection || chosenIncoming != nil) }
    // The received event plus the answers given here. Nothing is stored until the user saves it.
    private var selectedEvent: CapturedPayment {
        var e = event
        e.account = accountID
        e.incoming = incoming
        if chosenIncoming != nil { e.directionUnknown = nil }
        if needsAmount, let enteredMinor {
            e.minor = enteredMinor
            e.amountMissing = nil
        }
        // An amount without its own currency is in the currency of the chosen account.
        if needsAmount || event.currencyAssumed == true, let account = s.db.accounts.first(where: { $0.id == accountID }) { e.changeCurrency(to: account.code) }
        return e
    }
    private var accountChoices: [Account] {
        needsAmount || event.currencyAssumed == true ? s.db.accounts : s.db.accounts.filter { $0.code == event.currency }
    }
    private var hint: FinamiCaptureLearning.Suggestion? { s.captureSuggestion(event) }
    // An earlier answer fills in the form once. Everything stays editable and nothing is saved by itself.
    private func prepare() {
        // The form can appear again. That must not replace what the user has already chosen.
        guard !prepared else { return }
        prepared = true
        accountID = event.account
        kind = event.incoming ? (event.incomeHint == true ? .income : .unclassifiedCredit) : (event.clearPurchase || event.source == "Apple Pay") ? .expense : .unclassifiedDebit
        guard let hint else { return }
        if needsDirection { chosenIncoming = hint.kind.incoming }
        if accountID.isEmpty && event.ambiguousCard != true { accountID = hint.account ?? "" }
        kind = hint.kind
        category = hint.category ?? ""
    }
    private func save() {
        guard var o = s.capturedOperation(selectedEvent, kind: kind) else { return }
        if kind.isReportCategory && categories.contains(category) { o.category = category }
        if kind == .receipt { o.receiptTreatment = receiptTreatment }
        finish(FinamiCaptureAnswer(event: selectedEvent, operation: o, separate: accepted, repeated: acceptedRepeat,
                                   learn: remember && !category.isEmpty && category != "Без категорії",
                                   remember: rememberAnswer, bindCard: bindCard && event.walletKey != nil))
    }
    private func finish(_ answer: FinamiCaptureAnswer) {
        guard !saving else { return }
        saving = s.answerCapture(answer, completion: { saved in
            saving = false
            if saved { dismiss() }
        })
    }
    @ViewBuilder private var suggestionRow: some View {
        if let hint {
            VStack(alignment: .leading, spacing: 4) {
                Label("Як минулого разу", systemImage: "sparkles").font(.subheadline.weight(.semibold))
                Text([hint.kind.title, hint.category, hint.account.map { s.accountName($0) }].compactMap { $0 }.joined(separator: " · ")).font(.caption)
                Text("Підтверджено: \(hint.confirmations). Перевір і зміни, якщо цього разу інакше.").font(.caption).foregroundStyle(.secondary)
            }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.capture.suggestion")
        }
    }
    @ViewBuilder private var learningRows: some View {
        if !kind.needsReview && FinamiCaptureLearning.key(for: event) != nil {
            Toggle("Запам’ятати відповідь для схожих подій", isOn: $rememberAnswer).accessibilityIdentifier("qa.capture.remember")
            Text("Наступного разу Finami підкаже цей самий варіант. Текст повідомлення й суми не зберігаються.").font(.caption).foregroundStyle(.secondary)
        }
        if event.walletKey != nil && !accountID.isEmpty {
            Toggle("Прив’язати цю картку Apple Pay до рахунку", isOn: $bindCard)
        }
    }
    private var captureMasked: Bool { s.privacyPolicy.masksAggregates }
    private func captureMoney(_ minor: Int64, _ currency: String = "UAH") -> String { captureMasked ? "••••" : s.visibleMoney(minor, currency) }
    private var categories: [String] { kind == .receipt ? s.db.availableReceiptCategories : kind == .income ? s.db.incomeCategories : s.db.expenseCategories }
    @State private var receiptTreatment: FinamiReceiptTreatment = .pending
    @State private var confirm=false
    @State private var discard=false
    // What the person has called a different purchase. Anything else that is similar needs a new answer.
    @State private var accepted: Set<FinamiSimilarRecord> = []
    @State private var acceptedRepeat = false
    @State private var saving = false
    private func clearAccepted() { accepted = []; acceptedRepeat = false }
    private var allowed: [Kind] {Kind.allCases.filter{$0 != .transfer && $0.incoming==incoming}}
    @ViewBuilder private var amountRow: some View {
        if needsAmount {
            if let hint = event.amountHint { LabeledContent("Отримано", value: captureMasked ? "••••" : hint) }
            if let match = FinamiCaptureBatch.possibleBankMatch(event, in: s.db), accountID == event.account {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Можлива вже записана покупка", systemImage: "exclamationmark.circle")
                    LabeledContent("Сума за банком", value: captureMoney(match.sourceMinor ?? match.amount, event.currency))
                    Text("Збігаються рахунок, продавець і близький час. Звір з банком: якщо це та сама покупка, відхили цю подію без повторного списання. Якщо інша — введи її фактичну суму.").font(.caption).foregroundStyle(.secondary)
                }.accessibilityIdentifier("qa.capture.bankMatch")
            }
            FinamiField("Сума списання, " + selectedEvent.currency, text: $enteredAmount, keyboard: .decimalPad)
                .onChange(of: enteredAmount) { _ in clearAccepted() }
            Text(event.amountHint == nil ? "Сума не надійшла. Введи її з повідомлення банку або чека." : "Отримана сума в іншій валюті або форматі. Введи суму, яку банк списав із рахунку.").font(.caption).foregroundStyle(.secondary)
        } else {
            LabeledContent("Сума", value: captureMoney(event.minor, selectedEvent.currency))
        }
    }
    @ViewBuilder private var directionRow: some View {
        if needsDirection {
            Picker("Напрям", selection: $chosenIncoming) {
                Text("Вибрати").tag(Bool?.none)
                Text("Списання").tag(Bool?.some(false))
                Text("Зарахування").tag(Bool?.some(true))
            }.accessibilityIdentifier("qa.capture.direction")
                .onChange(of: chosenIncoming) { value in
                    if let hint, hint.kind.incoming == value { kind = hint.kind }
                    else { kind = value == true ? .unclassifiedCredit : .unclassifiedDebit }
                    clearAccepted()
                }
            if chosenIncoming == nil { Text("У повідомленні не вказано напрям. Звір його з банком.").font(.caption).foregroundStyle(.orange) }
        }
    }
    private func categorySelection(automatic: String) -> some View {
        let options = [FinamiSelectionOption(id: "", title: "Автоматично: " + automatic, icon: "sparkles")] + categories.map {
            FinamiSelectionOption(id: $0, title: $0, icon: finamiCategoryDisplayIcon($0, kind: kind))
        }
        return FinamiOperationSelection(title: "Категорія", identifier: "qa.capture.category",
            groups: [FinamiSelectionGroup(id: "categories", title: "", options: options)],
            selection: $category, searchable: true, navigate: true, compactGrid: true)
    }
    var body: some View {
        let reviewCandidates = s.captureReviewCandidates(selectedEvent)
        let similar = Set(reviewCandidates.map { FinamiSimilarRecord($0) })
        let repeated = s.captureRepeat(event)
        let duplicate = repeated || !similar.isEmpty
        let separate = duplicate && similar.isSubset(of: accepted) && (!repeated || acceptedRepeat)
        NavigationStack {
            FinamiForm {
                suggestionRow
                LabeledContent("Джерело",value:event.source)
                FinamiOperationAccountPicker(title: "Рахунок", identifier: "qa.capture.account", accounts: accountChoices, selection: $accountID, allowEmpty: true, showsBalances: false)
                if accountID.isEmpty { Text("Рахунок не визначено однозначно. Вибери його вручну.").foregroundStyle(.orange) }
                amountRow
                directionRow
                LabeledContent("Дата",value:event.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "uk_UA"))))
                if let available = event.reportedAvailable { LabeledContent("Доступно за даними банку", value: captureMoney(available, event.currency)); Text(event.balanceAccount == accountID ? "Це довідкова сума, а не витрата." : "Це довідкова сума іншого або невизначеного рахунку. Для вибраного рахунку її не буде збережено.").font(.caption).foregroundStyle(event.balanceAccount == accountID ? Color.primary : Color.orange) }
                if !event.merchant.isEmpty {LabeledContent("Продавець",value:event.merchant)}
                if event.incoming && event.incomeHint == true { Text("Явний тип доходу розпізнано. Підтвердьте, що це не переказ власних коштів.").font(.caption).foregroundStyle(.secondary) }
                Picker("Тип",selection:$kind){ForEach(allowed){k in Text(k.title).tag(k)}}
                if duplicate {
                    Text(repeated ? "Такий самий текст повідомлення вже оброблено. Повтор не змінить баланс автоматично." : "Схожа операція вже є. Якщо це та сама покупка, відхиліть подію.").foregroundStyle(.orange)
                    if !captureMasked {
                        ForEach(reviewCandidates) { candidate in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(candidate.note.isEmpty ? candidate.category : candidate.note).font(.subheadline.weight(.medium))
                                Text(candidate.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "uk_UA"))) + " · " + candidate.sourceLabel).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Toggle("Це інша, окрема покупка", isOn: Binding(get: { separate }, set: { value in
                        accepted = value ? similar : []
                        acceptedRepeat = value && repeated
                    }))
                }
                if let o=s.capturedOperation(selectedEvent,kind:kind) {
                    if kind.isReportCategory {
                        categorySelection(automatic: o.category)
                        if category.isEmpty, let reason = s.categoryReason(event.merchant, kind: kind) { Text(reason).font(.caption).foregroundStyle(.secondary) }
                        if !event.merchant.isEmpty { Toggle("Запам’ятати категорію продавця", isOn: $remember) }
                    }
                    if kind == .receipt { Picker("У звітах", selection: $receiptTreatment) { ForEach(FinamiReceiptTreatment.unlinkedChoices) { Text($0.title).tag($0) } } }
                    if let rate=o.exchangeRate {LabeledContent("Курс UAH/USD (поточний)",value:captureMasked ? "••••" : rate);LabeledContent("Еквівалент",value:captureMoney(o.amount));Text("Після збереження можна виправити курс у редакторі операції.").font(.caption)}
                }
                else if complete && !accountID.isEmpty {Text("Рахунок видалено, валюта не збігається або немає курсу. Перевірте рахунок і курс. За потреби внесіть платіж вручну.").foregroundStyle(.orange)}
                learningRows
                Button("Зберегти операцію"){confirm=true}.disabled(!complete || s.capturedOperation(selectedEvent,kind:kind)==nil || (duplicate && !separate))
                Button("Відхилити подію",role:.destructive){discard=true}
            }.accessibilityIdentifier("qa.capture.scroll").finamiSaving(saving).finamiPage().navigationTitle("Перевірка платежу").navigationBarTitleDisplayMode(.inline)
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("Закрити"){dismiss()}.disabled(saving)}}
                .interactiveDismissDisabled(saving)
                .onAppear(perform: prepare).onChange(of: kind) { value in category = hint?.kind == value ? hint?.category ?? "" : ""; receiptTreatment = .pending }.onChange(of: category) { value in if kind == .receipt { receiptTreatment = FinamiReceiptTreatment.suggestion(value) } }.onChange(of: accountID) { _ in clearAccepted() }
                .confirmationDialog("Зберегти платіж?",isPresented:$confirm){Button("Зберегти", action: save)}
                .confirmationDialog("Відхилити без запису?",isPresented:$discard){Button("Відхилити",role:.destructive){finish(FinamiCaptureAnswer(event:event,operation:nil))}}
        }
    }
}

// Only the answers are listed: there is no message text to show.
struct FinamiLearnedAnswersView: View {
    @EnvironmentObject private var s: Store
    @State private var forgetAll = false
    private var rows: [(key: String, value: FinamiCaptureLesson)] {
        (s.db.captureLessons?.items ?? [:]).sorted { $0.value.updated == $1.value.updated ? $0.key < $1.key : $0.value.updated > $1.value.updated }
    }
    private func title(_ lesson: FinamiCaptureLesson) -> String {
        [lesson.kind.title, lesson.category].compactMap { $0 }.joined(separator: " · ")
    }
    private func detail(_ key: String, _ lesson: FinamiCaptureLesson) -> String {
        let source = key.hasPrefix("wallet:") ? "Apple Pay" : "Повідомлення банку"
        return [source, lesson.account.map { s.accountName($0) }, "підтверджено: \(lesson.confirmations)"].compactMap { $0 }.joined(separator: " · ")
    }
    private func forget(_ keys: [String]) {
        s.change { d in d.captureLessons?.remove(keys) }
    }
    var body: some View {
        let rows = self.rows
        FinamiList {
            Section {
                Text("Finami запам’ятовує, як ти уточнив подію, і підказує це для такого самого повідомлення або магазину. Суми, номери карток, дати й тексти не зберігаються. Якщо вибрати інший варіант, він замінить попередній.").font(.caption)
                if rows.isEmpty { Text("Ще немає відповідей. Вони з’являться після уточнення подій у Вхідних операціях.").foregroundStyle(.secondary) }
            }
            ForEach(rows, id: \.key) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(title(row.value)).font(.subheadline.weight(.semibold))
                    Text(detail(row.key, row.value)).font(.caption).foregroundStyle(.secondary)
                    Text(row.value.updated.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "uk_UA")))).font(.caption2).foregroundStyle(.secondary)
                }.accessibilityElement(children: .combine)
            }.onDelete { offsets in forget(offsets.map { rows[$0].key }) }
            if !rows.isEmpty { Button("Забути всі відповіді", role: .destructive) { forgetAll = true } }
        }.finamiPage().navigationTitle("Навчені відповіді").toolbar { EditButton() }
            .confirmationDialog("Забути всі відповіді?", isPresented: $forgetAll, titleVisibility: .visible) {
                Button("Забути", role: .destructive) { s.change { $0.captureLessons = nil } }
            } message: { Text("Операції, категорії та правила магазинів не зміняться.") }
    }
}

struct AutomationGuide: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject var s:Store
    @State private var accountID=""
    let title: String
    let steps: [String]
    var body: some View {
        ScrollView {VStack(alignment:.leading,spacing:20){
            if title.contains("Apple Pay") || title.contains("Сповіщення банку") { Picker("Рахунок Finami",selection:$accountID){Text("Вибрати рахунок").tag("");ForEach(s.db.accounts){a in Text(a.name+" · "+a.code).tag(a.id)}};Button { UIPasteboard.general.string=accountID;if let url=URL(string:"shortcuts://") {openURL(url)} } label:{Label("Відкрити Команди для налаштування",systemImage:"bolt.fill")}.buttonStyle(.borderedProminent).disabled(accountID.isEmpty);Text("Код рахунку скопіюється. У Командах додай потрібний системний тригер. Ця кнопка відкриває Команди, а не імпортує готовий шаблон.").font(.caption).foregroundStyle(.secondary) }
            ForEach(Array(steps.enumerated()),id:\.offset){entry in
                HStack(alignment:.top,spacing:14){
                    Text(String(entry.offset+1)).font(.headline).foregroundStyle(.white).frame(width:36,height:36).background(finoraAccent,in:Circle())
                    Text(entry.element).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                }
            }
        }.padding()}.finamiPage().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
    static let wallet=[
        "У Finami → Рахунки створіть картку, перевірте валюту та кредитний ліміт. У Ще → Автоматизація виберіть цю картку і скопіюйте її код.",
        "Відкрийте Команди. У новому редакторі додайте тригер «Коли торкають картку»; у старішому — Автоматизація → + → Транзакція. Шукайте Wallet або Гаманець. Доступність залежить від iOS.",
        "Виберіть лише потрібну картку в When I tap / Коли торкаюся. Категорії та продавці — усі. Виберіть Run Immediately / Запускати негайно, якщо доступно.",
        "Краще додати дію вручну, а не з готового файлу команди: є повідомлення, що з файлу дозвіл «Завжди дозволяти» може не зберігатися. Якщо запит з’являється після кожної оплати, видаліть дію та додайте її вручну.",
        "Натисніть Далі → Нова порожня автоматизація → Додати дію. Знайдіть «Finami: Apple Pay · надійний запис» (пошук Finami): вона приймає суму текстом разом із валютою. Якщо дія не відображається, відкрийте Finami після встановлення, закрийте й знову відкрийте Команди. Спробуйте запустити Finami: перевірка зв’язку; це безпечний тест, не покупка.",
        "У Сума вставте змінну Shortcut Input / Вхідні дані команди. Торкніться змінної ще раз і виберіть властивість Amount, а не весь об’єкт. У Продавець — та сама змінна, властивість Merchant, у Картка — Card or Pass. Якщо властивості немає, залиште поле порожнім.",
        "У Код рахунку вставте скопійований код. Без нього рахунок визначається за прив’язкою картки. У розгорнутій дії можна явно вказати UAH для гривневих оплат; якщо валюта є у самій сумі, вона має пріоритет. Не фіксуй UAH для оплат в іншій валюті. Якщо сума не надійшла або вона в іншій валюті, оплата чекатиме у Вхідних: введіть там суму, яку списав банк.",
        "Стара дія «Finami: Apple Pay» працює далі, але приймає суму лише числом. Щоб перейти на нову, видаліть стару дію з автоматизації. Не залишайте обидві, інакше одна оплата потрапить у чергу двічі. Запуск кнопкою ▶ без оплати додасть порожню подію; її можна відхилити.",
        "Збережіть автоматизацію та перевірте, що її ввімкнено. При наступній звичайній покупці відкрийте Finami → Операції → Вхідні операції. Звірте суму та картку. Після успішного тесту за бажанням увімкніть Apple Pay без підтвердження.",
        "Повторіть для кожної картки. Wallet-тригер не гарантує облік онлайн-покупок, фізичних карток, Apple Watch або завершення банківського списання. Звіряйте з випискою; помилкову подію відхиліть або виправте операцію."]
    static let messages=[
        "У банку увімкніть саме SMS про проведені операції, якщо банк пропонує їх. Не використовуйте SMS з кодами безпеки. Застосунок не читає історію SMS.",
        "У Finami → Ще → Автоматизація виберіть картку, скопіюйте її код. Спочатку перевірте знеособлений приклад повідомлення в тесті розпізнавання.",
        "Команди → Автоматизація → + → Повідомлення (Message). Вкажіть справжнього відправника банківських SMS, а також фільтр тексту для покупок або останніх цифр потрібної картки. Не обирайте всі повідомлення. Увімкніть негайний запуск, якщо доступний.",
        "Нова порожня автоматизація → Додати дію → Finami: Bank message. У Message text передайте Shortcut Input → Content / Текст. У Account code вставте код відповідної картки. Збережіть.",
        "При наступному SMS відкрийте Finami → Операції → Вхідні операції. Спочатку звірте вручну. Якщо формат стабільно розпізнається, увімкніть Однозначні покупки з SMS.",
        "Приклад: Оплата 125,50 UAH; Магазин: ATБ; Баланс 1000 UAH. Розпізнається сума оплати, а не баланс. Якщо є кілька сум, незрозуміла валюта, OTP або відмова — дія не запише транзакцію. Внесіть підтверджений платіж вручну або імпортуйте виписку.",
        "Для різних карток використовуйте різні фільтри. SMS можуть бути платними або недоступними у вашому банку. Перекази, поповнення й погашення підтверджуйте окремо."]
    static let notifications=[
        "На iOS 27 відкрийте Команди, створіть нову команду та в редакторі виберіть розділ Автоматизація → Сповіщення (Notification). На старіших iOS використовуйте SMS, Wallet або виписки.",
        "Виберіть тільки застосунок потрібного банку. Заповніть фільтр Назва містить Купівля (якщо банк використовує цей заголовок) або видаліть порожній фільтр. Для інших типів операцій використайте окреме правило; коди безпеки не передавайте.",
        "Додайте дію Finami: сповіщення банку. У Текст сповіщення виберіть змінну Сповіщення та її текст/тіло (Body). Якщо банк передає тип операції окремо (наприклад, Купівля), розгорніть дію та передайте властивість Title в Заголовок сповіщення. Якщо сума у підзаголовку, об’єднайте потрібні поля через дію Текст. У Код рахунку Finami вставте скопійований код або Auto. Для Auto обов’язково розгорніть поле Банк і введіть ПУМБ (або відповідний банк), а в рахунку Finami перевірте маску картки. Не передавайте OTP чи повідомлення безпеки.",
        "Увімкніть автоматизацію в редакторі команди. За можливості вимкніть підтвердження перед запуском. Перевірте наступну реальну оплату у вхідних Finami та час останнього повідомлення. Не вмикайте одночасно два джерела для тієї ж картки без звірки. Готові дії доступні через Програми → Finami після реєстрації iOS. Щоб отримати імпортований шаблон, збережіть створену команду через Поділитися → Копіювати посилання iCloud."]
    static let banks=[
        "ПУМБ: Wallet або SMS/сповіщення, якщо доступні; для звірки використовуйте PDF-виписку. Кредитний ліміт задайте в картці, не як дохід.",
        "А-БАНК: Wallet або SMS/сповіщення, якщо доступні; PDF із MCC для точнішої категоризації.",
        "monobank: у Банки та імпорт можна підключити персональний API для ручного оновлення. Не дублюйте автоматичний облік через Wallet без перевірки.",
        "ОТП: Wallet або SMS/сповіщення, якщо доступні; підтримується XLSX-виписка.",
        "Приват24: Wallet або SMS/сповіщення, якщо доступні. PDF виписку можна перевірити через імпорт банків.",
        "Під час імпорту банк може показати іншу суму або дату. Можливі дублікати з автоматизації позначаються та не вибираються автоматично. Якщо це той самий платіж — залиште один запис і звірте його з банком. Якщо окремий — оберіть його вручну.",
        "Вимкнення: Команди → Автоматизація → виберіть створене правило → вимкніть або видаліть. В Finami також можна вимкнути автоматичне збереження; тоді події лишатимуться у вхідних. Для ручного введення використовуйте Додати операцію."]
}

// Diagnostic data is independent of the ledger. Invalid inputs cannot be replayed as money.
private struct FinamiAttemptJournalView: View {
    struct Row: Identifiable {
        let id: UUID
        let date: Date
        let label: String
        let accepted: Bool
    }
    let title: String
    let note: String
    let load: () throws -> [Row]
    @State private var rows: [Row] = []
    @State private var unavailable = false
    static var wallet: FinamiAttemptJournalView {
        FinamiAttemptJournalView(title: "Журнал Apple Pay", note: "Лише час і статус виклику. Прийняті платежі можна перевірити у Вхідних операціях. Якщо оплати немає в журналі, Команди не запустили дію: перевір, чи ввімкнена автоматизація. Журнал не створює фінансових операцій.", load: {
            try FinamiWalletJournal.read(in: FinamiWalletJournal.folder()).map { Row(id: $0.id, date: $0.date, label: $0.status.label, accepted: $0.status.accepted) }
        })
    }
    static var notifications: FinamiAttemptJournalView {
        FinamiAttemptJournalView(title: "Журнал сповіщень", note: "Лише час і статус, без тексту й сум. Якщо оплату пропущено, перевір знеособлений приклад у тесті розпізнавання. Якщо її немає в журналі, Команди не передали сповіщення.", load: {
            try FinamiNotificationJournal.read(in: FinamiNotificationJournal.folder()).map { Row(id: $0.id, date: $0.date, label: $0.status.label, accepted: $0.status.accepted) }
        })
    }
    private func reload() {
        do { rows = Array(try load().prefix(100)); unavailable = false }
        catch { unavailable = true }
    }
    var body: some View {
        FinamiList {
            Section {
                Text(note).font(.caption)
                if unavailable { Text("Журнал недоступний. Спробуй оновити.").foregroundStyle(.orange) }
                if rows.isEmpty && !unavailable { Text("Немає записів") }
            }
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Label(row.label, systemImage: row.accepted ? "checkmark.circle" : "exclamationmark.circle")
                    Text(row.date.formatted(Date.FormatStyle(date: .abbreviated, time: .standard, locale: Locale(identifier: "uk_UA")))).font(.caption).foregroundStyle(.secondary)
                }
            }
        }.finamiPage().navigationTitle(title).onAppear(perform: reload).refreshable { reload() }
    }
}
