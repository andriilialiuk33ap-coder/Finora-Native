import XCTest

final class FinamiUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset"]
        // These tests immediately launch their own fixture. Avoid launching and killing an unused app.
        let bootsOwnFixture = [
            "testOldDesignNamesOpenAccent", "testOnlyEightLooksAvailable",
            "testIndependentAccountPrivacyPersists", "testRealVisionOCR", "testPumbZeroNextPaymentOCR",
            "testConceptCreationMenu", "testDeletedOperationReturns", "testUnsavedOperationIsOfferedAfterRestart",
            "testOperationSelectionSheets", "testHiddenAccountMasksDerivedAmounts", "testHiddenAmountsCanBeShownAgain",
            "testInboxShowsSavedOperationsThatNeedAnswers", "testAddMenuOpensDebtAndReminder", "testScanOnlyRecordIsChosen",
            "testDesignGalleryAppliesAndRestores", "testCashFlowIncomeAndSimulation",
            "testCashFlowShowsBothDailyAmountsAndSavesScenario", "testHealthCheckNamesBrokenSchedule",
            "testBrokenScheduleLeadsToHealthCheck", "testReminderEditorProtectsChanges",
            "testFutureObligationsOpen", "testAppearanceSheetsSelectionAndPersistence",
            "testStatementImportOpensFromTools", "testLook",
            "testScanOrderIsOneCard", "testScanUpdatesKnownInstallment", "testInboxChoosesSeveral"
        ]
        if bootsOwnFixture.contains(where: { name.contains($0) }) { return }
        let fixtures = ["testCaptureLinksExistingExpense":"--finami-qa-match-fixture",
                        "testSeparateManualPurchase":"--finami-qa-repeat-fixture",
                        "testFullInstallmentPreview":"--finami-qa-payment-fixture",
                        "testUseExistingDebitFromCheckout":"--finami-qa-link-fixture",
                        "testDuplicateSubscriptionPeriod":"--finami-qa-hidden-subscription-fixture",
                        "testManualSubscriptionPaymentIsNotRepeated":"--finami-qa-hidden-subscription-fixture",
                        "testHiddenSubscriptionFromSearch":"--finami-qa-hidden-subscription-fixture",
                        "testIncomingOperationsFromJournal":"--finami-qa-inbox-fixture",
                        "testInboxFiltersAndDiagnostics":"--finami-qa-inbox-fixture",
                        "testInboxSavedCategoryCanBeSelectedAndPersisted":"--finami-qa-inbox-saved-category-fixture",
                        "testHomeReviewOpensMatchingOperations":"--finami-qa-home-review-fixture",
                        "testHomeAccountTemplateAndRightPersist":"--finami-qa-home-accounts-fixture",
                        "testAllUpcomingPaymentsAndArchive":"--finami-qa-upcoming-fixture",
                        "testReportShowsAccountLines":"--finami-qa-reports-fixture",
                        "testAccountRowOpensDetails":"--finami-qa-design-fixture",
                        "testBalanceReconciliationPersists":"--finami-qa-design-fixture",
                        "testNumberPadKeyboardCloses":"--finami-qa-design-fixture",
                        "testInstallmentPaidFromSelectedAccount":"--finami-qa-payment-fixture",
                        "testInstallmentRowOpensAndCloses":"--finami-qa-payment-fixture",
                        "testInstallmentArchiveAndReturn":"--finami-qa-payment-fixture",
                        "testExistingOperationLinksToInstallment":"--finami-qa-link-fixture",
                        "testStatementAsksAboutMovedDates":"--finami-qa-shift-fixture",
                        "testRecurringSuggestionCreatesSubscription":"--finami-qa-recurring-fixture"]
        if let fixture = fixtures.first(where: { name.contains($0.key) })?.value { app.launchArguments.append(fixture) }
        app.launch()
        visible(tabButton("Головна"))
    }
    /// There is no tab «Рахунки»: its page opens from «Ще» (`openAccounts`).
    private func tabButton(_ name: String) -> XCUIElement {
        app.buttons[["Головна": "qa.tab.0", "Операції": "qa.tab.1", "Звіти": "qa.tab.3", "Ще": "qa.tab.4"][name] ?? name]
    }
    /// Looks an element up by its accessibility identifier, whatever its type, so copy changes do not break tests.
    private func byID(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func visible(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        // Build 153: one look at the screen took 14 seconds on a busy CI runner, so 15 seconds allowed a single look.
        XCTAssertTrue(element.waitForExistence(timeout: 45), "Missing: \(element)", file: file, line: line)
    }
    private func awaitValue(_ element: XCUIElement, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        // On a busy CI runner a single accessibility snapshot can take over 15 seconds.
        // Poll the actual value; do not equate a waiter's timeout with an incorrect value.
        let deadline = ProcessInfo.processInfo.systemUptime + 30
        var observed: String?
        repeat {
            if element.exists {
                observed = element.value as? String
                if observed == value { return }
            }
            if ProcessInfo.processInfo.systemUptime < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            }
        } while ProcessInfo.processInfo.systemUptime < deadline
        XCTFail("Expected \(value), got \(String(describing: observed))", file: file, line: line)
    }
    /// Types only after the field really has keyboard focus. On a slow simulator the first tap can land
    /// before the field is ready, and typeText then fails with "no keyboard focus".
    private func typeInto(_ field: XCUIElement, _ text: String, file: StaticString = #filePath, line: UInt = #line) {
        visible(field, file: file, line: line)
        for _ in 0..<3 {
            field.tap()
            let deadline = ProcessInfo.processInfo.systemUptime + 5
            while ProcessInfo.processInfo.systemUptime < deadline {
                if (field.value(forKey: "hasKeyboardFocus") as? Bool) == true { field.typeText(text); return }
                RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            }
        }
        XCTFail("No keyboard focus: \(field)", file: file, line: line)
    }
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    /// Waits up to 10 seconds until an element can be tapped: a home that is still settling reports false for a moment.
    /// Build 49392040387: the «+» of a Pro home was found but not tappable at once. A failure now says why.
    private func waitHittable(_ element: XCUIElement, _ context: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        visible(element, file: file, line: line)
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while !element.isHittable && ProcessInfo.processInfo.systemUptime < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        guard !element.isHittable else { return }
        capture("not-hittable-" + context)
        let matches = app.descendants(matching: .any).matching(identifier: element.identifier).count
        XCTFail("Not tappable after \(Int(timeout)) s: \(context); frame \(element.frame), window \(app.windows.firstMatch.frame), enabled \(element.isEnabled), matches \(matches), keyboard \(app.keyboards.firstMatch.exists), sheets \(app.sheets.count), alerts \(app.alerts.count)", file: file, line: line)
    }
    /// Waits until a control stops moving. A menu that is still opening has an infinite or changing frame,
    /// and on a busy CI runner XCTest then has no point to tap. It never taps by itself.
    private func waitSettled(_ element: XCUIElement, _ context: String, timeout: TimeInterval = 90, file: StaticString = #filePath, line: UInt = #line) {
        visible(element, file: file, line: line)
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var last = CGRect.null
        repeat {
            let frame = element.exists ? element.frame : .null
            let usable = !frame.isNull && !frame.isInfinite && !frame.isEmpty && frame.midX.isFinite && frame.midY.isFinite
            if usable && frame == last { return }
            last = usable ? frame : .null
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        } while ProcessInfo.processInfo.systemUptime < deadline
        capture("not-settled-" + context)
        XCTFail("Still moving after \(Int(timeout)) s: \(context); last frame \(last)", file: file, line: line)
    }
    private func launchConcept(_ key: String, _ extra: [String] = []) {
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-concept", key] + extra
        app.launch()
        visible(tabButton("Головна"))
    }
    private func homeElement(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }
    // Every earlier design was removed. Its stored name opens «Акцент», also after the next ordinary start.
    func testOldDesignNamesOpenAccent() {
        for key in ["horizon", "bento", "ivoryLedger", "wallet"] {
            launchConcept(key)
            visible(homeElement("qa.home.design.Finami Accent")); visible(lookBlock)
            capture("design-old-name-" + key)
        }
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(homeElement("qa.home.design.Finami Accent"))
    }
    // «Черга справ»: every kind of task opens its own list.
    func testLookQueueRoutes() {
        let routes = [("--finami-qa-inbox-fixture", "incoming", "Вхідні операції"), ("--finami-qa-payment-fixture", "overdue", "Календар платежів"),
                      ("--finami-qa-home-review-fixture", "review", "Уточнення операцій")]
        for (fixture, id, title) in routes {
            app.terminate(); app.launchArguments = ["--finami-qa", "--finami-qa-reset", fixture]; app.launch()
            openMenuRow("qa.studio.inbox", group: "Дані")
            visible(app.navigationBars["Черга справ"])
            let link = byID("qa.look.attention." + id)
            waitHittable(link, "queue-" + id); link.tap()
            visible(app.navigationBars[title])
            capture("look-queue-" + id)
        }
    }
    func testLookAddButtonAndPrivacyEye() {
        launchConcept("finamiAccent")
        let add = app.buttons["qa.concept.add"]
        waitHittable(add, "dock-add")
        XCTAssertGreaterThanOrEqual(add.frame.height, 43.5)
        XCTAssertGreaterThanOrEqual(add.frame.width, 43.5)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(add.frame))
        add.tap()
        visible(app.buttons["qa.concept.add.manual"])
        let cancel = app.navigationBars["Швидка дія"].buttons["Скасувати"]
        visible(cancel); cancel.tap()
        let eye = app.buttons["qa.amounts.toggle"], sum = homeElement("qa.look.balance")
        waitHittable(eye, "privacy-eye"); awaitValue(eye, "Показано"); XCTAssertFalse(sum.label.contains("приховано"), sum.label)
        eye.tap(); awaitValue(eye, "Приховано"); XCTAssertTrue(sum.label.contains("приховано"), sum.label); capture("look-eye-hidden")
        eye.tap(); awaitValue(eye, "Показано"); XCTAssertFalse(sum.label.contains("приховано"), sum.label)
    }
    // 2026-12-09 · 2: the main flows on the interface that people really use.
    func testLookTabsCoreFlows() {
        launchConcept("finamiAccent")
        tabButton("Операції").tap(); visible(app.navigationBars["Операції"])
        visible(byID("qa.operations.summary")); capture("look-flow-operations")
        tabButton("Звіти").tap()
        visible(byID("qa.reports.period")); visible(byID("qa.reports.summary")); capture("look-flow-reports")
        openMenuRow("qa.reminders.open", group: "Платежі")
        visible(app.buttons["qa.reminders.add"])
        let test = byID("qa.reminders.test")
        for _ in 0..<6 { if test.exists && test.isHittable { break }; app.swipeUp() }
        visible(test); capture("look-flow-reminders")
    }
    // 4 and S1: an income dated in ten days is not in the balance yet, but its account lists it as planned.
    func testLookPlannedOperationsAreShown() {
        launchConcept("finamiAccent", ["--finami-qa-cash-fixture"])
        openAccounts()
        let row = app.buttons["qa.studio.account.qa-concept-card"]
        for _ in 0..<6 { if row.exists { break }; app.swipeUp() }
        visible(row); XCTAssertTrue(row.label.contains("Заплановано: 1"), row.label)
        capture("look-planned-account")
    }
    // AI3-90: the new look had no UI test at all.
    private var lookBlock: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "qa.look.block.")).firstMatch
    }
    func testLookHomeAndCalendar() {
        launchConcept("finamiAccent")
        visible(lookBlock); capture("look-home")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "••••")).firstMatch.exists, "nothing is hidden in this fixture")
        let edit = app.buttons["qa.look.home.edit"]
        visible(edit); edit.tap()
        let done = app.buttons["qa.look.edit.done"]
        visible(done); done.tap()
        visible(lookBlock)
    }
    // Mock-up Д3: the round button changes the balance, the eye hides only this card.
    func testLookBalanceCardSwitchesAndHides() {
        launchConcept("finamiAccent", ["--finami-qa-credit-account"])
        let sum = homeElement("qa.look.balance"), next = app.buttons["qa.look.balance.next"], eye = app.buttons["qa.look.balance.eye"]
        visible(sum); XCTAssertTrue(sum.label.contains("Власні кошти"), sum.label)
        visible(next); next.tap()
        XCTAssertTrue(sum.label.contains("Кредитний ліміт"), sum.label)
        next.tap(); XCTAssertTrue(sum.label.contains("Власні + кредит"), sum.label); capture("look-balance-together")
        visible(eye); eye.tap(); XCTAssertTrue(sum.label.contains("приховано"), sum.label); capture("look-balance-hidden")
        eye.tap(); XCTAssertFalse(sum.label.contains("приховано"), sum.label)
    }
    // Mock-ups 10–17: a tap opens the window of the operation, «Змінити» the editor with three types and two accounts.
    func testLookOperationWindowAndEditor() {
        launchConcept("finamiAccent")
        tabButton("Операції").tap()
        for id in ["month", "type", "account", "category"] { visible(byID("qa.operations.quick." + id)) }
        XCTAssertFalse(byID("qa.operations.search").exists)
        let find = byID("qa.operations.search.toggle")
        visible(find); find.tap(); visible(byID("qa.operations.search")); capture("look-operations-filters")
        find.tap(); waitForDisappearance(byID("qa.operations.search"), "the button now says «\(find.label)»")
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "qa.operations.record.")).firstMatch
        for _ in 0..<4 { if row.exists && row.isHittable { break }; app.swipeUp() }
        visible(row); capture("look-operations"); row.tap()
        let edit = app.buttons["qa.look.operation.edit"]
        visible(edit); visible(app.buttons["qa.look.receipt.add"]); capture("look-operation-window"); edit.tap()
        let type = app.buttons["qa.look.type"], transfer = app.buttons["Переказ"]
        visible(type); capture("look-editor"); type.tap(); visible(transfer); transfer.tap()
        visible(app.buttons["qa.editor.destination"]); capture("look-editor-transfer")
    }
    // «Перевірка даних»: one row of «Ще», one list, and each row opens the page that used to have its own row.
    func testLookDataChecksAreOneList() {
        launchConcept("finamiAccent")
        tabButton("Ще").tap()
        let group = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Дані")).firstMatch, checks = app.buttons["qa.look.open.checks"]
        for _ in 0..<6 { if group.exists && group.isHittable { break }; app.swipeUp() }
        visible(group); group.tap()
        for _ in 0..<4 { if checks.exists && checks.isHittable { break }; app.swipeUp() }
        visible(checks); checks.tap()
        visible(app.navigationBars["Перевірка даних"]); capture("look-data-checks")
        for (id, title) in [("reconcile", "Звірка залишків"), ("similar", "Перевірка операцій"), ("quality", "Якість фінансових даних"), ("state", "Перевірка стану")] {
            let row = app.buttons["qa.look.checks." + id]
            visible(row); row.tap(); visible(app.navigationBars[title])
            app.navigationBars[title].buttons.firstMatch.tap(); visible(app.navigationBars["Перевірка даних"])
        }
        let diagnostics = app.buttons["qa.look.checks.diagnostics"]
        visible(diagnostics); diagnostics.tap(); visible(app.navigationBars["Діагностика"])
        // Moved here from «Вхідні» (owner, 2026-12-23).
        let journals = app.descendants(matching: .any).matching(identifier: "qa.inbox.diagnostics").firstMatch
        visible(journals); journals.tap(); visible(app.navigationBars["Журнали та звірка"])
    }
    // ЧС1 (owner, 2026-12-23): one queue instead of «Вхідні» in «Ще».
    func testLookQueueOpensFromMenu() {
        launchConcept("finamiAccent")
        tabButton("Ще").tap()
        let queue = app.descendants(matching: .any).matching(identifier: "qa.studio.inbox").firstMatch
        visible(queue); queue.tap()
        visible(app.navigationBars["Черга справ"])
        capture("look-queue")
    }
    // The owner's notes of 2026-12-22: 2А «Усі платежі» with its calendar and 10В «Деталі платежу».
    func testLookAllPaymentsAndDetails() {
        launchConcept("finamiAccent")
        let pay = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Що оплатити")).firstMatch
        for _ in 0..<6 { if pay.exists && pay.isHittable { break }; app.swipeUp() }
        visible(pay); capture("look-home-blocks"); pay.tap()
        let all = app.buttons["Усі платежі й календар"]
        for _ in 0..<3 { if all.exists && all.isHittable { break }; app.swipeUp() }
        visible(all); all.tap(); visible(app.navigationBars["Усі платежі"])
        let row = app.buttons["qa.upcoming.row.qa-concept-loan"], calendar = app.buttons["qa.upcoming.mode.1"], list = app.buttons["qa.upcoming.mode.0"]
        visible(row); visible(byID("qa.upcoming.count")); capture("look-all-payments")
        visible(calendar); calendar.tap(); visible(byID("qa.look.calendar.month")); capture("look-all-payments-calendar")
        list.tap(); visible(row); row.tap()
        visible(app.navigationBars["Деталі платежу"]); visible(app.buttons["qa.payment.pay"]); visible(byID("qa.payment.amount"))
        capture("look-payment-details")
        app.buttons["qa.payment.close"].tap(); visible(app.navigationBars["Усі платежі"])
    }
    // П2: the window of a subscription in the new look.
    func testLookSubscriptionWindow() {
        launchConcept("finamiAccent")
        tabButton("Ще").tap()
        let open = app.buttons["qa.look.open.subscriptions"]
        let group = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Платежі")).firstMatch
        visible(group); if !open.exists { group.tap() }
        for _ in 0..<6 { if open.exists && open.isHittable { break }; app.swipeUp() }
        visible(open); open.tap()
        let add = app.buttons["qa.look.window.add"]; visible(add); add.tap()
        visible(app.navigationBars["Підписка"]); visible(byID("qa.subscription.period")); capture("look-subscription")
        // З3: «Зберегти» is at the bottom, closed until the window has what it needs.
        let save = app.buttons["qa.save.bottom"]; visible(save); XCTAssertFalse(save.isEnabled)
        XCTAssertGreaterThan(save.frame.midY, app.windows.firstMatch.frame.midY)
        let history = byID("qa.subscription.history"); visible(history)
        XCTAssertFalse(app.buttons["Записати оплату"].exists)
    }
    // РП2: regular payments on one page; the filter keeps only its kind.
    func testLookRegularPayments() {
        launchConcept("finamiAccent")
        openRegularPayments()
        visible(byID("qa.upcoming.count")); visible(app.buttons["qa.regular.add"]); capture("look-regular-payments")
        XCTAssertFalse(app.staticTexts["Загальний залишок"].exists)
    }
    // Р1: a new account asks only for what its type needs.
    func testLookAccountWindow() {
        launchConcept("finamiAccent")
        tabButton("Ще").tap()
        let group = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Гроші")).firstMatch, accounts = app.buttons["qa.look.open.accounts"]
        for _ in 0..<6 { if group.exists && group.isHittable { break }; app.swipeUp() }
        visible(group); if !accounts.exists { group.tap() }
        for _ in 0..<4 { if accounts.exists && accounts.isHittable { break }; app.swipeUp() }
        visible(accounts); accounts.tap()
        let add = app.buttons["Додати рахунок"].firstMatch; visible(add); add.tap()
        let cash = app.buttons["qa.account.type.cash"]; visible(cash); capture("look-account")
        let bank = app.textFields["Банк (необов’язково)"]; visible(bank)
        cash.tap(); waitForDisappearance(bank)
    }
    // 7А «Рахунки» and 6В «Видимість рахунків».
    func testLookAccountsAndVisibility() {
        launchConcept("finamiAccent", ["--finami-qa-credit-account"])
        tabButton("Ще").tap()
        let group = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Гроші")).firstMatch, accounts = app.buttons["qa.look.open.accounts"]
        for _ in 0..<6 { if group.exists && group.isHittable { break }; app.swipeUp() }
        visible(group); if !accounts.exists { group.tap() }
        for _ in 0..<4 { if accounts.exists && accounts.isHittable { break }; app.swipeUp() }
        visible(accounts); accounts.tap()
        let cards = app.buttons["Картки рахунків і порядок"]
        for _ in 0..<4 { if cards.exists && cards.isHittable { break }; app.swipeUp() }
        visible(cards); cards.tap(); visible(app.navigationBars["Рахунки"])
        let own = byID("qa.accounts.own.total"), eye = app.buttons["qa.accounts.own.eye"]
        visible(own); XCTAssertFalse(own.label.contains("••••"), own.label); capture("look-accounts")
        eye.tap(); XCTAssertTrue(own.label.contains("••••"), own.label)
        eye.tap(); XCTAssertFalse(own.label.contains("••••"), own.label)
        let visibility = app.buttons["qa.accounts.visibility"]
        for _ in 0..<4 { if visibility.exists && visibility.isHittable { break }; app.swipeUp() }
        visible(visibility); visibility.tap(); visible(app.navigationBars["Видимість рахунків"])
        visible(app.switches["qa.visibility.home.qa-concept-cash"]); capture("look-account-visibility")
        app.buttons["qa.visibility.place.1"].tap(); visible(app.switches["qa.visibility.accounts.qa-concept-cash"])
    }
    func testLookHidesTotalsOfAHiddenAccount() {
        // More is spent than received, and no title may say so while an account is hidden.
        launchConcept("finamiAccent", ["--finami-qa-overspent", "--finami-qa-masked-account"])
        visible(lookBlock)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "••••")).firstMatch.waitForExistence(timeout: 45), "a hidden account must hide the total")
        let sum = homeElement("qa.look.balance")
        visible(sum); XCTAssertTrue(sum.label.contains("приховано"), sum.label)
        capture("look-masked")
        for _ in 0..<4 {
            XCTAssertFalse(revealingText.exists, "Home must not reveal that too much was spent")
            app.swipeUp()
        }
        XCTAssertFalse(revealingText.exists, "Home must not reveal that too much was spent")
    }
    // 9: a hidden subscription keeps its own amounts hidden, but every account still shows its balance, so their sum is shown too.
    func testLookHiddenSubscriptionKeepsBalance() {
        launchConcept("finamiAccent", ["--finami-qa-hidden-concept-subscription"])
        let sum = homeElement("qa.look.balance")
        visible(sum); XCTAssertFalse(sum.label.contains("приховано"), sum.label)
        capture("look-hidden-subscription")
    }
    // Titles about overspending reveal something about hidden amounts.
    private var revealingText: XCUIElement {
        let words = ["перевищ", "не вистачить", "більше, ніж отримано"]
        let rules = words.map { NSPredicate(format: "label CONTAINS[c] %@", $0) }
        return app.descendants(matching: .any).matching(NSCompoundPredicate(orPredicateWithSubpredicates: rules)).firstMatch
    }
    /// The tap goes to the switch itself: SwiftUI can expose the whole row as its frame.
    private func turnOn(_ toggle: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        waitHittable(toggle, toggle.identifier, file: file, line: line); awaitValue(toggle, "0", file: file, line: line)
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        awaitValue(toggle, "1", file: file, line: line)
    }
    func testLookVisibilityKeepsTotals() {
        launchConcept("finamiAccent", ["--finami-qa-hidden-account"])
        let sum = homeElement("qa.look.balance")
        visible(sum)
        let total = sum.label
        openAccounts()
        let visibility = app.buttons["qa.accounts.visibility"]
        for _ in 0..<4 { if visibility.exists && visibility.isHittable { break }; app.swipeUp() }
        visible(visibility); visibility.tap(); visible(app.navigationBars["Видимість рахунків"])
        turnOn(app.switches["qa.visibility.home.qa-concept-cash"])
        app.buttons["qa.visibility.place.1"].tap()
        awaitValue(app.switches["qa.visibility.accounts.qa-concept-cash"], "1")
        capture("account-visibility")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(sum); XCTAssertEqual(sum.label, total, "Visibility must not change the totals")
    }
    /// A page behind the gear of «Ще».
    private func openSettingsRow(_ id: String, title: String) {
        tabButton("Ще").tap()
        let gear = app.buttons["qa.look.settings"], row = app.buttons[id]
        visible(gear); gear.tap(); visible(app.navigationBars["Налаштування"])
        visible(row); row.tap()
        visible(app.navigationBars[title])
    }
    // «Дизайн» is behind the gear of «Ще», not in its groups.
    private func openDesignGallery() { openSettingsRow("qa.quick.design", title: "Дизайн") }
    func testOnlyEightLooksAvailable() {
        launchConcept("finamiAccent")
        openDesignGallery()
        for name in ["Accent", "Premium", "Hybrid", "Night", "GPT Accent", "GPT Premium", "GPT Hybrid", "GPT Night"] {
            revealAppearanceControl(app.buttons["qa.look.design.Finami " + name])
        }
        for name in ["Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance", "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism", "Dark Classic", "Wallet Stack"] {
            XCTAssertFalse(app.buttons["qa.look.design." + name].exists, name + " must not be offered")
        }
        XCTAssertFalse(app.buttons["qa.look.design.previous"].exists)
        capture("eight-looks")
        let privacy = app.buttons["qa.look.design.privacy"]
        revealAppearanceControl(privacy); privacy.tap(); visible(app.navigationBars["Приховані суми"])
    }
    // Amounts hidden by one account used to hide the totals for good: the eye of the totals was switched off.
    func testHiddenAmountsCanBeShownAgain() {
        launchConcept("finamiAccent", ["--finami-qa-masked-account"])
        openAccounts()
        let eye = app.buttons["qa.accounts.own.eye"], total = byID("qa.accounts.own.total")
        visible(eye); visible(total)
        XCTAssertTrue(total.label.contains("••••"), "One hidden account hides the total")
        eye.tap()
        let showAll = app.buttons["qa.privacy.showAll"]
        visible(showAll); capture("hidden-amounts")
        visible(app.buttons["qa.privacy.show.account.qa-concept-cash"])
        showAll.tap()
        let deadline = Date().addingTimeInterval(45)
        while total.label.contains("••••") && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
        XCTAssertFalse(total.label.contains("••••"), "The total must be visible again")
        capture("hidden-amounts-shown")
        // The eye of the app still hides and shows everything.
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        let toggle = app.buttons["qa.amounts.toggle"]
        visible(toggle); awaitValue(toggle, "Показано")
        toggle.tap(); awaitValue(toggle, "Приховано")
        toggle.tap(); awaitValue(toggle, "Показано")
    }
    func testDesignGalleryAppliesAndRestores() {
        launchConcept("finamiAccent")
        openDesignGallery()
        let apply = app.buttons["qa.look.design.apply"], undo = app.buttons["qa.design.undo"], night = app.buttons["qa.look.design.Finami Night"]
        revealAppearanceControl(night); XCTAssertFalse(apply.isEnabled, "Opening the page must not offer a change"); night.tap()
        revealAppearanceControl(apply); XCTAssertTrue(apply.isEnabled); capture("design-gallery"); apply.tap()
        revealAppearanceControl(undo); capture("design-gallery-applied"); undo.tap()
        waitForDisappearance(undo)
        tabButton("Головна").tap()
        visible(homeElement("qa.home.design.Finami Accent"))
    }
    func testInboxShowsSavedOperationsThatNeedAnswers() {
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-home-review-fixture"]
        app.launch()
        visible(tabButton("Операції")); tabButton("Операції").tap()
        let inbox = app.descendants(matching: .any).matching(identifier: "qa.operations.inbox").firstMatch
        for _ in 0..<6 { if inbox.exists && inbox.isHittable { break }; app.swipeUp() }
        visible(inbox); XCTAssertEqual(inbox.value as? String, "3"); inbox.tap()
        visible(app.navigationBars["Вхідні операції"])
        visible(app.buttons["qa.review.operation.qa-review-in"])
        XCTAssertFalse(app.buttons["qa.review.operation.qa-reviewed"].exists)
        capture("inbox-saved-operations")
    }
    func testConceptCreationMenu() {
        launchConcept("finamiAccent")
        let add = app.buttons["qa.concept.add"]
        waitHittable(add, "plus-creation-menu"); add.tap()
        let manual = app.buttons["qa.concept.add.manual"].firstMatch
        let voice = app.buttons["qa.concept.add.voice"].firstMatch
        let scan = app.buttons["qa.concept.add.scan"].firstMatch
        let transfer = app.buttons["qa.concept.add.transfer"].firstMatch
        let type = app.buttons["qa.look.type"]
        visible(manual); visible(voice); visible(scan)
        manual.tap(); visible(app.navigationBars["Операція"]); awaitValue(type, "Витрата")
        app.navigationBars["Операція"].buttons["Скасувати"].tap()
        waitHittable(add, "plus-after-manual"); add.tap()
        waitSettled(transfer, "add-transfer"); transfer.tap()
        visible(app.navigationBars["Операція"]); awaitValue(type, "Переказ")
        app.navigationBars["Операція"].buttons["Скасувати"].tap()
        waitHittable(add, "plus-after-transfer"); add.tap()
        waitSettled(scan, "add-scan-menu"); scan.tap()
        visible(app.navigationBars["Finami Scan"])
        app.navigationBars.buttons["Закрити"].tap()
        visible(add)
    }
    // Review 3: a debt and a reminder start from «＋» too.
    func testAddMenuOpensDebtAndReminder() {
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-concept", "finamiAccent"]
        app.launch()
        let add = app.buttons["qa.concept.add"]
        func choose(_ key: String) {
            waitHittable(add, "plus-" + key); add.tap()
            let row = app.buttons["qa.concept.add." + key].firstMatch
            visible(row)
            for _ in 0..<4 { if row.isHittable { break }; app.swipeUp() }
            waitSettled(row, "add-" + key); row.tap()
        }
        choose("debt")
        let owed = app.buttons["Мені винні"].firstMatch
        visible(owed); capture("add-debt-question"); waitSettled(owed, "debt-owed"); owed.tap()
        visible(app.navigationBars.buttons["Скасувати"].firstMatch); capture("add-debt")
        app.navigationBars.buttons["Скасувати"].firstMatch.tap()
        choose("reminder")
        visible(app.navigationBars["Нагадування"]); capture("add-reminder")
    }
    // Review 3: an operation deleted by mistake comes back with one tap.
    func testDeletedOperationReturns() {
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-link-fixture"]
        app.launch()
        let tab = tabButton("Операції"); visible(tab); tab.tap()
        let debit = operationRows.firstMatch
        openOperationWindow(debit)
        let remove = app.buttons["qa.look.operation.remove"]
        for _ in 0..<4 { if remove.exists && remove.isHittable { break }; app.swipeUp() }
        waitHittable(remove, "operation-remove"); remove.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Видалити", "qa.look.operation.remove")).firstMatch
        waitSettled(confirm, "delete-confirm"); confirm.tap()
        // The offer to return stays for 10 seconds, so it is looked for first.
        let back = app.buttons["qa.undo.return"]
        visible(back); back.tap()
        visible(debit); waitForDisappearance(back)
        XCTAssertEqual(operationRows.count, 1); capture("operation-returned")
    }
    // №14: iOS can close Finami in the background. What was typed is offered in the next new operation.
    func testUnsavedOperationIsOfferedAfterRestart() {
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-concept", "finamiAccent"]
        app.launch()
        func openEditor() {
            let add = app.buttons["qa.concept.add"]
            visible(add); add.tap()
            let manual = app.buttons["qa.concept.add.manual"].firstMatch
            visible(manual); manual.tap()
            visible(app.navigationBars["Операція"])
        }
        openEditor()
        XCTAssertFalse(app.buttons["qa.editor.draft.restore"].exists)
        let category = app.buttons["qa.editor.category"]
        revealEditorControl(category); category.tap()
        let taxi = app.buttons["qa.editor.category.option.🚕 Таксі"]
        revealSelectionOption(taxi, title: "Категорія", identifier: "qa.editor.category"); taxi.tap()
        revealEditorControl(category); awaitValue(category, "Транспорт / 🚕 Таксі")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 45) || app.state == .runningBackgroundSuspended)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openEditor()
        let restore = app.buttons["qa.editor.draft.restore"]
        visible(restore); capture("editor-draft"); restore.tap()
        revealEditorControl(category); awaitValue(category, "Транспорт / 🚕 Таксі")
        XCTAssertFalse(restore.exists)
        app.navigationBars["Операція"].buttons["Скасувати"].tap()
        let discard = app.buttons["Відхилити зміни"].firstMatch
        visible(discard); discard.tap()
        openEditor()
        XCTAssertFalse(app.buttons["qa.editor.draft.restore"].exists, "a discarded draft came back")
    }
    func testOperationSelectionSheets() {
        launchConcept("finamiAccent")
        let add = app.buttons["qa.concept.add"]
        visible(add); add.tap()
        let manual = app.buttons["qa.concept.add.manual"].firstMatch
        visible(manual); manual.tap()
        visible(app.navigationBars["Операція"])
        let type = app.buttons["qa.look.type"]
        visible(type); awaitValue(type, "Витрата")
        let category = app.buttons["qa.editor.category"]
        revealEditorControl(category); category.tap()
        let search = app.textFields["qa.editor.category.search"]
        visible(search)
        let taxi = app.buttons["qa.editor.category.option.🚕 Таксі"]
        revealSelectionOption(taxi, title: "Категорія", identifier: "qa.editor.category"); taxi.tap()
        revealEditorControl(category); awaitValue(category, "Транспорт / 🚕 Таксі")
        let account = app.buttons["qa.editor.account"]
        revealEditorControl(account); account.tap()
        let accountSearch = app.textFields["qa.editor.account.search"]
        typeInto(accountSearch, "1234")
        let card = app.buttons["qa.editor.account.option.qa-concept-card"]
        revealSelectionOption(card, title: "Рахунок", identifier: "qa.editor.account"); card.tap()
        revealEditorControl(account); awaitValue(account, "Демо картка")
        revealEditorControl(type); type.tap()
        let transfer = app.buttons["Переказ"]
        waitSettled(transfer, "type-transfer"); transfer.tap()
        revealEditorControl(type); awaitValue(type, "Переказ")
        let destination = app.buttons["qa.editor.destination"]
        revealEditorControl(destination); destination.tap()
        visible(app.navigationBars["Куди"])
        XCTAssertFalse(app.buttons["qa.editor.destination.option.qa-concept-card"].exists)
        let cash = app.buttons["qa.editor.destination.option.qa-concept-cash"]
        revealSelectionOption(cash, title: "Куди", identifier: "qa.editor.destination"); capture("editor-destination-sheet"); cash.tap()
        revealEditorControl(destination); awaitValue(destination, "Готівка")
        // Changes are never discarded without a question. Opening an editor without changes closes at once.
        app.navigationBars["Операція"].buttons["Скасувати"].tap()
        let discard = app.buttons["Відхилити зміни"].firstMatch
        visible(discard); capture("editor-unsaved-changes")
        discard.tap()
        visible(add)
    }
    /// A row of «Ще». «Дані» is closed at first; a pinned tile leads to the same place as its row.
    private func openMenuRow(_ identifier: String, group title: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = tabButton("Ще"); visible(tab, file: file, line: line); tab.tap()
        // Avoid a whole-application .any snapshot of the large More menu.
        let menu = app.scrollViews["qa.more.scroll"], row = menu.buttons[identifier].firstMatch
        visible(menu, file: file, line: line)
        if !row.exists {
            let group = menu.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            visible(group, file: file, line: line); awaitValue(group, "Згорнуто", file: file, line: line)
            revealControl(group, title: nil, scrollID: "qa.more.scroll", collection: false, showsDock: true, file: file, line: line)
            group.tap()
        }
        revealControl(row, title: nil, scrollID: "qa.more.scroll", collection: false, showsDock: true, file: file, line: line)
        row.tap()
    }
    /// М2: the regular payments are the second half of «Платежі й календар».
    private func openRegularPayments() {
        openMenuRow("qa.calendar.open", group: "Платежі")
        visible(app.navigationBars["Календар платежів"])
        let regular = app.buttons["qa.look.payments.mode.1"]; waitHittable(regular, "payments-mode"); regular.tap()
        visible(app.navigationBars["Регулярні платежі"])
    }
    /// «Рахунки» with their totals. They open over «Ще», so the dock is covered until the next start.
    private func openAccounts() {
        openMenuRow("qa.look.open.accounts", group: "Гроші")
        let cards = app.buttons["Картки рахунків і порядок"]
        for _ in 0..<4 { if cards.exists && cards.isHittable { break }; app.swipeUp() }
        visible(cards); cards.tap(); visible(app.navigationBars["Рахунки"])
    }
    /// A page of «Перевірка даних».
    private func openCheck(_ id: String, title: String) {
        openMenuRow("qa.look.open.checks", group: "Дані")
        visible(app.navigationBars["Перевірка даних"])
        let row = app.buttons["qa.look.checks." + id]
        for _ in 0..<4 { if row.exists && row.isHittable { break }; app.swipeUp() }
        visible(row); row.tap(); visible(app.navigationBars[title])
    }
    /// The search among all records is offered under what was typed in «Ще».
    private func openGlobalSearch() {
        let tab = tabButton("Ще"); visible(tab); tab.tap()
        typeInto(app.textFields["qa.look.search"], "qa")
        let link = app.buttons["qa.search.open"]
        waitHittable(link, "search-open"); link.tap()
        visible(app.navigationBars["Пошук Finami"])
    }
    /// «План по місяцях» of the regular payments.
    private func openCommitments() {
        openRegularPayments()
        visible(app.navigationBars["Регулярні платежі"])
        let plan = app.buttons["План по місяцях"]
        for _ in 0..<8 { if plan.exists && plan.isHittable { break }; app.swipeUp() }
        visible(plan); plan.tap()
        visible(app.navigationBars["Майбутні платежі"])
    }
    // The global switch is off. One hidden account must still hide everything made from several records.
    func testHiddenAccountMasksDerivedAmounts() {
        func scrollTo(_ element: XCUIElement) {
            for _ in 0..<12 { if element.exists { break }; app.swipeUp() }
            visible(element)
        }
        launchConcept("finamiAccent", ["--finami-qa-masked-account"])
        openMenuRow("qa.planning.open", group: "План")
        scrollTo(app.descendants(matching: .any).matching(identifier: "qa.planning.masked").firstMatch)
        capture("privacy-planning")
        launchConcept("finamiAccent", ["--finami-qa-masked-account"])
        openMenuRow("qa.assistant.open", group: "План")
        for identifier in ["qa.insights.forecast", "qa.insights.cashflow"] {
            let amount = app.staticTexts[identifier]
            scrollTo(amount); XCTAssertEqual(amount.label, "••••")
            capture("privacy-" + identifier)
        }
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "qa.insights.cash").firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Частка невитраченого доходу")).firstMatch.exists)
    }
    private func enterTrialPurchase(_ text: String, in field: XCUIElement) {
        revealCashControl(field)
        // The first digit inserts the date picker and relays out the form. In #135
        // only "9" survived a single typeText("9000000"). Check both stages.
        let first = String(text.prefix(1))
        typeInto(field, first)
        awaitValue(field, first)
        if text.count > 1 {
            typeInto(field, String(text.dropFirst()))
            awaitValue(field, text)
        }
        app.swipeUp()
    }
    private func expectShortage(_ result: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        // One accessibility read can itself exceed 15 s. Check the returned
        // label before evaluating the deadline, even on the last read.
        let deadline = ProcessInfo.processInfo.systemUptime + 45
        while true {
            let observed = result.label
            if observed.contains("Може не вистачити") { return }
            if ProcessInfo.processInfo.systemUptime >= deadline {
                XCTFail("Expected a shortage after the trial purchase. Observed: " + observed, file: file, line: line)
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
    }
    func testCashFlowIncomeAndSimulation() {
        launchConcept("finamiAccent", ["--finami-qa-cash-fixture"])
        openMenuRow("qa.planning.open", group: "План")
        visible(app.navigationBars["Грошовий потік"])
        let status = app.descendants(matching: .any).matching(identifier: "qa.cash.status").firstMatch
        visible(status); capture("cash-flow")
        // Expected income has its own editor and is saved at once.
        let add = app.buttons["qa.cash.income.add"]
        revealCashControl(add); add.tap()
        visible(app.navigationBars["Очікуваний дохід"])
        let name = app.textFields["qa.cash.income.name"]
        typeInto(name, "QA Advance")
        let done = app.buttons["qa.keyboard.done"]
        XCTAssertFalse(done.exists, "A keyboard with its own return key needs no «Готово»")
        let amount = app.textFields["Сума після комісій, ₴"]
        typeInto(amount, "12000")
        _ = numberPadDone("income")
        name.tap()
        awaitCreditFieldFocus(name, true, "the name takes the keyboard, so it is not simply closed")
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        while done.exists && ProcessInfo.processInfo.systemUptime < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
        XCTAssertFalse(done.exists, "«Готово» goes away with the number pad")
        saveWindow()
        let income = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "qa.cash.income", "QA Advance")).firstMatch
        visible(income); capture("cash-flow-income")
        // A purchase larger than all the money is only a simulation.
        let purchase = app.textFields["Покупка, ₴"]
        enterTrialPurchase("9000000", in: purchase)
        let result = app.staticTexts["qa.cash.trial.result"]
        revealCashControl(result)
        // Require the shortage result before checking that the trial is transient.
        expectShortage(result)
        capture("cash-flow-simulation")
        for _ in 0..<6 { app.swipeUp() }
        capture("cash-flow-days")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openMenuRow("qa.planning.open", group: "План")
        revealCashControl(income)
        XCTAssertFalse(byID("qa.cash.trial.result").exists, "A simulation must not be saved")
    }
    func testCashFlowShowsBothDailyAmountsAndSavesScenario() {
        launchConcept("finamiAccent", ["--finami-qa-cash-fixture"])
        openMenuRow("qa.planning.open", group: "План")
        visible(app.navigationBars["Грошовий потік"])
        visible(app.descendants(matching: .any).matching(identifier: "qa.cash.status").firstMatch)
        for identifier in ["qa.cash.daily.cautious", "qa.cash.daily.usual"] {
            revealCashControl(app.descendants(matching: .any).matching(identifier: identifier).firstMatch)
        }
        capture("cash-flow-daily")
        let save = app.buttons["qa.cash.save"]
        revealCashControl(save); XCTAssertTrue(save.isEnabled); save.tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Сценарій збережено"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 15), .completed, save.label)
        XCTAssertFalse(save.isEnabled)
        capture("cash-flow-saved")
    }
    func testHealthCheckNamesBrokenSchedule() {
        launchConcept("finamiAccent", ["--finami-qa-health-fixture"])
        openCheck("state", title: "Перевірка стану")
        // The name of the payment, its status and a direct way to its editor. Nothing is fixed automatically.
        let broken = app.buttons["qa.health.item.schedule-qa-health-old-dates"]
        visible(broken)
        XCTAssertTrue(broken.label.contains("QA old date") && broken.label.contains("Помилка"), broken.label)
        visible(app.descendants(matching: .any).matching(identifier: "qa.health.status").firstMatch)
        capture("health-check")
        revealControl(broken, title: "Перевірка стану", scrollID: "qa.health.scroll", collection: true, showsDock: true); broken.tap()
        visible(app.navigationBars["Підписка"])
        app.navigationBars["Підписка"].buttons["Скасувати"].tap()
        visible(broken)
        for _ in 0..<6 { app.swipeUp() }
        capture("health-check-end")
    }
    func testBrokenScheduleLeadsToHealthCheck() {
        launchConcept("finamiAccent", ["--finami-qa-health-fixture"])
        openCommitments()
        let cause = app.descendants(matching: .any).matching(identifier: "qa.commitments.health").firstMatch
        visible(cause); capture("obligations-incomplete"); cause.tap()
        visible(app.buttons["qa.health.item.schedule-qa-health-old-dates"])
    }
    func testReminderEditorProtectsChanges() {
        launchConcept("finamiAccent")
        openMenuRow("qa.reminders.open", group: "Платежі")
        let addReminder = app.buttons["qa.reminders.add"]
        visible(addReminder); addReminder.tap()
        let title = app.textFields["Назва"]
        typeInto(title, "QA")
        app.navigationBars["Нагадування"].buttons["Скасувати"].tap()
        let discard = app.buttons["Відхилити зміни"].firstMatch
        visible(discard); capture("reminder-unsaved-changes"); discard.tap()
        visible(app.descendants(matching: .any).matching(identifier: "qa.reminders.add").firstMatch)
    }
    func testFutureObligationsOpen() {
        launchConcept("finamiAccent")
        openCommitments()
        visible(app.descendants(matching: .any).matching(identifier: "qa.commitments.period").firstMatch)
        XCTAssertFalse(byID("qa.commitments.calculationWarning").exists)
        capture("future-obligations")
    }
    // Both pages open from «Ще» and lead back to it.
    func testNextScreensOpen() {
        func back(_ title: String) {
            let button = app.navigationBars[title].buttons.firstMatch
            visible(button); button.tap()
        }
        openCheck("similar", title: "Перевірка операцій"); capture("qa.next.review")
        back("Перевірка операцій"); visible(app.navigationBars["Перевірка даних"]); back("Перевірка даних")
        visible(app.scrollViews["qa.more.scroll"])
        openMenuRow("qa.next.insights", group: "План")
        visible(app.navigationBars["Фінансові підсумки"]); capture("qa.next.insights")
        back("Фінансові підсумки"); visible(app.scrollViews["qa.more.scroll"])
    }
    func testAccountRowOpensDetails() {
        openAccounts()
        let credit = app.buttons["qa.studio.account.credit.qa-design-credit"], debit = app.buttons["qa.studio.account.qa-design-debit"]
        visible(debit); capture("look-account-rows")
        for _ in 0..<6 { if credit.exists && credit.isHittable { break }; app.swipeUp() }
        visible(credit); credit.tap(); visible(app.navigationBars["Деталі рахунку"]); capture("look-account-details")
        app.navigationBars["Деталі рахунку"].buttons["Готово"].tap()
        visible(app.navigationBars["Рахунки"]); visible(credit)
    }
    private func revealAppearanceControl(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        revealControl(element, title: "Дизайн", scrollID: "qa.look.design.scroll", collection: false, showsDock: true, file: file, line: line)
    }
    private func revealEditorControl(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        revealControl(element, title: "Операція", scrollID: "qa.editor.scroll", collection: true, file: file, line: line)
    }
    private func revealCashControl(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        revealControl(element, title: "Грошовий потік", scrollID: "qa.cash.scroll", collection: true, showsDock: true, file: file, line: line)
    }
    private func revealSelectionOption(_ element: XCUIElement, title: String, identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        revealControl(element, title: title, scrollID: identifier + ".scroll", collection: false, file: file, line: line)
    }
    private func revealControl(_ element: XCUIElement, title: String?, scrollID: String, collection: Bool, showsDock: Bool = false, requiresHit: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        // «Ще» and «Звіти» draw their own title, so there is no navigation bar to wait for.
        let bar = title.map { app.navigationBars[$0] }
        if let bar { visible(bar, file: file, line: line) }
        let scroll = collection ? app.collectionViews[scrollID] : app.scrollViews[scrollID]
        visible(scroll, file: file, line: line)
        // The navigation bar, dock and keyboard can cover a row even when isHittable is true.
        // Scroll only the explicitly named page or presented sheet, never its underlying form.
        for attempt in 0..<48 {
            let frame = scroll.frame
            let window = app.windows.firstMatch.frame
            let top = max(frame.minY, bar?.frame.maxY ?? 0, window.minY) + 8
            var bottom = min(frame.maxY, window.maxY) - 8
            if showsDock {
                let dock = tabButton("Головна")
                if dock.exists { bottom = min(bottom, dock.frame.minY - 8) }
            }
            // The bar with «Зберегти» lies over the end of a form. A row below the visible part of a lazy list is not in the tree
            // yet, and reading its identifier would end the test before the first scroll (build 52716095777).
            let save = app.buttons["qa.save.bottom"]
            if save.exists && !(element.exists && element.identifier == "qa.save.bottom") { bottom = min(bottom, save.frame.minY - 16) }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists && keyboard.frame.intersects(frame) { bottom = min(bottom, keyboard.frame.minY - 8) }
            guard bottom - top > 60, frame.width > 0 else { break }
            let row = element.exists ? element.frame : .null
            // A lazy collection can expose an off-screen element with an empty frame.
            // Never ask XCTest for a hit point until its actual frame is inside the viewport.
            if !row.isNull && !row.isInfinite && !row.isEmpty && row.minY >= top && row.maxY <= bottom && row.maxX > max(frame.minX, window.minX) && row.minX < min(frame.maxX, window.maxX) {
                if !requiresHit || element.isHittable { return }
            }
            let up: Bool
            if !row.isNull && !row.isInfinite && !row.isEmpty && row.midY < (top + bottom) / 2 { up = false }
            else if !row.isNull && !row.isInfinite && !row.isEmpty { up = true }
            else { up = attempt < 24 }
            let startY = top + (bottom - top) * (up ? 0.78 : 0.22)
            let endY = top + (bottom - top) * (up ? 0.22 : 0.78)
            let origin = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            let start = origin.withOffset(CGVector(dx: frame.width / 2, dy: startY - frame.minY))
            let end = origin.withOffset(CGVector(dx: frame.width / 2, dy: endY - frame.minY))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        capture("viewport-missing-" + element.identifier)
        print("FINAMI-VIEWPORT " + (title ?? "") + " / " + scrollID + " / " + element.identifier + "\n" + app.debugDescription)
        XCTFail("Control not fully visible in " + (title ?? scrollID) + ": " + element.identifier, file: file, line: line)
    }
    // The choices of the removed page live in «Дизайн» and survive a restart.
    func testAppearanceSheetsSelectionAndPersistence() {
        launchConcept("finamiAccent")
        openDesignGallery()
        let font = app.buttons["qa.look.design.font"], confirm = app.switches["qa.look.design.confirm"], theme = byID("qa.look.design.theme")
        revealAppearanceControl(font); font.tap()
        let rounded = app.buttons["Округлений"].firstMatch
        waitSettled(rounded, "font-menu"); rounded.tap()
        revealAppearanceControl(theme); capture("appearance-choices")
        revealAppearanceControl(confirm); XCTAssertEqual(confirm.value as? String, "0")
        confirm.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); awaitValue(confirm, "1")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openDesignGallery()
        revealAppearanceControl(font); XCTAssertTrue(font.label.contains("Округлений"), font.label)
        revealAppearanceControl(confirm); awaitValue(confirm, "1")
    }
    // «Головна», «Звіти» and «Ще» draw their own title; «Рахунки» are a page of «Ще».
    func testAllTabsOpen() {
        for (title, mark) in [("Головна", "qa.look.balance"), ("Операції", "qa.operations.summary"), ("Звіти", "qa.reports.period"), ("Ще", "qa.look.search")] {
            let tab = tabButton(title); visible(tab); tab.tap()
            visible(byID(mark)); capture(title)
        }
        XCTAssertFalse(app.buttons["qa.tab.2"].exists)
        openAccounts(); capture("Рахунки")
    }
    // The editor of the home: a hidden block and the size of another one stay after a restart.
    func testLookHomeBlocksPersist() {
        launchConcept("finamiAccent")
        func openPart(_ index: Int) {
            let edit = app.buttons["qa.look.home.edit"], part = app.buttons["qa.look.edit.part.\(index)"]
            waitHittable(edit, "home-edit"); edit.tap(); visible(app.navigationBars["Блоки головної"])
            visible(part); part.tap(); XCTAssertTrue(part.isSelected)
        }
        func close() { app.buttons["qa.look.edit.done"].tap(); waitForDisappearance(app.navigationBars["Блоки головної"]) }
        func reach(_ element: XCUIElement) {
            for _ in 0..<8 { if element.exists && element.isHittable { break }; app.swipeUp() }
            visible(element)
        }
        let balance = byID("qa.look.block.balance"), subscriptions = byID("qa.look.block.subscriptions")
        visible(balance); visible(subscriptions); let full = balance.frame.height
        openPart(0)
        let hide = app.buttons["qa.look.hide.subscriptions"]; reach(hide); hide.tap(); waitForDisappearance(hide)
        app.buttons["qa.look.edit.part.1"].tap()
        let small = app.buttons["qa.look.size.balance.0"]; reach(small); small.tap(); XCTAssertTrue(small.isSelected); close()
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(balance); XCTAssertLessThan(balance.frame.height, full); XCTAssertFalse(subscriptions.exists); capture("look-home-small")
        openPart(2)
        let show = app.buttons["qa.look.show.subscriptions"]; reach(show); show.tap(); waitForDisappearance(show); close()
        visible(subscriptions); capture("look-home-block-returned")
    }
    func testIndependentAccountPrivacyPersists() {
        launchConcept("finamiAccent", ["--finami-qa-credit-account"])
        openAccounts()
        let own = app.buttons["qa.accounts.own.eye"], credit = app.buttons["qa.accounts.credit.eye"]
        visible(own); XCTAssertEqual(own.label, "Приховати власний баланс"); own.tap()
        func check() {
            visible(app.buttons["Показати власний баланс"]); XCTAssertTrue(byID("qa.accounts.own.total").label.contains("••••"))
            for _ in 0..<4 { if credit.exists && credit.isHittable { break }; app.swipeUp() }
            visible(credit); XCTAssertEqual(credit.label, "Приховати кредитний баланс")
            XCTAssertFalse(byID("qa.accounts.credit.total").label.contains("••••"))
        }
        check(); capture("accountPrivacy")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch(); openAccounts(); check()
    }
    func testRealVisionOCRPopulatesInstallmentFields() {
        assertInstallmentImage(fixtureID: "qa.scan.fixture.installment", screenshot: "ocr-populated")
    }
    func testRealVisionOCRPopulatesTwoColumnInstallmentFields() {
        assertInstallmentImage(fixtureID: "qa.scan.fixture.installment.columns", screenshot: "ocr-columns-populated")
    }
    private func revealScanControl(_ element: XCUIElement, requiresHit: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        revealControl(element, title: "Перевірка розстрочки", scrollID: "qa.scan.installment.scroll",
                      collection: true, requiresHit: requiresHit, file: file, line: line)
    }
    private func confirmScanSwitch(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let toggle = app.switches[id]
        // Native SwiftUI switches may expose a valid row but no accessibility activation point.
        // Only use a coordinate inside the visible, enabled switch, never an off-screen hit query.
        for _ in 0..<3 {
            revealScanControl(toggle, requiresHit: false, file: file, line: line)
            if toggle.value as? String == "1" { return }
            guard toggle.value as? String == "0", toggle.isEnabled else { break }
            let f = toggle.frame
            let window = app.windows.firstMatch
            let bounds = window.frame
            guard !f.isEmpty, !f.isNull, !f.isInfinite, bounds.contains(f) else { break }
            let x = f.maxX - min(24, f.width / 2) // switch at trailing edge in Ukrainian UI
            let point = window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
                .withOffset(CGVector(dx: x - bounds.minX, dy: f.midY - bounds.minY))
            point.tap()
            let deadline = ProcessInfo.processInfo.systemUptime + 5
            repeat {
                if toggle.exists && toggle.value as? String == "1" { return }
                RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            } while ProcessInfo.processInfo.systemUptime < deadline
        }
        capture("ocr-confirmation-failed-" + id)
        let details = XCTAttachment(string: app.debugDescription)
        details.name = "ocr-confirmation-tree-" + id
        details.lifetime = .keepAlways
        add(details)
        awaitValue(toggle, "1", file: file, line: line)
    }
    /// These windows exist only in the new look, where the scan opens from «＋».
    private func openLookScan() {
        launchConcept("finamiAccent")
        let add = app.buttons["qa.concept.add"], scan = app.buttons["qa.concept.add.scan"].firstMatch
        waitHittable(add, "plus-scan"); add.tap()
        waitSettled(scan, "add-scan"); scan.tap()
        visible(app.navigationBars["Finami Scan"])
    }
    /// СК1: an exchange order is one card with the fee, and «Що це за гроші?» is a list that drops down.
    func testScanOrderIsOneCard() {
        openLookScan()
        let fixture = app.buttons["qa.scan.fixture.order"]
        for _ in 0..<8 { if fixture.exists && fixture.isHittable { break }; app.swipeUp() }
        visible(fixture); fixture.tap()
        let review = app.buttons["qa.scan.open.single"]
        visible(review); review.tap()
        visible(app.navigationBars["Перевірка"])
        let sum = app.textFields["Сума, UAH"]
        visible(sum); XCTAssertEqual(sum.value as? String, "10250.41")
        let question = app.buttons["qa.incoming.choice"]
        visible(question); question.tap()
        let later = app.buttons["Визначу пізніше"]
        for _ in 0..<6 { if later.exists && later.isHittable { break }; app.swipeUp() }
        visible(later); later.tap()
        XCTAssertTrue(question.label.contains("Визначу пізніше"))
        visible(app.buttons["qa.scan.save"])
        capture("scan-order-one-card")
    }
    /// Review 25.12, No. 14: the only record of a screenshot is chosen, so its window asks about the money, not «Вибери записи».
    func testScanOnlyRecordIsChosen() {
        openLookScan()
        let fixture = app.buttons["qa.scan.fixture.one"]
        for _ in 0..<8 { if fixture.exists && fixture.isHittable { break }; app.swipeUp() }
        visible(fixture); fixture.tap()
        let review = app.buttons["qa.scan.open.single"]
        visible(review); review.tap()
        visible(app.navigationBars["Перевірка"])
        let sum = app.textFields["Сума, UAH"]
        visible(sum); XCTAssertEqual(sum.value as? String, "250.00")
        visible(app.buttons["qa.scan.save"])
        let summary = app.descendants(matching: .any)["qa.save.summary"].firstMatch
        visible(summary); XCTAssertFalse(summary.label.contains("Вибери записи"), summary.label)
        capture("scan-only-record")
    }
    /// РО4: a new screenshot of a known installment opens its update and says what was paid.
    func testScanUpdatesKnownInstallment() {
        openLookScan()
        let fixture = app.buttons["qa.scan.fixture.update"]
        for _ in 0..<8 { if fixture.exists && fixture.isHittable { break }; app.swipeUp() }
        visible(fixture); fixture.tap()
        let review = app.buttons["qa.scan.open.single"]
        visible(review); review.tap()
        visible(app.navigationBars["Оновлення розстрочки"])
        let news = app.staticTexts["qa.scan.update.news"]
        visible(news); XCTAssertTrue(news.label.contains("оплачено 1 платіж"), news.label)
        capture("scan-installment-update")
        let paid = app.buttons["qa.scan.update.paid"]
        for _ in 0..<6 { if paid.exists && paid.isHittable { break }; app.swipeUp() }
        visible(paid); paid.tap()
        let only = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Без витрати")).firstMatch
        for _ in 0..<6 { if only.exists && only.isHittable { break }; app.swipeUp() }
        visible(only); only.tap()
        let save = app.buttons["qa.scan.update.save"]
        visible(save); XCTAssertTrue(save.isEnabled); save.tap()
        visible(app.navigationBars["Finami Scan"])
    }
    func testPumbZeroNextPaymentOCR() {
        assertInstallmentImage(fixtureID: "qa.scan.fixture.pumb.zero", screenshot: "ocr-pumb-zero", expected: ["12000.00", "4000.00", "4000.00"])
        for id in ["qa.scan.confirm.date", "qa.scan.confirm.all"] {
            confirmScanSwitch(id)
        }
        // Both confirmations must still be set; a later form update must not
        // silently clear the first confirmation.
        for id in ["qa.scan.confirm.date", "qa.scan.confirm.all"] {
            let toggle = app.switches[id]
            revealScanControl(toggle, requiresHit: false)
            awaitValue(toggle, "1")
        }
        let save = app.buttons["qa.scan.save.installment"]
        // Inspect blockers even if save is disabled; enabled buttons must also be tappable.
        revealScanControl(save, requiresHit: false)
        if !save.isEnabled {
            capture("ocr-pumb-save-blocked")
            let detail = app.staticTexts["qa.scan.blockers"]
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.name = "ocr-pumb-save-blockers"; attachment.lifetime = .keepAlways; add(attachment)
            XCTFail("Save blocked: " + (detail.exists ? detail.label : "unknown reason")); return
        }
        revealScanControl(save)
        save.tap()
        visible(app.navigationBars["Finami Scan"])
        waitForDisappearance(app.navigationBars["Перевірка розстрочки"])
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openInstallments()
        visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "ПУМБ · Сплачуйте частинами")).firstMatch)
        capture("ocr-pumb-saved-after-relaunch")
    }
    func testHomeAccountTemplateAndRightPersist() {
        func openSettings() {
            openAccounts()
            let settings = app.buttons["qa.accounts.settings"], page = app.buttons["Вигляд, показники та порядок"]
            for _ in 0..<6 { if settings.exists && settings.isHittable { break }; app.swipeUp() }
            visible(settings); settings.tap(); visible(app.navigationBars["Налаштування рахунків"])
            for _ in 0..<6 { if page.exists && page.isHittable { break }; app.swipeUp() }
            visible(page); page.tap(); visible(app.navigationBars["Мої рахунки"])
        }
        openSettings()
        let template = app.descendants(matching: .any).matching(identifier: "qa.home.accounts.template").firstMatch
        let right = app.descendants(matching: .any).matching(identifier: "qa.home.accounts.right").firstMatch
        func revealSetting(_ control: XCUIElement) {
            revealControl(control, title: "Мої рахунки", scrollID: "qa.home.accounts.settings.scroll", collection: true)
        }
        revealSetting(template); template.tap()
        let physical = app.buttons["qa.home.accounts.template.option.physical"]
        revealSelectionOption(physical, title: "Шаблон рахунку", identifier: "qa.home.accounts.template"); physical.tap()
        visible(app.navigationBars["Мої рахунки"]); revealSetting(template); awaitValue(template, "Банківська картка")
        revealSetting(right); right.tap()
        let count = app.buttons["qa.home.accounts.right.option.count"]
        revealSelectionOption(count, title: "Права частина", identifier: "qa.home.accounts.right"); count.tap()
        visible(app.navigationBars["Мої рахунки"]); revealSetting(right); awaitValue(right, "Кількість операцій")
        // Cancellation is a real navigation operation and must preserve the chosen value.
        right.tap(); visible(app.navigationBars["Права частина"])
        app.buttons["qa.home.accounts.right.cancel"].tap()
        visible(app.navigationBars["Мої рахунки"]); revealSetting(right); awaitValue(right, "Кількість операцій")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openSettings()
        revealSetting(template); awaitValue(template, "Банківська картка")
        revealSetting(right); awaitValue(right, "Кількість операцій")
        capture("home-account-template-right-persisted")
    }
    func testMoreReselectReturnsToRoot() {
        openGlobalSearch()
        let search = app.textFields["qa.search.field"]
        visible(search); XCTAssertTrue(search.isHittable, "Search must be visible without a swipe")
        let tab = tabButton("Ще"); waitHittable(tab, "more-reselect"); tab.tap()
        waitForDisappearance(app.navigationBars["Пошук Finami"])
        visible(app.scrollViews["qa.more.scroll"]); visible(app.textFields["qa.look.search"])
    }
    private func assertInstallmentImage(fixtureID: String, screenshot: String, expected: [String] = ["30000.00", "15000.00", "2500.00"]) {
        openLookScan()
        let fixture = app.buttons[fixtureID]
        for _ in 0..<8 { if fixture.exists && fixture.isHittable { break }; app.swipeUp() }
        visible(fixture); XCTAssertTrue(fixture.isHittable); fixture.tap()
        // The result action is pinned outside the lazy List, so successful OCR
        // does not depend on the list's current scroll position.
        // Narrow queries: a search through every element timed out on a busy simulator (build 49435696778, part 1/4).
        let review = app.buttons["qa.scan.open.single"]
        let failed = app.staticTexts["qa.scan.failed"]
        let processing = app.activityIndicators["qa.scan.processing"]
        let start = ProcessInfo.processInfo.systemUptime
        // Slow simulators can still be recognizing the image at 60 s. Only
        // extend the wait while the app actually shows the processing state.
        while ProcessInfo.processInfo.systemUptime - start < 150 {
            if (review.exists && review.isHittable) || failed.exists { break }
            if ProcessInfo.processInfo.systemUptime - start >= 60 && !processing.exists { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        guard review.exists && review.isHittable else {
            capture(screenshot + "-review-missing")
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = screenshot + "-accessibility"; tree.lifetime = .keepAlways; add(tree)
            XCTFail("OCR did not expose a tappable result. Error status: \(failed.exists)")
            return
        }
        review.tap()
        visible(app.navigationBars["Перевірка розстрочки"])
        let fields = [("Загальний кредит", expected[0]), ("Поточний залишок", expected[1]), ("Щомісячний платіж", expected[2])]
        for (label, expected) in fields {
            let field = app.textFields[label]
            for _ in 0..<15 { if field.exists && field.isHittable { break }; app.swipeUp() }
            visible(field); XCTAssertEqual(field.value as? String, expected)
        }
        capture(screenshot)
    }
    func testAllUpcomingPaymentsAndArchive() {
        let pay = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Що оплатити")).firstMatch
        for _ in 0..<6 { if pay.exists && pay.isHittable { break }; app.swipeUp() }
        visible(pay); pay.tap()
        let all = app.buttons["Усі платежі й календар"]
        for _ in 0..<3 { if all.exists && all.isHittable { break }; app.swipeUp() }
        visible(all); all.tap(); visible(app.navigationBars["Усі платежі"])
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "qa.upcoming.row.qa-upcoming-"))
        let sixth = app.buttons["qa.upcoming.row.qa-upcoming-6"]
        for _ in 0..<8 { if sixth.exists && sixth.isHittable { break }; app.swipeUp() }
        visible(sixth); XCTAssertEqual(rows.count, 6)
        sixth.press(forDuration: 1.5)
        let remove = app.buttons["Видалити в архів"].firstMatch
        waitSettled(remove, "archive-menu"); remove.tap()
        visible(app.staticTexts["Видалити розстрочку з активного плану?"])
        waitSettled(remove, "archive-confirm"); remove.tap()
        waitForDisappearance(sixth)
        XCTAssertEqual(rows.count, 5)
        capture("upcoming-all-and-archive")
    }
    /// Closes a confirmation dialog without choosing anything. iOS 26 shows it as a menu next to its button, often without
    /// a cancel row; older systems show a sheet with «Скасувати». The editor behind has its own «Скасувати», so the button
    /// of the screen is never tapped. Build 49392040387: a tap at the top of the screen did not close the iOS 26 menu.
    private func cancelDialog(showing control: XCUIElement, cancelID: String) {
        let ways: [() -> XCUIElement] = [
            { self.app.sheets.buttons["Скасувати"].firstMatch },
            { self.byID(cancelID) },
            { self.app.otherElements["PopoverDismissRegion"].firstMatch },
            { self.app.otherElements["dismiss popup"].firstMatch },
        ]
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        while ProcessInfo.processInfo.systemUptime < deadline {
            for way in ways {
                let element = way()
                if element.exists && element.isHittable { element.tap(); return }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        // Nothing to tap: the menu closes when the person touches outside it, far from the button that opened it.
        let frame = control.exists ? control.frame : .null
        let below = !frame.isNull && frame.midY < app.windows.firstMatch.frame.midY
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: below ? 0.92 : 0.08)).tap()
    }
    // Build 160: one look at the screen took up to 14 seconds, so a short wait is a single look.
    private func waitForDisappearance(_ control: XCUIElement, _ note: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: control)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 45), .completed, "Still there: \(control). \(note())", file: file, line: line)
    }
    private var operationRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "qa.operations.record."))
    }
    private func reopenOperations() {
        app.terminate()
        app.launchArguments = ["--finami-qa"]
        app.launch()
        let tab = tabButton("Операції"); visible(tab); tab.tap()
        visible(app.navigationBars["Операції"])
    }
    func testCaptureLinksExistingExpense() {
        tabButton("Операції").tap()
        let inbox = byID("qa.operations.inbox")
        for _ in 0..<6 { if inbox.exists && inbox.isHittable { break }; app.swipeUp() }
        visible(inbox); inbox.tap()
        let event = app.buttons["qa.inbox.event.00000000-0000-4000-8000-000000000068"]
        revealControl(event, title: "Вхідні операції", scrollID: "qa.inbox.scroll", collection: true, showsDock: true)
        event.tap()
        let match = app.buttons["qa.capture.match.qa-first-expense"]
        revealControl(match, title: "Перевірка платежу", scrollID: "qa.capture.scroll", collection: true)
        match.tap()
        let confirm = app.buttons["Так, не записувати вдруге"]
        visible(confirm); confirm.tap()
        visible(app.navigationBars["Вхідні операції"])
        visible(app.staticTexts["Немає нових повідомлень"])
        reopenOperations()
        visible(app.buttons["qa.operations.record.qa-first-expense"])
        XCTAssertEqual(operationRows.count, 1)
        awaitValue(inbox, "0")
    }
    // «Копія» of a saved purchase is a second operation only after the person says that it is another purchase.
    func testSeparateManualPurchase() {
        let first = app.buttons["qa.operations.record.qa-first-expense"]
        tabButton("Операції").tap()
        openOperationWindow(first)
        let copy = app.buttons["qa.look.operation.copy"]
        for _ in 0..<4 { if copy.exists && copy.isHittable { break }; app.swipeUp() }
        waitHittable(copy, "operation-copy"); copy.tap()
        visible(app.navigationBars["Операція"])
        saveWindow()
        let separate = app.buttons["qa.manual.separate"]
        visible(separate); waitSettled(separate, "manual-separate"); separate.tap()
        waitForDisappearance(app.navigationBars["Операція"])
        reopenOperations()
        visible(first)
        waitForOperationRows(2)
        XCTAssertEqual(operationRows.count, 2)
    }
    private func waitForOperationRows(_ count: Int, timeout: TimeInterval = 60, file: StaticString = #filePath, line: UInt = #line) {
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while operationRows.count < count && ProcessInfo.processInfo.systemUptime < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        let found = operationRows.count
        guard found < count else { return }
        capture("operation-rows-\(found)-of-\(count)")
        XCTFail("\(found) of \(count) operations after \(Int(timeout)) s; sheets \(app.sheets.count), alerts \(app.alerts.count), separate button \(app.buttons["qa.manual.separate"].exists)", file: file, line: line)
    }
    /// ВО1: a chosen event is put away after a question and can be returned.
    func testInboxChoosesSeveral() {
        launchConcept("finamiAccent", ["--finami-qa-inbox-fixture"])
        tabButton("Операції").tap()
        let inbox = app.descendants(matching: .any).matching(identifier: "qa.operations.inbox").firstMatch
        for _ in 0..<6 { if inbox.exists && inbox.isHittable { break }; app.swipeUp() }
        visible(inbox); inbox.tap()
        let choose = app.buttons["qa.inbox.choose"]
        visible(choose); choose.tap()
        let row = app.buttons["qa.inbox.choose.00000000-0000-4000-8000-000000000068"]
        visible(row); row.tap()
        visible(app.navigationBars["Вибрано 1"])
        visible(app.descendants(matching: .any).matching(identifier: "qa.inbox.choice.category").firstMatch)
        capture("inbox-choose-several")
        let delete = app.buttons["qa.inbox.choice.delete"]
        visible(delete); delete.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", "Видалити", "qa.inbox.choice.delete")).firstMatch
        visible(confirm); confirm.tap()
        // The offer to return stays for 10 seconds, so it is looked for first.
        let back = app.buttons["qa.undo.return"]
        visible(back); back.tap()
        visible(app.navigationBars["Вхідні операції"])
        visible(app.buttons["qa.inbox.event.00000000-0000-4000-8000-000000000068"])
    }

    func testInboxFiltersAndDiagnostics() {
        tabButton("Операції").tap()
        let inbox = app.descendants(matching: .any).matching(identifier: "qa.operations.inbox").firstMatch
        for _ in 0..<6 { if inbox.exists && inbox.isHittable { break }; app.swipeUp() }
        visible(inbox); inbox.tap()
        visible(app.navigationBars["Вхідні операції"])
        let filter = app.descendants(matching: .any).matching(identifier: "qa.inbox.filter").firstMatch
        visible(filter); filter.tap()
        let missing = app.buttons["Без суми"].firstMatch
        visible(missing); missing.tap()
        visible(app.staticTexts["За цим фільтром немає подій"])
        filter.tap()
        let wallet = app.buttons["Apple Pay"].firstMatch
        visible(wallet); wallet.tap()
        visible(app.buttons["qa.inbox.event.00000000-0000-4000-8000-000000000068"])
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "qa.inbox.diagnostics").firstMatch.exists)
    }

    func testIncomingOperationsFromJournal() {
        tabButton("Операції").tap()
        let inbox = app.descendants(matching: .any).matching(identifier: "qa.operations.inbox").firstMatch
        for _ in 0..<6 { if inbox.exists && inbox.isHittable { break }; app.swipeUp() }
        visible(inbox); XCTAssertTrue(inbox.isHittable); inbox.tap()
        visible(app.navigationBars["Вхідні операції"])
        let event = app.buttons["qa.inbox.event.00000000-0000-4000-8000-000000000068"]
        visible(event); XCTAssertTrue(event.isHittable); event.tap()
        let review = app.navigationBars["Перевірка платежу"]
        if !review.waitForExistence(timeout: 15) {
            capture("inbox-review-missing")
            let detail = XCTAttachment(string: app.debugDescription)
            detail.name = "inbox-review-accessibility"; detail.lifetime = .keepAlways; add(detail)
            XCTFail("Incoming event did not open its review"); return
        }
        visible(app.staticTexts["QA Inbox Shop"].firstMatch)
        // A new event must keep its review open when a category is chosen or cancelled.
        let category = app.descendants(matching: .any).matching(identifier: "qa.capture.category").firstMatch
        revealControl(category, title: "Перевірка платежу", scrollID: "qa.capture.scroll", collection: true)
        category.tap()
        visible(app.navigationBars["Категорія"])
        visible(app.textFields["qa.capture.category.search"])
        let taxi = app.buttons["qa.capture.category.option.🚕 Таксі"]
        revealSelectionOption(taxi, title: "Категорія", identifier: "qa.capture.category"); taxi.tap()
        revealControl(category, title: "Перевірка платежу", scrollID: "qa.capture.scroll", collection: true)
        awaitValue(category, "🚕 Таксі")
        category.tap(); visible(app.navigationBars["Категорія"])
        app.buttons["qa.capture.category.cancel"].tap()
        revealControl(category, title: "Перевірка платежу", scrollID: "qa.capture.scroll", collection: true)
        awaitValue(category, "🚕 Таксі")
        let discard = app.buttons["Відхилити подію"]
        for _ in 0..<8 { if discard.exists && discard.isHittable { break }; app.swipeUp() }
        visible(discard); discard.tap()
        let confirm = app.buttons["Відхилити"].firstMatch
        visible(confirm); confirm.tap()
        visible(app.navigationBars["Вхідні операції"])
        waitForDisappearance(event)
        capture("operations-inbox-resolved")
    }
    func testInboxSavedCategoryCanBeSelectedAndPersisted() {
        tabButton("Операції").tap()
        let inbox = app.descendants(matching: .any).matching(identifier: "qa.operations.inbox").firstMatch
        for _ in 0..<8 { if inbox.exists && inbox.isHittable { break }; app.swipeUp() }
        visible(inbox); awaitValue(inbox, "1"); inbox.tap()
        visible(app.navigationBars["Вхідні операції"])
        let saved = app.buttons["qa.review.operation.qa-saved-inbox-category"]
        revealControl(saved, title: "Вхідні операції", scrollID: "qa.inbox.scroll", collection: true, showsDock: true)
        saved.tap()
        let category = app.descendants(matching: .any).matching(identifier: "qa.editor.category").firstMatch
        revealEditorControl(category); awaitValue(category, "Без категорії"); category.tap()
        visible(app.navigationBars["Категорія"])
        visible(app.textFields["qa.editor.category.search"])
        app.buttons["qa.editor.category.cancel"].tap()
        revealEditorControl(category); awaitValue(category, "Без категорії"); category.tap()
        let taxi = app.buttons["qa.editor.category.option.🚕 Таксі"]
        revealSelectionOption(taxi, title: "Категорія", identifier: "qa.editor.category"); taxi.tap()
        revealEditorControl(category); awaitValue(category, "Транспорт / 🚕 Таксі")
        saveWindow()
        visible(app.navigationBars["Вхідні операції"])
        waitForDisappearance(saved)
        // Relaunch without resetting the fixture. The exact operation must still exist and have the selected category.
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Операції")); tabButton("Операції").tap()
        let record = app.buttons["qa.operations.record.qa-saved-inbox-category"]
        for _ in 0..<12 { if record.exists && record.isHittable { break }; app.swipeUp() }
        openEditor(of: record)
        revealEditorControl(category); awaitValue(category, "Транспорт / 🚕 Таксі")
        capture("inbox-saved-category-persisted")
    }
    func testHomeReviewOpensMatchingOperations() {
        let open = byID("qa.look.attention.review")
        for _ in 0..<6 { if open.exists && open.isHittable { break }; app.swipeUp() }
        visible(open); XCTAssertTrue(open.label.contains("3"), open.label); open.tap()
        visible(app.navigationBars["Уточнення операцій"])
        let credit = app.buttons["qa.review.operation.qa-review-in"]
        let debit = app.buttons["qa.review.operation.qa-review-out"]
        visible(credit); visible(debit)
        XCTAssertFalse(app.buttons["qa.review.operation.qa-reviewed"].exists)
        visible(app.buttons["qa.review.operation.qa-review-previous"])
        credit.tap(); visible(app.navigationBars["Операція"])
        capture("home-review-editor")
    }
    // 2026-12-09: the statement import has its own row in «Ще».
    func testStatementImportOpensFromTools() {
        launchConcept("finamiAccent")
        openMenuRow("qa.statements.open", group: "Дані")
        visible(app.navigationBars["Банки та імпорт"])
        capture("statement-import")
    }
    /// Six rows are saved with the purchase of the next day; the seventh asks. After the answer the same file has nothing new.
    func testStatementAsksAboutMovedDates() {
        openMenuRow("qa.statements.open", group: "Дані")
        visible(app.navigationBars["Банки та імпорт"])
        func openStatement() {
            let fixture = app.buttons["qa.statement.fixture.shift"]; waitHittable(fixture, "statement-fixture"); fixture.tap()
            let open = byID("qa.statement.open")
            for _ in 0..<8 where !(open.exists && open.isHittable) { app.swipeUp() }
            waitHittable(open, "statement-open"); open.tap()
            visible(app.navigationBars["Перевірити імпорт"])
        }
        openStatement()
        let save = app.buttons["qa.statement.save"]
        visible(save); XCTAssertFalse(save.isEnabled, "Nothing is saved before an answer")
        let review = app.buttons["qa.statement.review"]
        revealControl(review, title: "Перевірити імпорт", scrollID: "qa.statement.scroll", collection: true)
        review.tap()
        confirmUncountedDebit("qa.statement.shift.all", title: "Перевірити імпорт", scrollID: "qa.statement.scroll")
        capture("statement-moved-dates")
        XCTAssertTrue(save.isEnabled); save.tap()
        let confirm = app.buttons["Зберегти"]; waitHittable(confirm, "statement-confirm"); confirm.tap()
        waitForDisappearance(app.navigationBars["Перевірити імпорт"])
        // The summary of the import is an alert.
        let ok = app.alerts.buttons.firstMatch
        if ok.waitForExistence(timeout: 15) { ok.tap() }
        for _ in 0..<8 where !app.buttons["qa.statement.fixture.shift"].isHittable { app.swipeDown() }
        openStatement()
        visible(save); XCTAssertFalse(save.isEnabled, "The same file has nothing new")
        let done = app.staticTexts["У цій виписці немає нових операцій"]
        revealControl(done, title: "Перевірити імпорт", scrollID: "qa.statement.scroll", collection: true, requiresHit: false)
        XCTAssertFalse(app.switches["qa.statement.shift.all"].exists)
        reopenOperations()
        visible(operation(named: "QA Silpo"))
        XCTAssertFalse(operation(named: "QA Silpo 123").exists, "No purchase was added")
    }
    func testImportHubOpensAndShowsReview() {
        openMenuRow("qa.smart.hub", group: "Дані")
        visible(app.navigationBars["Імпорт та експорт"])
        visible(byID("qa.smart.installments"))
        capture("import-hub")
    }
    func testExportAndRulesScreensOpen() {
        openMenuRow("qa.smart.hub", group: "Дані"); visible(app.navigationBars["Імпорт та експорт"])
        let export = byID("qa.smart.export")
        for _ in 0..<10 { if export.exists && export.isHittable { break }; app.swipeUp() }
        visible(export);export.tap();visible(app.navigationBars["Експорт звітів"])
        visible(byID("qa.export.amounts"));capture("export-privacy")
        app.navigationBars.buttons.firstMatch.tap()
        let rules=byID("qa.smart.rules")
        for _ in 0..<10 { if rules.exists && rules.isHittable { break }; app.swipeUp() }
        visible(rules);rules.tap();visible(app.navigationBars["Правила категорій"])
        let install=app.buttons["Додати погоджений набір категорій і правил"]
        visible(install);install.tap();capture("category-rules")
    }
    func testDiagnosticsRunsLocalParser() {
        openCheck("diagnostics", title: "Діагностика")
        let test = app.buttons["qa.diagnostics.run"]
        for _ in 0..<12 { if test.exists && test.isHittable { break }; app.swipeUp() }
        visible(test)
        let status = app.staticTexts["qa.diagnostics.parser"]
        visible(status); XCTAssertEqual(status.label, "Парсер: Не перевірено")
        test.tap()
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label == %@", "Парсер: Тест пройдено"), object: status)], timeout: 15)
        XCTAssertEqual(result, .completed, "Parser result: \(status.label)")
        let safety = app.staticTexts["qa.diagnostics.safety"]
        visible(safety)
        let safe = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND label == %@", "Фінансові межі: Тест пройдено"), object: safety)], timeout: 15)
        XCTAssertEqual(safe, .completed, "Safety result: \(safety.label)")
        capture("diagnostics")
    }
    // Every account has its own line in «Звіти», and the eye of the app hides its sum there too.
    func testReportShowsAccountLines() {
        let pumb = byID("qa.report.account.line.qa-pumb"), otp = byID("qa.report.account.line.qa-otp")
        func openLines() {
            tabButton("Звіти").tap()
            for _ in 0..<16 { if pumb.exists && otp.exists { break }; app.swipeUp() }
            visible(pumb); visible(otp)
        }
        openLines()
        XCTAssertTrue(pumb.label.contains("QA Pumb") && pumb.label.contains("300"), pumb.label)
        XCTAssertTrue(otp.label.contains("QA OTP") && otp.label.contains("100"), otp.label)
        capture("look-report-accounts")
        tabButton("Головна").tap()
        let eye = app.buttons["qa.amounts.toggle"]; waitHittable(eye, "privacy-eye"); eye.tap(); awaitValue(eye, "Приховано")
        openLines()
        XCTAssertTrue(pumb.label.contains("••••") && !pumb.label.contains("300"), pumb.label)
        XCTAssertTrue(otp.label.contains("••••") && !otp.label.contains("100"), otp.label)
        capture("look-report-accounts-hidden")
    }

    // The first open contract opens by itself; a tap on its row closes and opens it again.
    func testInstallmentRowOpensAndCloses() {
        openInstallments()
        let row = app.buttons["qa.look.row.qa-loan"], pay = app.buttons["qa.look.installment.pay"]
        visible(row); awaitValue(row, "Розгорнуто"); visible(pay); capture("look-installment-open")
        row.tap(); awaitValue(row, "Згорнуто"); waitForDisappearance(pay)
        row.tap(); awaitValue(row, "Розгорнуто"); visible(pay)
    }
    // A contract taken off the plan is in the archive by years and can be brought back.
    func testInstallmentArchiveAndReturn() {
        openInstallments()
        let row = app.buttons["qa.look.row.qa-loan"], more = app.buttons["qa.look.installment.more"]
        visible(row); waitHittable(more, "installment-more"); more.tap()
        let archive = app.buttons["В архів"]; waitHittable(archive, "installment-to-archive"); archive.tap()
        let confirm = app.buttons["Видалити в архів"]; waitHittable(confirm, "installment-archive-confirm"); confirm.tap()
        waitForDisappearance(row)
        let link = app.buttons["qa.look.installment.archive"]; waitHittable(link, "installment-archive-link"); link.tap()
        visible(app.navigationBars["Архів розстрочок"]); capture("look-installment-archive")
        let closed = app.buttons["qa.look.archive.qa-loan"]; waitHittable(closed, "archived-installment"); closed.tap()
        let back = app.buttons["qa.look.archive.restore"]; waitHittable(back, "archived-installment-return")
        capture("look-installment-archive-details"); back.tap()
        visible(app.staticTexts["Закритих розстрочок ще немає."])
    }
    private func openInstallments() {
        openMenuRow("qa.look.open.installments", group: "Платежі")
        visible(app.buttons["qa.look.window.close"])
    }
    private func openInstallmentCheckout() {
        openInstallments()
        let row = app.buttons["qa.look.row.qa-loan"]; visible(row); awaitValue(row, "Розгорнуто")
        let pay = app.buttons["qa.look.installment.pay"]; waitHittable(pay, "installment-pay"); pay.tap()
        visible(app.navigationBars["Записати оплату"])
    }
    /// The one place of «Зберегти»: the bar at the bottom of a window.
    private func saveWindow(file: StaticString = #filePath, line: UInt = #line) {
        let save = app.buttons["qa.save.bottom"]
        waitHittable(save, "save-bottom", file: file, line: line)
        XCTAssertTrue(save.isEnabled, byID("qa.save.summary").label, file: file, line: line); save.tap()
    }
    /// A tap on a record opens its window, not the editor.
    private func openOperationWindow(_ row: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 { if row.exists && row.isHittable { break }; app.swipeUp() }
        waitHittable(row, "operation-row", timeout: 20, file: file, line: line); row.tap()
        visible(app.buttons["qa.look.operation.edit"], file: file, line: line)
    }
    private func openEditor(of row: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        openOperationWindow(row, file: file, line: line)
        let edit = app.buttons["qa.look.operation.edit"]
        waitSettled(edit, "operation-edit", file: file, line: line); edit.tap()
        visible(app.navigationBars["Операція"], file: file, line: line)
    }
    private func operation(named note: String) -> XCUIElement {
        operationRows.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
    }
    private func chooseNewDebit() {
        let account = byID("qa.payment.account")
        revealControl(account, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        visible(account);account.tap();let card=app.buttons["QA Card"];waitSettled(card, "payment-account-option");card.tap()
        let mode = app.descendants(matching:.any).matching(identifier:"qa.payment.mode").firstMatch
        revealControl(mode, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        visible(mode);mode.tap();let new=app.buttons["Створити списання"];waitSettled(new, "payment-mode-option");new.tap()
    }
    func testFullInstallmentPreview() {
        openInstallmentCheckout()
        let fill = app.buttons["qa.payment.fullAmount"]
        revealControl(fill, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        let preview = byID("qa.payment.preview")
        visible(preview)
        let before = preview.label + String(describing: preview.value)
        fill.tap()
        waitForDisappearance(fill)
        visible(preview)
        XCTAssertNotEqual(preview.label + String(describing: preview.value), before)
        let confirm = app.buttons["qa.payment.confirm"]
        revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        XCTAssertFalse(confirm.isEnabled, "A preview cannot commit a payment without a mode")
    }
    private func confirmUncountedDebit(_ id: String, title: String, scrollID: String) {
        let answer = app.switches[id]
        revealControl(answer, title: title, scrollID: scrollID, collection: true, requiresHit: false)
        XCTAssertEqual(answer.value as? String, "0")
        XCTAssertTrue(answer.isEnabled)
        waitSettled(answer, id)
        // Target the switch itself even if SwiftUI exposes the whole row as its frame.
        let width = answer.frame.width
        // One tap only: a second one would hide a switch that ignores the first.
        print("FINAMI-SWITCH before \(id) \(answer.frame) in \(app.windows.firstMatch.frame)")
        guard width > 0 else { return XCTFail("Missing payment confirmation switch") }
        answer.coordinate(withNormalizedOffset: CGVector(dx: 1 - min(24, width / 2) / width, dy: 0.5)).tap()
        capture("switch-after-tap-" + id)
        print("FINAMI-SWITCH after \(id) \(answer.exists ? answer.frame : .null)")
        awaitValue(answer, "1")
    }
    func testUseExistingDebitFromCheckout() {
        openInstallmentCheckout()
        chooseNewDebit()
        let use = app.buttons["qa.payment.useExisting"]
        revealControl(use, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        use.tap()
        let existing = byID("qa.payment.existing")
        revealControl(existing, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        existing.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "QA existing debit")).firstMatch
        waitSettled(row, "payment-existing-option"); row.tap()
        let confirm = app.buttons["qa.payment.confirm"]
        // The fixture already contains one unlinked installment of this exact amount.
        revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true, requiresHit: false)
        XCTAssertFalse(confirm.isEnabled, "An ambiguous debit must wait for an explicit answer")
        confirmUncountedDebit("qa.payment.notCounted", title: "Записати оплату", scrollID: "qa.payment.scroll")
        revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        XCTAssertTrue(confirm.isEnabled); confirm.tap()
        waitForDisappearance(app.navigationBars["Записати оплату"]); visible(app.buttons["qa.look.window.close"])
        reopenOperations()
        visible(operation(named: "QA existing debit"))
        XCTAssertEqual(operationRows.count, 1, "A link must not add a second debit")
    }
    func testInstallmentPaidFromSelectedAccount() {
        openInstallmentCheckout()
        chooseNewDebit()
        let confirm=app.buttons["qa.payment.confirm"]
        revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        visible(confirm);XCTAssertTrue(confirm.isEnabled);confirm.tap()
        waitForDisappearance(app.navigationBars["Записати оплату"]); visible(app.buttons["qa.look.window.close"])
        capture("payment-saved")
        app.terminate();app.launchArguments=["--finami-qa"];app.launch()
        let operations=tabButton("Операції");visible(operations);operations.tap()
        visible(operation(named: "QA installment"));capture("payment-operation-persisted")
    }
    func testExistingOperationLinksToInstallment() {
        let tab = tabButton("Операції"); visible(tab); tab.tap()
        let debit = operation(named: "QA existing debit"); openEditor(of: debit)
        let picker = app.descendants(matching: .any).matching(identifier: "qa.operation.payment").firstMatch
        revealEditorControl(picker); picker.tap()
        let loan = app.buttons["qa.operation.payment.option.qa-loan"]
        revealSelectionOption(loan, title: "Розстрочка, кредит або підписка", identifier: "qa.operation.payment"); loan.tap()
        let save = app.buttons["qa.save.bottom"]
        visible(save)
        XCTAssertFalse(save.isEnabled, "An ambiguous debit cannot be linked silently in the editor")
        confirmUncountedDebit("qa.operation.notCounted", title: "Операція", scrollID: "qa.editor.scroll")
        XCTAssertTrue(save.isEnabled); save.tap()
        waitForDisappearance(app.navigationBars["Операція"])
        reopenOperations()
        visible(debit); XCTAssertEqual(operationRows.count, 1, "A link must not add a second debit")
        openEditor(of: debit)
        let linked = app.descendants(matching: .any).matching(identifier: "qa.operation.linked").firstMatch
        for _ in 0..<8 { if linked.exists && linked.isHittable { break }; app.swipeUp() }
        visible(linked); capture("operation-linked-persisted")
        // A wrong link can be removed here: the debit stays and can be linked again.
        let unlink = app.buttons["Відв’язати від оплати"]
        revealControl(unlink, title: "Операція", scrollID: "qa.editor.scroll", collection: true)
        unlink.tap()
        let only = app.buttons["Лише відв’язати списання"]
        visible(only); capture("operation-unlink-question"); only.tap()
        for _ in 0..<8 { if picker.exists && picker.isHittable { break }; app.swipeUp() }
        visible(picker); XCTAssertFalse(linked.exists); capture("operation-unlinked")
    }
    func testGlobalSearchOpensReconciliation() {
        openGlobalSearch()
        let field = app.textFields["qa.search.field"], result = app.buttons["qa.search.reconcile"]
        waitHittable(field, "search-field"); typeInto(field, "balance")
        awaitValue(field, "balance")
        waitHittable(result, "search-reconcile"); result.tap()
        visible(app.navigationBars["Звірити баланс"])
        capture("search-reconciliation")
    }
    private func openPrivateSubscription() {
        openGlobalSearch()
        let field = app.textFields["qa.search.field"]
        typeInto(field, "QA Private Subscription")
        let row = app.buttons["qa.search.payment.qa-private-subscription"]
        visible(row); row.tap()
        visible(app.navigationBars["Деталі платежу"])
    }
    /// The payments of a subscription and «Записати оплату» are folded under «Історія оплат».
    private func openSubscriptionHistory() {
        visible(app.navigationBars["Підписка"])
        let add = app.buttons["Записати оплату"]
        guard !add.exists else { return }
        let history = byID("qa.subscription.history")
        revealControl(history, title: "Підписка", scrollID: "qa.subscription.scroll", collection: true)
        history.tap()
        // Each recorded payment is one more row, so the button can start below the visible part of the lazy list.
        revealControl(add, title: "Підписка", scrollID: "qa.subscription.scroll", collection: true)
    }
    func testDuplicateSubscriptionPeriod() {
        openPrivateSubscription()
        let editor = app.buttons["qa.payment.edit"]
        visible(editor); editor.tap()
        openSubscriptionHistory()
        let add = app.buttons["Записати оплату"]
        for _ in 0..<2 {
            revealControl(add, title: "Підписка", scrollID: "qa.subscription.scroll", collection: true)
            add.tap()
        }
        let again = app.buttons["Так, це інша оплата"]
        visible(again)
        cancelDialog(showing: again, cancelID: "qa.subscription.duplicate.cancel")
        waitForDisappearance(again)
        visible(app.navigationBars["Підписка"])
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Сплачено: ")).count, 1)
    }
    /// A payment written by hand has closed its period already. Paying it again asks first, and «та сама» adds nothing.
    func testManualSubscriptionPaymentIsNotRepeated() {
        openPrivateSubscription()
        let editor = app.buttons["qa.payment.edit"]
        visible(editor); editor.tap()
        openSubscriptionHistory()
        let add = app.buttons["Записати оплату"]
        revealControl(add, title: "Підписка", scrollID: "qa.subscription.scroll", collection: true)
        add.tap()
        saveWindow()
        visible(app.navigationBars["Деталі платежу"])
        let pay = app.buttons["qa.payment.pay"]; visible(pay); pay.tap()
        let mode = byID("qa.payment.mode")
        revealControl(mode, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        mode.tap()
        let mark = app.buttons["Лише позначити сплаченим"]; waitSettled(mark, "payment-mode-mark"); mark.tap()
        let confirm = app.buttons["qa.payment.confirm"]
        revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        XCTAssertTrue(confirm.isEnabled); confirm.tap()
        // iOS 26 lists one dialog action twice in the tree (build 49435696778). The question below names one earlier
        // payment, so the dialog has a single «та сама» answer; take its first copy by identifier and label.
        let same = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@", "qa.payment.unlinked.same", "Це та сама оплата")).firstMatch
        visible(same)
        // This subscription is hidden, so the question must not show its price.
        visible(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "вже записано оплату ••••")).firstMatch)
        capture("manual-subscription-payment-question")
        waitHittable(same, "unlinked-same"); same.tap()
        waitForDisappearance(app.navigationBars["Записати оплату"])
        visible(editor); editor.tap()
        openSubscriptionHistory()
        revealControl(add, title: "Підписка", scrollID: "qa.subscription.scroll", collection: true)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Сплачено: ")).count, 1)
    }
    func testHiddenSubscriptionFromSearch() {
        openPrivateSubscription()
        let amount = app.staticTexts["qa.payment.amount"]
        visible(amount); XCTAssertEqual(amount.label, "••••")
        let entries = app.buttons["qa.payment.history"]
        for _ in 0..<4 { if entries.exists && entries.isHittable { break }; app.swipeUp() }
        visible(entries); entries.tap(); visible(app.navigationBars["Історія оплат"])
        let history = app.staticTexts["qa.payment.history.amount.qa-private-history"]
        for _ in 0..<10 { if history.exists && history.isHittable { break }; app.swipeUp() }
        visible(history); XCTAssertEqual(history.label, "••••")
        capture("hidden-subscription-details")
    }
    func testCategoryIconAndNamePersist() {
        openSettingsRow("qa.quick.categories", title: "Категорії")
        let add = app.buttons["qa.category.add"]; visible(add); add.tap()
        let name = app.textFields["Іконка та назва"]; typeInto(name, "QA Fitness")
        let icons = app.descendants(matching:.any).matching(identifier:"qa.category.icons").firstMatch
        visible(icons); icons.tap(); visible(app.navigationBars["Іконки категорій"])
        let search = app.searchFields.firstMatch; typeInto(search, "sport"); awaitValue(search, "sport")
        let icon = app.buttons["💪"]
        for _ in 0..<8 { if icon.exists && icon.isHittable { break }; app.swipeUp() }
        visible(icon); icon.tap(); visible(app.buttons["Зберегти"]); app.buttons["Зберегти"].tap()
        let category = app.staticTexts["💪 QA Fitness"]
        revealControl(category, title: "Категорії", scrollID: "qa.categories.scroll", collection: true, showsDock: true, requiresHit: false)
        visible(category)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openSettingsRow("qa.quick.categories", title: "Категорії")
        revealControl(category, title: "Категорії", scrollID: "qa.categories.scroll", collection: true, showsDock: true, requiresHit: false)
        visible(category); capture("category-persisted")
    }
    /// «Готово» above the number pad: one, and really tappable.
    private func numberPadDone(_ step: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let all = app.buttons.matching(identifier: "qa.keyboard.done")
        waitHittable(all.firstMatch, "keyboard-done-" + step, file: file, line: line)
        XCTAssertEqual(all.count, 1, "One «Готово» is expected: " + step, file: file, line: line)
        return all.firstMatch
    }
    private func awaitCreditFieldFocus(_ field: XCUIElement, _ expected: Bool, _ step: String, file: StaticString = #filePath, line: UInt = #line) {
        func focused() -> Bool { (field.value(forKey: "hasKeyboardFocus") as? Bool) == true }
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        while focused() != expected && ProcessInfo.processInfo.systemUptime < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
        XCTAssertEqual(focused(), expected, step, file: file, line: line)
    }
    // 2026-12-17 (owner): a number pad had no key and no other way to close it. A tap outside the field and «Готово»
    // close the keyboard; the typed amount stays.
    func testNumberPadKeyboardCloses() {
        openCheck("reconcile", title: "Звірка залишків")
        let manual = app.buttons["qa.reconcile.manual"]; visible(manual); manual.tap()
        let title = app.navigationBars["Звірити баланс"]; visible(title)
        let picker = app.descendants(matching: .any).matching(identifier: "qa.reconcile.account").firstMatch
        visible(picker); picker.tap()
        let card = app.buttons["QA Credit Card"]; visible(card); card.tap()
        let used = app.textFields["Використано кредиту, UAH"]
        for _ in 0..<8 { if used.exists && used.isHittable { break }; app.swipeUp() }
        typeInto(used, "250")
        _ = numberPadDone("first focus"); capture("keyboard-done")
        title.tap()
        awaitCreditFieldFocus(used, false, "a tap outside the field closes the keyboard")
        XCTAssertEqual(used.value as? String, "250")
        capture("keyboard-closed-by-tap")
        used.tap()
        awaitCreditFieldFocus(used, true, "the field takes the keyboard again")
        numberPadDone("second focus").tap()
        awaitCreditFieldFocus(used, false, "«Готово» closes the number pad")
        XCTAssertEqual(used.value as? String, "250")
    }
    func testBalanceReconciliationPersists() {
        func openCreditReconciliation() {
            openCheck("reconcile", title: "Звірка залишків")
            let manual = app.buttons["qa.reconcile.manual"]; visible(manual); manual.tap(); visible(app.navigationBars["Звірити баланс"])
            let picker = app.descendants(matching: .any).matching(identifier: "qa.reconcile.account").firstMatch
            visible(picker); picker.tap()
            let card = app.buttons["QA Credit Card"]; visible(card); card.tap()
        }
        func assertBalanceField(_ id: String, _ amount: Double, file: StaticString = #filePath, line: UInt = #line) {
            let field = app.descendants(matching: .any).matching(identifier: id).firstMatch
            for _ in 0..<8 { if field.exists { break }; app.swipeUp() }
            visible(field, file: file, line: line)
            // The app writes a real minus «−» (the owner's choice), Foundation writes a hyphen.
            let expected = amount.formatted(.currency(code: "UAH").locale(Locale(identifier: "uk_UA"))).replacingOccurrences(of: "-", with: "−")
            awaitValue(field, expected, file: file, line: line)
        }
        openCreditReconciliation()
        let used = app.textFields["Використано кредиту, UAH"]
        for _ in 0..<8 { if used.exists && used.isHittable { break }; app.swipeUp() }
        typeInto(used, "250")
        // Finish entering the amount before locating the save row and opening the confirmation.
        app.navigationBars["Звірити баланс"].tap()
        awaitCreditFieldFocus(used, false, "the keyboard closes before saving")
        awaitValue(used, "250")
        let save = app.buttons["qa.reconcile.save"]
        for _ in 0..<10 { if save.exists && save.isHittable { break }; app.swipeUp() }
        visible(save); save.tap()
        let confirm = app.buttons["Застосувати"]; visible(confirm); confirm.tap()
        // This is a non-interactive status. Do not use isHittable or scroll it away.
        let saved = app.staticTexts["qa.reconcile.saved"]
        visible(saved)
        XCTAssertEqual(saved.label, "Контрольний баланс збережено")
        capture("reconciliation-write-confirmed")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Ще")); openCreditReconciliation()
        // Verify the actual reloaded financial values independently of the account-card style.
        assertBalanceField("qa.reconcile.currentNet", -250)
        assertBalanceField("qa.reconcile.currentAvailable", 750)
        assertBalanceField("qa.reconcile.persistedNet", -250)
        capture("reconciled-credit-persisted")
        // «Рахунки» must show the same value after the restart.
        openAccounts()
        let credit = app.buttons["qa.studio.account.credit.qa-design-credit"]
        for _ in 0..<10 { if credit.exists && credit.isHittable { break }; app.swipeUp() }
        visible(credit)
        let expected = (750.0).formatted(.currency(code: "UAH").precision(.fractionLength(0)).locale(Locale(identifier: "uk_UA")))
        XCTAssertTrue(credit.label.contains(expected), "The account must show the reloaded available credit: " + credit.label)
        capture("reconciled-credit-card-persisted")
    }
    func testLaunchPerformance() {
        app.terminate();app.launchArguments=["--finami-qa"]
        measure(metrics:[XCTApplicationLaunchMetric()]) { app.launch() }
    }

    func testRecurringSuggestionCreatesSubscription() {
        openRegularPayments()
        let suggestions = app.descendants(matching: .any).matching(identifier: "qa.recurring.suggestions").firstMatch
        for _ in 0..<8 { if suggestions.exists && suggestions.isHittable { break }; app.swipeUp() }
        visible(suggestions); suggestions.tap()
        visible(app.staticTexts["QA Streaming"])
        let accept = app.buttons["qa.recurring.accept"]; visible(accept); accept.tap()
        let add = app.alerts.buttons["Додати"]; visible(add); add.tap()
        visible(app.staticTexts["qa.recurring.empty"]); capture("recurring-suggestion-accepted")
    }
    func testPaymentCalendarOpensAndChangesMonth() {
        openMenuRow("qa.calendar.open", group: "Платежі")
        visible(app.navigationBars["Календар платежів"])
        let next = app.buttons["Наступний місяць"]; visible(next); next.tap()
        let prev = app.buttons["Попередній місяць"]; visible(prev); prev.tap()
        capture("calendar-month")
    }

}
