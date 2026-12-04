import Foundation

/// Pure presentation tokens shared by the app and widgets. Existing raw design keys remain untouched.
struct FinamiStudioTokens: Equatable {
    let background: UInt32
    let surface: UInt32
    let ink: UInt32
    let muted: UInt32
    let line: UInt32
    let track: UInt32
    let accent: UInt32
    let onAccent: UInt32
    let soft: UInt32
    let onSoft: UInt32

    static let clarity = ["Ivory Ledger", "Nordic Slate", "Metro Glass", "Ink Balance"]
    static let finance = ["Studio Orbit", "Studio Pulse", "Studio Atlas", "Studio Prism"]
    static func resolve(_ name: String, dark: Bool) -> Self? {
        // Separate foreground and filled-control inks guarantee contrast in both schemes.
        switch name {
        case "Ivory Ledger":
            return dark ? .init(background:0x211D18,surface:0x312B23,ink:0xFFF9EF,muted:0xC9BBA8,line:0x493E31,track:0x493E31,accent:0xE0B878,onAccent:0x211D18,soft:0x483824,onSoft:0xF4D8A7) : .init(background:0xF6F2EC,surface:0xFFFCF8,ink:0x29231D,muted:0x685D50,line:0xE6DED3,track:0xE8E0D5,accent:0x805A25,onAccent:0xFFFFFF,soft:0xEEE2CF,onSoft:0x674719)
        case "Nordic Slate":
            return dark ? .init(background:0x111C28,surface:0x1E2B3A,ink:0xF0F5FA,muted:0xB2C0CE,line:0x35465B,track:0x35465B,accent:0x9BC5F1,onAccent:0x111C28,soft:0x293F58,onSoft:0xC8E2FF) : .init(background:0xEDF2F7,surface:0xFFFFFF,ink:0x233548,muted:0x526579,line:0xD8E2EC,track:0xD8E2EC,accent:0x365E88,onAccent:0xFFFFFF,soft:0xDFEAF5,onSoft:0x284B70)
        case "Metro Glass":
            return dark ? .init(background:0x16192E,surface:0x232943,ink:0xF3F5FF,muted:0xBAC3DF,line:0x3A4266,track:0x3A4266,accent:0xB6B9FF,onAccent:0x16192E,soft:0x393B68,onSoft:0xD8D9FF) : .init(background:0xE9EDFB,surface:0xF9FAFF,ink:0x273357,muted:0x555F80,line:0xD9DFF1,track:0xD9DFF1,accent:0x5251A3,onAccent:0xFFFFFF,soft:0xE3E5FA,onSoft:0x3E4089)
        case "Ink Balance":
            return dark ? .init(background:0x101114,surface:0x1D1F24,ink:0xF5F5F6,muted:0xB7BBC4,line:0x33363C,track:0x33363C,accent:0xDBDEE5,onAccent:0x101114,soft:0x303238,onSoft:0xE5E7EB) : .init(background:0xF3F3F4,surface:0xFFFFFF,ink:0x191A1D,muted:0x5B5F67,line:0xDFE0E3,track:0xDFE0E3,accent:0x373A40,onAccent:0xFFFFFF,soft:0xE7E8EA,onSoft:0x303238)
        case "Studio Orbit":
            return dark ? .init(background:0x091626,surface:0x142942,ink:0xF3F8FF,muted:0xB3C8DF,line:0x294560,track:0x294560,accent:0x27E2F3,onAccent:0x092231,soft:0x1B3B55,onSoft:0xBCF5FF) : .init(background:0xEAF4F9,surface:0xFFFFFF,ink:0x152F45,muted:0x486278,line:0xD1E3EC,track:0xD1E3EC,accent:0x006A80,onAccent:0xFFFFFF,soft:0xD6EEF3,onSoft:0x174C60)
        case "Studio Pulse":
            return dark ? .init(background:0x281724,surface:0x3C2637,ink:0xFFF3F7,muted:0xD9B9C9,line:0x593C50,track:0x593C50,accent:0xFFA1B5,onAccent:0x351322,soft:0x613448,onSoft:0xFFE0E8) : .init(background:0xFBEEF2,surface:0xFFF9FA,ink:0x422332,muted:0x765261,line:0xECD7E0,track:0xECD7E0,accent:0xA13558,onAccent:0xFFFFFF,soft:0xF5DDE5,onSoft:0x812E4A)
        case "Studio Atlas":
            return dark ? .init(background:0x102821,surface:0x1A3B31,ink:0xF0FFF5,muted:0xB4D3C1,line:0x315446,track:0x315446,accent:0xA8E0BB,onAccent:0x102821,soft:0x2B5141,onSoft:0xD1F5DC) : .init(background:0xE9F3ED,surface:0xFCFFFD,ink:0x203D31,muted:0x506D60,line:0xD4E5DB,track:0xD4E5DB,accent:0x256A48,onAccent:0xFFFFFF,soft:0xD7EDE0,onSoft:0x24583F)
        case "Studio Prism":
            return dark ? .init(background:0x201F1D,surface:0x32302C,ink:0xFBF7F0,muted:0xD0C7B8,line:0x4B453B,track:0x4B453B,accent:0xF2C17D,onAccent:0x282013,soft:0x51432D,onSoft:0xFFE6BC) : .init(background:0xF5F1E9,surface:0xFFFDF8,ink:0x332D24,muted:0x6B6051,line:0xE7DFD1,track:0xE7DFD1,accent:0x82571E,onAccent:0xFFFFFF,soft:0xF1E3CB,onSoft:0x6B4617)
        default: return nil
        }
    }
    static func luminance(_ rgb: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((rgb >> shift) & 255) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x,y) + 0.05) / (min(x,y) + 0.05)
    }
}
