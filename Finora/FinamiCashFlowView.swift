import SwiftUI
import Charts

extension FinamiCashAssessment.Level {
    var icon: String {
        switch self {
        case .shortage: return "exclamationmark.triangle.fill"
        case .possibleShortage, .reserve, .possibleReserve: return "exclamationmark.circle.fill"
        case .incomplete: return "questionmark.circle.fill"
        case .enough: return "checkmark.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .shortage: return .red
        case .possibleShortage, .reserve, .possibleReserve: return .finamiWarning
        case .incomplete: return .secondary
        case .enough: return .finamiPositive
        }
    }
}

/// Cash Flow: own money day by day. Nothing here creates an operation or changes a schedule.
struct FinamiPlanningView: View {
    @EnvironmentObject private var s: Store
    @State private var planned = ""
    @State private var reserve = ""
    @State private var workday = ""
    @State private var weekend = ""
    @State private var fromHistory = true
    @State private var days = 30
    @State private var includeSchedule = true
    @State private var loaded = false
    @State private var income: FinamiExpectedIncome?
    @State private var confirmClear = false
    @State private var showAll = false
    @State private var window: FinamiLookPlace?
    // "А якщо?" is never saved.
    @State private var purchase = ""
    @State private var purchaseDate = Date()
    @State private var movedPayment = ""
    @State private var movedTo = Date()
    // The saved scenario and incomes that the screen started from. Only its own changes update them.
    @State private var opened = ForecastPreferences()
    @State private var openedIncomes: [FinamiExpectedIncome] = []
    @State private var shown: Shown?
    @State private var today = Calendar.current.startOfDay(for: Date())

