import Foundation

// Store only passes data to Cash Flow and saves its scenario. The calculation is in FinamiCashBase and FinamiCashPlan.
@MainActor extension Store {
    /// Everything one calculation needs. The database is only copied here, so the rest can run outside the main thread.
    func cashWork(_ settings: ForecastPreferences, now: Date = Date()) -> FinamiCashWork {
        let calendar = Calendar.current, rate = currentRate, schedule = settings.includeSchedule != false
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: max(1, min(365, settings.days)), to: today) ?? today.addingTimeInterval(86_400)
        let start: FinamiCashWork.Start
        if let base = knownCashBase(schedule: schedule, now: now) { start = .base(base) }
        else {
            let regular = upcomingPayments.map { payment in
                FinamiCashRegular(id: payment.id, name: payment.name, date: payment.date, amount: payment.recurringAmount ?? payment.amount, currency: payment.currency,
                                  component: payment.component, step: payment.step, day: payment.agreedDay, purpose: cashPurpose(payment))
            }
            start = .source(FinamiCashSource(accounts: db.accounts, operations: db.operations, ledger: ledgerCopy,
                                             linked: Set((db.paidRecords ?? []).compactMap(\.operationID)),
                                             regular: regular, rate: rate, schedule: schedule, now: now))
        }
        guard schedule, let due = duePayments(before: end) else { return FinamiCashWork(start: start, due: schedule ? nil : [], settings: settings) }
        let links = (db.paidRecords ?? []).compactMap { record in record.operationID.map { ($0, record.paymentID) } }
        let contracts = FinamiCashContracts(typed: db.obligations.map { (id: $0.id, identity: FinamiContractIdentity(bank: $0.creditBank, suffix: $0.creditContractSuffix)) },
                                            payments: Dictionary(links, uniquingKeysWith: { first, _ in first }), operations: db.operations)
        // One name for all dates of a payment.
        var names: [String: String] = [:]
        let items = due.map { item -> FinamiCashDue in
            let payment = item.payment, occurrence = item.occurrence
            let name = names[payment.id] ?? finamiCashName(finamiMerchantKey(payment.name))
            names[payment.id] = name
            let record = FinamiCashRecord(id: occurrence.id, date: occurrence.date, amount: occurrence.amount, currency: payment.currency,
                                          name: name, purpose: cashPurpose(payment))
            return FinamiCashDue(record: record, title: payment.name.isEmpty ? payment.kind : payment.name,
                                 value: finamiCashValue(occurrence.amount, payment.currency, rate: rate), payment: payment.id)
        }
        return FinamiCashWork(start: start, due: items, settings: settings, contracts: contracts)
    }
    /// A subscription is a purchase and a loan payment is not. Other regular payments can be either.
    private func cashPurpose(_ payment: FinamiPayment) -> FinamiCashRecord.Purpose {
        if payment.subscription { return .purchase }
        return [ObligationKind.installment.title, ObligationKind.owe.title].contains(payment.kind) ? .repayment : .either
    }
    /// The only way to show a forecast. Nothing is calculated for hidden amounts. nil: the task was cancelled, the data
    /// changed or the amounts were hidden in the meantime, so there is nothing to show.
    func calculateCash(_ settings: ForecastPreferences, trial: FinamiCashTrial? = nil) async -> FinamiCashAnswer? {
        guard !Task.isCancelled, !aggregatesMasked else { return nil }
        let revision = financialRevision, now = Date()
        let known = knownCashPlan(settings, now: now)
        let work = known == nil ? cashWork(settings, now: now) : nil
        let task = Task.detached(priority: .userInitiated) { () -> (FinamiCashWork.Result?, FinamiCashAnswer)? in
            let result = work?.run(isCancelled: { Task.isCancelled })
            guard let plan = known ?? result?.plan, !Task.isCancelled else { return nil }
            return (result, FinamiCashAnswer(plan: plan, trial: trial.flatMap { finamiCashTrial(plan, $0) }))
        }
        // A detached task does not stop with its screen by itself.
        let done = await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        guard let done, !Task.isCancelled, revision == financialRevision, !aggregatesMasked else { return nil }
        if let result = done.0 { rememberCash(result, settings: settings, revision: revision, now: now) }
        return done.1
    }

    var expectedIncomes: [FinamiExpectedIncome] { finamiExpectedIncomes(db.forecast) }
    /// The saved fields of the Cash Flow screen without the incomes.
    var savedScenario: ForecastPreferences { finamiCashScenario(db.forecast) }
    // These three are the only changes of the scenario. Each of them first checks that the screen still shows the saved data.
    /// original: the scenario as it was when the screen was opened. The incomes stay as they are now.
    func saveScenario(_ scenario: ForecastPreferences, original: ForecastPreferences) -> Bool {
        guard savedScenario == original else {
            error = "Сценарій змінився. Вийди з Грошовий потік і відкрий його знову."
            return false
        }
        return change { $0.forecast = finamiCashScenario(scenario, incomesOf: $0.forecast) }
    }
    /// Clearing also removes the incomes, so they must be the same as on the screen too.
    func clearScenario(original: ForecastPreferences, incomes: [FinamiExpectedIncome]) -> Bool {
        guard finamiCanClearScenario(db.forecast, original: original, incomes: incomes) else {
            error = "Сценарій або доходи змінилися, тому нічого не видалено. Вийди з Грошовий потік і відкрий його знову."
            return false
        }
        return change { $0.forecast = nil }
    }
    /// The person says that this operation is not the expected income, so the income is expected again.
    func separateIncome(_ key: String) {
        guard !(db.forecast?.otherIncomes ?? []).contains(key) else { return }
        change { d in
            var forecast = d.forecast ?? ForecastPreferences()
            forecast.otherIncomes = finamiIncomeAnswers(forecast.otherIncomes ?? [], adding: key)
            d.forecast = forecast
        }
    }
    /// Incomes are records of their own, so they are saved at once, apart from the other fields of the scenario.
    func saveIncome(_ value: FinamiExpectedIncome?, id: String, original: FinamiExpectedIncome?) -> Bool {
        switch finamiChangedIncomes(expectedIncomes, id: id, original: original, value: value) {
        case .stale: error = "Дохід змінився. Закрий редактор і відкрий дохід знову."; return false
        case .full: error = "Можна додати не більше 100 доходів."; return false
        case .saved(let list):
            return change { d in
                var forecast = d.forecast ?? ForecastPreferences()
                forecast.incomes = list
                // The single income of older builds is now in the list.
                if forecast.incomeDate != nil { forecast.expected = 0; forecast.incomeDate = nil }
                d.forecast = forecast
            }
        }
    }
}
