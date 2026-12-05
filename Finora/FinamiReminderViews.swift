import SwiftUI
import UserNotifications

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
            let trigger = UNCalendarNotificationTrigger(dateMatching: extra.date, repeats: extra.repeats)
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
        return UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents(fields, from: r.date), repeats: r.recurrence != .once)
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
        if reminderSync.release(saved: saved) { reminderSync.start() }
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
        reminderSync.start(first)
    }
}
struct ReminderList: View {
    @EnvironmentObject var s: Store
    var body: some View {
        FinamiList {
            ForEach((s.db.reminders ?? []).sorted{$0.date < $1.date}) { r in
                NavigationLink { ReminderEditor(.saved(r)) } label: { VStack(alignment: .leading) { IzanamiLabel(title: r.title, icon: r.enabled ? "bell.fill" : "bell.slash", color: .red); Text(r.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "uk_UA"))) + " · " + r.recurrence.rawValue).font(.caption).foregroundStyle(.secondary) } }
            }.onDelete { offsets in let sorted = (s.db.reminders ?? []).sorted{$0.date < $1.date}; s.perform(.removeReminders(offsets.map{sorted[$0]})) }
            NavigationLink { ReminderEditor(.new(PersonalReminder(date: Date().addingTimeInterval(3600)))) } label: { Label("Нове нагадування", systemImage: "plus.circle.fill") }.accessibilityIdentifier("qa.reminders.add")
            if (s.db.reminders ?? []).contains(where: { finamiReminderNotifies($0, now: Date()) }) {
                Button { s.activateReminders() } label: { Label("Встановити сповіщення на цьому iPhone", systemImage: "bell.badge") }.accessibilityIdentifier("qa.reminders.activate")
            }
            Text("Нагадування локальні. Після відновлення бази на іншому iPhone натисни кнопку вище або збережи потрібні нагадування повторно. Якщо сповіщення працюють і на старому пристрої, вони надходитимуть на обидва.").font(.caption)
        }.finamiPage().navigationTitle("Нагадування")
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
            TextField("Назва", text: $r.title)
            Toggle("Увімкнено", isOn: $r.enabled)
            DatePicker("Дата та час", selection: $r.date, displayedComponents: [.date,.hourAndMinute])
            Picker("Повторення", selection: $r.recurrence) { ForEach(ReminderRepeat.allCases, id: \.self){Text($0.rawValue).tag($0)} }
            if r.recurrence != .once { Text("Повторення починається з найближчого відповідного дня й часу; для конкретної майбутньої дати обери «Один раз».").font(.caption) }
            Toggle("Приховувати деталі", isOn: $r.hideDetails)
            Button("Зберегти нагадування", action: save).disabled(r.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }.disabled(busy).finamiPage().navigationTitle("Нагадування")
            .finamiEditor(r, saving: busy, pushed: true) { dismiss() }
    }
}