    /// Everything the result depends on. A new value starts a new calculation and cancels the old one.
    private struct Request: Equatable {
        // Appearance only does not change it. Privacy is checked separately.
        let revision: UInt64
        let day: Date
        // nil: nothing to calculate. The amounts are hidden or invalid, or the fields are not filled in yet.
        let settings: ForecastPreferences?
        let trial: FinamiCashTrial?
        let typed: [String]
    }
    private struct Shown {
        let request: Request
        let plan: FinamiCashPlan
        let trial: FinamiCashTrialResult?
    }
    private var request: Request {
        let trial = self.trial
        return Request(revision: s.financialRevision, day: today, settings: loaded && valid && !masked ? settings : nil,
                       trial: purchaseValid && trial.isActive ? trial : nil, typed: [planned, reserve, workday, weekend, purchase])
    }
    /// The database is only copied here, on the main thread. Everything else runs outside it and stops with this task.
    private func update(_ request: Request) async {
        guard let settings = request.settings else { shown = nil; return }
        if shown?.request == request { return }
        // Wait for the end of typing only. Other changes and new data are calculated at once.
        if let shown, shown.request.revision == request.revision, shown.request.typed != request.typed {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        // A newer request has its own task, so a result for other data is never shown.
        guard !Task.isCancelled, request.revision == s.financialRevision,
              let answer = await s.calculateCash(settings, trial: request.trial), !Task.isCancelled else { return }
        shown = Shown(request: request, plan: answer.plan, trial: answer.trial)
    }

    private var masked: Bool { s.aggregatesMasked }
    private var valid: Bool { [planned, reserve, workday, weekend].allSatisfy { $0.isEmpty || (cents($0) ?? -1) >= 0 } }
    private var purchaseValid: Bool { purchase.isEmpty || (cents(purchase) ?? -1) >= 0 }
    private var settings: ForecastPreferences {
        var value = s.db.forecast ?? ForecastPreferences()
        value.planned = cents(planned) ?? 0
        value.reserve = cents(reserve) ?? 0
        value.days = days
        value.includeSchedule = includeSchedule
        value.spendingFromHistory = fromHistory
        value.daily = cents(workday) ?? 0
        value.weekend = weekend.isEmpty ? nil : cents(weekend)
        return value
    }
    private var trial: FinamiCashTrial {
        FinamiCashTrial(purchase: cents(purchase) ?? 0, purchaseDate: purchaseDate, payment: movedPayment, movedTo: movedTo)
    }
    private func cash(_ value: Int64) -> String { s.aggregateMoney(value) }
    private func day(_ date: Date) -> String { date.formatted(.finamiDate.day().month(.wide).locale(Locale(identifier: "uk_UA"))) }

    private func load() {
        guard !loaded else { return }
        loaded = true
        opened = s.savedScenario
        openedIncomes = s.expectedIncomes
        guard let saved = s.db.forecast else { return }
        planned = saved.planned == 0 ? "" : amountText(saved.planned)
        reserve = saved.reserve == 0 ? "" : amountText(saved.reserve)
        workday = (saved.daily ?? 0) == 0 ? "" : amountText(saved.daily ?? 0)
        weekend = saved.weekend.map { amountText($0) } ?? ""
        fromHistory = saved.spendingFromHistory ?? (saved.daily == nil)
        days = max(1, min(365, saved.days))
        includeSchedule = saved.includeSchedule ?? true
    }
    private func clear() {
        guard s.clearScenario(original: opened, incomes: openedIncomes) else { return }
        opened = s.savedScenario
        openedIncomes = s.expectedIncomes
        planned = ""; reserve = ""; workday = ""; weekend = ""
        fromHistory = true; days = 30; includeSchedule = true
    }
    private func save() {
        if s.saveScenario(settings, original: opened) { opened = s.savedScenario }
    }
    /// Repeats only this change. A change made elsewhere must still stop "Очистити".
    private func incomeSaved(_ id: String, _ value: FinamiExpectedIncome?) {
        let original = openedIncomes.first { $0.id == id }
        if case .saved(let list) = finamiChangedIncomes(openedIncomes, id: id, original: original, value: value) { openedIncomes = list }
    }

    var body: some View {
        let current = request
        // The previous result keeps its place, dimmed and marked as old, until the new one is ready. Hidden or invalid
        // amounts remove it at once.
        let result = current.settings == nil ? nil : shown
        let updating = current.settings != nil && result?.request != current
        let snapshot = result?.plan.snapshot
        FinamiForm {
            FinamiScreenIntro(title: "Прогноз залишку", detail: "Власні кошти, майбутні надходження та витрати. Доступний кредит не є доходом.", icon: "chart.line.uptrend.xyaxis")
            resultSection(result?.plan, updating: updating)
            periodSection
            incomeSection
            spendingSection(snapshot)
            paymentsSection(result?.plan, updating: updating)
            trialSection(result?.plan, after: result?.trial, updating: updating)
            stepsSection(snapshot, updating: updating)
            linksSection
        }
        .accessibilityIdentifier("qa.cash.scroll")
        .finamiPage().navigationTitle("Грошовий потік").finamiLookWindow($window)
        // The number pad has no key of its own to close it.
        .scrollDismissesKeyboard(.immediately)
        .onAppear(perform: load)
        .task(id: current) { await update(current) }
        .finamiDay($today)
        .sheet(item: $income) { item in
            FinamiIncomeEditor(income: item, original: s.expectedIncomes.first { $0.id == item.id }, saved: { incomeSaved(item.id, $0) })
        }
        .confirmationDialog("Очистити сценарій?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Очистити сценарій і доходи", role: .destructive, action: clear)
            Button("Скасувати", role: .cancel) {}
        } message: { Text("Операції, рахунки та графіки платежів не зміняться.") }
    }

    // MARK: Result

