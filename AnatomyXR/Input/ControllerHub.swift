import AnatomyCore
import Foundation
import GameController

/// Ereignis eines Eingabegeräts, bereits in AnatomyCore-Typen übersetzt.
enum ControllerEvent: Sendable {
    case connected(DeviceInfo)
    case disconnected(deviceID: String)
    case sample(InputSample, element: String, kind: ElementKind, deviceID: String)
}

/// Einzige Stelle, die Game-Controller und Hardware-Tastaturen ausliest.
/// GameController erlaubt nur einen Handler pro Gerät; der Hub verteilt jedes
/// Ereignis an alle Zuhörer (Diagnose, Tastenbelegung).
///
/// Gelesen wird über `GCController.physicalInputProfile`, damit auch Elemente
/// auftauchen, die nicht ins Xbox-Standardprofil passen.
@MainActor
final class ControllerHub {
    typealias Listener = @MainActor (ControllerEvent) -> Void

    private struct Attached {
        let device: AnyObject
        let info: DeviceInfo
    }

    private var listeners: [Listener] = []
    private var attached: [ObjectIdentifier: Attached] = [:]
    private var observers: [any NSObjectProtocol] = []

    /// Zuhörer anmelden; bereits verbundene Geräte werden sofort gemeldet.
    func addListener(_ listener: @escaping Listener) {
        listeners.append(listener)
        for entry in attached.values {
            listener(.connected(entry.info))
        }
    }

    private func emit(_ event: ControllerEvent) {
        for listener in listeners {
            listener(event)
        }
    }

