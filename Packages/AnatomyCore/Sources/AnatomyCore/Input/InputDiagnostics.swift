import Foundation

/// Zustand des Diagnose-Screens: verbundene Geräte, Live-Werte je Element und
/// ein Protokoll der Eingaben. Reine Logik ohne GameController-Abhängigkeit;
/// die App übersetzt Controller-Ereignisse in `InputSample`s.
public struct InputDiagnostics: Sendable {
    public struct Settings: Sendable {
        /// Auslenkung, unterhalb der ein Stick als in Ruhelage gilt.
        public var deadzone: Float = 0.15
        /// Mindeständerung, ab der eine Stickbewegung erneut protokolliert wird.
        public var analogStep: Float = 0.25
        /// Ab dieser Haltedauer gilt ein Tastendruck als lang.
        public var longPressThreshold: TimeInterval = 0.5
        /// Maximale Anzahl Protokolleinträge.
        public var logLimit = 500

        public init() {}
    }

    public var settings: Settings
    /// Alle bisher gesehenen Geräte in der Reihenfolge des ersten Verbindens.
    public private(set) var devices: [DeviceInfo] = []
    /// Protokoll, neueste Einträge zuerst.
    public private(set) var log: [InputEvent] = []
    public private(set) var states: [ElementKey: ElementState] = [:]

    private var pressStarts: [ElementKey: Date] = [:]
    private var lastLoggedPoint: [ElementKey: SIMD2<Float>] = [:]
    private var nextEventID = 1

    public init(settings: Settings = Settings()) {
        self.settings = settings
    }

    // MARK: Abfragen

    public func state(for key: ElementKey) -> ElementState {
        states[key] ?? ElementState()
    }

    public func device(withID id: String) -> DeviceInfo? {
        devices.first { $0.id == id }
    }

    public var connectedDevices: [DeviceInfo] {
        devices.filter(\.isConnected)
    }

    /// Jüngstes Ereignis, das ein Element betrifft (nicht Verbinden/Trennen).
    public var lastElementEvent: InputEvent? {
        log.first { $0.element != nil }
    }

    // MARK: Geräte

    public mutating func connect(_ device: DeviceInfo, at time: Date) {
        var device = device
        device.isConnected = true
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            // Zur Laufzeit hinzugekommene Elemente (z. B. Tastatur-Tasten) behalten.
            let known = Set(device.elements.map(\.name))
            device.elements += devices[index].elements.filter { !known.contains($0.name) }
            devices[index] = device
        } else {
            devices.append(device)
        }
        append(kind: .connected, element: nil, deviceID: device.id, at: time)
    }

    public mutating func disconnect(deviceID: String, at time: Date) {
        guard let index = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        devices[index].isConnected = false
        for key in states.keys where key.deviceID == deviceID {
            states[key]?.isActive = false
            states[key]?.valueText = "–"
        }
        pressStarts = pressStarts.filter { $0.key.deviceID != deviceID }
        lastLoggedPoint = lastLoggedPoint.filter { $0.key.deviceID != deviceID }
        append(kind: .disconnected, element: nil, deviceID: deviceID, at: time)
    }

    // MARK: Eingaben

    /// Verarbeitet eine Momentaufnahme eines Elements.
    /// - Parameter kind: Art für Elemente, die das Gerät nicht vorab gemeldet hat.
    /// - Returns: `true`, wenn sich etwas Sichtbares geändert hat.
    @discardableResult
    public mutating func ingest(
        _ sample: InputSample,
        element: String,
        deviceID: String,
        kind: ElementKind? = nil,
        at time: Date
    ) -> Bool {
        guard let deviceIndex = devices.firstIndex(where: { $0.id == deviceID }),
              devices[deviceIndex].isConnected else { return false }

        var changed = false
        if !devices[deviceIndex].elements.contains(where: { $0.name == element }) {
            devices[deviceIndex].elements.append(ElementInfo(name: element, kind: kind ?? sample.inferredKind))
            changed = true
        }

        let key = ElementKey(deviceID: deviceID, element: element)
        let oldState = state(for: key)
        var newState = oldState
        let event: InputEvent.Kind?

        switch sample {
        case let .button(isPressed, value):
            event = buttonEvent(key: key, isPressed: isPressed, value: value, state: &newState, at: time)
        case let .axis(value):
            event = analogEvent(key: key, x: value, y: nil, state: &newState)
        case let .pad(x, y):
            event = analogEvent(key: key, x: x, y: y, state: &newState)
        }

        if let event {
            newState.lastActivity = time
            append(kind: event, element: element, deviceID: deviceID, at: time)
            changed = true
        }
        if newState != oldState {
            states[key] = newState
            changed = true
        }
        return changed
    }

    /// Leert das Protokoll und setzt die Zähler zurück; Geräte bleiben erhalten.
    public mutating func clearLog() {
        log.removeAll()
        for key in states.keys {
            states[key]?.activationCount = 0
            states[key]?.lastActivity = nil
        }
    }

    // MARK: Intern

    private mutating func buttonEvent(
        key: ElementKey, isPressed: Bool, value: Float, state: inout ElementState, at time: Date
    ) -> InputEvent.Kind? {
        let wasPressed = state.isActive
        state.isActive = isPressed
        if isPressed {
            state.valueText = value >= InputFormat.fullPressValue ? "gedrückt" : InputFormat.number(value, signed: false)
        } else {
            state.valueText = value > 0.005 ? InputFormat.number(value, signed: false) : "–"
        }

        switch (wasPressed, isPressed) {
        case (false, true):
            state.activationCount += 1
            pressStarts[key] = time
            return .pressed(value: value)
        case (true, false):
            let held = time.timeIntervalSince(pressStarts.removeValue(forKey: key) ?? time)
            return .released(heldFor: held, isLongPress: held >= settings.longPressThreshold)
        default:
            return nil
        }
    }

    private mutating func analogEvent(
        key: ElementKey, x: Float, y: Float?, state: inout ElementState
    ) -> InputEvent.Kind? {
        let point = SIMD2(x, y ?? 0)
        let magnitude = (point * point).sum().squareRoot()
        let isActive = magnitude > settings.deadzone
        let wasActive = state.isActive
        state.isActive = isActive
        if isActive {
            state.valueText = y.map { InputFormat.padValue(x: x, y: $0, deadzone: settings.deadzone) }
                ?? InputFormat.number(x)
        } else {
            state.valueText = "–"
        }

        switch (wasActive, isActive) {
        case (false, true):
            state.activationCount += 1
            lastLoggedPoint[key] = point
            return .moved(x: x, y: y)
        case (true, false):
            lastLoggedPoint.removeValue(forKey: key)
            return .centered
        case (true, true):
            let last = lastLoggedPoint[key] ?? .zero
            let delta = point - last
            guard (delta * delta).sum().squareRoot() >= settings.analogStep else { return nil }
            lastLoggedPoint[key] = point
            return .moved(x: x, y: y)
        case (false, false):
            return nil
        }
    }

    private mutating func append(kind: InputEvent.Kind, element: String?, deviceID: String, at time: Date) {
        let event = InputEvent(
            id: nextEventID,
            time: time,
            deviceID: deviceID,
            deviceName: device(withID: deviceID)?.name ?? deviceID,
            element: element,
            kind: kind
        )
        nextEventID += 1
        log.insert(event, at: 0)
        if log.count > settings.logLimit {
            log.removeLast(log.count - settings.logLimit)
        }
    }
}
