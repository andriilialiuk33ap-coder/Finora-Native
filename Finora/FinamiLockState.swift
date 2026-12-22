/// What the lock does with the open screens. They stay below the lock, so an entry that is not saved yet is not lost when
/// the person looks at another app. Without a cover above the sheets they are removed instead: amounts must never be seen.
struct FinamiLockState: Equatable {
    private var unlocked = false
    private var kept = false
    private var asks = false

    func locked(enabled: Bool) -> Bool { enabled && !unlocked }
    /// false: only the lock is built, nothing below it.
    func keepsScreens(enabled: Bool) -> Bool { !enabled || unlocked || kept }

    mutating func opened() { unlocked = true; kept = false; asks = false }
    mutating func disabled() { self = FinamiLockState() }
    /// The app went to the background. covered: the lock is above every sheet of this window.
    mutating func left(enabled: Bool, covered: Bool) {
        guard enabled else { return }
        kept = covered && (unlocked || kept)
        unlocked = false
        asks = kept
    }
    /// Face ID opens by itself once after a return. Its own window also makes the app active again, so a refusal waits for the button.
    mutating func asksOnReturn(enabled: Bool) -> Bool {
        defer { asks = false }
        return enabled && !unlocked && asks
    }
}
