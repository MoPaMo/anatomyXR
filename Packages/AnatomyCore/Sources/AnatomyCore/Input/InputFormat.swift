import Foundation

/// Formatierung von Eingabewerten für Anzeige und Bericht (deutsche Schreibweise).
public enum InputFormat {
    /// Ab diesem Wert gilt eine analoge Taste als voll gedrückt.
    static let fullPressValue: Float = 0.995

    /// `0.5` → `"+0,50"`; mit `signed: false` → `"0,50"`.
    public static func number(_ value: Float, signed: Bool = true) -> String {
        let normalized = abs(value) < 0.005 ? 0 : Double(value)
        let text = String(format: signed ? "%+.2f" : "%.2f", normalized)
        return text.replacingOccurrences(of: ".", with: ",")
    }

    /// `0.4167` → `"0,42 s"`.
    public static func seconds(_ interval: TimeInterval) -> String {
        String(format: "%.2f s", max(0, interval)).replacingOccurrences(of: ".", with: ",")
    }

    /// Richtung eines zweiachsigen Elements in acht Sektoren, `nil` in der Ruhelage.
    public static func direction(x: Float, y: Float, deadzone: Float = 0.15) -> String? {
        guard (x * x + y * y).squareRoot() > deadzone else { return nil }
        let names = ["rechts", "oben rechts", "oben", "oben links", "links", "unten links", "unten", "unten rechts"]
        let degrees = Double(atan2(y, x)) * 180 / .pi
        let normalized = (degrees + 22.5 + 360).truncatingRemainder(dividingBy: 360)
        return names[Int(normalized / 45) % names.count]
    }

    /// `"rechts (x +1,00 · y +0,00)"` bzw. `"Ruhelage (x +0,00 · y +0,00)"`.
    public static func padValue(x: Float, y: Float, deadzone: Float = 0.15) -> String {
        let name = direction(x: x, y: y, deadzone: deadzone) ?? "Ruhelage"
        return "\(name) (x \(number(x)) · y \(number(y)))"
    }

    /// Uhrzeit mit Millisekunden, z. B. `"10:12:01.234"`.
    public static func clockTime(_ date: Date, timeZone: TimeZone) -> String {
        let (whole, millis) = splitMilliseconds(date)
        let parts = calendar(timeZone).dateComponents([.hour, .minute, .second], from: whole)
        return String(format: "%02d:%02d:%02d.%03d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0, millis)
    }

    /// Datum und Uhrzeit, z. B. `"30.11.2026 10:12:01"`.
    public static func dateTime(_ date: Date, timeZone: TimeZone) -> String {
        let (whole, _) = splitMilliseconds(date)
        let parts = calendar(timeZone).dateComponents([.day, .month, .year, .hour, .minute, .second], from: whole)
        return String(
            format: "%02d.%02d.%04d %02d:%02d:%02d",
            parts.day ?? 0, parts.month ?? 0, parts.year ?? 0,
            parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0
        )
    }

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Rundet auf ganze Millisekunden, damit z. B. .234 nicht als .233 erscheint.
    private static func splitMilliseconds(_ date: Date) -> (Date, Int) {
        let totalMillis = (date.timeIntervalSince1970 * 1000).rounded()
        let wholeSeconds = (totalMillis / 1000).rounded(.down)
        let millis = Int(totalMillis - wholeSeconds * 1000)
        return (Date(timeIntervalSince1970: wholeSeconds), millis)
    }
}
