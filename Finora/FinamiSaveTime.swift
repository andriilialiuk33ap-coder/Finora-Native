import UIKit

/// Asks iOS for time to finish a save after the app leaves the screen. This is a request and not a promise: iOS can refuse
/// it or end the process at any moment, and closing the app in the app switcher ends it too. Then the save does not finish,
/// and the next launch says so. The database file is replaced at once, so even without
/// this time either the whole old version or the whole new one remains.
@MainActor final class FinamiSaveTime {
    private var task = UIBackgroundTaskIdentifier.invalid
    init() {
        task = UIApplication.shared.beginBackgroundTask(withName: "Finami save") { [weak self] in
            // iOS calls it on the main thread and expects an answer before it returns.
            MainActor.assumeIsolated { self?.end() }
        }
    }
    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
