#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Rules for the source itself.
if grep -rn 'backgroundCommitInProgress' Finora --include='*.swift' | grep -v '^Finora/FinamiStore.swift:'; then
  echo "FAIL: only Store reserves the database"; exit 1
fi
test "$(grep -c 'finishCaptureBatch(batch, in: dir, saved:' Finora/AutomationView.swift)" = 2
# Handled earlier and just saved.
test "$(grep -c 'removeCaptured(e, in: dir, warnings: &warnings)' Finora/AutomationView.swift)" = 2
echo "PASS: one reservation, and accepted events leave the queue in one place"

# The real saving code of Store and the real disk code. Only the models, the check of a database, the notification and
# the background time of iOS are replaced.
cat > "$tmp/Store.swift" <<'SWIFT'
import Foundation
struct Database: Codable, Equatable {
    var operations = [Int]()
    var accounts = [1]
    var obligations = [Int]()
    var scanImages: [String: Data]? = nil
    var scanFileHashes: [String: String]? = nil
    var appearanceRevision: String? = nil
    var preferences = "base"
    var reminders: [Bool]? = nil
}
func finamiReminderNotifies(_ on: Bool, now: Date) -> Bool { on }
struct Rejected: LocalizedError { var errorDescription: String? { "rejected" } }
/// The real commands are tested in check-build118.sh. Here only their turn matters.
struct FinamiCommand {
    let run: @Sendable (inout Database) throws -> Void
    func apply(to d: inout Database) throws { try run(&d) }
}
/// How long a check takes, whether it rejects the database, and whether the next one has to wait.
final class Checks: @unchecked Sendable {
    static let shared = Checks()
    private let lock = NSLock()
    private var delay = 0.0, rejects = false, reached = false
    private var gate: DispatchSemaphore?
    /// Stops only the next check until the returned action. The order of two saves must not depend on how long a pause
    /// takes: on a busy computer, a pause of 0.1 s can be longer than a check of 0.2 s.
    func holdNext() -> () -> Void {
        let gate = DispatchSemaphore(value: 0)
        lock.lock(); defer { lock.unlock() }
        self.gate = gate
        reached = false
        return { gate.signal() }
    }
    var isHeld: Bool {
        lock.lock(); defer { lock.unlock() }
        return reached
    }
    func set(delay: Double = 0, rejects: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        self.delay = delay
        self.rejects = rejects
    }
    func run() throws {
        lock.lock()
        let delay = self.delay, rejects = self.rejects, gate = self.gate
        self.gate = nil
        if gate != nil { reached = true }
        lock.unlock()
        gate?.wait()
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        if rejects { throw Rejected() }
    }
}
enum FinamiMutationPreparation {
    struct Encoded { let database: Database; let data: Data; let captured: Int }
    // In this test, captured operations start at 1000.
    static func prepare(before: Database, candidate: Database) throws -> (Database, Int) {
        (candidate, candidate.operations.filter { $0 >= 1_000 && !before.operations.contains($0) }.count)
    }
    static func encoded(before: Database, candidate: Database) throws -> Encoded {
        try Checks.shared.run()
        let (database, captured) = try prepare(before: before, candidate: candidate)
        return Encoded(database: database, data: try JSONEncoder().encode(database), captured: captured)
    }
}
@MainActor enum FinamiSavedNotification {
    static var posted = 0
    static func post(count: Int) { posted += count }
}
@MainActor final class FinamiSaveTime {
    static var open = 0, started = 0
    private var ended = false
    init() { Self.open += 1; Self.started += 1 }
    func end() {
        guard !ended else { return }
        ended = true
        Self.open -= 1
    }
}
@MainActor final class Store {
    var db = Database() { didSet { mutationVersion &+= 1 } }
    var error: String?
    var ready = true
    var mutationVersion: UInt64 = 0
    var backgroundCommitInProgress = false
    var writeBusyMessage = "busy"
    /// Every write must hold the reminders first and release them afterwards.
    var reminderSteps: [String] = []
    /// Runs once when a write begins: the database is reserved, and its file is not replaced yet.
    var onWrite: (@MainActor () -> Void)?
    func holdReminders(for candidate: Database, restored: Bool) {
        reminderSteps.append(restored ? "hold restored" : "hold")
        let action = onWrite
        onWrite = nil
        action?()
    }
    func releaseReminders(saved: Bool) { reminderSteps.append(saved ? "saved" : "refused") }
    func launch() { checkUnfinishedSaves() }
    var waitingSaves = 0
    var loading = false, offerReminderActivation = false
    func restore(_ data: Data) { restoreDatabase(data, localSnapshot: false) }
    nonisolated static func restorable(_ data: Data, localSnapshot: Bool, recovery: Bool, file: URL, appearance: URL) throws -> Database {
        try Checks.shared.run()
        return try JSONDecoder().decode(Database.self, from: data)
    }
    let url: URL
    var appearanceURL: URL { url.deletingLastPathComponent().appendingPathComponent("FinamiAppearance.json") }
    init(_ url: URL) { self.url = url }
SWIFT
{
  sed -n '/^  @discardableResult func change(forceSnapshot/,/^  }/p' Finora/FinamiStore.swift
  sed -n '/^  \/\/ BEGIN_BACKGROUND_SAVING/,/^  \/\/ END_BACKGROUND_SAVING/p' Finora/FinamiStore.swift
  sed -n '/^  private func prepareChange(/,/^  }/p' Finora/FinamiStore.swift
  sed -n '/^  private func commitInBackground(/,/^  private func write(/p' Finora/FinamiStore.swift | sed '$d'
  sed -n '/^  private func restoreDatabase(/,/^  }/p' Finora/FinamiStore.swift
  sed -n '/^  private func write(_ copy: Database/,/^  func totals(/p' Finora/FinamiStore.swift | sed '$d'
  echo '}'
  sed -n '/^private enum FinamiRestoreFailure/,/^}/p' Finora/FinamiStore.swift
} >> "$tmp/Store.swift"
cat > "$tmp/Harness.swift" <<'SWIFT'
import Foundation
extension FinamiLocalList {
    var items: [String] { (try? read()) ?? ["unreadable"] }
    func put(_ items: [String]) { try! write(items) }
}
/// details: only for a failure, so the log says what was wrong.
func check(_ condition: Bool, _ label: String, _ details: @autoclosure () -> String = "") {
    guard condition else {
        let text = details()
        Swift.print("FAIL: " + label + (text.isEmpty ? "" : " | " + text))
        exit(1)
    }
    Swift.print("PASS: " + label)
}
/// Another process holds the database file. Returns the action that lets it go. The file is free when the action ends, so
/// the next save never depends on how soon the other thread continues.
func holdFile(_ url: URL) -> () -> Void {
    let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), free = DispatchSemaphore(value: 0)
    Thread.detachNewThread {
        _ = try? FinamiDiskWriteGate.withLock(file: url) { () -> Void in
            entered.signal()
            release.wait()
        }
        free.signal()
    }
    entered.wait()
    return {
        release.signal()
        free.wait()
    }
}
@main struct Harness {
    @MainActor static func main() async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let store = Store(root.appendingPathComponent("Finora.json"))
        func disk() -> [Int] { (try? JSONDecoder().decode(Database.self, from: Data(contentsOf: store.url)))?.operations ?? [] }
        func wait(_ condition: () -> Bool) async {
            for _ in 0..<500 where !condition() { try? await Task.sleep(nanoseconds: 10_000_000) }
        }
        func pause() async { try? await Task.sleep(nanoseconds: 100_000_000) }
        check(store.change { $0.operations = [1] } && disk() == [1], "an ordinary change still works")

