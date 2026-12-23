import Foundation

// A reminder is in two places: the database and the system notifications. They cannot change in one step, so the database
// decides and the notifications follow it. This is the only code that sets or removes notifications of a reminder after it
// was saved. It is never the other way round: a failed notification does not change the saved reminder.

/// System notifications behind closures, so every failure can be tested without iOS.
@MainActor struct FinamiReminderCenter {
    /// Throws when iOS does not allow notifications. true: it may ask for permission.
    let allow: (Bool) async throws -> Void
    /// All notifications of a reminder or, after an error, none of them.
    let set: (PersonalReminder) async throws -> Void
    /// By the identifier of the reminder, because the reminder itself may already be removed.
    let clear: (String) -> Void
    /// Identifiers of the reminders that have notifications on this iPhone now, also of removed ones.
    let shown: () async -> Set<String>
}

/// The reminder of one notification, or nil for other notifications of Finami.
func finamiReminderID(request: String) -> String? {
    let prefix = PersonalReminder.requestID("")
    guard request.hasPrefix(prefix) else { return nil }
    let id = String(request.dropFirst(prefix.count)).replacingOccurrences(of: #"\.(month|february)[0-9]+$"#, with: "", options: .regularExpression)
    return id.isEmpty ? nil : id
}

/// A disabled or past reminder has no notifications.
func finamiReminderNotifies(_ r: PersonalReminder, now: Date) -> Bool {
    r.enabled && (r.recurrence != .once || r.date > now)
}
/// The reminder that «Нагадати» opens: one that will still come, else one that is only switched off. A single reminder
/// whose time has passed is not one of them: then a new one is made.
func finamiReminderToEdit(_ reminders: [PersonalReminder], for id: String, now: Date) -> PersonalReminder? {
    let linked = reminders.filter { $0.linkedID == id && ($0.recurrence != .once || $0.date > now) }
    return linked.first { $0.enabled } ?? linked.first
}
func finamiChangedReminders(_ before: [PersonalReminder], _ after: [PersonalReminder]) -> Set<String> {
    guard before != after else { return [] }
    let old = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let new = Dictionary(after.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return Set(old.keys).union(new.keys).filter { old[$0] != new[$0] }
}

/// Keeps the reminders whose notifications may differ from the database. A reminder is on this list before its change is
/// written and leaves it only when both places match. So a failure, another change or the end of the process only delays
/// the notifications. A reminder that is not on the list is never scheduled, for example after a restore on another iPhone.
@MainActor final class FinamiReminderSync {
    private let center: FinamiReminderCenter
    private let list: FinamiServiceList
    /// The saved reminders, or nil while the database cannot be used.
    private let saved: () -> [PersonalReminder]?
    private let report: (Error) -> Void
    private let now: () -> Date
    private lazy var waiting = Set(list.items)
    private var listChecked = false
    // The change that is being written now, and what it has added to the list.
    private var held = Set<String>()
    private var added = Set<String>()
    private var heldByPerson = false
    // Changed by a person since the last attempt: it may ask for permission, and its failure is shown once.
    private var recent = Set<String>()
    private var last: Task<Void, Never>?

    init(center: FinamiReminderCenter, list: FinamiServiceList, saved: @escaping () -> [PersonalReminder]?,
         report: @escaping (Error) -> Void, now: @escaping () -> Date = { Date() }) {
        self.center = center
        self.list = list
        self.saved = saved
        self.report = report
        self.now = now
    }

    private func keepList() { list.save(waiting.sorted()) }
    var listFailed: Bool { list.writeFailed }
    var listDamaged: Bool { list.damaged }
    var waitingCount: Int { waiting.count }
    /// Nobody knows what an unreadable list had. So every reminder that has notifications here is compared with the
    /// database: changed ones are set again and removed ones are cleared. Others are never scheduled by this. Health
    /// Check names the missing ones, and a person can set them.
    private func checkDamagedList() async {
        guard list.damaged, !listChecked, saved() != nil else { return }
        listChecked = true
        let shown = await center.shown()
        waiting.formUnion(shown)
        keepList()
        if !list.writeFailed { list.forgetDamagedFile() }
    }

    /// Before a change is written. Only one change is written at a time, and release always follows.
    func hold(_ ids: Set<String>, byPerson: Bool) {
        held = ids
        heldByPerson = byPerson
        added = ids.subtracting(waiting)
        guard !added.isEmpty else { return }
        waiting.formUnion(added)
        keepList()
    }
    /// After the change was saved or refused. true: call start.
    func release(saved: Bool) -> Bool {
        let ids = held, new = added
        held = []
        added = []
        guard !ids.isEmpty else { return false }
        if saved {
            if heldByPerson { recent.formUnion(ids) }
        } else if !new.isEmpty {
            // Nothing has changed, so nothing of it has to follow.
            waiting.subtract(new)
            keepList()
        }
        return true
    }
    /// Sets the notifications again although the reminder has not changed.
    func request(_ ids: Set<String>) {
        recent.formUnion(ids)
        waiting.formUnion(ids)
        keepList()
    }

    /// Goes through the list after all earlier work has ended. first: other work with the same notifications.
    @discardableResult func start(_ first: (@MainActor () async -> Void)? = nil) -> Task<Void, Never> {
        let earlier = last
        let task = Task { @MainActor in
            await earlier?.value
            await first?()
            await checkDamagedList()
            list.retry()
            for id in waiting.subtracting(held).sorted() { await synchronize(id) }
        }
        last = task
        return task
    }
    private func synchronize(_ id: String) async {
        // The reminder can change while iOS is answering. Then the notifications are already old and are set again.
        for _ in 0..<5 {
            guard !held.contains(id), let before = saved() else { return }
            let reminder = before.first { $0.id == id }
            var failure: Error?
            if let reminder, finamiReminderNotifies(reminder, now: now()) {
                do {
                    try await center.allow(recent.contains(id))
                    try await center.set(reminder)
                } catch {
                    failure = error
                    // An old notification would show a date or a payment that is no longer saved.
                    center.clear(id)
                }
            } else {
                center.clear(id)
            }
            guard let after = saved() else { return }
            guard after.first(where: { $0.id == id }) == reminder else { continue }
            // A new change of this reminder is being written. After it, start is called again.
            guard !held.contains(id) else { return }
            let show = recent.remove(id) != nil
            if let failure {
                if show { report(failure) }
            } else {
                waiting.remove(id)
                keepList()
            }
            return
        }
        // Still on the list. The newest change has already asked for its own attempt.
    }
}