    private func range(_ cautious: Int64, _ usual: Int64) -> String {
        cautious == usual ? cash(usual) : cash(cautious) + " – " + cash(usual)
    }
    private func lowest(_ flow: FinamiCashFlow) -> String {
        range(flow.cautious.lowest?.beforeIncome ?? 0, flow.usual.lowest?.beforeIncome ?? 0)
    }
    private func closing(_ flow: FinamiCashFlow) -> String { range(flow.cautious.result.closing, flow.usual.result.closing) }
    @ViewBuilder private func resultSection(_ plan: FinamiCashPlan?, updating: Bool) -> some View {
        let snapshot = plan?.snapshot
        Section {
            if masked {
                Text("Частину сум приховано. Прогноз і графік з’являться, коли всі суми будуть видимі.").font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("qa.planning.masked")
            } else if !valid {
                Text("Перевір введені суми.").foregroundStyle(Color.finamiWarning)
            } else if let plan, let snapshot, let flow = snapshot.flow, let state = plan.assessment {
                Group {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: state.level.icon).font(.title2).foregroundStyle(state.level.color).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(state.title { cash($0) }).font(.headline).fixedSize(horizontal: false, vertical: true)
                            Text(state.detail({ cash($0) }, { day($0) })).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.cash.status")
                    LabeledContent("Власні кошти на кінець сьогодні", value: cash(snapshot.opening))
                    Text("Доступний кредит не входить у прогноз. Витрати й очікувані доходи після сьогодні враховуються за датами. Резерв — поріг безпеки, а не списання.").font(.caption).foregroundStyle(.secondary)
                    LabeledContent("Найменший залишок", value: lowest(flow))
                    LabeledContent("Залишок наприкінці періоду", value: closing(flow)).accessibilityIdentifier("qa.cash.closing")
                    chart(flow, reserve: plan.reserve)
                    notes(snapshot)
                }.opacity(updating ? 0.5 : 1)
            } else if snapshot?.complete == false {
                Text("Не вдалося порахувати всі платежі або доходи. Перевір суми й дати.").foregroundStyle(Color.finamiWarning)
                NavigationLink("Знайти причину") { FinamiHealthView() }
            } else if updating || !loaded {
                Text("Рахую прогноз…").foregroundStyle(.secondary)
            } else { Text("Перевір введені суми.").foregroundStyle(Color.finamiWarning) }
        } header: {
            // The same height in both states, so the fields below never move while typing.
            Text(updating ? "Прогноз · оновлюю…" : "Прогноз")
        }
    }
    private func chart(_ flow: FinamiCashFlow, reserve: Int64) -> some View {
        Chart {
            RuleMark(y: .value("Нуль", 0.0)).foregroundStyle(Color.secondary.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1))
            if reserve > 0 {
                RuleMark(y: .value("Резерв", Double(reserve) / 100)).foregroundStyle(Color.orange).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) { Text("Резерв").font(.caption2).foregroundStyle(.secondary) }
            }
            if flow.isRange {
                ForEach(flow.cautious.result.days) { point in
                    LineMark(x: .value("Дата", point.date), y: .value("Залишок", Double(point.balance) / 100), series: .value("Лінія", "Обережний"))
                        .foregroundStyle(by: .value("Прогноз", "Обережний")).lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                }
            }
            ForEach(flow.usual.result.days) { point in
                LineMark(x: .value("Дата", point.date), y: .value("Залишок", Double(point.balance) / 100), series: .value("Лінія", "Звичайний"))
                    .foregroundStyle(by: .value("Прогноз", "Звичайний")).lineStyle(StrokeStyle(lineWidth: 2))
            }
        }
        .chartForegroundStyleScale(["Звичайний": Color.accentColor, "Обережний": Color.secondary])
        .chartLegend(flow.isRange ? .visible : .hidden)
        .frame(height: 190)
        .accessibilityLabel("Графік власних коштів. Усі зміни перелічено нижче в розділі «День за днем».")
    }
    private func note(_ text: String, warning: Bool = true) -> some View {
        Text(text).font(.caption).foregroundStyle(warning ? Color.finamiWarning : Color.secondary).fixedSize(horizontal: false, vertical: true)
    }
    private func list(_ names: [String]) -> String {
        names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " та інші (усього \(names.count))" : "")
    }
    private func matchedText(_ names: [String]) -> String {
        "Схоже, вже є в журналі: \(list(names)). Сума така сама, дата близька, а для покупки збігається назва, для кредиту — банк і договір. Звичайний прогноз рахує їх один раз, обережний — окремо. Щоб уточнити, зв’яжи оплату з платежем."
    }
    private func arrivalText(_ item: FinamiCashSnapshot.Arrival) -> String {
        let operation = s.db.operations.first { $0.id == item.operation }
        let name = operation.map { $0.note.isEmpty ? $0.displayKindTitle : $0.note } ?? "операція в журналі"
        return "«\(item.title)» на \(day(item.date)): схоже, це вже записане «\(name)»" + (operation.map { " від " + day($0.date) } ?? "") + "."
    }
    private func similarText(_ names: [String]) -> String {
        "Перевір: у журналі є операції з такою самою сумою та близькою датою, як у платежів: \(list(names)). Доказів, що це одна оплата, замало, тому обидва прогнози рахують їх окремо. Якщо це одна оплата, зв’яжи її з платежем."
    }
    private func historyText(_ value: FinamiOrdinarySpending) -> String {
        let period = value.basis == .weekdays ? "За останні 8 тижнів." : "За останні 4 тижні, будні й вихідні разом."
        let schedules = includeSchedule ? " Сюди не входять оплати, зв’язані з платежами, а також ті, у яких із графіком збігаються вся назва, сума, валюта й дата. Обережний прогноз не враховує лише зв’язані." : ""
        return "\(period) Вплив великих разових покупок обмежено. Обережний прогноз бере повне середнє разом із ними.\(schedules)"
    }
    @ViewBuilder private func notes(_ snapshot: FinamiCashSnapshot) -> some View {
        if snapshot.spending == .missing { note("Звичайні витрати не враховано: історії ще замало. Вкажи їх вручну.") }
        if snapshot.spending == .zero { note("Звичайні витрати не враховано: вказано 0 ₴ на день. Вибери «З історії» або введи суму.") }
        if snapshot.unknown > 0 { note("Не вдалося перевести в гривні залишків, платежів або записаних операцій: \(snapshot.unknown). Прогноз неповний. Перевір курс у «Ще» → «Валюти».") }
        if snapshot.overdue > 0 { note("Прострочених платежів: \(snapshot.overdue). Усі вони враховані сьогодні.") }
        if !snapshot.matched.isEmpty { note(matchedText(snapshot.matched)) }
        if !snapshot.similar.isEmpty { note(similarText(snapshot.similar)) }
        if snapshot.arrived > 0 { note("Доходів, схожих на записані в журналі: \(snapshot.arrived). Удруге їх не додано.") }
        ForEach(snapshot.arrivals) { item in
            VStack(alignment: .leading, spacing: 4) {
                Text(arrivalText(item)).font(.caption).foregroundStyle(.secondary)
                Button("Ні, це інше надходження") { s.separateIncome(item.id) }.font(.caption).buttonStyle(.borderless).frame(minHeight: 44)
                    .accessibilityLabel("Ні, це інше надходження, не «\(item.title)»").accessibilityIdentifier("qa.cash.arrived.other")
            }
        }
        if snapshot.past > 0 { note("Доходи із сьогоднішньою або минулою датою не додано: \(snapshot.past). Запиши їх у журнал, коли гроші надійдуть.") }
        note("Це оцінка, не гарантія. Кредитний ліміт не вважається грошима, а борг за карткою враховано, лише якщо він є в графіках. Якщо в один день є платіж і дохід, спершу враховано платіж. Для доларів використано поточний курс, обидві лінії спільні для всіх врахованих рахунків.", warning: false)
    }

    // MARK: Scenario

    private var periodSection: some View {
        Section("Період") {
            Picker("Період", selection: $days) {
                ForEach([7, 30, 90, 365], id: \.self) { Text("\($0) дн.").tag($0) }
                if ![7, 30, 90, 365].contains(days) { Text("\(days) дн.").tag(days) }
            }.pickerStyle(.segmented).accessibilityIdentifier("qa.cash.period")
            Stepper("Днів: \(days)", value: $days, in: 1...365)
        }
    }
    private var incomeSection: some View {
        Section("Очікувані доходи") {
            ForEach(s.expectedIncomes) { item in
                Button { income = item } label: {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name.isEmpty ? "Очікуваний дохід" : item.name)
                            Text(item.monthly ? "Щомісяця, з " + day(item.date) : "Один раз, " + day(item.date)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(s.visibleMoney(item.amount)).monospacedDigit()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityIdentifier("qa.cash.income")
            }
            Button { income = FinamiExpectedIncome(date: Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today) } label: { Label("Додати дохід", systemImage: "plus.circle") }
                .accessibilityIdentifier("qa.cash.income.add")
            note("Суму вказуй у гривнях після комісій. Це лише прогноз: операція не створюється. Дохід ураховується із завтрашнього дня.", warning: false)
        }
    }
    @ViewBuilder private func spendingSection(_ snapshot: FinamiCashSnapshot?) -> some View {
        Section("Звичайні витрати") {
            Picker("Звичайні витрати", selection: $fromHistory) {
                Text("З історії").tag(true)
                Text("Вручну").tag(false)
            }.pickerStyle(.segmented).accessibilityIdentifier("qa.cash.spending")
            if fromHistory {
                if let snapshot, case .history(let value) = snapshot.spending {
                    LabeledContent("У будній день", value: cash(value.workday))
                    LabeledContent("У вихідний день", value: cash(value.weekend))
                    note(historyText(value), warning: false)
                } else if masked {
                    note("Суми приховано, тому витрати з історії не показано.", warning: false)
                } else if snapshot?.spending == .missing { note("Потрібно понад 4 тижні витрат у журналі. Поки що вибери «Вручну».") }
            } else {
                FinamiField("У будній день, ₴", text: $workday, keyboard: .decimalPad, hidden: masked)
                FinamiField("У вихідний день, ₴ (порожньо = як у будні)", text: $weekend, keyboard: .decimalPad, hidden: masked)
            }
            note("Сьогодні враховано лише те, що ще не витрачено. Покупки кредиткою також вважаються витратою власних грошей.", warning: false)
        }
    }
    @ViewBuilder private func dailyRows(_ plan: FinamiCashPlan, updating: Bool) -> some View {
        if let daily = plan.daily {
            LabeledContent(daily.title, value: cash(daily.cautious)).fontWeight(.semibold)
                .opacity(updating ? 0.5 : 1).accessibilityElement(children: .combine).accessibilityIdentifier("qa.cash.daily.cautious")
            LabeledContent("За звичайним прогнозом", value: cash(daily.usual))
                .opacity(updating ? 0.5 : 1).accessibilityElement(children: .combine).accessibilityIdentifier("qa.cash.daily.usual")
            if !daily.isRecommended { note("Прогноз неповний, тому це не рекомендація, а найбільша можлива межа за відомими платежами й доходами.") }
            note("Головна сума — за обережним прогнозом. Обидві рахуються замість звичайних витрат і так, щоб зберегти резерв до кінця періоду. Вони різняться, лише якщо платіж, схоже, вже є в журналі.", warning: false)
        } else {
            LabeledContent("Сума на день", value: "—")
            note("Не всі суми вдалося перевести в гривні, тому навіть межу назвати не можна.")
        }
    }
    private func paymentsSection(_ plan: FinamiCashPlan?, updating: Bool) -> some View {
        let snapshot = plan?.snapshot
        let saved = valid && s.db.forecast == settings
        return Section("Платежі та резерв") {
            Toggle("Враховувати графіки платежів", isOn: $includeSchedule)
            if includeSchedule, let snapshot, snapshot.complete { LabeledContent("За графіками", value: cash(snapshot.payments)).opacity(updating ? 0.5 : 1) }
            FinamiField("Інші обов’язкові платежі, ₴", text: $planned, keyboard: .decimalPad, hidden: masked)
            FinamiField("Резерв, який не хочеться витрачати, ₴", text: $reserve, keyboard: .decimalPad, hidden: masked)
            if !masked, let plan, plan.snapshot.flow != nil { dailyRows(plan, updating: updating) }
            Button(saved ? "Сценарій збережено" : "Зберегти сценарій", action: save).disabled(!valid || saved).accessibilityIdentifier("qa.cash.save")
            Button("Очистити сценарій", role: .destructive) { confirmClear = true }.disabled(s.db.forecast == nil)
        }
    }

    // MARK: What if

    @ViewBuilder private func trialSection(_ plan: FinamiCashPlan?, after: FinamiCashTrialResult?, updating: Bool) -> some View {
        if !masked, let plan, let before = plan.snapshot.flow {
            let snapshot = plan.snapshot
            let last = Calendar.current.date(byAdding: .day, value: -1, to: snapshot.end) ?? today
            Section("А якщо?") {
                FinamiField("Покупка, ₴", text: $purchase, keyboard: .decimalPad)
                if !purchase.isEmpty { DatePicker("Дата покупки", selection: $purchaseDate, in: today...max(today, last), displayedComponents: .date) }
                if !snapshot.movable.isEmpty {
                    Picker("Перенести платіж", selection: $movedPayment) {
                        Text("Не переносити").tag("")
                        ForEach(snapshot.movable.prefix(60)) { event in Text(event.title + " · " + day(event.date)).tag(event.id) }
                        // The chosen payment can leave a shorter period.
                        if !movedPayment.isEmpty, !snapshot.movable.prefix(60).contains(where: { $0.id == movedPayment }) { Text("Поза періодом").tag(movedPayment) }
                    }.pickerStyle(.menu).accessibilityIdentifier("qa.cash.trial.payment")
                }
                if !movedPayment.isEmpty { DatePicker("Нова дата", selection: $movedTo, in: today..., displayedComponents: .date) }
                if !purchaseValid { note("Перевір суму покупки.") }
                else if trial.isActive, let after, let state = plan.assessment(of: after) { trialResult(state, before, after).opacity(updating ? 0.5 : 1) }
                else if trial.isActive { note(updating ? "Рахую…" : "Перевір суму покупки.", warning: !updating) }
                if trial.isActive || !purchase.isEmpty { Button("Скинути перевірку") { purchase = ""; purchaseDate = Date(); movedPayment = ""; movedTo = Date() } }
                note("Це лише перевірка. Вона не зберігається, не створює операцій і не змінює дату платежу.", warning: false)
            }
        }
    }
    /// The same assessment as for the forecast itself, so a simulation can never look safer or more complete than it is.
    @ViewBuilder private func trialResult(_ state: FinamiCashAssessment, _ before: FinamiCashFlow, _ after: FinamiCashTrialResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(state.title { cash($0) }).font(.subheadline.weight(.semibold)).foregroundStyle(state.level.color).fixedSize(horizontal: false, vertical: true)
            Text(state.detail({ cash($0) }, { day($0) })).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Найменший залишок: \(lowest(before)) → \(lowest(after.flow))").font(.caption)
            Text("Наприкінці періоду: \(closing(before)) → \(closing(after.flow))").font(.caption)
        }.accessibilityElement(children: .combine).accessibilityIdentifier("qa.cash.trial.result")
        if after.paymentMissing { note("Вибраного платежу вже немає в цьому прогнозі, тому його не перенесено. Вибери платіж знову.") }
        if after.outside { note("Нова дата платежу або дата покупки після кінця періоду, тому в результаті їх немає. Заплатити все одно доведеться.") }
    }

    // MARK: Day by day

    private func change(_ title: String, _ amount: Int64) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            Text((amount > 0 ? "+" : "") + cash(amount)).monospacedDigit()
        }.font(.caption).foregroundStyle(.secondary)
    }
    private func title(_ event: FinamiCashEvent) -> String {
        switch event.kind {
        case .overdue: return event.title + " · прострочено"
        case .recorded: return event.title + " · у журналі"
        case .payment, .income, .extra, .trial: return event.title
        }
    }
    private func stepRow(_ step: FinamiCashStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(day(step.date)).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text(cash(step.balance)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(step.balance < 0 ? Color.red : Color.primary)
            }
            if step.spending > 0 { change("Звичайні витрати від попереднього рядка", -step.spending) }
            ForEach(step.events) { change(title($0), $0.amount) }
            if step.beforeIncome < step.balance {
                Text("До надходження: " + cash(step.beforeIncome)).font(.caption.weight(.medium)).foregroundStyle(step.beforeIncome < 0 ? Color.red : Color.secondary)
            }
        }.padding(.vertical, 4).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func stepsSection(_ snapshot: FinamiCashSnapshot?, updating: Bool) -> some View {
        if !masked, let snapshot, let flow = snapshot.flow {
            let steps = flow.usual.steps
            Section("День за днем · звичайний прогноз") {
                LabeledContent("Початок прогнозу", value: cash(snapshot.opening)).font(.subheadline)
                ForEach(showAll ? steps : Array(steps.prefix(20))) { stepRow($0).opacity(updating ? 0.5 : 1) }
                if !showAll && steps.count > 20 { Button("Показати всі дні: \(steps.count)") { showAll = true } }
            }
        }
    }
    private var linksSection: some View {
        Section {
            NavigationLink("Майбутні платежі") { FinamiCommitmentsView() }
            NavigationLink("Календар платежів") { CalendarView() }
            Button("Бюджети й ліміти") { window = .budgets }
            Button("Рахунки й кредитні картки") { window = .accounts }
            NavigationLink("Фінансові цілі") { Obligations(kind: .goal) }
        }
    }
}