        // A save of a person.
        Checks.shared.set(delay: 0.4)
        var results: [Bool] = [], value = 2
        let started = store.startSaving({ $0.operations.append(value) }, completion: { results.append($0) })
        value = 99
        check(started && store.db.operations == [1] && disk() == [1] && results.isEmpty, "nothing looks saved before it is on the disk")
        let older = store.db
        check(!store.change { $0 = older } && store.error == "busy", "a prepared copy of older data is refused, not applied later")
        check(!store.change { $0.operations.append(50) }, "any other change is refused")
        check(!store.startSaving({ $0.operations.append(51) }, completion: { _ in results.append(false) }), "a second save does not start")
        let second = await store.changeInBackground(forceSnapshot: false) { $0.operations.append(52) }
        check(!second, "also from another background action")
        let early = await store.saveAutomatically(older, expectedVersion: store.mutationVersion)
        check(early == .postponed, "an automatic save waits")
        await wait { !results.isEmpty }
        check(results == [true] && store.db.operations == [1, 2] && disk() == [1, 2], "the saved data is what the button had, and completion is called once")
        check(!store.backgroundCommitInProgress && FinamiSaveTime.open == 0 && store.change { $0.operations.append(3) } && disk() == [1, 2, 3], "then everything is free again")

        // Failures.
        store.error = nil
        Checks.shared.set(rejects: true)
        results = []
        check(store.startSaving({ $0.operations.append(60) }, completion: { results.append($0) }), "a save that will be rejected starts")
        await wait { !results.isEmpty }
        check(results == [false] && store.error == "rejected" && store.db.operations == [1, 2, 3] && disk() == [1, 2, 3] && !store.backgroundCommitInProgress, "a rejected save changes nothing")
        Checks.shared.set()
        let letGo = holdFile(store.url)
        let blocked = await store.changeInBackground(forceSnapshot: false) { $0.operations.append(61) }
        check(!blocked && store.db.operations == [1, 2, 3] && !store.backgroundCommitInProgress, "a failed write changes nothing in memory")
        var staged = store.db
        staged.operations.append(1_000)
        let copy = staged
        let refused = await store.saveAutomatically(copy, expectedVersion: store.mutationVersion)
        check(refused == .failed && store.db.operations == [1, 2, 3], "also for an automatic save")
        letGo()
        await pause()
        check(disk() == [1, 2, 3] && FinamiSaveTime.open == 0, "the file is unchanged")

