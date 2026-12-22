import SwiftUI
import UserNotifications
import UIKit

@MainActor enum ReminderScheduler {
    private static func requestIDs(_ request: String) -> [String] {
        [request] + shortMonthIDs(request)
    }
    private static func shortMonthIDs(_ request: String) -> [String] {
        (1...12).map { request + ".month\($0)" } + (0..<februaries).map { request + ".february\($0)" }
    }
    private static func content(_ r: PersonalReminder) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Finami · Нагадування"
        content.body = r.hideDetails ? "Відкрий застосунок, щоб переглянути платіж." : r.title
        content.sound = .default
        return content
    }
    // Replaces requests with the same identifier first and removes only what is no longer needed,
    // including the yearly 28 February of Build 108.
    private static func addShortMonths(_ r: PersonalReminder) async throws {
        let center = UNUserNotificationCenter.current()
        let wanted = shortMonths(r)
        for extra in wanted {
            let trigger = UNCalendarNotificationTrigger(dateMatching: finamiNotificationTime(extra.date), repeats: extra.repeats)
            try await center.add(UNNotificationRequest(identifier: r.requestID + extra.suffix, content: content(r), trigger: trigger))
        }
        let kept = Set(wanted.map { r.requestID + $0.suffix })
        center.removePendingNotificationRequests(withIdentifiers: shortMonthIDs(r.requestID).filter { !kept.contains($0) })
    }
    /// Keeps the next Februaries scheduled and upgrades reminders saved by older builds. Runs once per launch,
    /// never asks for permission and never schedules a reminder that is not already active on this iPhone. It runs inside
    /// FinamiReminderSync, so a reminder that changes in the meantime is set again after it.
    static func refreshShortMonths(_ reminders: [PersonalReminder]) async {
        let affected = reminders.filter { $0.enabled && !shortMonths($0).isEmpty }
        guard !affected.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        let active = Set(await center.pendingNotificationRequests().map(\.identifier))
        for reminder in affected where active.contains(reminder.requestID) { try? await addShortMonths(reminder) }
    }
    private static func cancel(_ id: String) {
        let ids = requestIDs(PersonalReminder.requestID(id))
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }
    struct ShortMonth: Equatable {
        let suffix: String
        let date: DateComponents
        let repeats: Bool
    }
    static let februaries = 3
    /// iOS skips a month without the chosen day, so every shorter month needs a reminder on its last day.
    /// April, June, September and November repeat every year. February changes its length, so its dates are added
    /// for exact years: one reminder on the 28th or 29th, and none where the main reminder already fires.
    static func shortMonths(_ r: PersonalReminder, now: Date = Date(), calendar: Calendar = .current) -> [ShortMonth] {
        let chosen = calendar.dateComponents([.month, .day, .hour, .minute], from: r.date)
        guard let day = chosen.day, day > 28, r.recurrence == .monthly || (r.recurrence == .yearly && chosen.month == 2) else { return [] }
        var result: [ShortMonth] = []
        if r.recurrence == .monthly && day == 31 {
            for month in [4, 6, 9, 11] {
                result.append(.init(suffix: ".month\(month)", date: DateComponents(month: month, day: 30, hour: chosen.hour, minute: chosen.minute), repeats: true))
            }
        }
        let year = calendar.component(.year, from: now)
        var slot = 0
        for candidate in year...(year + 12) where slot < februaries {
            guard let first = calendar.date(from: DateComponents(year: candidate, month: 2, day: 1)),
                  let last = calendar.range(of: .day, in: .month, for: first)?.count, last < day else { continue }
            let date = DateComponents(year: candidate, month: 2, day: last, hour: chosen.hour, minute: chosen.minute)
            guard let moment = calendar.date(from: date), moment > now else { continue }
            result.append(.init(suffix: ".february\(slot)", date: date, repeats: false))
            slot += 1
        }
        return result
    }
    private static func trigger(_ r: PersonalReminder) -> UNCalendarNotificationTrigger {
        let fields: Set<Calendar.Component>
        switch r.recurrence { case .once: fields = [.year,.month,.day,.hour,.minute]; case .daily: fields = [.hour,.minute]; case .weekly: fields = [.weekday,.hour,.minute]; case .monthly: fields = [.day,.hour,.minute]; case .yearly: fields = [.month,.day,.hour,.minute] }
        // A calendar recurrence starts at its next matching occurrence, not necessarily at the selected future date.
        return UNCalendarNotificationTrigger(dateMatching: finamiNotificationTime(Calendar.current.dateComponents(fields, from: r.date)), repeats: r.recurrence != .once)
    }
    /// The same calendar triggers as the actual scheduler, including short months.
    static func nextDate(_ reminder: PersonalReminder, now: Date = Date()) -> Date? {
        guard finamiReminderNotifies(reminder, now: now) else { return nil }
        let main = trigger(reminder).nextTriggerDate()
        let extra = shortMonths(reminder, now: now).compactMap {
            UNCalendarNotificationTrigger(dateMatching: finamiNotificationTime($0.date), repeats: $0.repeats).nextTriggerDate()
        }
        return ([main].compactMap { $0 } + extra).filter { $0 > now }.min()
    }
    private static func allow(asking: Bool) async throws {
        let center = UNUserNotificationCenter.current()
        if asking {
            guard try await center.requestAuthorization(options: [.alert,.sound,.badge]) else { throw ReminderFailure.denied }
        } else {
            let status = await center.notificationSettings().authorizationStatus
            guard status == .authorized || status == .provisional || status == .ephemeral else { throw ReminderFailure.denied }
        }
    }
    /// Before saving, while the reminder can still be corrected. It may ask for permission and changes no notifications.
    static func check(_ r: PersonalReminder) async throws {
        guard r.enabled else { return }
        try await allow(asking: true)
        guard finamiReminderNotifies(r, now: Date()), trigger(r).nextTriggerDate() != nil else { throw ReminderFailure.past }
    }
    /// All notifications of the reminder or none of them. After an error, the added part would still come, although the
    /// app says that the reminder was not set.
    private static func set(_ r: PersonalReminder) async throws {
        let center = UNUserNotificationCenter.current()
        do {
            let main = trigger(r)
            guard main.nextTriggerDate() != nil else { throw ReminderFailure.past }
            // What has already come was sent before this change.
            center.removeDeliveredNotifications(withIdentifiers: requestIDs(r.requestID))
            try await center.add(UNNotificationRequest(identifier: r.requestID, content: content(r), trigger: main))
            try await addShortMonths(r)
        } catch {
            cancel(r.id)
            throw error
        }
    }
    /// Only for FinamiReminderSync. A screen saves the reminder, and the notifications follow by themselves.
    static var access: FinamiReminderCenter {
        FinamiReminderCenter(allow: { try await allow(asking: $0) }, set: { try await set($0) }, clear: { cancel($0) },
                             shown: { Set(await UNUserNotificationCenter.current().pendingNotificationRequests().compactMap { finamiReminderID(request: $0.identifier) }) })
    }
    /// R1 (2026-12-09): one notification in a minute, to check that this iPhone shows Finami notifications. It is not a
    /// reminder: it is never saved and its identifier is not a reminder's, so FinamiReminderSync never touches it.
    static func sendTest() async throws {
        try await allow(asking: true)
        let content = UNMutableNotificationContent()
        content.title = "Finami · Перевірка сповіщень"
        content.body = "Сповіщення працюють. Так само прийдуть і нагадування."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "finami-test-notification", content: content, trigger: trigger))
    }
    enum ReminderFailure: LocalizedError { case denied,past; var errorDescription: String? { self == .denied ? "Дозволь сповіщення Finami в налаштуваннях iPhone." : "Вибери майбутню дату й час." } }
}
@MainActor extension Store {
    func makeReminderSync() -> FinamiReminderSync {
        FinamiReminderSync(
            center: ReminderScheduler.access,
            list: FinamiServiceList(file: databaseFile.deletingLastPathComponent().appendingPathComponent("FinamiReminderSync.json")),
            saved: { [weak self] in
                guard let self, self.storageHealthy, !self.loading else { return nil }
                return self.db.reminders ?? []
            },
            report: { [weak self] failure in
                self?.error = "Зміну збережено, але сповіщення нагадування ще не встановлено. " + failure.localizedDescription + " Finami спробує ще раз під час наступного відкриття."
            })
    }
    /// Before every write. A restored copy can come from another iPhone, so only reminders that were already here follow it,
    /// and it never asks for permission.
    func holdReminders(for candidate: Database, restored: Bool) {
        let before = db.reminders ?? []
        var ids = finamiChangedReminders(before, candidate.reminders ?? [])
        if restored { ids.formIntersection(before.map(\.id)) }
        reminderSync.hold(ids, byPerson: !restored)
    }
    func releaseReminders(saved: Bool) {
        if reminderSync.release(saved: saved) { trackMissingReminders(after: reminderSync.start()) }
    }
    /// R2: after a pass, counts the active reminders that still have no notification here. It reads iOS and the saved
    /// reminders only; setting notifications stays with FinamiReminderSync.
    func trackMissingReminders(after pass: Task<Void, Never>) {
        Task { @MainActor [weak self] in
            await pass.value
            guard let self, self.storageHealthy, !self.loading else { return }
            let shown = await ReminderScheduler.access.shown()
            let now = Date()
            let count = (self.db.reminders ?? []).filter { finamiReminderNotifies($0, now: now) && !shown.contains($0.id) }.count
            if count != self.remindersWithoutNotification { self.remindersWithoutNotification = count }
        }
    }
    /// 10 (2026-12-09, owner-approved): the next notification date of every reminder, computed once per database version
    /// and kept until the earliest of them passes (at most an hour, for a clock or time-zone change). Screens read it
    /// instead of computing nextDate for each row on every drawing. Only a cache: nothing is scheduled here.
    func reminderNextDates(now: Date = Date()) -> [String: Date] {
        if let known = cachedReminderDates, known.version == reminderDatesVersion, now < known.until, now >= known.made { return known.dates }
        var dates: [String: Date] = [:]
        for reminder in db.reminders ?? [] {
            if let next = ReminderScheduler.nextDate(reminder, now: now) { dates[reminder.id] = next }
        }
        let hour = now.addingTimeInterval(3600)
        cachedReminderDates = (reminderDatesVersion, now, min(dates.values.min() ?? hour, hour), dates)
        return dates
    }
    /// Only a button calls it. Nothing else schedules the reminders of a copy from another iPhone.
    func activateReminders() {
        let now = Date()
        reminderSync.request(Set((db.reminders ?? []).filter { finamiReminderNotifies($0, now: now) }.map(\.id)))
        synchronizeReminders()
    }
    /// After the launch and each return to the app. It shows nothing and never asks for permission.
    func synchronizeReminders(_ first: (@MainActor () async -> Void)? = nil) {
        guard storageHealthy, !loading else { return }
        trackMissingReminders(after: reminderSync.start(first))
    }
}
struct ReminderList: View {
    @EnvironmentObject var s: Store
    @Environment(\.scenePhase) private var scenePhase
    @State private var authorization: UNAuthorizationStatus?
    @State private var scheduled: Set<String> = []
    @State private var reminderToDelete: PersonalReminder?
    @State private var confirmDelete = false
    @State private var calendarMode = false
    @State private var calendarDay = Date()
    @State private var showInactive = false
    @State private var testStatus: String?
    @State private var settingMissing = false
    private var records: [PersonalReminder] { s.db.reminders ?? [] }
    private var notificationsAllowed: Bool { authorization == .authorized || authorization == .provisional || authorization == .ephemeral }
    /// R2: active reminders that iOS does not have, as the last check of this screen found.
    private var missing: [PersonalReminder] { notificationsAllowed ? active.filter { !scheduled.contains($0.id) } : [] }
    private func sendTest() async {
        do {
            try await ReminderScheduler.sendTest()
            testStatus = "Тестове сповіщення прийде приблизно за хвилину. Можна закрити Finami."
        } catch { testStatus = error.localizedDescription }
        await refreshStatus()
    }
    private func setMissing() {
        guard !settingMissing else { return }
        settingMissing = true
        s.activateReminders()
        Task { @MainActor in
            // Waits for the pass that activateReminders started, then reads iOS again.
            await s.reminderSync.start().value
            await refreshStatus()
            settingMissing = false
        }
    }
    private var active: [PersonalReminder] {
        let now = Date()
        let enabled: [PersonalReminder] = records.filter { finamiReminderNotifies($0, now: now) }
        // 10: the next occurrences come from the Store's cache, once per database version.
        let nextDates = s.reminderNextDates(now: now)
        var dated: [(reminder: PersonalReminder, next: Date)] = []
        for reminder in enabled {
            let next: Date = nextDates[reminder.id] ?? Date.distantFuture
            dated.append((reminder: reminder, next: next))
        }
        dated.sort { lhs, rhs in
            if lhs.next == rhs.next {
                return lhs.reminder.id < rhs.reminder.id
            }
            return lhs.next < rhs.next
        }
        return dated.map { $0.reminder }
    }
    private var inactive: [PersonalReminder] {
        let now = Date()
        return records.filter { !finamiReminderNotifies($0, now: now) }.sorted { $0.date > $1.date }
    }
    private func refreshStatus() async {
        let center = UNUserNotificationCenter.current()
        authorization = await center.notificationSettings().authorizationStatus
        scheduled = Set(await center.pendingNotificationRequests().compactMap { finamiReminderID(request: $0.identifier) })
    }
    private func reminderRow(_ r: PersonalReminder) -> some View {
        NavigationLink { ReminderEditor(.saved(r)) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: r.enabled ? "bell.fill" : "bell.slash").foregroundStyle(r.enabled ? Color.accentColor : Color.secondary).frame(width: 28, height: 32)
                VStack(alignment: .leading, spacing: 5) {
                    Text(r.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text((s.reminderNextDates()[r.id] ?? r.date).formatted(FinamiDateText.dayTime))
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(r.recurrence.rawValue + (r.hideDetails ? " · Деталі приховано у сповіщенні" : "")).font(.caption).foregroundStyle(.secondary)
                    if !r.enabled { Text("Вимкнено").font(.caption).foregroundStyle(.secondary) }
                    else if !finamiReminderNotifies(r, now: Date()) { Text("Дата минула").font(.caption).foregroundStyle(.secondary) }
                    else if authorization != nil && !scheduled.contains(r.id) { Text("Не знайдено у сповіщеннях під час останньої перевірки").font(.caption).foregroundStyle(Color.finamiWarning) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minHeight: 44, alignment: .leading)
        }.swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { reminderToDelete = r; confirmDelete = true } label: { Label("Видалити", systemImage: "trash") }
        }
    }
    var body: some View {
        FinamiList {
            FinamiScreenIntro(title: "Нагадування", detail: "Активних: \(active.count). Обери день у календарі або додай нове сповіщення.", icon: "bell.badge")
            if !missing.isEmpty {
                // R2 (2026-12-09): the reminders that are saved but would not come, with one button to set them.
                Section {
                    Label("Сповіщення не встановлено: \(missing.count)", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.finamiWarning)
                    Text("Так буває після перевстановлення Finami або відновлення копії. Нагадування збережені, але iPhone про них не знає.").font(.caption).foregroundStyle(.secondary)
                    Button { setMissing() } label: { Label(settingMissing ? "Встановлюю…" : "Встановити зараз", systemImage: "bell.badge") }
                        .disabled(settingMissing).frame(minHeight: 44).accessibilityIdentifier("qa.reminders.missing.set")
                }
            }
            Section {
                NavigationLink { ReminderEditor(.new(PersonalReminder(date: Date().addingTimeInterval(3600)))) } label: {
                    Label("Нове нагадування", systemImage: "plus.circle.fill").font(.headline).frame(minHeight: 44)
                }.accessibilityIdentifier("qa.reminders.add")
                if records.isEmpty { Text("Додай нагадування про оплату, підписку або іншу важливу подію.").font(.subheadline).foregroundStyle(.secondary) }
            }
            Section {
                Picker("Вигляд", selection: $calendarMode) { Text("Список").tag(false); Text("Календар").tag(true) }.pickerStyle(.segmented)
                if calendarMode {
                    DatePicker("Дата", selection: $calendarDay, displayedComponents: .date).datePickerStyle(.graphical).environment(\.locale, Locale(identifier: "uk_UA"))
                    NavigationLink { ReminderEditor(.new(PersonalReminder(date: max(calendarDay, Date().addingTimeInterval(3600))))) } label: { Label("Додати нагадування на дату", systemImage: "plus.circle") }
                    Text("Календар показує найближче сповіщення кожного активного нагадування.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if calendarMode {
                let nextDates = s.reminderNextDates()
                let matches = active.filter { r in nextDates[r.id].map { Calendar.current.isDate($0, inSameDayAs: calendarDay) } ?? false }
                Section("На обрану дату") {
                    if matches.isEmpty { Text("Немає найближчих сповіщень на цю дату").foregroundStyle(.secondary) }
                    ForEach(matches) { reminderRow($0) }
                }
            } else if !active.isEmpty {
                Section("Майбутні · \(active.count)") { ForEach(active) { reminderRow($0) } }
            }
            if !calendarMode && !inactive.isEmpty {
                Section {
                    DisclosureGroup("Вимкнені та минулі · \(inactive.count)", isExpanded: $showInactive) {
                        ForEach(inactive) { reminderRow($0) }
                    }.accessibilityIdentifier("qa.reminders.inactive")
                }
            }
            Section("Сповіщення iPhone") {
                if authorization == .authorized || authorization == .provisional || authorization == .ephemeral {
                    Label("Дозвіл на сповіщення є", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                if authorization == .denied {
                    Text("Сповіщення заборонено. Дозволь їх у налаштуваннях iPhone.").foregroundStyle(Color.finamiWarning)
                    Button("Відкрити налаштування") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                } else if authorization == .notDetermined { Text("Дозвіл буде запитано під час збереження активного нагадування.").font(.caption) }
                if !active.isEmpty {
                    Button { s.activateReminders() } label: { Label("Встановити сповіщення на цьому iPhone", systemImage: "bell.badge") }.accessibilityIdentifier("qa.reminders.activate")
                }
                Button("Оновити стан сповіщень") { Task { await refreshStatus() } }
                // R1 (2026-12-09): checks the whole path (permission, Focus, sound) without a reminder.
                Button { Task { await sendTest() } } label: { Label("Тестове сповіщення за 1 хвилину", systemImage: "bell.circle") }
                    .frame(minHeight: 44).accessibilityIdentifier("qa.reminders.test")
                if let testStatus { Text(testStatus).font(.caption).foregroundStyle(.secondary) }
                Text("Нагадування локальні. Після відновлення бази на іншому iPhone встанови сповіщення на ньому. Якщо вони активні й на старому пристрої, надходитимуть на обидва.").font(.caption).foregroundStyle(.secondary)
            }
        }.finamiPage().navigationTitle("Нагадування")
            .task(id: records) { await refreshStatus() }
            .onChange(of: scenePhase) { phase in if phase == .active { Task { await refreshStatus() } } }
            .refreshable { await refreshStatus() }
            .confirmationDialog("Видалити нагадування?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Видалити", role: .destructive) { if let reminderToDelete { s.perform(.removeReminders([reminderToDelete])) }; reminderToDelete = nil }
                Button("Скасувати", role: .cancel) { reminderToDelete = nil }
            }
    }
}
struct ReminderEditor: View {
    @EnvironmentObject var s: Store; @Environment(\.dismiss) var dismiss
    @State var r: PersonalReminder; @State private var busy = false
    // This editor can stay open in another tab while a payment moves or removes its reminder.
    @State private var conflicts: FinamiEditConflictGuard<PersonalReminder>
    init(_ edit: FinamiEdit<PersonalReminder>) { _conflicts = State(initialValue: FinamiEditConflictGuard(edit)); _r = State(initialValue: edit.record) }
    private func save() {
        guard !busy else { return }
        // Exactly what was on the screen when the button was pressed. The fields are disabled until the end.
        let draft = r, opened = conflicts
        busy = true
        Task { @MainActor in
            do {
                try opened.place(of: draft.id, in: s.db.reminders ?? [])
                // The question about permission can stay open for a long time, so the command checks the reminder again.
                try await ReminderScheduler.check(draft)
            } catch {
                s.error = error.localizedDescription
                busy = false
                return
            }
            let started = s.perform(.saveReminder(draft, opened)) { saved in
                busy = false
                guard saved else { return }
                // Also without a change: after a restore on another iPhone, this is how notifications are set again.
                s.reminderSync.request([draft.id])
                s.synchronizeReminders()
                dismiss()
            }
            if !started { busy = false }
        }
    }
    var body: some View {
        FinamiForm {
            Section("Нагадування") {
                TextField("Назва", text: $r.title)
                Toggle("Увімкнено", isOn: $r.enabled).accessibilityIdentifier("qa.reminders.enabled")
            }
            Section("Розклад") {
                DatePicker("Дата та час", selection: $r.date, displayedComponents: [.date,.hourAndMinute]).environment(\.locale, Locale(identifier: "uk_UA"))
                Picker("Повторення", selection: $r.recurrence) { ForEach(ReminderRepeat.allCases, id: \.self){Text($0.rawValue).tag($0)} }
                if r.enabled && !finamiReminderNotifies(r, now: Date()) { Text("Вибери майбутню дату й час або вимкни нагадування.").font(.caption).foregroundStyle(Color.finamiWarning) }
                if r.recurrence != .once { Text("Повторення починається з найближчого відповідного дня й часу; для конкретної майбутньої дати обери «Один раз».").font(.caption) }
            }
            Section("Приватність") {
                Toggle("Приховувати деталі", isOn: $r.hideDetails)
                Text("На заблокованому екрані не буде назви нагадування.").font(.caption).foregroundStyle(.secondary)
            }
            Button("Зберегти нагадування", action: save)
                .accessibilityIdentifier("qa.reminders.save")
                .disabled(r.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (r.enabled && !finamiReminderNotifies(r, now: Date())))
        }.disabled(busy).finamiPage().navigationTitle("Нагадування")
            .finamiEditor(r, saving: busy, pushed: true) { dismiss() }
    }
}
