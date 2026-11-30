import Foundation

/// Art eines Eingabeelements, wie sie das GameController-Framework liefert.
public enum ElementKind: String, Hashable, Sendable, CaseIterable {
    case button
    case axis
    case directionPad
    case touchpad
    case key
    case other

    public var displayName: String {
        switch self {
        case .button: "Taste"
        case .axis: "Achse"
        case .directionPad: "Steuerkreuz/Stick"
        case .touchpad: "Touchpad"
        case .key: "Tastatur-Taste"
        case .other: "Sonstiges"
        }
    }
}

/// Beschreibung eines Elements aus `GCPhysicalInputProfile.elements`.
public struct ElementInfo: Identifiable, Hashable, Sendable {
    /// Schlüssel im Profil, z. B. „Button A“ oder „Left Thumbstick“.
    public var name: String
    public var kind: ElementKind
    public var localizedName: String?
    public var symbolName: String?
    /// Weitere Namen, unter denen das Element im Profil erreichbar ist.
    public var aliases: [String]
    public var isAnalog: Bool
    /// iOS belegt das Element für eine Systemgeste (z. B. Home-Taste).
    public var isBoundToSystemGesture: Bool

    public var id: String { name }

    public init(
        name: String,
        kind: ElementKind,
        localizedName: String? = nil,
        symbolName: String? = nil,
        aliases: [String] = [],
        isAnalog: Bool = false,
        isBoundToSystemGesture: Bool = false
    ) {
        self.name = name
        self.kind = kind
        self.localizedName = localizedName
        self.symbolName = symbolName
        self.aliases = aliases
        self.isAnalog = isAnalog
        self.isBoundToSystemGesture = isBoundToSystemGesture
    }
}

/// Ein Eingabegerät (Controller oder Tastatur) mit seinen Elementen.
public struct DeviceInfo: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    /// `GCController.productCategory`, z. B. „Xbox One“.
    public var category: String
    /// Unterstützte Profile, z. B. `extendedGamepad`, `microGamepad`.
    public var profiles: [String]
    public var battery: String?
    public var elements: [ElementInfo]
    public var isConnected: Bool

    public init(
        id: String,
        name: String,
        category: String,
        profiles: [String] = [],
        battery: String? = nil,
        elements: [ElementInfo] = [],
        isConnected: Bool = true
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.profiles = profiles
        self.battery = battery
        self.elements = elements
        self.isConnected = isConnected
    }
}

/// Momentaufnahme eines Elements, unabhängig vom GameController-Framework.
public enum InputSample: Hashable, Sendable {
    case button(isPressed: Bool, value: Float)
    case axis(Float)
    /// Zweiachsiges Element: Steuerkreuz, Stick, Touchpad. `y` positiv = oben.
    case pad(x: Float, y: Float)

    var inferredKind: ElementKind {
        switch self {
        case .button: .button
        case .axis: .axis
        case .pad: .directionPad
        }
    }
}

public struct ElementKey: Hashable, Sendable {
    public var deviceID: String
    public var element: String

    public init(deviceID: String, element: String) {
        self.deviceID = deviceID
        self.element = element
    }
}

/// Live-Zustand eines Elements für die Anzeige.
public struct ElementState: Hashable, Sendable {
    /// Wie oft das Element gedrückt bzw. aus der Ruhelage bewegt wurde.
    public var activationCount = 0
    public var isActive = false
    public var valueText = "–"
    public var lastActivity: Date?

    public init() {}
}

/// Ein Eintrag im Diagnose-Protokoll.
public struct InputEvent: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case connected
        case disconnected
        case pressed(value: Float)
        case released(heldFor: TimeInterval, isLongPress: Bool)
        /// Analoges Element hat die Ruhelage verlassen oder sich deutlich bewegt.
        case moved(x: Float, y: Float?)
        case centered
    }

    public var id: Int
    public var time: Date
    public var deviceID: String
    public var deviceName: String
    /// `nil` bei Verbinden/Trennen.
    public var element: String?
    public var kind: Kind

    public init(id: Int, time: Date, deviceID: String, deviceName: String, element: String?, kind: Kind) {
        self.id = id
        self.time = time
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.element = element
        self.kind = kind
    }

    /// Kurzbeschreibung auf Deutsch, z. B. „losgelassen nach 0,42 s“.
    public var summary: String {
        switch kind {
        case .connected:
            return "verbunden"
        case .disconnected:
            return "getrennt"
        case let .pressed(value):
            return value >= InputFormat.fullPressValue ? "gedrückt" : "gedrückt (Wert \(InputFormat.number(value, signed: false)))"
        case let .released(heldFor, isLongPress):
            let text = "losgelassen nach \(InputFormat.seconds(heldFor))"
            return isLongPress ? text + " – langer Druck" : text
        case let .moved(x, y):
            if let y { return InputFormat.padValue(x: x, y: y) }
            return "Wert \(InputFormat.number(x))"
        case .centered:
            return "zurück in Ruhelage"
        }
    }

    /// Eine Zeile für Protokoll und Bericht.
    public func line(timeZone: TimeZone) -> String {
        var parts = [InputFormat.clockTime(time, timeZone: timeZone), deviceName]
        if let element { parts.append(element) }
        parts.append(summary)
        return parts.joined(separator: "  ")
    }
}