        // The screen that started a save is closed.
        Checks.shared.set(delay: 0.3)
        let closing = Task { @MainActor in await store.changeInBackground(forceSnapshot: false) { $0.operations.append(4) } }
        await pause()
        closing.cancel()
        let finished = await closing.value
        check(finished && disk() == [1, 2, 3, 4] && store.db.operations == disk(), "a confirmed save finishes after its screen is closed")

        // Automatic saves.
        func automatic(_ operation: Int) -> Task<Store.AutomaticSave, Never> {
            var draft = store.db
            draft.operations.append(operation)
            let candidate = draft, version = store.mutationVersion
            return Task { @MainActor in await store.saveAutomatically(candidate, expectedVersion: version) }
        }
        /// The automatic save has started and stays at the preparation of its copy until release.
        func held(_ operation: Int) async -> (save: Task<Store.AutomaticSave, Never>, release: () -> Void) {
            let release = Checks.shared.holdNext()
            let save = automatic(operation)
            await wait { Checks.shared.isHeld }
            check(Checks.shared.isHeld, "the copy with \(operation) is being prepared")
            return (save, release)
        }
        store.error = nil
        let first = await held(1_001)
        check(store.change { $0.operations.append(5) } && store.error == nil, "a person can save while an automatic copy is being prepared")
        first.release()
        var outcome = await first.save.value
        check(outcome == .postponed && store.error == nil && disk() == [1, 2, 3, 4, 5], "the person wins, and the old copy is dropped without a message", "\(outcome) \(disk())")
        outcome = await automatic(1_001).value
        check(outcome == .saved && disk() == [1, 2, 3, 4, 5, 1_001] && store.db.operations == disk() && FinamiSavedNotification.posted == 1, "the next attempt keeps both changes")
        let reserved = await held(1_002)
        results = []
        check(store.startSaving({ $0.operations.append(6) }, completion: { results.append($0) }), "a background save of a person starts as well")
        reserved.release()
        outcome = await reserved.save.value
        await wait { !results.isEmpty }
        check(outcome == .postponed && results == [true] && disk() == [1, 2, 3, 4, 5, 1_001, 6], "and it wins too", "\(outcome) \(results) \(disk())")
        let cancelled = await held(1_003)
        cancelled.save.cancel()
        cancelled.release()
        outcome = await cancelled.save.value
        check(outcome == .postponed && !disk().contains(1_003), "a cancelled automatic save writes nothing", "\(outcome) \(disk())")
        outcome = await store.saveAutomatically(store.db, expectedVersion: store.mutationVersion &- 1)
        check(outcome == .postponed, "data read before another change is never saved")
        Checks.shared.set(delay: 0.3, rejects: true)
        let old = await held(1_004)
        check(store.change { $0.operations.append(7) }, "another change during a check that will fail")
        old.release()
        outcome = await old.save.value
        check(outcome == .postponed && store.error == nil, "a rejected copy of older data shows no error", "\(outcome) \(store.error ?? "no error")")
        outcome = await automatic(1_005).value
        check(outcome == .failed && store.error == "rejected" && !disk().contains(1_005), "a rejected copy of current data does")
        Checks.shared.set()
        store.ready = false
        outcome = await automatic(1_006).value
        let locked = store.startSaving({ $0.operations.append(8) }, completion: { _ in })
        check(outcome == .postponed && !locked && !disk().contains(8), "a blocked database is never written")
        store.ready = true
        check(store.db.operations == disk() && !store.backgroundCommitInProgress && FinamiSaveTime.open == 0 && FinamiSaveTime.started > 8, "memory and disk are equal, and all the time from iOS is returned")

