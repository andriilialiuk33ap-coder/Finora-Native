import Foundation

/// The small card of an account in every list (І1, owner, 2026-12-23): a colour and a pattern the user chooses.
/// Display only. It is stored by name as «blue.wave»; an unknown part of a newer version falls back to the usual one.
struct FinamiCardMark: Equatable {
    enum Tint: String, CaseIterable, Identifiable {
        case auto, blue, violet, green, teal, orange, red, pink, graphite
        var id: String { rawValue }
        var title: String {
            switch self {
            case .auto: return "Колір банку"
            case .blue: return "Синій"
            case .violet: return "Фіолетовий"
            case .green: return "Зелений"
            case .teal: return "Бірюзовий"
            case .orange: return "Помаранчевий"
            case .red: return "Червоний"
            case .pink: return "Рожевий"
            case .graphite: return "Графітовий"
            }
        }
        /// The card and its pattern. nil: the colour of the bank.
        var colours: (base: UInt32, light: UInt32)? {
            switch self {
            case .auto: return nil
            case .blue: return (0x2F5FD0, 0x7FA6FF)
            case .violet: return (0x7A3FB0, 0xC59AF0)
            case .green: return (0x1F7A5A, 0x4FB58D)
            case .teal: return (0x12707F, 0x55BFCB)
            case .orange: return (0xB5571A, 0xF2A566)
            case .red: return (0xA32A35, 0xEB7C80)
            case .pink: return (0xA83A72, 0xF08FBC)
            case .graphite: return (0x3A4157, 0x8D97B3)
            }
        }
    }
    enum Pattern: String, CaseIterable, Identifiable {
        case wave, stripes, dots, rings
        var id: String { rawValue }
        var title: String {
            switch self {
            case .wave: return "Хвиля"
            case .stripes: return "Смужки"
            case .dots: return "Крапки"
            case .rings: return "Кола"
            }
        }
    }
    var tint: Tint
    var pattern: Pattern
    var stored: String { tint.rawValue + "." + pattern.rawValue }

    /// Without a choice: the colour of the bank and a pattern that depends only on the account, so it never changes by itself.
    static func resolve(stored: String?, id: String, credit: Bool) -> Self {
        let usual: [Pattern] = [.wave, .stripes, .dots]
        let own: Pattern = credit ? .rings : usual[id.utf8.reduce(0) { ($0 * 31 + Int($1)) % 9_973 } % usual.count]
        let parts = (stored ?? "").split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { return .init(tint: .auto, pattern: own) }
        return .init(tint: Tint(rawValue: parts[0]) ?? .auto, pattern: Pattern(rawValue: parts[1]) ?? own)
    }
}
