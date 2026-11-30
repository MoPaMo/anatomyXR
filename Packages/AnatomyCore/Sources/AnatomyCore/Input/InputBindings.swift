import Foundation

/// Logische Taste eines Gamepads, unabhängig vom GameController-Framework.
public enum GameButton: String, CaseIterable, Hashable, Sendable {
    case a, b, x, y
    case menu, options, home
    case dpadUp, dpadDown, dpadLeft, dpadRight
    case leftShoulder, rightShoulder, leftTrigger, rightTrigger

    /// Kurzname für Anzeigen und Hilfetexte.
    public var displayName: String {
        switch self {
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .menu: "Menü"
        case .options: "Ansicht"
        case .home: "Xbox"
        case .dpadUp: "Steuerkreuz hoch"
        case .dpadDown: "Steuerkreuz runter"
        case .dpadLeft: "Steuerkreuz links"
        case .dpadRight: "Steuerkreuz rechts"
        case .leftShoulder: "LB"
        case .rightShoulder: "RB"
        case .leftTrigger: "LT"
        case .rightTrigger: "RT"
        }
    }

    /// Zuordnung der Elementnamen aus `GCPhysicalInputProfile` (ohne Steuerkreuz,
    /// das als zweiachsiges Element kommt, siehe `directionPadButtons`).
    public init?(elementName: String) {
        switch elementName {
        case "Button A": self = .a
        case "Button B": self = .b
        case "Button X": self = .x
        case "Button Y": self = .y
        case "Button Menu": self = .menu
        case "Button Options": self = .options
        case "Button Home": self = .home
        case "Left Shoulder": self = .leftShoulder
        case "Right Shoulder": self = .rightShoulder
        case "Left Trigger": self = .leftTrigger
        case "Right Trigger": self = .rightTrigger
        default: return nil
        }
    }

    /// Steuerkreuz-Richtungen, die bei dieser Auslenkung gedrückt sind.
    public static func directionPadButtons(x: Float, y: Float, threshold: Float = 0.5) -> Set<GameButton> {
        var buttons: Set<GameButton> = []
        if y > threshold { buttons.insert(.dpadUp) }
        if y < -threshold { buttons.insert(.dpadDown) }
        if x < -threshold { buttons.insert(.dpadLeft) }
        if x > threshold { buttons.insert(.dpadRight) }
        return buttons
    }
}

public enum Direction: String, Hashable, Sendable {
    case up, down, left, right
}

/// Aktion der App. Welche Taste sie auslöst, legt `InputBinding` fest.
public enum InputAction: Hashable, Sendable {
    /// Modell abstellen bzw. Detailkarte zum Ziel öffnen/schließen.
    case confirm
    /// Karte schließen, Isolieren beenden, zuletzt Ausgeblendetes zurückholen.
    case back
    case hideTarget
    case isolateTarget
    case cycleLayers
    case toggleBones
    case selectPrevious
    case selectNext
    case modeMenu
    case replaceModel
    /// Einzelschritt in einer Liste (Einstellungen): hoch/runter wählen, links/rechts ändern.
    case navigate(Direction)
    case resetToDefaults
    // Fortlaufend, solange gehalten:
    case rotate(Direction)
    case zoomIn
    case zoomOut
    case move(Direction)

    public var isContinuous: Bool {
        switch self {
        case .rotate, .zoomIn, .zoomOut, .move: true
        default: false
        }
    }
}

public struct InputBinding: Hashable, Sendable {
    public enum Trigger: Hashable, Sendable {
        /// Kurz drücken. Hat dieselbe Taste auch eine `longPress`-Belegung,
        /// löst `press` erst beim Loslassen aus, sonst sofort beim Drücken.
        case press
        /// Mindestens `ButtonInterpreter.longPressThreshold` halten.
        case longPress
        /// Fortlaufend, solange gehalten.
        case hold
    }

    public var button: GameButton
    /// Taste, die dabei gehalten sein muss (z. B. LB + Steuerkreuz).
    public var modifier: GameButton?
    public var trigger: Trigger
    public var action: InputAction

    public init(_ button: GameButton, _ trigger: Trigger, modifier: GameButton? = nil, _ action: InputAction) {
        self.button = button
        self.modifier = modifier
        self.trigger = trigger
        self.action = action
    }

    /// Kurzform für einen einfachen Tastendruck ohne Modifikator.
    public init(_ button: GameButton, _ action: InputAction) {
        self.init(button, .press, action)
    }
}

public enum DefaultBindings {
    /// Belegung im Einstellungs-Modus der Brille: Steuerkreuz in Einzelschritten.
    public static let settings: [InputBinding] = [
        InputBinding(.dpadUp, .navigate(.up)),
        InputBinding(.dpadDown, .navigate(.down)),
        InputBinding(.dpadLeft, .navigate(.left)),
        InputBinding(.dpadRight, .navigate(.right)),
        InputBinding(.a, .confirm),
        InputBinding(.b, .back),
        InputBinding(.y, .longPress, .resetToDefaults),
        InputBinding(.menu, .modeMenu),
    ]