        // Build 118: only typed commands wait. Each one sees the newest data when its turn comes.
        let marks = FinamiLocalList(file: root.appendingPathComponent("FinamiUnfinishedSaves.json"))
        check(marks.items.isEmpty, "finished and rejected saves leave no mark")
        func append(_ value: Int, after last: Int? = nil) -> FinamiCommand {
            FinamiCommand { d in
                if let last, d.operations.last != last { throw Rejected() }
                d.operations.append(value)
            }
        }
        /// What the next launch finds if the process ends now.
        func relaunch() throws -> Store {
            let copy = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try manager.createDirectory(at: copy, withIntermediateDirectories: true)
            defer { try? manager.removeItem(at: copy) }
            for name in ["Finora.json", "FinamiUnfinishedSaves.json"] where manager.fileExists(atPath: root.appendingPathComponent(name).path) {
                try manager.copyItem(at: root.appendingPathComponent(name), to: copy.appendingPathComponent(name))
            }
            let left = FinamiLocalList(file: copy.appendingPathComponent("FinamiUnfinishedSaves.json"))
            func start() throws -> Store {
                let next = Store(copy.appendingPathComponent("Finora.json"))
                next.db = try JSONDecoder().decode(Database.self, from: Data(contentsOf: next.url))
                next.launch()
                return next
            }
            let background = try start()
            let kept = left.items
            check(background.error == nil, "a launch in the background shows nothing")
            let next = try start()
            check(left.items == kept, "and keeps the marks for the next launch")
            next.reportUnfinishedSaves()
            let text = next.error
            next.reportUnfinishedSaves()
            check(left.items.isEmpty && next.error == text, "the message comes only once")
            return next
        }
        _ = store.change { $0.operations = [1] }
        Checks.shared.set(delay: 0.3)
        store.error = nil
        var order: [String] = []
        check(store.startSaving({ $0.operations.append(2) }, completion: { saved in
            // The database is free here, although two commands are waiting.
            order.append("save \(saved) \(store.change { $0.operations.append(3) })")
        }), "a save starts")
        check(store.perform(append(4, after: 3), completion: { order.append("first \($0) \(store.db.operations)") }), "a command waits during a save")
        check(store.perform(append(5, after: 4), completion: { order.append("second \($0)") }) && store.error == nil, "so does the next one, without a message")
        let stale = store.db
        check(!store.change { $0 = stale } && store.error == "busy", "an old copy still never waits")
        check(store.db.operations == [1] && disk() == [1] && order.isEmpty, "a waiting command does not look saved")
        let busy = await store.saveAutomatically(store.db, expectedVersion: store.mutationVersion)
        check(busy == .postponed, "an automatic save gives way to them")
        check(marks.items.count == 3, "every change that a person has started has a mark")
        let ended = try relaunch()
        check(ended.error?.contains("3") == true && ended.db.operations == [1], "the next launch says that three changes are missing, and the old data is complete")
        await wait { order.count == 3 }
        check(order == ["save true true", "first true [1, 2, 3, 4]", "second true"], "each result comes before the next command, and commands see the newest data: \(order)")
        check(disk() == [1, 2, 3, 4, 5] && store.db.operations == disk() && marks.items.isEmpty, "nothing is lost, and no mark remains")
        let clean = try relaunch()
        check(clean.error == nil, "a launch after finished saves shows nothing")
        // The file was replaced, but the process ended before its mark was removed.
        marks.put([store.db.appearanceRevision ?? ""])
        let written = try relaunch()
        check(written.error == nil, "a written change is not reported as missing")
        marks.put([])

