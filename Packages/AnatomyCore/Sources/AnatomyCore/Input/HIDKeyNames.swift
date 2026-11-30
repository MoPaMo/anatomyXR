import Foundation

/// Namen für USB-HID-Tastaturcodes (Usage Page 0x07). `GCKeyCode.rawValue`
/// entspricht diesen Codes. Viele Fernbedienungen und „Anki-Remotes“ senden im
/// Tastaturmodus Pfeiltasten, Leertaste, Enter oder Bild auf/ab.
public enum HIDKeyNames {
    public static func name(for usage: Int) -> String? {
        switch usage {
        case 0x04...0x1D:
            return String(UnicodeScalar(UInt8(ascii: "A") + UInt8(usage - 0x04)))
        case 0x1E...0x26:
            return String(usage - 0x1D)
        case 0x27:
            return "0"
        case 0x3A...0x45:
            return "F\(usage - 0x39)"
        default:
            return named[usage]
        }
    }

    /// Anzeigename für eine Tastatur-Taste, z. B. `"Pfeil rechts (HID 0x4F)"`.
    public static func displayName(for usage: Int) -> String {
        let hex = "0x" + String(usage, radix: 16, uppercase: true).leftPadded(to: 2)
        if let name = name(for: usage) {
            return "\(name) (HID \(hex))"
        }
        return "Taste HID \(hex)"
    }

    private static let named: [Int: String] = [
        0x28: "Enter",
        0x29: "Escape",
        0x2A: "Rückschritt",
        0x2B: "Tab",
        0x2C: "Leertaste",
        0x2D: "-",
        0x2E: "=",
        0x39: "Feststelltaste",
        0x49: "Einfg",
        0x4A: "Pos1",
        0x4B: "Bild auf",
        0x4C: "Entf",
        0x4D: "Ende",
        0x4E: "Bild ab",
        0x4F: "Pfeil rechts",
        0x50: "Pfeil links",
        0x51: "Pfeil unten",
        0x52: "Pfeil oben",
        0x7F: "Ton aus",
        0x80: "Lauter",
        0x81: "Leiser",
        0xE0: "Strg links",
        0xE1: "Umschalt links",
        0xE2: "Alt links",
        0xE3: "Befehl links",
        0xE4: "Strg rechts",
        0xE5: "Umschalt rechts",
        0xE6: "Alt rechts",
        0xE7: "Befehl rechts",
    ]
}

private extension String {
    func leftPadded(to length: Int) -> String {
        count >= length ? self : String(repeating: "0", count: length - count) + self
    }
}
