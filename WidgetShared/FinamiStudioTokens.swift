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
        // Separate foreground and filled-control inks guarantee contrast in both schemes (≥ 4.5:1, Tests/check-build131.sh).
        // Interface A «Рідний iOS» uses the four Clarity keys, interface B «Необанк» the four Studio keys.
        switch name {
        case "Ivory Ledger": // A · Класичний: system grey and white, indigo.
            return dark ? .init(background:0x000000,surface:0x1C1C1E,ink:0xFFFFFF,muted:0xA8A8AE,line:0x38383A,track:0x38383A,accent:0x9E9CFF,onAccent:0x0E0B3D,soft:0x26254A,onSoft:0xC9C8FF) : .init(background:0xF2F2F7,surface:0xFFFFFF,ink:0x000000,muted:0x5E5E63,line:0xE3E3E8,track:0xE3E3E8,accent:0x4643C9,onAccent:0xFFFFFF,soft:0xE8E8FB,onSoft:0x3330A8)
        case "Nordic Slate": // A · Синій: cool slate, system blue.
            return dark ? .init(background:0x0A0F16,surface:0x161D27,ink:0xF2F6FA,muted:0xA4B0BD,line:0x2C3644,track:0x2C3644,accent:0x5AA9FF,onAccent:0x04182E,soft:0x17304D,onSoft:0xBBDBFF) : .init(background:0xEFF3F8,surface:0xFFFFFF,ink:0x0B1724,muted:0x56636F,line:0xDDE4EC,track:0xDDE4EC,accent:0x0A5BC4,onAccent:0xFFFFFF,soft:0xDCEAFB,onSoft:0x0A4A9E)
        case "Metro Glass": // A · Скло: lavender, violet.
            return dark ? .init(background:0x0F0E1C,surface:0x1D1B33,ink:0xF4F3FF,muted:0xB1AFCB,line:0x36334F,track:0x36334F,accent:0xB9A8FF,onAccent:0x1C1240,soft:0x312A5C,onSoft:0xDCD3FF) : .init(background:0xEBEBF7,surface:0xFAFAFF,ink:0x17162B,muted:0x5A5970,line:0xDCDCEE,track:0xDCDCEE,accent:0x5B44C9,onAccent:0xFFFFFF,soft:0xE6E1FA,onSoft:0x45309E)
        case "Ink Balance": // A · Монохром: black and white only.
            return dark ? .init(background:0x000000,surface:0x161616,ink:0xF5F5F5,muted:0xA6A6A6,line:0x2E2E2E,track:0x2E2E2E,accent:0xF2F2F2,onAccent:0x0A0A0A,soft:0x2A2A2A,onSoft:0xE6E6E6) : .init(background:0xF5F5F5,surface:0xFFFFFF,ink:0x0A0A0A,muted:0x5C5C5C,line:0xE2E2E2,track:0xE2E2E2,accent:0x111111,onAccent:0xFFFFFF,soft:0xEBEBEB,onSoft:0x262626)
        case "Finami Accent": // New look · Акцент: deep blue, a tint of its own for every block.
            return dark ? .init(background:0x0D1A40,surface:0x18234C,ink:0xEEF2F8,muted:0xAAB3C5,line:0x2F3B66,track:0x2F3B66,accent:0x9FC0FF,onAccent:0x0D1A40,soft:0x26376F,onSoft:0xCFDFFF) : .init(background:0xE9EFF8,surface:0xFFFFFF,ink:0x101A33,muted:0x4C5872,line:0xD8E0ED,track:0xD8E0ED,accent:0x2456C4,onAccent:0xFFFFFF,soft:0xDCE7FC,onSoft:0x1B439C)
        case "Finami Premium": // New look · Premium: black and gold (owner's choice 3А, 2026-12-22). Light: white with gold buttons (choice Б, 2026-12-23).
            return dark ? .init(background:0x0C0C0E,surface:0x1B1B1F,ink:0xF7F3EA,muted:0xB5B0A6,line:0x46402F,track:0x46402F,accent:0xE3C078,onAccent:0x271B04,soft:0x332D20,onSoft:0xF1DDB0) : .init(background:0xF7F7F6,surface:0xFFFFFF,ink:0x1A1916,muted:0x66625A,line:0xECEBE8,track:0xECEBE8,accent:0x7A5710,onAccent:0xFFFFFF,soft:0xF8EBCB,onSoft:0x5A3F08)
        case "Finami Hybrid": // New look · Hybrid: graphite and blue (owner's choice 3В, 2026-12-22).
            return dark ? .init(background:0x12151C,surface:0x1F242E,ink:0xF1F4F9,muted:0xA9B1BF,line:0x3A4250,track:0x3A4250,accent:0x7FB0FF,onAccent:0x081A38,soft:0x26364F,onSoft:0xC4DAFF) : .init(background:0xEEF1F7,surface:0xFFFFFF,ink:0x141A24,muted:0x55606F,line:0xDCE2EC,track:0xDCE2EC,accent:0x1F58B8,onAccent:0xFFFFFF,soft:0xDCE8FB,onSoft:0x143F87)
        case "Finami GPT Accent": // ChatGPT · Акцент (mock-up v9): white cards on a pale page, blue.
            return dark ? .init(background:0x0B1018,surface:0x182231,ink:0xF1F5FA,muted:0xACBACA,line:0x2A3545,track:0x2A3545,accent:0x8DC5FF,onAccent:0x0A1A31,soft:0x203651,onSoft:0x94C2FF) : .init(background:0xF1F5FB,surface:0xFFFFFF,ink:0x112124,muted:0x52666C,line:0xDDE8E7,track:0xDDE8E7,accent:0x155CAA,onAccent:0xFFFFFF,soft:0xE2EDFF,onSoft:0x155CAA)
        case "Finami GPT Premium": // ChatGPT · Premium: deep blue, tinted cards.
            return dark ? .init(background:0x08142B,surface:0x132745,ink:0xF1F7FF,muted:0xAEC4DF,line:0x284160,track:0x284160,accent:0x91CAFF,onAccent:0x06132E,soft:0x1F4166,onSoft:0xAEDCFF) : .init(background:0xE1ECF9,surface:0xFFFFFF,ink:0x112124,muted:0x52666C,line:0xDDE8E7,track:0xDDE8E7,accent:0x155490,onAccent:0xFFFFFF,soft:0xDFEDFF,onSoft:0x124E86)
        case "Finami GPT Hybrid": // ChatGPT · Hybrid: lilac page, see-through cards, violet. Surface = the card over the page.
            return dark ? .init(background:0x111424,surface:0x1F2434,ink:0xF3F5FF,muted:0xBCBFD8,line:0x373B52,track:0x373B52,accent:0xC2BAFF,onAccent:0x170F2F,soft:0x393453,onSoft:0xC7B9FF) : .init(background:0xE7E9F5,surface:0xFAFBFD,ink:0x112124,muted:0x52666C,line:0xDDDDEC,track:0xDDDDEC,accent:0x534797,onAccent:0xFFFFFF,soft:0xEAE4FB,onSoft:0x685397)
        case "Studio Orbit", "Finami Night", "Finami GPT Night": // B · Нічний: near-black, mint. Both night skins keep the colours of Orbit.
            return dark ? .init(background:0x0B0C10,surface:0x17181D,ink:0xF4F4F5,muted:0xA0A3AD,line:0x2A2B31,track:0x2A2B31,accent:0x2EE6C5,onAccent:0x00201B,soft:0x12342F,onSoft:0x9FF5E5) : .init(background:0xF1F4F7,surface:0xFFFFFF,ink:0x0C1116,muted:0x55606B,line:0xDDE3E9,track:0xDDE3E9,accent:0x00756A,onAccent:0xFFFFFF,soft:0xD5F2EE,onSoft:0x005A51)
        case "Studio Pulse": // B · Корал: plum black, coral.
            return dark ? .init(background:0x130B10,surface:0x22151D,ink:0xFFF0F4,muted:0xC7AAB8,line:0x3E2833,track:0x3E2833,accent:0xFF7A98,onAccent:0x2E0612,soft:0x4A1A2A,onSoft:0xFFCDD9) : .init(background:0xFFF5F6,surface:0xFFFFFF,ink:0x1F0F15,muted:0x6E5560,line:0xF1DDE3,track:0xF1DDE3,accent:0xC21E52,onAccent:0xFFFFFF,soft:0xFCDDE6,onSoft:0x9C1640)
        case "Studio Atlas": // B · Ліс: deep green, emerald.
            return dark ? .init(background:0x08110D,surface:0x131F19,ink:0xEEFBF3,muted:0xA2B8AB,line:0x26372E,track:0x26372E,accent:0x4BE39B,onAccent:0x002613,soft:0x153827,onSoft:0xB3F5D1) : .init(background:0xF0F6F2,surface:0xFFFFFF,ink:0x0D1A13,muted:0x506358,line:0xD9E6DE,track:0xD9E6DE,accent:0x157347,onAccent:0xFFFFFF,soft:0xD3EEDF,onSoft:0x0F5A37)
        case "Studio Prism": // B · Бурштин: warm black, amber.
            return dark ? .init(background:0x100E0A,surface:0x1E1A14,ink:0xFBF6EE,muted:0xB9AF9F,line:0x38322A,track:0x38322A,accent:0xFFB547,onAccent:0x2B1A00,soft:0x45331A,onSoft:0xFFDDA6) : .init(background:0xFAF6EF,surface:0xFFFFFF,ink:0x1B160E,muted:0x635A4C,line:0xEBE3D5,track:0xEBE3D5,accent:0x8A5300,onAccent:0xFFFFFF,soft:0xF6E6C9,onSoft:0x6E4300)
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