        // Failures of a command, and commands after an automatic save.
        store.error = nil
        order = []
        check(store.perform(append(6, after: 99), completion: { order.append("conflict \($0)") }) && store.perform(append(6, after: 5), completion: { order.append("next \($0)") }), "two commands, the first one is old")
        await wait { order.count == 2 }
        check(order == ["conflict false", "next true"] && store.error == "rejected" && disk() == [1, 2, 3, 4, 5, 6], "an old command is refused with a message, and the next one continues")
        Checks.shared.set()
        let release = holdFile(store.url)
        order = []
        check(store.perform(append(7), completion: { order.append("blocked \($0)") }), "a command starts while the file is held")
        await wait { order.count == 1 }
        release()
        await pause()
        check(order == ["blocked false"] && store.db.operations == [1, 2, 3, 4, 5, 6] && disk() == store.db.operations && marks.items.isEmpty, "a failed write changes nothing and leaves no mark")
        Checks.shared.set()
        order = []
        let capture = await held(1_010)
        check(store.perform(append(8), completion: { order.append("person \($0)") }), "a command starts while an automatic copy is being prepared")
        capture.release()
        outcome = await capture.save.value
        await wait { order.count == 1 }
        check(outcome == .postponed && order == ["person true"] && disk() == [1, 2, 3, 4, 5, 6, 8], "the person wins again", "\(outcome) \(order) \(disk())")
        // The other correct order: the file is already being replaced, so the command waits, and both changes are kept.
        order = []
        var joined = false, behind = 0
        store.onWrite = {
            joined = store.perform(append(9), completion: { order.append("person \($0)") })
            behind = store.waitingSaves
        }
        outcome = await automatic(1_011).value
        check(joined && behind == 1 && outcome == .saved, "a command waits while an automatic copy is being written", "\(joined) \(behind) \(outcome)")
        await wait { order.count == 1 }
        check(order == ["person true"] && disk() == [1, 2, 3, 4, 5, 6, 8, 1_011, 9] && store.db.operations == disk(), "then both changes are saved", "\(order) \(disk())")
        order = []
        let many = (20..<40).map { $0 }
        for value in many { check(store.perform(append(value), completion: { order.append("\(value) \($0)") }), "command \(value)") }
        await wait { order.count == many.count }
        check(order == many.map { "\($0) true" } && Array(disk().suffix(many.count)) == many, "twenty commands keep the order of their buttons")
        // The queue has a limit. Nothing that was accepted is lost.
        Checks.shared.set(delay: 0.5)
        order = []
        store.error = nil
        check(store.startSaving({ $0.operations.append(99) }, completion: { _ in order.append("first") }), "a save before a long queue")
        let full = Array(100..<(100 + Store.waitingLimit))
        let accepted = full.filter { value in store.perform(append(value), completion: { order.append("\(value) \($0)") }) }
        check(accepted == full && store.waitingSaves == full.count && store.error == nil, "the whole queue is accepted and counted")
        check(!store.perform(append(999), completion: { _ in order.append("refused") }) && store.error != nil, "one more command is refused with a message")
        check(marks.items.count == full.count + 1, "and has no mark")
        Checks.shared.set()
        for _ in 0..<6 where order.count <= full.count { await wait { order.count > full.count } }
        check(order == ["first"] + full.map { "\($0) true" } && Array(disk().suffix(full.count)) == full, "the queue keeps its order up to the end")
        check(store.waitingSaves == 0 && marks.items.isEmpty, "then it is empty")
        // A damaged list of marks: the next launch does not say that everything is fine.
        try Data("broken".utf8).write(to: marks.file)
        let unknown = Store(store.url)
        unknown.db = store.db
        unknown.launch()
        check(unknown.error == nil && unknown.saveMarksDamaged, "a launch in the background only notices the damage")
        let shown = Store(store.url)
        shown.db = store.db
        shown.launch()
        shown.reportUnfinishedSaves()
        check(shown.error?.contains("невідомо") == true, "the next launch says that the last change is unknown")
        let calm = Store(store.url)
        calm.db = store.db
        calm.launch()
        calm.reportUnfinishedSaves()
        check(calm.error == nil && marks.items.isEmpty, "only once")
        store.ready = false
        check(!store.perform(append(90), completion: { _ in }) && marks.items.isEmpty, "a blocked database accepts no command")
        store.ready = true
        let steps = store.reminderSteps
        let pairs = stride(from: 0, to: steps.count, by: 2).allSatisfy { steps[$0] == "hold" && $0 + 1 < steps.count && ["saved", "refused"].contains(steps[$0 + 1]) }
        check(pairs && steps.contains("saved") && steps.contains("refused"), "every write holds the reminders first and then releases them")
        check(store.db.operations == disk() && !store.backgroundCommitInProgress && FinamiSaveTime.open == 0, "everything is free again, and all the time from iOS is returned")

