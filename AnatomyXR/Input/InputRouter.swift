import AnatomyCore
import Foundation

/// Übersetzt Controller-Ereignisse anhand der Belegung in App-Aktionen.
/// Einzelaktionen gehen an `onAction`; fortlaufende (gehaltene) Aktionen
/// fragt die Szene pro Frame über `heldActions` ab.
@MainActor
final class InputRouter {
    var onAction: ((InputAction) -> Void)?
    /// Belegungs-Editor: Ist das gesetzt, wird der nächste Tastendruck (mit der
    /// gerade gehaltenen anderen Taste als Modifikator) gemeldet statt ausgeführt.
    var captureNextPress: ((GameButton, GameButton?) -> Void)?

    private var interpreter: ButtonInterpreter
    private var directionPad: [String: Set<GameButton>] = [:]
    /// Physisch gehaltene Tasten (für den Modifikator beim Aufnehmen).
    private var pressed: Set<GameButton> = []
    private var timer: Timer?

    init(hub: ControllerHub, bindings: [InputBinding]) {
        interpreter = ButtonInterpreter(bindings: bindings)
        hub.addListener { [weak self] event in
            self?.receive(event)
        }
        // Lange Drücke sollen schon während des Haltens auslösen.
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.deliver(self.interpreter.tick(at: .now))
            }
        }
    }

    var heldActions: Set<InputAction> {
        interpreter.heldActions
    }

    /// Belegung wechseln (z. B. im Einstellungs-Modus); gehaltene Tasten verfallen.
    var bindings: [InputBinding] {
        get { interpreter.bindings }
        set {
            interpreter.bindings = newValue
            reset()
        }
    }

    /// Alle Tasten als losgelassen behandeln, ohne Aktionen auszulösen.
    func reset() {
        interpreter.reset()
        directionPad.removeAll()
        pressed.removeAll()
    }

    private func press(_ button: GameButton) {
        let held = pressed
        pressed.insert(button)
        if let capture = captureNextPress {
            captureNextPress = nil
            interpreter.reset()
            capture(button, held.subtracting([button]).sorted { $0.rawValue < $1.rawValue }.first)
            return
        }
        deliver(interpreter.press(button, at: .now))
    }

    private func release(_ button: GameButton) {
        pressed.remove(button)
        deliver(interpreter.release(button, at: .now))
    }

    private func receive(_ event: ControllerEvent) {
        switch event {
        case .connected:
            break
        case .disconnected:
            reset()
        case let .sample(sample, element, _, deviceID):
            if element == "Direction Pad", case let .pad(x, y) = sample {
                let now = GameButton.directionPadButtons(x: x, y: y)
                let before = directionPad[deviceID] ?? []
                directionPad[deviceID] = now
                for button in before.subtracting(now) {
                    release(button)
                }
                for button in now.subtracting(before) {
                    press(button)
                }
            } else if let button = GameButton(elementName: element), case let .button(isPressed, _) = sample {
                if isPressed {
                    if !pressed.contains(button) { press(button) }
                } else {
                    release(button)
                }
            }
        }
    }

    private func deliver(_ actions: [InputAction]) {
        for action in actions {
            onAction?(action)
        }
    }
}