    /// Standardbelegung für den Inspizieren-Modus. Der Controller hat keine
    /// Sticks; „Ansicht“ löst einen iOS-Screenshot aus und bleibt frei.
    public static let inspect: [InputBinding] = [
        InputBinding(.a, .confirm),
        InputBinding(.b, .back),
        InputBinding(.x, .hideTarget),
        InputBinding(.x, .longPress, .isolateTarget),
        InputBinding(.y, .cycleLayers),
        InputBinding(.y, .longPress, .toggleBones),
        InputBinding(.leftTrigger, .selectPrevious),
        InputBinding(.rightTrigger, .selectNext),
        InputBinding(.menu, .modeMenu),
        InputBinding(.menu, .longPress, .replaceModel),
        InputBinding(.dpadLeft, .hold, .rotate(.left)),
        InputBinding(.dpadRight, .hold, .rotate(.right)),
        InputBinding(.dpadUp, .hold, .rotate(.up)),
        InputBinding(.dpadDown, .hold, .rotate(.down)),
        InputBinding(.dpadUp, .hold, modifier: .leftShoulder, .zoomIn),
        InputBinding(.dpadDown, .hold, modifier: .leftShoulder, .zoomOut),
        InputBinding(.dpadLeft, .hold, modifier: .rightShoulder, .move(.left)),
        InputBinding(.dpadRight, .hold, modifier: .rightShoulder, .move(.right)),
        InputBinding(.dpadUp, .hold, modifier: .rightShoulder, .move(.up)),
        InputBinding(.dpadDown, .hold, modifier: .rightShoulder, .move(.down)),
    ]
}

/// Übersetzt Tastendrücke anhand einer Belegung in Aktionen: kurz, lang,
/// gehalten und mit Modifikator. Reine Logik, Zeit kommt von außen.
public struct ButtonInterpreter: Sendable {
    public var bindings: [InputBinding]
    public var longPressThreshold: TimeInterval

    private struct Pending: Sendable {
        var start: Date
        var shortAction: InputAction?
        var longAction: InputAction?
        var longFired = false
    }

    private var pending: [GameButton: Pending] = [:]
    public private(set) var held: Set<GameButton> = []

    public init(bindings: [InputBinding], longPressThreshold: TimeInterval = 0.5) {
        self.bindings = bindings
        self.longPressThreshold = longPressThreshold
    }

    private var modifiers: Set<GameButton> {
        Set(bindings.compactMap(\.modifier))
    }

    /// Belegungen dieser Taste unter den gerade gehaltenen Modifikatoren.
    /// Gibt es für den gehaltenen Modifikator nichts, gilt die Belegung ohne.
    private func resolve(_ button: GameButton, _ trigger: InputBinding.Trigger) -> InputAction? {
        let candidates = bindings.filter { $0.button == button && $0.trigger == trigger }
        let activeModifiers = held.intersection(modifiers).subtracting([button])
        if let match = candidates.first(where: { $0.modifier.map(activeModifiers.contains) ?? false }) {
            return match.action
        }
        return candidates.first { $0.modifier == nil }?.action
    }

    /// - Returns: sofort auszuführende Aktionen.
    public mutating func press(_ button: GameButton, at time: Date) -> [InputAction] {
        guard !held.contains(button) else { return [] }
        held.insert(button)
        let short = resolve(button, .press)
        let long = resolve(button, .longPress)
        if let long {
            pending[button] = Pending(start: time, shortAction: short, longAction: long)
            return []
        }
        return short.map { [$0] } ?? []
    }

    public mutating func release(_ button: GameButton, at time: Date) -> [InputAction] {
        guard held.remove(button) != nil else { return [] }
        guard let entry = pending.removeValue(forKey: button) else { return [] }
        if entry.longFired { return [] }
        if time.timeIntervalSince(entry.start) >= longPressThreshold, let long = entry.longAction {
            return [long]
        }
        return entry.shortAction.map { [$0] } ?? []
    }

    /// Regelmäßig aufrufen, damit lange Drücke schon während des Haltens auslösen.
    public mutating func tick(at time: Date) -> [InputAction] {
        var actions: [InputAction] = []
        for (button, entry) in pending where !entry.longFired {
            if time.timeIntervalSince(entry.start) >= longPressThreshold, let long = entry.longAction {
                pending[button]?.longFired = true
                actions.append(long)
            }
        }
        return actions
    }

    /// Fortlaufende Aktionen der gerade gehaltenen Tasten.
    public var heldActions: Set<InputAction> {
        Set(held.compactMap { resolve($0, .hold) })
    }

    /// Alle Tasten loslassen, ohne Aktionen auszulösen (z. B. bei Moduswechsel).
    public mutating func reset() {
        held.removeAll()
        pending.removeAll()
    }
}
