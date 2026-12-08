import XCTest

final class FinamiUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset"]
        let fixtures = ["testHiddenSubscriptionFromSearch":"--finami-qa-hidden-subscription-fixture",
                        "testIncomingOperationsFromJournal":"--finami-qa-inbox-fixture",
                        "testInboxSavedCategoryCanBeSelectedAndPersisted":"--finami-qa-inbox-saved-category-fixture",
                        "testHomeReviewOpensMatchingOperations":"--finami-qa-home-review-fixture",
                        "testHomeAccountTemplateAndRightPersist":"--finami-qa-home-accounts-fixture",
                        "testAllUpcomingPaymentsAndArchive":"--finami-qa-upcoming-fixture",
                        "testAccountReportFieldsIndependentAndPersist":"--finami-qa-reports-fixture",
                        "testCompactAccountGridAlignmentAndDetails":"--finami-qa-design-fixture",
                        "testBalanceReconciliationPersists":"--finami-qa-design-fixture",
                        "testInstallmentPaidFromSelectedAccount":"--finami-qa-payment-fixture",
                        "testInstallmentCollapsePersists":"--finami-qa-payment-fixture",
                        "testExistingOperationLinksToInstallment":"--finami-qa-link-fixture",
                        "testRecurringSuggestionCreatesSubscription":"--finami-qa-recurring-fixture"]
        if let fixture = fixtures.first(where: { name.contains($0.key) })?.value { app.launchArguments.append(fixture) }
        app.launch()
        visible(tabButton("Головна"))
    }
    private func tabButton(_ name: String) -> XCUIElement {
        let names = ["Головна", "Операції", "Рахунки", "Звіти", "Ще"]
        guard let index = names.firstIndex(of: name) else { return app.buttons[name] }
        if index == 2 {
            // Studio docks hold the round add button in the middle; there the accounts open from the home header.
            _ = app.buttons["qa.tab.0"].waitForExistence(timeout: 15)
            if !app.buttons["qa.tab.2"].exists {
                let header = app.buttons["qa.studio.accounts.open"]
                if !header.exists { app.buttons["qa.tab.0"].tap() }
                return header
            }
        }
        return app.buttons["qa.tab.\(index)"]
    }
    private func visible(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 15), "Missing: \(element)", file: file, line: line)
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
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testApprovedDesignMatrixScreenshots() {
        let designs = [("original", "Dark Classic"), ("crimson", "Finami Crimson"), ("aurora", "Aurora Glass"), ("bento", "Bento Focus"), ("neoClassic", "Original Neo Classic"), ("graphitePro", "Original Graphite Pro"), ("softGlass", "Original Soft Glass"), ("sapphireBlue", "Original Sapphire Blue"), ("obsidianBlack", "Original Obsidian Black")]
        for pro in [false, true] {
            for (key, name) in designs {
                app.terminate()
                app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-concept", key] + (pro ? ["--finami-qa-pro"] : [])
                app.launch()
                visible(tabButton("Головна"))
                let mode = pro ? "analytics" : "premium"
                let active = app.descendants(matching: .any).matching(identifier: "qa.home.design." + name + "." + mode).firstMatch
                visible(active)
                let capital = app.descendants(matching: .any).matching(identifier: "qa.dashboard.tile.ownFunds").firstMatch
                visible(capital)
                if key != "original" {
                    XCTAssertFalse(app.buttons["qa.home.scan"].exists, "Concept home must not show the legacy capture strip")
                    let add = app.buttons["qa.concept.add"]
                    visible(add); XCTAssertTrue(add.isHittable)
                    // Two tabs on each side: the "+" is in the middle of the screen, and Reports open from the home screen.
                    XCTAssertEqual(add.frame.midX, app.windows.firstMatch.frame.midX, accuracy: 2, "The plus button must be centred")
                    XCTAssertFalse(tabButton("Звіти").exists)
                    visible(app.descendants(matching: .any).matching(identifier: "qa.home.reports").firstMatch)
                }
                capture("design-" + (pro ? "pro-" : "main-") + key)
                if name.hasPrefix("Original ") {
                    let shortcuts = app.descendants(matching: .any).matching(identifier: "qa.original.shortcuts").firstMatch
                    if !shortcuts.exists { app.swipeUp() }
                    visible(shortcuts)
                    capture("design-shortcuts-" + (pro ? "pro-" : "main-") + key)
                }
            }
        }
    }
    private func launchConcept(_ key: String, _ extra: [String] = []) {
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-concept", key] + extra
        app.launch()
        visible(tabButton("Головна"))
    }
    func testOwnHomeDesigns() {
        for (key, name, marker) in [("dailyLimit", "Daily Limit", "qa.daily.limit"), ("wallet", "Wallet Stack", "qa.wallet.total")] {
            launchConcept(key)
            visible(app.descendants(matching: .any).matching(identifier: "qa.home.design." + name).firstMatch)
            visible(app.staticTexts[marker])
            let add = app.buttons["qa.concept.add"]
            visible(add); XCTAssertTrue(add.isHittable)
            capture("design-own-" + key)
            let screen = app.windows.firstMatch.frame
            for title in ["Операції", "Рахунки", "Звіти", "Ще", "Головна"] {
                let tab = tabButton(title)
                visible(tab)
                XCTAssertGreaterThanOrEqual(tab.frame.width, 43.5); XCTAssertGreaterThanOrEqual(tab.frame.height, 43.5)
                XCTAssertTrue(screen.contains(tab.frame), title + " must fit on the screen")
                tab.tap(); capture("design-own-" + key + "-" + title)
            }
            visible(add); add.tap()
            visible(app.buttons["qa.concept.add.manual"].firstMatch)
            app.buttons["Скасувати"].firstMatch.tap()
            visible(app.staticTexts[marker])
        }
    }
    private func homeElement(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }
    func testFlowHomeDesigns() {
        for (key, name) in [("horizon", "Horizon"), ("route", "Month Route"), ("stack", "Month Stack"), ("bars", "Account Bars")] {
            launchConcept(key)
            visible(homeElement("qa.home.design." + name))
            visible(homeElement("qa.home.total"))
            let add = app.buttons["qa.concept.add"], screen = app.windows.firstMatch.frame
            visible(add); XCTAssertTrue(add.isHittable)
            XCTAssertEqual(add.frame.midX, screen.midX, accuracy: 2, "The plus button must be centred")
            XCTAssertFalse(tabButton("Звіти").exists)
            visible(homeElement("qa.home.reports"))
            for title in ["Головна", "Операції", "Рахунки", "Ще"] {
                let tab = tabButton(title)
                visible(tab)
                XCTAssertGreaterThanOrEqual(tab.frame.width, 43.5); XCTAssertGreaterThanOrEqual(tab.frame.height, 43.5)
                XCTAssertTrue(screen.contains(tab.frame), title + " must fit on the screen")
            }
            if key == "horizon" {
                let found = homeElement("qa.horizon.chart").waitForExistence(timeout: 15)
                if !found { capture("design-flow-horizon-missing") }
                // The forecast and the history come separately, so the message says which of them is missing.
                let state = ["qa.home.forecast", "qa.home.history.note"].map { identifier -> String in
                    let element = homeElement(identifier)
                    return identifier + ": " + (element.exists ? element.label : "absent")
                }
                XCTAssertTrue(found, "The chart is missing. " + state.joined(separator: "; "))
            }
            capture("design-flow-" + key)
            app.swipeUp(); capture("design-flow-" + key + "-below")
        }
    }
    // «ТЕСТ ОСНОВНИЙ» works like the other designs with their own home. The owner turns it on; it is never the default.
    func testMainTestDesign() {
        launchConcept("testMain")
        visible(homeElement("qa.home.design.Test Main"))
        visible(homeElement("qa.clear.limit"))
        visible(homeElement("qa.clear.payments"))
        let add = app.buttons["qa.concept.add"], screen = app.windows.firstMatch.frame
        visible(add); XCTAssertTrue(add.isHittable)
        XCTAssertEqual(add.frame.midX, screen.midX, accuracy: 2, "The plus button must be centred")
        XCTAssertFalse(tabButton("Звіти").exists)
        visible(homeElement("qa.home.reports"))
        for title in ["Головна", "Операції", "Рахунки", "Ще"] {
            let tab = tabButton(title)
            visible(tab)
            XCTAssertGreaterThanOrEqual(tab.frame.width, 43.5); XCTAssertGreaterThanOrEqual(tab.frame.height, 43.5)
            XCTAssertTrue(screen.contains(tab.frame), title + " must fit on the screen")
        }
        capture("design-test-main")
        app.swipeUp(); capture("design-test-main-below")
        // The colours of the design are on the other pages too.
        tabButton("Рахунки").tap(); capture("design-test-main-accounts")
        tabButton("Операції").tap(); capture("design-test-main-operations")
    }
    // Build 126: every design of the references has its home, its tab bar and its colours on the other pages.
    func testNewDesignSystem() {
        let designs = [("gridPrecision", "Grid Precision", "qa.ref.accounts"), ("ledgerCompact", "Ledger Compact", "qa.ref.list"),
                       ("titaniumMono", "Titanium Mono", "qa.ref.accounts"), ("studioCrisp", "Studio Crisp", "qa.ref.categories"),
                       ("crimsonPulse", "Crimson Pulse", "qa.ref.hero"), ("auroraSurface", "Aurora Surface", "qa.ref.hero"),
                       ("bentoAnalytics", "Bento Analytics", "qa.ref.days"), ("bankClassic", "Bank Classic", "qa.ref.card")]
        for (key, name, marker) in designs {
            launchConcept(key)
            visible(homeElement("qa.home.design." + name))
            visible(homeElement("qa.home.total"))
            visible(homeElement(marker))
            let screen = app.windows.firstMatch.frame
            for title in ["Головна", "Операції", "Рахунки", "Звіти", "Ще"] {
                let tab = tabButton(title)
                visible(tab)
                XCTAssertGreaterThanOrEqual(tab.frame.height, 43.5)
                XCTAssertTrue(screen.contains(tab.frame), title + " must fit on the screen")
            }
            if key == "bankClassic" {
                let expense = app.buttons["qa.ref.quick.expense"]
                visible(expense); expense.tap()
                // The quick button opens the editor of a new expense.
                let cancel = app.buttons["Скасувати"].firstMatch
                visible(cancel); capture("design-bankClassic-expense"); cancel.tap()
            }
            capture("design-" + key)
            app.swipeUp(); capture("design-" + key + "-below")
            tabButton("Рахунки").tap(); capture("design-" + key + "-accounts")
            tabButton("Операції").tap(); capture("design-" + key + "-operations")
        }
        // An older design becomes the nearest new one after the start.
        for (key, expected) in [("horizon", "Studio Prism"), ("bento", "Studio Atlas"), ("dailyLimit", "Studio Pulse")] {
            launchConcept(key, ["--finami-qa-adopt"])
            visible(homeElement("qa.home.design." + expected))
            capture("design-adopted-" + key)
        }
    }
    func testB138ActionCenterRoutes() {
        let routes = [("qa.studio.queue.inbox", "Вхідні операції"), ("qa.studio.queue.payments", "Майбутні платежі"), ("qa.studio.queue.reminders", "Нагадування")]
        for (identifier, title) in routes {
            launchConcept("ivoryLedger", ["--finami-qa-action-center"])
            let link = homeElement(identifier)
            for _ in 0..<20 { if link.exists && link.isHittable { break }; app.swipeUp() }
            visible(link); XCTAssertTrue(link.isHittable); link.tap()
            visible(app.navigationBars[title])
            capture("b138-action-" + identifier)
        }
    }
    func testB131StudioHomes() {
        let designs = [("ivoryLedger", "Ivory Ledger"), ("nordicSlate", "Nordic Slate"), ("metroGlass", "Metro Glass"), ("inkBalance", "Ink Balance"),
                       ("studioOrbit", "Studio Orbit"), ("studioPulse", "Studio Pulse"), ("studioAtlas", "Studio Atlas"), ("studioPrism", "Studio Prism")]
        for (key, name) in designs {
            launchConcept(key)
            visible(homeElement("qa.home.design." + name))
            visible(homeElement("qa.studio.scroll"))
            visible(homeElement("qa.studio.blueprint." + name))
            let add = app.buttons["qa.concept.add"]
            visible(add)
            XCTAssertGreaterThanOrEqual(add.frame.height, 43.5)
            XCTAssertGreaterThanOrEqual(add.frame.width, 43.5)
            XCTAssertTrue(app.windows.firstMatch.frame.contains(add.frame))
            XCTAssertTrue(add.isHittable)
            capture("b131-" + key + "-home")
            add.tap()
            visible(app.buttons["qa.concept.add.manual"])
            let cancel = app.navigationBars["Швидка дія"].buttons["Скасувати"]
            visible(cancel); cancel.tap()
            visible(homeElement("qa.home.design." + name))
            if key == "ivoryLedger" || key == "studioOrbit" {
                let eye = app.buttons["qa.amounts.toggle"]
                visible(eye); eye.tap(); awaitValue(eye, "Приховано")
                XCTAssertTrue(homeElement("qa.home.total").label.contains("••••"))
                eye.tap(); awaitValue(eye, "Показано")
            }
            do {
                // Both interfaces open the accounts from the header; the middle of the dock is the add button.
                let accounts = app.buttons["qa.studio.accounts.open"]
                visible(accounts); accounts.tap(); visible(app.navigationBars["Рахунки"]); capture("b131-" + key + "-accounts")
                tabButton("Операції").tap(); visible(app.navigationBars["Операції"]); capture("b131-" + key + "-operations")
                tabButton("Звіти").tap(); visible(app.navigationBars["Звіти"]); capture("b131-" + key + "-reports")
                tabButton("Ще").tap(); visible(app.navigationBars["Ще"]); capture("b131-" + key + "-more")
            }
        }
    }
    func testModuleHomeDesigns() {
        for (key, name) in [("mosaic", "Mosaic"), ("heat", "Heat Map"), ("levels", "Levels"), ("split", "Now and Later")] {
            launchConcept(key)
            visible(homeElement("qa.home.design." + name))
            visible(homeElement("qa.home.total"))
            let add = app.buttons["qa.concept.add"], screen = app.windows.firstMatch.frame
            visible(add); XCTAssertTrue(add.isHittable)
            XCTAssertGreaterThan(add.frame.width, screen.width * 0.8, "The add button must be wide")
            for title in ["Головна", "Операції", "Рахунки", "Звіти", "Ще"] {
                let tab = tabButton(title)
                visible(tab)
                XCTAssertGreaterThanOrEqual(tab.frame.width, 43.5); XCTAssertGreaterThanOrEqual(tab.frame.height, 43.5)
                XCTAssertTrue(screen.contains(tab.frame), title + " must fit on the screen")
            }
            capture("design-module-" + key)
            if key == "heat" {
                // Always another day: on the 1st, a tap on the 1st would change nothing.
                let target = Calendar.current.component(.day, from: Date()) == 1 ? 2 : 1
                let button = app.buttons["qa.heat.day.\(target)"]
                visible(button); button.tap()
                let chosen = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "qa.heat.selected", "\(target) ")).firstMatch
                visible(chosen); capture("design-module-heat-day")
            }
            app.swipeUp(); capture("design-module-" + key + "-below")
        }
    }
    // Titles about overspending reveal something about hidden amounts.
    private var revealingText: XCUIElement {
        let words = ["перевищ", "не вистачить", "більше, ніж отримано"]
        let rules = words.map { NSPredicate(format: "label CONTAINS[c] %@", $0) }
        return app.descendants(matching: .any).matching(NSCompoundPredicate(orPredicateWithSubpredicates: rules)).firstMatch
    }
    func testNewHomesHideAmountsAndCharts() {
        // With visible amounts the same data shows these titles, so the checks below really test something.
        for key in ["mosaic", "stack"] {
            launchConcept(key, ["--finami-qa-overspent"])
            visible(homeElement("qa.home.total"))
            visible(revealingText)
            capture("design-overspent-" + key)
        }
        for key in ["horizon", "route", "stack", "bars", "mosaic", "heat", "levels", "split"] {
            launchConcept(key, ["--finami-qa-overspent", "--finami-qa-masked-account"])
            let total = homeElement("qa.home.total")
            visible(total); XCTAssertTrue(total.label.contains("••••"), key + " must hide its total")
            XCTAssertFalse(revealingText.exists, key + " must not reveal that too much was spent")
            if key == "horizon" { XCTAssertFalse(homeElement("qa.horizon.chart").exists, "A chart would show hidden amounts") }
            if key == "stack" { visible(homeElement("qa.stack.hidden")) }
            if key == "split" {
                let closing = homeElement("qa.split.closing")
                visible(closing); XCTAssertTrue(closing.label.contains("••••"))
            }
            capture("design-hidden-" + key)
        }
    }
    func testCategoryOrderIsHiddenInOlderDesigns() {
        for key in ["original", "bento"] {
            launchConcept(key, ["--finami-qa-masked-account"])
            let note = homeElement("qa.categories.hidden")
            for _ in 0..<10 { if note.exists { break }; app.swipeUp() }
            visible(note); capture("categories-hidden-" + key)
        }
    }
    func testPaymentWithoutRateStaysOnNewHomes() {
        for key in ["horizon", "route", "mosaic", "heat", "levels", "split"] {
            launchConcept(key, ["--finami-qa-dollar-payment"])
            visible(homeElement("qa.home.total"))
            let payment = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "QA Dollars")).firstMatch
            visible(payment)
            capture("design-dollars-" + key)
        }
    }
    func testWalletCardSelectionPersists() {
        launchConcept("wallet")
        let cashCard = app.buttons["qa.wallet.account.qa-concept-cash"]
        visible(cashCard); XCTAssertTrue(cashCard.isHittable); cashCard.tap()
        let selected = app.staticTexts["qa.wallet.selected.qa-concept-cash"]
        visible(selected); capture("wallet-cash-selected")
        app.terminate(); app.launchArguments = ["--finami-qa", "--finami-qa-keep-retired-design"]; app.launch()
        // The fixture itself must survive the relaunch; distinguish that from selection loss.
        visible(app.staticTexts["qa.wallet.total"])
        visible(selected)
        let other = app.buttons["qa.wallet.account.qa-concept-card"]
        visible(other); other.tap()
        let cardSelected = app.staticTexts["qa.wallet.selected.qa-concept-card"]
        visible(cardSelected)
        app.terminate(); app.launch()
        visible(app.staticTexts["qa.wallet.total"])
        visible(cardSelected)
        // Explicitly enable production migration in the QA environment. B132
        // retires Bank Classic too; a saved Wallet migrates directly to Studio Orbit.
        app.terminate(); app.launchArguments = ["--finami-qa", "--finami-qa-adopt"]; app.launch()
        visible(homeElement("qa.home.design.Studio Orbit"))
        XCTAssertFalse(app.staticTexts["qa.wallet.total"].exists)
        // Verify the migrated selection itself survives another ordinary QA launch.
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(homeElement("qa.home.design.Studio Orbit"))
        XCTAssertFalse(app.staticTexts["qa.wallet.total"].exists)
    }
    func testAccountVisibilityHidesAndShowsOnHome() {
        launchConcept("wallet", ["--finami-qa-hidden-account"])
        let hiddenCard = app.buttons["qa.wallet.account.qa-concept-cash"]
        visible(app.staticTexts["qa.wallet.total"])
        XCTAssertFalse(hiddenCard.exists)
        let total = app.staticTexts["qa.wallet.total"].label
        app.buttons["qa.signature.menu"].tap()
        let item = app.buttons["Видимість рахунків"].firstMatch
        visible(item); item.tap()
        visible(app.navigationBars["Видимість рахунків"])
        let eye = app.buttons["qa.visibility.home.qa-concept-cash"]
        visible(eye); awaitValue(eye, "Приховано"); eye.tap(); awaitValue(eye, "Показано")
        awaitValue(app.buttons["qa.visibility.accounts.qa-concept-cash"], "Показано")
        capture("account-visibility")
        app.navigationBars["Видимість рахунків"].buttons["Готово"].tap()
        visible(hiddenCard)
        XCTAssertEqual(app.staticTexts["qa.wallet.total"].label, total, "Visibility must not change the totals")
    }
    private func openDesignGallery() {
        tabButton("Ще").tap()
        let link = app.descendants(matching: .any).matching(identifier: "qa.quick.design").firstMatch
        for _ in 0..<8 { if link.exists && link.isHittable { break }; app.swipeDown() }
        visible(link); link.tap()
        visible(app.navigationBars["Finami Design"])
    }
    func testOnlyEightStudioDesignsAvailable() {
        launchConcept("ivoryLedger")
        openDesignGallery()
        for name in ["Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance", "Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism"] {
            revealAppearanceControl(app.buttons["qa.design.option." + name])
        }
        for name in ["Dark Classic", "Original Neo Classic", "Grid Precision", "Crimson Pulse", "Horizon", "Mosaic", "Test Main", "Wallet Stack", "Bento Focus", "Finami Crimson"] {
            XCTAssertFalse(app.buttons["qa.design.option." + name].exists, name + " must not be offered")
        }
        XCTAssertFalse(app.buttons["qa.design.others"].exists)
        XCTAssertFalse(app.buttons["qa.design.apply"].exists)
        capture("b132-eight-designs")
    }
    // Amounts hidden by one account used to hide the totals for good: the eye of the totals was switched off.
    func testHiddenAmountsCanBeShownAgain() {
        for key in ["horizon", "original"] {
            launchConcept(key, ["--finami-qa-masked-account"])
            tabButton("Рахунки").tap()
            let eye = app.buttons["qa.accounts.own.eye"], total = app.buttons["qa.accounts.own.total"]
            visible(eye); visible(total)
            XCTAssertTrue(total.label.contains("••••"), "One hidden account hides the total")
            eye.tap()
            let showAll = app.buttons["qa.privacy.showAll"]
            visible(showAll); capture("hidden-amounts-" + key)
            visible(app.buttons["qa.privacy.show.account.qa-concept-cash"])
            showAll.tap()
            let deadline = Date().addingTimeInterval(15)
            while total.label.contains("••••") && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
            XCTAssertFalse(total.label.contains("••••"), key + ": the total must be visible again")
            capture("hidden-amounts-shown-" + key)
        }
        // The eye of the app still hides and shows everything.
        tabButton("Головна").tap()
        let toggle = app.buttons["qa.amounts.toggle"]
        visible(toggle); awaitValue(toggle, "Показано")
        toggle.tap(); awaitValue(toggle, "Приховано")
        toggle.tap(); awaitValue(toggle, "Показано")
    }
    func testDesignGalleryAppliesAndRestores() {
        launchConcept("ivoryLedger")
        openDesignGallery()
        let apply = app.buttons["qa.design.apply"], undo = app.buttons["qa.design.undo"]
        XCTAssertFalse(apply.exists, "Opening the gallery must not offer a change")
        let wallet = app.buttons["qa.design.option.Studio Orbit"]
        revealAppearanceControl(wallet); wallet.tap()
        visible(apply); XCTAssertTrue(apply.isHittable); capture("design-gallery"); apply.tap()
        visible(undo); capture("design-gallery-applied")
        undo.tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: undo)], timeout: 15), .completed)
        tabButton("Головна").tap()
        visible(homeElement("qa.home.design.Ivory Ledger"))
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
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-concept", "bento"]
        app.launch()
        visible(tabButton("Головна"))
        let add = app.buttons["qa.concept.add"]
        visible(add); XCTAssertTrue(add.isHittable); add.tap()
        let manual = app.buttons["qa.concept.add.manual"].firstMatch
        let voice = app.buttons["qa.concept.add.voice"].firstMatch
        let scan = app.buttons["qa.concept.add.scan"].firstMatch
        visible(manual); visible(voice); visible(scan)
        manual.tap(); visible(app.navigationBars["Операція"])
        app.buttons["Скасувати"].firstMatch.tap()
        visible(add); add.tap(); visible(scan); scan.tap()
        visible(app.navigationBars["Finami Scan"])
        app.navigationBars.buttons["Закрити"].tap()
        visible(add)
        XCTAssertFalse(app.buttons["qa.home.scan"].exists)
    }
    func testOperationSelectionSheets() {
        app.terminate()
        app.launchArguments = ["--finami-qa", "--finami-qa-reset", "--finami-qa-concept", "bento"]
        app.launch()
        let add = app.buttons["qa.concept.add"]
        visible(add); add.tap()
        let manual = app.buttons["qa.concept.add.manual"].firstMatch
        visible(manual); manual.tap()
        visible(app.navigationBars["Операція"])
        let kind = app.buttons["qa.editor.kind"]
        revealEditorControl(kind); awaitValue(kind, "Витрата"); kind.tap()
        visible(app.navigationBars["Тип"])
        app.buttons["qa.editor.kind.cancel"].tap()
        awaitValue(kind, "Витрата")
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
        visible(accountSearch); accountSearch.tap(); accountSearch.typeText("1234")
        let card = app.buttons["qa.editor.account.option.qa-concept-card"]
        revealSelectionOption(card, title: "Рахунок", identifier: "qa.editor.account"); card.tap()
        revealEditorControl(account); awaitValue(account, "Демо картка")
        revealEditorControl(kind); kind.tap()
        let transfer = app.buttons["qa.editor.kind.option.transfer"]
        revealSelectionOption(transfer, title: "Тип", identifier: "qa.editor.kind"); transfer.tap()
        revealEditorControl(kind); awaitValue(kind, "Переказ коштів")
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
    private func openMenuItem(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        // Avoid a whole-application .any snapshot of the large More menu.
        let menu = app.scrollViews["qa.more.scroll"]
        visible(menu, file: file, line: line)
        let item = menu.buttons[identifier].firstMatch
        revealControl(item, title: "Ще", scrollID: "qa.more.scroll", collection: false,
                      showsDock: true, file: file, line: line)
        item.tap()
    }
    // The global switch is off. One hidden account must still hide everything made from several records.
    func testHiddenAccountMasksDerivedAmounts() {
        func scrollTo(_ element: XCUIElement) {
            for _ in 0..<12 { if element.exists { break }; app.swipeUp() }
            visible(element)
        }
        launchConcept("bento", ["--finami-qa-masked-account"])
        tabButton("Ще").tap()
        openMenuItem("qa.planning.open")
        scrollTo(app.descendants(matching: .any).matching(identifier: "qa.planning.masked").firstMatch)
        capture("privacy-planning")
        launchConcept("bento", ["--finami-qa-masked-account"])
        tabButton("Ще").tap()
        openMenuItem("qa.assistant.open")
        for identifier in ["qa.insights.forecast", "qa.insights.cashflow"] {
            let amount = app.staticTexts[identifier]
            scrollTo(amount); XCTAssertEqual(amount.label, "••••")
            capture("privacy-" + identifier)
        }
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "qa.insights.cash").firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Частка невитраченого доходу")).firstMatch.exists)
    }
    // Scrolling closes the number pad, so it never covers the next control.
    private func enter(_ text: String, in field: XCUIElement) {
        revealCashControl(field); field.tap(); field.typeText(text)
        app.swipeUp()
    }
    func testCashFlowIncomeAndSimulation() {
        launchConcept("bento", ["--finami-qa-cash-fixture"])
        tabButton("Ще").tap()
        openMenuItem("qa.planning.open")
        visible(app.navigationBars["Грошовий потік"])
        let status = app.descendants(matching: .any).matching(identifier: "qa.cash.status").firstMatch
        visible(status); capture("cash-flow")
        // Expected income has its own editor and is saved at once.
        let add = app.buttons["qa.cash.income.add"]
        revealCashControl(add); add.tap()
        visible(app.navigationBars["Очікуваний дохід"])
        let name = app.textFields["qa.cash.income.name"]
        visible(name); name.tap(); name.typeText("QA Advance")
        let amount = app.textFields["Сума після комісій, ₴"]
        visible(amount); amount.tap(); amount.typeText("12000")
        app.navigationBars["Очікуваний дохід"].buttons["Зберегти"].tap()
        let income = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "qa.cash.income", "QA Advance")).firstMatch
        visible(income); capture("cash-flow-income")
        // A purchase larger than all the money is only a simulation.
        enter("9000000", in: app.textFields["Покупка, ₴"])
        let result = app.descendants(matching: .any).matching(identifier: "qa.cash.trial.result").firstMatch
        revealCashControl(result)
        // The calculation runs outside the main thread, so the label can change a moment later.
        let shortage = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Може не вистачити"), object: result)
        XCTAssertEqual(XCTWaiter.wait(for: [shortage], timeout: 15), .completed, result.label)
        capture("cash-flow-simulation")
        for _ in 0..<6 { app.swipeUp() }
        capture("cash-flow-days")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Ще")); tabButton("Ще").tap()
        openMenuItem("qa.planning.open")
        revealCashControl(income)
        XCTAssertFalse(result.exists, "A simulation must not be saved")
    }
    func testCashFlowShowsBothDailyAmountsAndSavesScenario() {
        launchConcept("bento", ["--finami-qa-cash-fixture"])
        tabButton("Ще").tap()
        openMenuItem("qa.planning.open")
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
        launchConcept("bento", ["--finami-qa-health-fixture"])
        tabButton("Ще").tap()
        openMenuItem("qa.health.open")
        visible(app.navigationBars["Перевірка стану"])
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
        launchConcept("bento", ["--finami-qa-health-fixture"])
        tabButton("Ще").tap()
        openMenuItem("qa.commitments.open")
        let cause = app.descendants(matching: .any).matching(identifier: "qa.commitments.health").firstMatch
        visible(cause); capture("obligations-incomplete"); cause.tap()
        visible(app.buttons["qa.health.item.schedule-qa-health-old-dates"])
    }
    func testReminderEditorProtectsChanges() {
        launchConcept("bento")
        tabButton("Ще").tap()
        openMenuItem("qa.reminders.open")
        let addReminder = app.buttons["qa.reminders.add"]
        visible(addReminder); addReminder.tap()
        let title = app.textFields["Назва"]
        visible(title); title.tap(); title.typeText("QA")
        app.navigationBars["Нагадування"].buttons["Скасувати"].tap()
        let discard = app.buttons["Відхилити зміни"].firstMatch
        visible(discard); capture("reminder-unsaved-changes"); discard.tap()
        visible(app.descendants(matching: .any).matching(identifier: "qa.reminders.add").firstMatch)
    }
    func testFutureObligationsOpen() {
        launchConcept("bento")
        tabButton("Ще").tap()
        let open = app.descendants(matching: .any).matching(identifier: "qa.commitments.open").firstMatch
        for _ in 0..<12 { if open.exists && open.isHittable { break }; app.swipeUp() }
        visible(open); open.tap()
        visible(app.navigationBars["Майбутні платежі"])
        visible(app.descendants(matching: .any).matching(identifier: "qa.commitments.period").firstMatch)
        XCTAssertFalse(app.staticTexts["Не вдалося порахувати всі платежі. Перевір суми й дати графіків."].exists)
        capture("future-obligations")
    }
    func testHomeQuickActionsOpenEditor() {
        for kind in ["expense", "income", "transfer"] {
            let tile = app.buttons["qa.home.quick." + kind]
            for _ in 0..<5 { if tile.exists && tile.isHittable { break }; app.swipeUp() }
            visible(tile)
            XCTAssertTrue(tile.isHittable)
            tile.tap()
            visible(app.navigationBars["Операція"])
            let cancel = app.buttons["Скасувати"].firstMatch
            visible(cancel); cancel.tap()
        }
    }
    // Use short, scoped gestures and search in both directions. A return from a
    // destination can leave a menu row just above or below the viewport.
    private func revealNextMenuItem(_ item: XCUIElement, in menu: XCUIElement) {
        func ready() -> Bool { item.exists && item.isHittable }
        func step(up: Bool) {
            let start = menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 : 0.32))
            let end = menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.32 : 0.72))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        // Try the direction indicated by the accessibility frame before scanning.
        if item.exists && !ready() {
            let frame = item.frame
            if !frame.isEmpty && !frame.isInfinite {
                step(up: frame.midY > menu.frame.midY)
            }
        }
        for up in [false, true, false] {
            for _ in 0..<12 {
                if ready() { return }
                step(up: up)
            }
        }
        if !ready() {
            capture("next-menu-missing-" + item.identifier)
            let details = XCTAttachment(string: app.debugDescription)
            details.name = "next-menu-accessibility-tree"
            details.lifetime = .keepAlways
            add(details)
        }
        XCTAssertTrue(ready(), "Menu item not reachable: \(item)")
    }
    func testNextScreensOpen() {
        tabButton("Ще").tap()
        let root = app.navigationBars["Ще"]
        for (identifier,title) in [("qa.next.review","Перевірка операцій"),("qa.next.insights","Фінансові підсумки"),("qa.next.usdt","Журнал USDT")] {
            visible(root)
            // Some iOS accessibility snapshots omit a ScrollView's custom identifier.
            // The verified root has a single scrolling menu, so keep a structural fallback.
            let identifiedMenu = app.scrollViews["qa.more.scroll"]
            let menu = identifiedMenu.exists ? identifiedMenu : app.scrollViews.firstMatch
            visible(menu)
            let item = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
            revealNextMenuItem(item, in: menu)
            item.tap()
            let destination = app.navigationBars[title]
            visible(destination); capture(identifier)
            let back = destination.buttons.firstMatch
            visible(back); back.tap()
            visible(root); visible(menu)
        }
    }
    func testCompactAccountGridAlignmentAndDetails() {
        visible(tabButton("Рахунки"));tabButton("Рахунки").tap()
        let credit=app.buttons["qa.account.compact.qa-design-credit"]
        let debit=app.buttons["qa.account.compact.qa-design-debit"]
        for _ in 0..<10 { if credit.exists && credit.isHittable && debit.exists && debit.isHittable { break }; app.swipeUp() }
        visible(credit);visible(debit)
        XCTAssertEqual(credit.frame.minY,debit.frame.minY,accuracy:2)
        XCTAssertEqual(credit.frame.height,debit.frame.height,accuracy:2)
        capture("design-grid-aligned")
        credit.tap();visible(app.navigationBars["Деталі рахунку"])
        app.navigationBars.buttons["Готово"].tap()
        let layout=app.segmentedControls["qa.account.layout"]
        for _ in 0..<8 { if layout.exists && layout.isHittable { break }; app.swipeDown() }
        visible(layout);layout.buttons["Список"].tap()
        visible(credit);visible(debit)
        XCTAssertEqual(credit.frame.minX,debit.frame.minX,accuracy:2)
        XCTAssertGreaterThan(debit.frame.minY,credit.frame.minY)
        capture("design-list")
    }
    private func revealAppearanceControl(_ element: XCUIElement, title: String = "Finami Design", file: StaticString = #filePath, line: UInt = #line) {
        let root = title == "Finami Design"
        revealControl(element, title: title, scrollID: root ? "qa.design.settings" : "qa.design.sheet.scroll",
                      collection: root, showsDock: root, file: file, line: line)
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
    private func revealControl(_ element: XCUIElement, title: String, scrollID: String, collection: Bool, showsDock: Bool = false, requiresHit: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.navigationBars[title]
        visible(bar, file: file, line: line)
        let scroll = collection ? app.collectionViews[scrollID] : app.scrollViews[scrollID]
        visible(scroll, file: file, line: line)
        // The navigation bar, dock and keyboard can cover a row even when isHittable is true.
        // Scroll only the explicitly named page or presented sheet, never its underlying form.
        for attempt in 0..<48 {
            let frame = scroll.frame
            let window = app.windows.firstMatch.frame
            let top = max(frame.minY, bar.frame.maxY, window.minY) + 8
            var bottom = min(frame.maxY, window.maxY) - 8
            if showsDock {
                let dock = tabButton("Головна")
                if dock.exists { bottom = min(bottom, dock.frame.minY - 8) }
            }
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
        print("FINAMI-VIEWPORT " + title + " / " + scrollID + " / " + element.identifier + "\n" + app.debugDescription)
        XCTFail("Control not fully visible in " + title + ": " + element.identifier, file: file, line: line)
    }
    func testAppearanceSheetsSelectionAndPersistence() {
        launchConcept("ivoryLedger")
        func openDesign() {
            tabButton("Ще").tap()
            let link = app.descendants(matching: .any).matching(identifier: "qa.quick.design").firstMatch
            for _ in 0..<8 { if link.exists && link.isHittable { break }; app.swipeDown() }
            visible(link); link.tap()
            visible(app.navigationBars["Finami Design"])
        }
        func control(_ kind: String) -> XCUIElement { app.buttons["qa.design." + kind] }
        func select(_ kind: String, title: String, key: String, value: String) {
            let button = control(kind)
            revealAppearanceControl(button); button.tap()
            if !app.navigationBars[title].waitForExistence(timeout: 15) {
                capture("appearance-sheet-missing-" + kind)
                print("FINAMI-LOST-TAP " + kind + "\n" + app.debugDescription)
                XCTFail("Appearance sheet did not open: " + title)
                return
            }
            let option = app.buttons["qa.design." + kind + ".option." + key]
            revealAppearanceControl(option, title: title); option.tap()
            let sheetGone = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.navigationBars[title])], timeout: 15)
            XCTAssertEqual(sheetGone, .completed)
            revealAppearanceControl(button); awaitValue(button, value)
        }
        openDesign()
        visible(app.staticTexts["Обери свій стиль"])
        XCTAssertFalse(app.staticTexts["6.2 · Finami Design"].exists)
        XCTAssertFalse(app.staticTexts["Finami Design · нові стилі"].exists)
        select("accent", title: "Акцент", key: "blue", value: "Синій")
        let accent = control("accent")
        revealAppearanceControl(accent); accent.tap()
        visible(app.navigationBars["Акцент"]); capture("appearance-accent-sheet")
        app.buttons["qa.design.sheet.cancel"].tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.navigationBars["Акцент"])], timeout: 15), .completed)
        revealAppearanceControl(accent); awaitValue(accent, "Синій")
        select("mode", title: "Режим", key: "light", value: "Світлий")
        select("font", title: "Шрифт", key: "rounded", value: "Округлений")
        select("template", title: "Шаблон карток", key: "Minimal", value: "Мінімальний")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openDesign()
        for (kind, value) in [("accent", "Синій"), ("mode", "Світлий"), ("font", "Округлений"), ("template", "Мінімальний")] {
            let button = control(kind)
            revealAppearanceControl(button); awaitValue(button, value)
        }
    }
    func testAlternateHomeCanBeEnabledAndRestored() {
        let summary = app.staticTexts["qa.home.simple.summary"]
        XCTAssertFalse(summary.exists)
        func selectLayout(_ title: String) {
            tabButton("Ще").tap()
            let design = app.descendants(matching:.any).matching(identifier:"qa.more.dashboard.settings").firstMatch
            for _ in 0..<12 { if design.exists && design.isHittable { break }; app.swipeUp() }
            visible(design); design.tap()
            let picker = app.segmentedControls["qa.home.layout"]
            visible(picker)
            let choice = picker.buttons[title]
            visible(choice)
            choice.tap()
            let selected = NSPredicate { object, _ in (object as? XCUIElement)?.isSelected == true }
            if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: choice)], timeout: 5) != .completed {
                // A tap can be lost while the collection settles. Do not hide a persistence alert.
                XCTAssertFalse(app.alerts.firstMatch.exists, app.debugDescription)
                capture("home-layout-unacknowledged-" + title)
                print("FINAMI-HOME-LAYOUT-UNACKNOWLEDGED " + title + "\n" + app.debugDescription)
                visible(choice)
                choice.tap()
            }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: choice)], timeout: 15), .completed, app.debugDescription)
            XCTAssertFalse(app.alerts.firstMatch.exists)
            app.navigationBars["Блоки головної"].buttons.firstMatch.tap()
            tabButton("Головна").tap()
        }
        selectLayout("Спрощена")
        visible(summary)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        tabButton("Головна").tap(); visible(summary)
        selectLayout("Поточна")
        let gone = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: summary)], timeout: 30)
        XCTAssertEqual(gone, .completed, app.debugDescription)
        visible(app.buttons["qa.home.scan"])
        // Restoration, just like enabling the alternate layout, must survive a genuine restart.
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Головна")); tabButton("Головна").tap()
        visible(app.buttons["qa.home.scan"])
        XCTAssertFalse(summary.exists)
    }
    func testAllFiveTabsOpen() {
        for title in ["Головна", "Операції", "Рахунки", "Звіти", "Ще"] {
            let tab = tabButton(title); visible(tab); tab.tap()
            visible(app.navigationBars[title]); capture(title)
        }
    }
    func testCollapsedDashboardPreviewPersistsAndRespectsPrivacy() {
        let open = app.buttons["Згорнути Найближчі платежі"]
        for _ in 0..<8 { if open.exists && open.isHittable { break }; app.swipeUp() }
        visible(open); open.tap()
        let collapsed = app.buttons["qa.dashboard.collapsed.obligations"]
        visible(collapsed)
        XCTAssertEqual(collapsed.value as? String,"Немає активних платежів")
        XCTAssertGreaterThanOrEqual(collapsed.frame.height,44)
        app.buttons["Приховати або показати суми"].tap()
        awaitValue(collapsed,"Суми приховано")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        for _ in 0..<8 { if collapsed.exists && collapsed.isHittable { break }; app.swipeUp() }
        visible(collapsed); awaitValue(collapsed,"Суми приховано")
        capture("collapsed-dashboard-privacy")
        collapsed.tap();visible(open)
    }
    func testDashboardSizeChangesAndPersists() {
        let tile = app.descendants(matching: .any).matching(identifier: "qa.dashboard.tile.ownFunds").firstMatch
        visible(tile)
        let largeHeight = tile.frame.height
        func changeSize(_ value: String) {
            app.buttons["Налаштувати блоки"].tap()
            let picker = app.segmentedControls["qa.dashboard.size.ownFunds"]
            for _ in 0..<16 { if picker.exists && picker.isHittable { break }; app.swipeUp() }
            visible(picker); let button = picker.buttons[value]; visible(button); button.tap()
            app.navigationBars.buttons["Готово"].tap()
            visible(tile)
        }
        changeSize("Компактний"); let small = tile.frame.height; capture("small")
        changeSize("Середній"); let medium = tile.frame.height; capture("medium")
        XCTAssertLessThan(small, medium); XCTAssertLessThan(medium, largeHeight)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch(); visible(tile)
        XCTAssertEqual(tile.frame.height, medium, accuracy: 2)
    }
    func testIndependentAccountPrivacyAndLayout() {
        tabButton("Рахунки").tap()
        let own = app.buttons["Приховати власний баланс"]; visible(own); own.tap()
        visible(app.buttons["Показати власний баланс"])
        visible(app.buttons["Приховати кредитний баланс"])
        app.buttons["Вигляд балансу"].tap(); app.buttons["Один спільний блок"].tap()
        visible(app.buttons["Показати власний баланс"]); capture("accountPrivacy")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch(); visible(tabButton("Рахунки")); tabButton("Рахунки").tap()
        visible(app.buttons["Показати власний баланс"]); visible(app.buttons["Приховати кредитний баланс"])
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
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.navigationBars["Перевірка розстрочки"])], timeout: 15) == .completed)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Ще")); tabButton("Ще").tap()
        let installment = app.staticTexts["Розстрочка"].firstMatch
        for _ in 0..<15 { if installment.exists && installment.isHittable { break }; app.swipeUp() }
        visible(installment); installment.tap(); visible(app.navigationBars["Розстрочка"])
        visible(app.staticTexts["ПУМБ · Сплачуйте частинами"].firstMatch)
        capture("ocr-pumb-saved-after-relaunch")
    }
    func testHomeAccountTemplateAndRightPersist() {
        let settings = app.buttons["qa.home.accounts.settings"]
        for _ in 0..<8 { if settings.exists && settings.isHittable { break }; app.swipeUp() }
        visible(settings); settings.tap(); visible(app.navigationBars["Мої рахунки"])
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
        app.navigationBars.buttons["Готово"].tap()
        let stripe = app.staticTexts["qa.account.physical.qa-home-account"]
        let metric = app.staticTexts["Операцій за місяць"].firstMatch
        visible(stripe); visible(metric)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Головна")); visible(stripe); visible(metric)
        capture("home-account-template-right-persisted")
    }
    func testMoreReselectReturnsToRoot() {
        tabButton("Ще").tap()
        let link = app.descendants(matching: .any).matching(identifier: "qa.search.open").firstMatch
        visible(link); link.tap()
        visible(app.navigationBars["Пошук Finami"])
        let search = app.textFields["qa.search.field"]
        visible(search); XCTAssertTrue(search.isHittable, "Search must be visible without a swipe")
        tabButton("Ще").tap()
        visible(app.navigationBars["Ще"]); visible(link)
    }
    private func assertInstallmentImage(fixtureID: String, screenshot: String, expected: [String] = ["30000.00", "15000.00", "2500.00"]) {
        let scan = app.buttons["qa.home.scan"]
        visible(scan); XCTAssertTrue(scan.isHittable, "Home scan button must not be covered by navigation")
        scan.tap(); visible(app.navigationBars["Finami Scan"])
        let fixture = app.buttons[fixtureID]
        for _ in 0..<8 { if fixture.exists && fixture.isHittable { break }; app.swipeUp() }
        visible(fixture); XCTAssertTrue(fixture.isHittable); fixture.tap()
        // The result action is pinned outside the lazy List, so successful OCR
        // does not depend on the list's current scroll position.
        let review = app.descendants(matching: .any).matching(identifier: "qa.scan.open.single").firstMatch
        let failed = app.descendants(matching: .any).matching(identifier: "qa.scan.failed").firstMatch
        let deadline = ProcessInfo.processInfo.systemUptime + 60
        while ProcessInfo.processInfo.systemUptime < deadline {
            if (review.exists && review.isHittable) || failed.exists { break }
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
        let all = app.descendants(matching: .any).matching(identifier: "qa.upcoming.all.all").firstMatch
        for _ in 0..<10 { if all.exists && all.isHittable { break }; app.swipeUp() }
        visible(all); all.tap(); visible(app.navigationBars["Усі платежі"])
        let sixth = app.buttons["qa.upcoming.row.qa-upcoming-6"]
        for _ in 0..<8 { if sixth.exists && sixth.isHittable { break }; app.swipeUp() }
        visible(sixth); sixth.swipeLeft()
        let remove = app.buttons["Видалити"]; visible(remove); remove.tap()
        let confirm = app.buttons["Видалити в архів"]; visible(confirm); confirm.tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: sixth)], timeout: 8), .completed)
        visible(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Усього: 5")).firstMatch)
        capture("upcoming-all-and-archive")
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
        visible(app.staticTexts["QA Inbox Shop"])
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
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: event)], timeout: 15) == .completed)
        capture("operations-inbox-resolved")
    }
    func testInboxSavedCategoryCanBeSelectedAndPersisted() {
        tabButton("Операції").tap()
        let inbox = app.descendants(matching: .any).matching(identifier: "qa.operations.inbox").firstMatch
        for _ in 0..<8 { if inbox.exists && inbox.isHittable { break }; app.swipeUp() }
        visible(inbox); awaitValue(inbox, "1"); inbox.tap()
        visible(app.navigationBars["Вхідні операції"])
        let saved = app.buttons["qa.review.operation.qa-saved-inbox-category"]
        visible(saved); saved.tap()
        let category = app.descendants(matching: .any).matching(identifier: "qa.editor.category").firstMatch
        revealEditorControl(category); awaitValue(category, "Без категорії"); category.tap()
        visible(app.navigationBars["Категорія"])
        visible(app.textFields["qa.editor.category.search"])
        app.buttons["qa.editor.category.cancel"].tap()
        revealEditorControl(category); awaitValue(category, "Без категорії"); category.tap()
        let taxi = app.buttons["qa.editor.category.option.🚕 Таксі"]
        revealSelectionOption(taxi, title: "Категорія", identifier: "qa.editor.category"); taxi.tap()
        revealEditorControl(category); awaitValue(category, "Транспорт / 🚕 Таксі")
        let save = app.navigationBars["Операція"].buttons["Зберегти"]
        visible(save); XCTAssertTrue(save.isEnabled); save.tap()
        visible(app.navigationBars["Вхідні операції"])
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: saved)], timeout: 15), .completed)
        // Relaunch without resetting the fixture. The exact operation must still exist and have the selected category.
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Операції")); tabButton("Операції").tap()
        let record = app.buttons["qa.operations.record.qa-saved-inbox-category"]
        for _ in 0..<12 { if record.exists && record.isHittable { break }; app.swipeUp() }
        visible(record); record.tap()
        revealEditorControl(category); awaitValue(category, "Транспорт / 🚕 Таксі")
        capture("inbox-saved-category-persisted")
    }
    func testHomeReviewOpensMatchingOperations() {
        let open = app.descendants(matching: .any).matching(identifier: "qa.dashboard.review.open").firstMatch
        visible(open); XCTAssertEqual(open.value as? String, "3"); open.tap()
        visible(app.navigationBars["Уточнення операцій"])
        let credit = app.buttons["qa.review.operation.qa-review-in"]
        let debit = app.buttons["qa.review.operation.qa-review-out"]
        visible(credit); visible(debit)
        XCTAssertFalse(app.buttons["qa.review.operation.qa-reviewed"].exists)
        visible(app.buttons["qa.review.operation.qa-review-previous"])
        credit.tap(); visible(app.navigationBars["Операція"])
        capture("home-review-editor")
    }
    func testImportHubOpensAndShowsReview() {
        tabButton("Ще").tap()
        let hub = app.descendants(matching: .any).matching(identifier: "qa.smart.hub").firstMatch
        for _ in 0..<12 { if hub.exists && hub.isHittable { break }; app.swipeUp() }
        visible(hub); hub.tap()
        visible(app.navigationBars["Імпорт та експорт"])
        visible(app.staticTexts["Скриншоти розстрочок"])
        capture("import-hub")
    }
    func testExportAndRulesScreensOpen() {
        tabButton("Ще").tap()
        let hub = app.descendants(matching:.any).matching(identifier:"qa.smart.hub").firstMatch
        for _ in 0..<12 { if hub.exists && hub.isHittable { break }; app.swipeUp() }
        visible(hub);hub.tap();visible(app.navigationBars["Імпорт та експорт"])
        let export = app.staticTexts["PDF, Excel, CSV, календар"].firstMatch
        for _ in 0..<10 { if export.exists && export.isHittable { break }; app.swipeUp() }
        visible(export);export.tap();visible(app.navigationBars["Експорт звітів"])
        visible(app.staticTexts["Показувати суми"]);capture("export-privacy")
        app.navigationBars.buttons.firstMatch.tap()
        let rules=app.staticTexts["Правила категоризації"].firstMatch
        for _ in 0..<10 { if rules.exists && rules.isHittable { break }; app.swipeUp() }
        visible(rules);rules.tap();visible(app.navigationBars["Правила категорій"])
        let install=app.buttons["Додати погоджений набір категорій і правил"]
        visible(install);install.tap();capture("category-rules")
    }
    func testDiagnosticsRunsLocalParser() {
        tabButton("Ще").tap()
        let diagnostics = app.descendants(matching: .any).matching(identifier: "qa.smart.diagnostics").firstMatch
        for _ in 0..<12 { if diagnostics.exists && diagnostics.isHittable { break }; app.swipeUp() }
        visible(diagnostics); diagnostics.tap()
        visible(app.navigationBars["Діагностика"])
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
    func testAccountReportFieldsIndependentAndPersist() {
        visible(tabButton("Звіти")); tabButton("Звіти").tap()
        func openSettings(_ account: String) {
            let button = app.buttons["qa.report.account.settings." + account]
            for _ in 0..<16 { if button.exists && button.isHittable { break }; app.swipeUp() }
            visible(button); button.tap()
        }
        openSettings("qa-pumb")
        let compact = app.buttons["qa.report.fields.compact"]
        visible(compact); compact.tap()
        let income = app.buttons["qa.report.fields.toggle.income"]
        visible(income); awaitValue(income, "Увімкнено")
        income.tap(); awaitValue(income, "Вимкнено")
        income.tap(); awaitValue(income, "Увімкнено")
        income.tap(); awaitValue(income, "Вимкнено")
        app.navigationBars.buttons["Готово"].tap()
        let expense = app.descendants(matching: .any).matching(identifier: "qa.report.account.row.qa-pumb.expense").firstMatch
        visible(expense)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "qa.report.account.row.qa-pumb.income").firstMatch.exists)
        capture("compact-account-report")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Звіти")); tabButton("Звіти").tap(); openSettings("qa-pumb")
        visible(income); awaitValue(income, "Вимкнено")
        app.navigationBars.buttons["Готово"].tap()
        openSettings("qa-otp"); visible(income); awaitValue(income, "Увімкнено")
        app.navigationBars.buttons["Готово"].tap()
    }

    func testInstallmentCollapsePersists() {
        func openInstallments() {
            tabButton("Ще").tap()
            let installment = app.staticTexts["Розстрочка"]
            for _ in 0..<12 { if installment.exists && installment.isHittable { break }; app.swipeUp() }
            visible(installment); installment.tap()
        }
        openInstallments()
        let toggle = app.buttons["qa.installment.collapse.qa-loan"]
        visible(toggle); XCTAssertEqual(toggle.label, "Згорнути розстрочку")
        toggle.tap(); XCTAssertEqual(toggle.label, "Розгорнути розстрочку")
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        openInstallments(); visible(toggle); XCTAssertEqual(toggle.label, "Розгорнути розстрочку")
        toggle.tap(); XCTAssertEqual(toggle.label, "Згорнути розстрочку")
    }
    func testInstallmentPaidFromSelectedAccount() {
        let more = tabButton("Ще"); visible(more); more.tap()
        let installment = app.staticTexts["Розстрочка"]
        for _ in 0..<12 { if installment.exists && installment.isHittable {break};app.swipeUp() }
        visible(installment); installment.tap()
        let loan = app.staticTexts["QA installment"]; visible(loan);loan.tap()
        let pay = app.buttons["qa.payment.pay"];visible(pay);pay.tap()
        visible(app.navigationBars["Записати оплату"])
        let account = app.descendants(matching:.any).matching(identifier:"qa.payment.account").firstMatch
        visible(account);account.tap();let card=app.buttons["QA Card"];visible(card);card.tap()
        let mode = app.descendants(matching:.any).matching(identifier:"qa.payment.mode").firstMatch
        visible(mode);mode.tap();let new=app.buttons["Створити списання"];visible(new);new.tap()
        let confirm=app.buttons["qa.payment.confirm"]
        revealControl(confirm, title: "Записати оплату", scrollID: "qa.payment.scroll", collection: true)
        visible(confirm);XCTAssertTrue(confirm.isEnabled);confirm.tap()
        visible(app.navigationBars["Розстрочка"])
        capture("payment-saved")
        app.terminate();app.launchArguments=["--finami-qa"];app.launch()
        let operations=tabButton("Операції");visible(operations);operations.tap()
        visible(app.staticTexts["QA installment"]);capture("payment-operation-persisted")
    }
    func testExistingOperationLinksToInstallment() {
        let tab = tabButton("Операції"); visible(tab); tab.tap()
        let debit = app.staticTexts["QA existing debit"]; visible(debit); debit.tap()
        let picker = app.descendants(matching: .any).matching(identifier: "qa.operation.payment").firstMatch
        for _ in 0..<8 { if picker.exists && picker.isHittable { break }; app.swipeUp() }
        visible(picker); picker.tap()
        let loan = app.buttons["qa.operation.payment.option.qa-loan"]
        revealSelectionOption(loan, title: "Розстрочка, кредит або підписка", identifier: "qa.operation.payment"); loan.tap()
        let save = app.navigationBars.buttons["Зберегти"]; visible(save); XCTAssertTrue(save.isEnabled); save.tap()
        visible(debit); XCTAssertEqual(app.staticTexts.matching(identifier: "QA existing debit").count, 1)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tab); tab.tap(); visible(debit); debit.tap()
        let linked = app.descendants(matching: .any).matching(identifier: "qa.operation.linked").firstMatch
        for _ in 0..<8 { if linked.exists && linked.isHittable { break }; app.swipeUp() }
        visible(linked); capture("operation-linked-persisted")
    }
    func testGlobalSearchOpensReconciliation() {
        tabButton("Ще").tap()
        let link = app.descendants(matching:.any).matching(identifier:"qa.search.open").firstMatch
        visible(link); link.tap()
        visible(app.navigationBars["Пошук Finami"])
        let field = app.textFields["qa.search.field"]
        visible(field); XCTAssertTrue(field.isHittable); field.tap(); field.typeText("balance")
        let result = app.descendants(matching:.any).matching(identifier:"qa.search.reconcile").firstMatch
        visible(result); result.tap()
        visible(app.navigationBars["Звірити баланс"])
        capture("search-reconciliation")
    }
    func testHiddenSubscriptionFromSearch() {
        tabButton("Ще").tap()
        let link = app.descendants(matching:.any).matching(identifier:"qa.search.open").firstMatch
        visible(link); link.tap()
        let field = app.textFields["qa.search.field"]
        visible(field); field.tap(); field.typeText("QA Private Subscription")
        let row = app.buttons["qa.search.payment.qa-private-subscription"]
        visible(row); row.tap()
        visible(app.navigationBars["Деталі платежу"])
        let amount = app.staticTexts["qa.payment.amount"]
        visible(amount); XCTAssertEqual(amount.label, "••••")
        let history = app.staticTexts["qa.payment.history.amount.qa-private-history"]
        for _ in 0..<10 { if history.exists && history.isHittable { break }; app.swipeUp() }
        visible(history); XCTAssertEqual(history.label, "••••")
        capture("hidden-subscription-details")
    }
    func testCategoryIconAndNamePersist() {
        tabButton("Ще").tap()
        let categories = app.descendants(matching:.any).matching(identifier:"qa.quick.categories").firstMatch
        visible(categories); categories.tap()
        let add = app.buttons["qa.category.add"]; visible(add); add.tap()
        let name = app.textFields["Іконка та назва"]; visible(name); name.tap(); name.typeText("QA Fitness")
        let icons = app.descendants(matching:.any).matching(identifier:"qa.category.icons").firstMatch
        visible(icons); icons.tap(); visible(app.navigationBars["Іконки категорій"])
        let search = app.searchFields.firstMatch; visible(search); search.tap(); search.typeText("sport")
        let icon = app.buttons["💪"]
        for _ in 0..<8 { if icon.exists && icon.isHittable { break }; app.swipeUp() }
        visible(icon); icon.tap(); visible(app.buttons["Зберегти"]); app.buttons["Зберегти"].tap()
        let category = app.staticTexts["💪 QA Fitness"]
        revealControl(category, title: "Категорії", scrollID: "qa.categories.scroll", collection: true, showsDock: true, requiresHit: false)
        visible(category)
        app.terminate(); app.launchArguments = ["--finami-qa"]; app.launch()
        visible(tabButton("Ще")); tabButton("Ще").tap(); visible(categories); categories.tap()
        revealControl(category, title: "Категорії", scrollID: "qa.categories.scroll", collection: true, showsDock: true, requiresHit: false)
        visible(category); capture("category-persisted")
    }
    func testBalanceReconciliationPersists() {
        func openCreditReconciliation() {
            tabButton("Ще").tap()
            let quick = app.descendants(matching: .any).matching(identifier: "qa.quick.reconcile").firstMatch
            for _ in 0..<8 { if quick.exists && quick.isHittable { break }; app.swipeDown() }
            visible(quick); quick.tap(); visible(app.navigationBars["Звірка залишків"])
            let manual = app.buttons["qa.reconcile.manual"]; visible(manual); manual.tap(); visible(app.navigationBars["Звірити баланс"])
            let picker = app.descendants(matching: .any).matching(identifier: "qa.reconcile.account").firstMatch
            visible(picker); picker.tap()
            let card = app.buttons["QA Credit Card"]; visible(card); card.tap()
        }
        func assertBalanceField(_ id: String, _ amount: Double, file: StaticString = #filePath, line: UInt = #line) {
            let field = app.descendants(matching: .any).matching(identifier: id).firstMatch
            for _ in 0..<8 { if field.exists { break }; app.swipeUp() }
            visible(field, file: file, line: line)
            let expected = amount.formatted(.currency(code: "UAH").locale(Locale(identifier: "uk_UA")))
            awaitValue(field, expected, file: file, line: line)
        }
        openCreditReconciliation()
        let used = app.textFields["Використано кредиту, UAH"]
        for _ in 0..<8 { if used.exists && used.isHittable { break }; app.swipeUp() }
        visible(used); used.tap(); used.typeText("250")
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
        // Keep the original integration check as well: the persisted grid must
        // expose the same value without changing the saved account mode or layout.
        tabButton("Рахунки").tap()
        visible(app.navigationBars["Рахунки"])
        let credit = app.descendants(matching: .any).matching(identifier: "qa.account.compact.qa-design-credit").firstMatch
        for _ in 0..<10 { if credit.exists && credit.isHittable { break }; app.swipeUp() }
        visible(credit); XCTAssertTrue(credit.isHittable)
        let expected = (750.0).formatted(.currency(code: "UAH").locale(Locale(identifier: "uk_UA")))
        XCTAssertEqual(credit.value as? String, expected, "Account card must display the reloaded available credit")
        capture("reconciled-credit-card-persisted")
    }
    func testLaunchPerformance() {
        app.terminate();app.launchArguments=["--finami-qa"]
        measure(metrics:[XCTApplicationLaunchMetric()]) { app.launch() }
    }

    func testRecurringSuggestionCreatesSubscription() {
        let more = tabButton("Ще"); visible(more); more.tap()
        let open = app.descendants(matching:.any).matching(identifier:"qa.recurring.open").firstMatch
        visible(open); open.tap()
        let suggestions = app.descendants(matching: .any).matching(identifier: "qa.recurring.suggestions").firstMatch
        visible(suggestions); suggestions.tap()
        visible(app.staticTexts["QA Streaming"])
        let accept = app.buttons["qa.recurring.accept"]; visible(accept); accept.tap()
        let add = app.alerts.buttons["Додати"]; visible(add); add.tap()
        visible(app.staticTexts["qa.recurring.empty"]); capture("recurring-suggestion-accepted")
    }
    func testPaymentCalendarOpensAndChangesMonth() {
        tabButton("Ще").tap()
        let open = app.descendants(matching:.any).matching(identifier:"qa.calendar.open").firstMatch
        for _ in 0..<12 { if open.exists && open.isHittable { break }; app.swipeUp() }
        visible(open); open.tap()
        visible(app.navigationBars["Календар платежів"])
        let next = app.buttons["Наступний місяць"]; visible(next); next.tap()
        let prev = app.buttons["Попередній місяць"]; visible(prev); prev.tap()
        capture("calendar-month")
    }

}
