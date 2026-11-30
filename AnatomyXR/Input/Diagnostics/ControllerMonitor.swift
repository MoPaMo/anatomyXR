import AnatomyCore
import Foundation
import Observation

/// Zustand des Diagnose-Screens; bekommt alle Eingaben vom `ControllerHub`.
@MainActor
@Observable
final class ControllerMonitor {
    private(set) var diagnostics = InputDiagnostics()

    init(hub: ControllerHub) {
        hub.addListener { [weak self] event in
            self?.receive(event)
        }
    }

    func clearLog() {
        diagnostics.clearLog()
    }

    func report() -> String {
        diagnostics.report(generatedAt: .now, timeZone: .current)
    }

    private func receive(_ event: ControllerEvent) {
        switch event {
        case let .connected(info):
            diagnostics.connect(info, at: .now)
        case let .disconnected(deviceID):
            diagnostics.disconnect(deviceID: deviceID, at: .now)
        case let .sample(sample, element, kind, deviceID):
            // Erst auf einer Kopie prüfen, damit SwiftUI nur bei sichtbaren
            // Änderungen neu zeichnet (Sticks senden sehr viele Werte).
            var copy = diagnostics
            if copy.ingest(sample, element: element, deviceID: deviceID, kind: kind, at: .now) {
                diagnostics = copy
            }
        }
    }
}