struct FinamiIncomeEditor: View {
    @EnvironmentObject private var s: Store
    @Environment(\.dismiss) private var dismiss
    @State private var income: FinamiExpectedIncome
    @State private var amount: String
    @State private var confirm = false
    // The saved income when the editor was opened, or nil for a new one. Later updates of the screen do not replace it.
    @State private var original: FinamiExpectedIncome?
    @State private var failure: String?
    // nil: the income was deleted.
    private let saved: (FinamiExpectedIncome?) -> Void
    init(income: FinamiExpectedIncome, original: FinamiExpectedIncome?, saved: @escaping (FinamiExpectedIncome?) -> Void) {
        self.saved = saved
        _income = State(initialValue: income)
        _amount = State(initialValue: income.amount == 0 ? "" : amountText(income.amount))
        _original = State(initialValue: original)
    }
    private var value: Int64? { cents(amount).flatMap { $0 > 0 ? $0 : nil } }
    private var draft: FinamiEditorDraft<FinamiExpectedIncome> { FinamiEditorDraft(value: income, fields: [amount]) }
    private func store(_ value: FinamiExpectedIncome?) {
        if s.saveIncome(value, id: income.id, original: original) {
            saved(value)
            dismiss()
        } else { failure = s.error ?? "Не вдалося зберегти. Спробуй ще раз." }
    }
    private func save() {
        guard let value else { return }
        var result = income
        result.amount = value
        result.name = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
        store(result)
    }
    var body: some View {
        NavigationStack {
            FinamiForm {
                if let failure { Text(failure).font(.subheadline).foregroundStyle(Color.finamiWarning) }
                TextField("Назва, наприклад «Аванс»", text: $income.name).accessibilityIdentifier("qa.cash.income.name")
                FinamiField("Сума після комісій, ₴", text: $amount, keyboard: .decimalPad, hidden: s.privateAmounts && original != nil)
                DatePicker("Дата", selection: $income.date, displayedComponents: .date)
                Toggle("Щомісяця", isOn: $income.monthly)
                Text("Якщо в місяці немає такого числа, прогноз бере його останній день. Це не операція, баланс рахунку не зміниться.").font(.caption).foregroundStyle(.secondary)
                if original != nil { Button("Видалити дохід", role: .destructive) { confirm = true } }
            }
            .finamiPage().navigationTitle("Очікуваний дохід").navigationBarTitleDisplayMode(.inline)
            .finamiSave(s.privateAmounts && original != nil ? "••••" : value.map { "+" + s.visibleMoney($0) } ?? "—", income.name, ready: value != nil, missing: "Введи суму", action: save)
            .finamiEditor(draft) { dismiss() }
            .confirmationDialog("Видалити дохід із прогнозу?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Видалити", role: .destructive) { store(nil) }
            }
        }
    }
}
