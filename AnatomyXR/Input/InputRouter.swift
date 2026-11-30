import AnatomyCore
import Foundation

/// Übersetzt Controller-Ereignisse anhand der Belegung in App-Aktionen.
/// Einzelaktionen gehen an `onAction`; fortlaufende (gehaltene) Aktionen
/// fragt die Szene pro Frame über `heldActions` ab.
@MainActor
final class InputRouter {
    var onAction: ((InputAction) -> Void)?

    private var interpreter: ButtonInterpreter
    private var directionPad: [String: Set<GameButton>] = [:]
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
                    deliver(interpreter.release(button, at: .now))
                }
                for button in now.subtracting(before) {
                    deliver(interpreter.press(button, at: .now))
                }
            } else if let button = GameButton(elementName: element), case let .button(isPressed, _) = sample {
                deliver(isPressed ? interpreter.press(button, at: .now) : interpreter.release(button, at: .now))
            }
        }
    }

    private func deliver(_ actions: [InputAction]) {
        for action in actions {
            onAction?(action)
        }
    }
}
