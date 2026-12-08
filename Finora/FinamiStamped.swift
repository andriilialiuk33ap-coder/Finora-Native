import Foundation

/// A value remembered together with the revisions of the data it was built from.
///
/// Reading it for other revisions rebuilds it, so a cached result can never outlive the data
/// behind it, and a new cache needs no reset line anywhere: it only has to name its revisions.
/// The stamp is a list of revision counters (and, where a value depends on the date, a day key).
struct FinamiStamped<Value> {
    private var stamp: [UInt64]?
    private var stored: Value?

    init() {}

    /// The stored value when it was built for the same stamp, otherwise a new one from `build`.
    /// `build` must not read this same cache.
    mutating func value(for stamp: [UInt64], build: () -> Value) -> Value {
        if self.stamp == stamp, let stored { return stored }
        let fresh = build()
        self.stamp = stamp
        stored = fresh
        return fresh
    }

    /// Mutable access for caches that keep several entries. A different stamp starts again from `fresh`.
    /// `body` must not read this same cache.
    mutating func update<Result>(for stamp: [UInt64], fresh: () -> Value, _ body: (inout Value) -> Result) -> Result {
        if self.stamp != stamp || stored == nil {
            stored = fresh()
            self.stamp = stamp
        }
        return body(&stored!)
    }
}

extension Date {
    /// A stamp component that changes with the calendar day of this date.
    func finamiDayStamp(_ calendar: Calendar = .current) -> UInt64 {
        UInt64(bitPattern: Int64(calendar.startOfDay(for: self).timeIntervalSinceReferenceDate.rounded()))
    }
}
