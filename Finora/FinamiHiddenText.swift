import Foundation

/// A saved sum in a field of an editor while amounts are hidden. It is not shown and it is not lost: an empty field is
/// «nothing typed», never zero.
enum FinamiHiddenText {
    static func conceals(hidden: Bool, typing: Bool, text: String) -> Bool { hidden && !typing && !text.isEmpty }
    static func result(typed: String, saved: String) -> String {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? saved : typed
    }
}