        do {
            // A copy replaces the database outside the main thread (review 25.12, No. 4).
            let old = store.db.operations
            let copy = try JSONEncoder().encode(Database(operations: [70, 71], reminders: [true]))
            let open = Checks.shared.holdNext()
            store.reminderSteps = []
            store.restore(copy)
            await wait { Checks.shared.isHeld }
            check(Checks.shared.isHeld && store.db.operations == old && disk() == old, "the old data stays until the copy is checked and written")
            check(!store.change { $0.operations = [] } && store.error == "busy", "nothing can be changed while a copy is being restored")
            store.restore(try JSONEncoder().encode(Database(operations: [72])))
            open()
            await wait { !store.backgroundCommitInProgress }
            check(store.db.operations == [70, 71] && disk() == [70, 71] && store.error == nil, "the first copy is restored, a second tap changes nothing")
            check(store.reminderSteps == ["hold restored", "saved"] && store.offerReminderActivation, "its notifications wait for an answer")
            Checks.shared.set(rejects: true)
            store.restore(copy)
            await wait { !store.backgroundCommitInProgress }
            Checks.shared.set()
            check(store.db.operations == [70, 71] && disk() == [70, 71] && store.error?.contains("rejected") == true, "a refused copy changes nothing and says why")
            store.ready = false
            store.restore(try JSONEncoder().encode(Database(operations: [73])))
            await wait { !store.backgroundCommitInProgress }
            check(store.ready && store.db.operations == [73] && disk() == [73], "a copy also brings back a blocked database")
            check(marks.items.isEmpty && FinamiSaveTime.open == 0 && store.change { $0.operations.append(74) } && disk() == [73, 74], "after that everything works as before")
        }
    }
}
SWIFT
swiftc -swift-version 5 Finora/FinamiLocalList.swift Finora/FinamiScanFiles.swift Finora/FinamiScanStorage.swift Finora/FinamiSnapshotPolicy.swift Tests/StorageTestSupport.swift "$tmp/Store.swift" "$tmp/Harness.swift" -o "$tmp/saving"
"$tmp/saving"
