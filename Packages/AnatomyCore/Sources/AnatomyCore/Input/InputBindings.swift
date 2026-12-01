import Foundation

/// Logische Taste eines Gamepads, unabhängig vom GameController-Framework.
public enum GameButton: String, CaseIterable, Codable, Hashable, Sendable {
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

public enum Direction: String, Codable, Hashable, Sendable {
    case up, down, left, right
}

/// Aktion der App. Welche Taste sie auslöst, legt `InputBinding` fest.
public enum InputAction: Codable, Hashable, Sendable {
    /// Modell abstellen; Detailkarte öffnen/schließen; im Abfragen-Modus aufdecken bzw. „Gut“.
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
    /// Einzelschritt in einer Liste (Menü, Einstellungen): hoch/runter wählen, links/rechts ändern.
    case navigate(Direction)
    case resetToDefaults
    /// Lernen: nächster bzw. vorheriger Muskel.
    case next
    case previous
    case nextRegion
    case previousRegion
    /// Abfragen: Karte bewerten.
    case rate(ReviewRating)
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

    /// Bezeichnung im Belegungs-Editor.
    public var displayName: String {
        switch self {
        case .confirm: "Bestätigen / Karte / Aufdecken"
        case .back: "Zurück"
        case .hideTarget: "Muskel ausblenden"
        case .isolateTarget: "Muskel isolieren"
        case .cycleLayers: "Schicht wechseln"
        case .toggleBones: "Knochen ein/aus"
        case .selectPrevious: "Vorheriger Muskel"
        case .selectNext: "Nächster Muskel"
        case .modeMenu: "Modus-Menü"
        case .replaceModel: "Modell neu platzieren"
        case let .navigate(direction): "Auswahl \(direction.displayName)"
        case .resetToDefaults: "Standardwerte"
        case .next: "Weiter"
        case .previous: "Zurück"
        case .nextRegion: "Nächste Region"
        case .previousRegion: "Vorherige Region"
        case let .rate(rating): "Bewerten: \(rating.displayName)"
        case let .rotate(direction): "Drehen \(direction.displayName)"
        case .zoomIn: "Vergrößern"
        case .zoomOut: "Verkleinern"
        case let .move(direction): "Verschieben \(direction.displayName)"
        }
    }
}

extension Direction {
    public var displayName: String {
        switch self {
        case .up: "hoch"
        case .down: "runter"
        case .left: "links"
        case .right: "rechts"
        }
    }
}

public struct InputBinding: Codable, Hashable, Sendable {
    public enum Trigger: String, Codable, Hashable, Sendable {
        /// Kurz drücken. Hat dieselbe Taste auch eine `longPress`-Belegung,
        /// löst `press` erst beim Loslassen aus, sonst sofort beim Drücken.
        case press
        /// Mindestens `ButtonInterpreter.longPressThreshold` halten.
        case longPress
        /// Fortlaufend, solange gehalten.
        case hold

        public var displayName: String {
            switch self {
            case .press: "kurz"
            case .longPress: "lang"
            case .hold: "halten"
            }
        }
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

    /// z. B. „LB + Steuerkreuz hoch (halten)“.
    public var buttonDescription: String {
        let base = modifier.map { "\($0.displayName) + \(button.displayName)" } ?? button.displayName
        return "\(base) (\(trigger.displayName))"
    }
}

public enum DefaultBindings {
    /// Drehen, Zoomen, Verschieben – gleich in Lernen, Inspizieren und Abfragen.
    /// Der Controller hat keine Sticks.
    public static let manipulation: [InputBinding] = [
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

    /// Menü kurz = Modus-Menü, Menü lang = Modell neu platzieren. „Ansicht“
    /// löst einen iOS-Screenshot aus und bleibt frei.
    private static let common: [InputBinding] = [
        InputBinding(.menu, .modeMenu),
        InputBinding(.menu, .longPress, .replaceModel),
    ]

    public static let inspect: [InputBinding] = [
        InputBinding(.a, .confirm),
        InputBinding(.b, .back),
        InputBinding(.x, .hideTarget),
        InputBinding(.x, .longPress, .isolateTarget),
        InputBinding(.y, .cycleLayers),
        InputBinding(.y, .longPress, .toggleBones),
        InputBinding(.leftTrigger, .selectPrevious),
        InputBinding(.rightTrigger, .selectNext),
    ] + common + manipulation

    /// Lernen laut Plan: A weiter, B zurück, X isolieren, Y Schicht.
    /// Region wechseln liegt auf LT/RT, weil das Steuerkreuz das Modell dreht.
    public static let learn: [InputBinding] = [
        InputBinding(.a, .next),
        InputBinding(.b, .previous),
        InputBinding(.x, .isolateTarget),
        InputBinding(.y, .cycleLayers),
        InputBinding(.y, .longPress, .toggleBones),
        InputBinding(.leftTrigger, .previousRegion),
        InputBinding(.rightTrigger, .nextRegion),
    ] + common + manipulation

    /// Abfragen laut Plan: A aufdecken bzw. Gut, B Nochmal, X Schwer, Y Leicht.
    /// Vor dem Aufdecken wirken B/X/Y wie beim Inspizieren (zurückholen,
    /// ausblenden, Schicht) – das übersetzt die App.
    public static let quiz: [InputBinding] = [
        InputBinding(.a, .confirm),
        InputBinding(.b, .rate(.again)),
        InputBinding(.x, .rate(.hard)),
        InputBinding(.y, .rate(.easy)),
    ] + common + manipulation

    /// Modus-Menü in der Brille.
    public static let menu: [InputBinding] = [
        InputBinding(.dpadUp, .navigate(.up)),
        InputBinding(.dpadDown, .navigate(.down)),
        InputBinding(.dpadLeft, .navigate(.left)),
        InputBinding(.dpadRight, .navigate(.right)),
        InputBinding(.a, .confirm),
        InputBinding(.b, .back),
        InputBinding(.menu, .modeMenu),
    ]

    /// Brillen-Einstellungen: Steuerkreuz in Einzelschritten.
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