    func start() {
        guard observers.isEmpty else { return }
        let names: [Notification.Name] = [
            .GCControllerDidConnect, .GCControllerDidDisconnect,
            .GCKeyboardDidConnect, .GCKeyboardDidDisconnect,
        ]
        observers = names.map { name in
            let isDisconnect = name == .GCControllerDidDisconnect || name == .GCKeyboardDidDisconnect
            return NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                // Das getrennte Gerät explizit entfernen, falls es beim Eintreffen
                // der Meldung noch in GCController.controllers() steht.
                let removed = isDisconnect ? Self.identifier(of: note.object) : nil
                guard let self else { return }
                MainActor.assumeIsolated { self.syncDevices(removing: removed) }
            }
        }
        syncDevices(removing: nil)
    }

    // MARK: Geräte abgleichen

    /// Gleicht die angemeldeten Geräte mit dem aktuellen Systemstand ab.
    private func syncDevices(removing removed: ObjectIdentifier?) {
        var current: [ObjectIdentifier: AnyObject] = [:]
        for controller in GCController.controllers() {
            current[ObjectIdentifier(controller)] = controller
        }
        if let keyboard = GCKeyboard.coalesced {
            current[ObjectIdentifier(keyboard)] = keyboard
        }
        if let removed {
            current[removed] = nil
        }

        for (id, entry) in attached where current[id] == nil {
            detach(entry)
            attached[id] = nil
        }
        for (id, device) in current where attached[id] == nil {
            if let controller = device as? GCController {
                attach(controller)
            } else if let keyboard = device as? GCKeyboard {
                attach(keyboard)
            }
        }
    }

    private func attach(_ controller: GCController) {
        let deviceID = uniqueDeviceID(base: "\(controller.productCategory)|\(controller.vendorName ?? "")")

        let profile = controller.physicalInputProfile
        var names: [ObjectIdentifier: String] = [:]
        var elements: [ElementInfo] = []
        for name in profile.elements.keys.sorted() {
            guard let element = profile.elements[name], names[ObjectIdentifier(element)] == nil else { continue }
            names[ObjectIdentifier(element)] = name
            elements.append(Self.info(for: element, name: name))
            // Für die Diagnose auch Tasten mit Systemgeste (Home, Teilen) mitlesen.
            // Die Systemfunktion bleibt dabei aktiv.
            if element.isBoundToSystemGesture {
                element.preferredSystemGestureState = .alwaysReceive
            }
        }

        var profiles: [String] = []
        if controller.extendedGamepad != nil { profiles.append("extendedGamepad") }
        if controller.microGamepad != nil { profiles.append("microGamepad") }
        if controller.motion != nil { profiles.append("motion") }

        let info = DeviceInfo(
            id: deviceID,
            name: controller.vendorName ?? "Unbekannter Controller",
            category: controller.productCategory,
            profiles: profiles,
            battery: Self.batteryText(controller.battery),
            elements: elements
        )
        attached[ObjectIdentifier(controller)] = Attached(device: controller, info: info)
        emit(.connected(info))

        controller.handlerQueue = .main
        profile.valueDidChangeHandler = { [weak self] _, element in
            // Teil-Elemente (z. B. eine Achse eines Sticks) dem bekannten
            // Eltern-Element zuordnen.
            var target = element
            if names[ObjectIdentifier(element)] == nil,
               let parent = element.collection,
               names[ObjectIdentifier(parent)] != nil {
                target = parent
            }
            guard let sample = Self.sample(of: target) else { return }
            let name = names[ObjectIdentifier(target)] ?? Self.fallbackName(of: target)
            let kind = Self.kind(of: target)
            MainActor.assumeIsolated {
                self?.emit(.sample(sample, element: name, kind: kind, deviceID: deviceID))
            }
        }
    }

    private func attach(_ keyboard: GCKeyboard) {
        let deviceID = uniqueDeviceID(base: "keyboard")

        // Die Tastatur meldet über 100 Tasten; sie erscheinen erst beim Drücken.
        let info = DeviceInfo(
            id: deviceID,
            name: keyboard.vendorName ?? "Hardware-Tastatur",
            category: keyboard.productCategory,
            profiles: ["keyboard"]
        )
        attached[ObjectIdentifier(keyboard)] = Attached(device: keyboard, info: info)
        emit(.connected(info))

        keyboard.handlerQueue = .main
        keyboard.keyboardInput?.keyChangedHandler = { [weak self] _, button, keyCode, isPressed in
            let name = HIDKeyNames.displayName(for: keyCode.rawValue)
            let sample = InputSample.button(isPressed: isPressed, value: button.value)
            MainActor.assumeIsolated {
                self?.emit(.sample(sample, element: name, kind: .key, deviceID: deviceID))
            }
        }
    }

    private func detach(_ entry: Attached) {
        if let controller = entry.device as? GCController {
            controller.physicalInputProfile.valueDidChangeHandler = nil
        } else if let keyboard = entry.device as? GCKeyboard {
            keyboard.keyboardInput?.keyChangedHandler = nil
        }
        emit(.disconnected(deviceID: entry.info.id))
    }

    /// Gleiche Geräte (z. B. zwei identische Controller) unterscheidbar machen.
    private func uniqueDeviceID(base: String) -> String {
        let used = Set(attached.values.map(\.info.id))
        var candidate = base
        var counter = 2
        while used.contains(candidate) {
            candidate = "\(base) #\(counter)"
            counter += 1
        }
        return candidate
    }

    // MARK: Übersetzung GameController → AnatomyCore

    nonisolated private static func identifier(of object: Any?) -> ObjectIdentifier? {
        if let controller = object as? GCController { return ObjectIdentifier(controller) }
        if let keyboard = object as? GCKeyboard { return ObjectIdentifier(keyboard) }
        return nil
    }

    nonisolated private static func info(for element: GCControllerElement, name: String) -> ElementInfo {
        ElementInfo(
            name: name,
            kind: kind(of: element),
            localizedName: element.localizedName,
            symbolName: element.sfSymbolsName,
            aliases: element.aliases.sorted(),
            isAnalog: element.isAnalog,
            isBoundToSystemGesture: element.isBoundToSystemGesture
        )
    }

    nonisolated private static func kind(of element: GCControllerElement) -> ElementKind {
        switch element {
        case is GCControllerDirectionPad: .directionPad
        case is GCControllerButtonInput: .button
        case is GCControllerAxisInput: .axis
        case is GCControllerTouchpad: .touchpad
        default: .other
        }
    }

    nonisolated private static func sample(of element: GCControllerElement) -> InputSample? {
        switch element {
        case let pad as GCControllerDirectionPad:
            .pad(x: pad.xAxis.value, y: pad.yAxis.value)
        case let button as GCControllerButtonInput:
            .button(isPressed: button.isPressed, value: button.value)
        case let axis as GCControllerAxisInput:
            .axis(axis.value)
        case let touchpad as GCControllerTouchpad:
            .pad(x: touchpad.touchSurface.xAxis.value, y: touchpad.touchSurface.yAxis.value)
        default:
            nil
        }
    }

    nonisolated private static func fallbackName(of element: GCControllerElement) -> String {
        element.localizedName ?? element.aliases.sorted().first ?? "Unbekanntes Element"
    }

    nonisolated private static func batteryText(_ battery: GCDeviceBattery?) -> String? {
        guard let battery else { return nil }
        let percent = Int((battery.batteryLevel * 100).rounded())
        let state = switch battery.batteryState {
        case .charging: "lädt"
        case .discharging: "entlädt"
        case .full: "voll"
        default: "Zustand unbekannt"
        }
        return "\(percent) %, \(state)"
    }
}
