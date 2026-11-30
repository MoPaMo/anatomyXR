import Foundation
import Testing
@testable import AnatomyCore

private let t0 = Date(timeIntervalSince1970: 1_764_497_521) // 30.11.2025 10:12:01 UTC

private func pad() -> DeviceInfo {
    DeviceInfo(
        id: "pad",
        name: "Xbox Wireless Controller",
        category: "Xbox One",
        profiles: ["extendedGamepad"],
        elements: [
            ElementInfo(name: "Button A", kind: .button, symbolName: "a.circle"),
            ElementInfo(name: "Left Thumbstick", kind: .directionPad, isAnalog: true),
            ElementInfo(name: "Direction Pad", kind: .directionPad),
        ]
    )
}

private func connected() -> InputDiagnostics {
    var diagnostics = InputDiagnostics()
    diagnostics.connect(pad(), at: t0)
    return diagnostics
}

private func released(_ event: InputEvent) -> (held: TimeInterval, isLong: Bool)? {
    if case let .released(held, isLong) = event.kind { return (held, isLong) }
    return nil
}

private let buttonA = ElementKey(deviceID: "pad", element: "Button A")
private let stick = ElementKey(deviceID: "pad", element: "Left Thumbstick")

@Suite("Tasten")
struct ButtonTests {
    @Test func pressAndReleaseAreLoggedWithDuration() throws {
        var diagnostics = connected()
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0)
        #expect(diagnostics.state(for: buttonA).isActive)
        #expect(diagnostics.state(for: buttonA).valueText == "gedrückt")

        diagnostics.ingest(.button(isPressed: false, value: 0), element: "Button A", deviceID: "pad", at: t0 + 0.2)
        #expect(diagnostics.log.count == 3)
        #expect(diagnostics.log[1].kind == .pressed(value: 1))
        #expect(diagnostics.log[2].kind == .connected)
        let (held, isLong) = try #require(released(diagnostics.log[0]))
        #expect(abs(held - 0.2) < 0.001)
        #expect(!isLong)
        #expect(diagnostics.log[0].summary == "losgelassen nach 0,20 s")
        #expect(diagnostics.state(for: buttonA).activationCount == 1)
        #expect(!diagnostics.state(for: buttonA).isActive)
        #expect(diagnostics.lastElementEvent?.element == "Button A")
    }

    @Test func longPressIsMarked() throws {
        var diagnostics = connected()
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0)
        diagnostics.ingest(.button(isPressed: false, value: 0), element: "Button A", deviceID: "pad", at: t0 + 0.8)
        #expect(try #require(released(diagnostics.log[0])).isLong)
        #expect(diagnostics.log[0].summary == "losgelassen nach 0,80 s – langer Druck")
    }

    @Test func repeatedSampleChangesNothing() {
        var diagnostics = connected()
        let first = diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0)
        let repeated = diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0 + 0.1)
        #expect(first)
        #expect(!repeated)
        #expect(diagnostics.log.count == 2)
    }

    @Test func analogTriggerShowsValueWithoutExtraEvents() {
        var diagnostics = connected()
        let trigger = ElementKey(deviceID: "pad", element: "Right Trigger")
        diagnostics.ingest(.button(isPressed: false, value: 0.3), element: "Right Trigger", deviceID: "pad", at: t0)
        #expect(diagnostics.state(for: trigger).valueText == "0,30")
        #expect(diagnostics.log.count == 1)

        diagnostics.ingest(.button(isPressed: true, value: 0.6), element: "Right Trigger", deviceID: "pad", at: t0)
        #expect(diagnostics.log[0].summary == "gedrückt (Wert 0,60)")
    }
}

@Suite("Analoge Elemente")
struct AnalogTests {
    @Test func movementInsideDeadzoneIsIgnored() {
        var diagnostics = connected()
        let changed = diagnostics.ingest(.pad(x: 0.05, y: -0.1), element: "Left Thumbstick", deviceID: "pad", at: t0)
        #expect(!changed)
        #expect(diagnostics.log.count == 1)
        #expect(diagnostics.state(for: stick).activationCount == 0)
    }

    @Test func leavingRestMovingAndReturningAreLogged() {
        var diagnostics = connected()
        diagnostics.ingest(.pad(x: 0.5, y: 0), element: "Left Thumbstick", deviceID: "pad", at: t0)
        // Kleine Änderung: Anzeige ja, Protokoll nein.
        let changed = diagnostics.ingest(.pad(x: 0.6, y: 0), element: "Left Thumbstick", deviceID: "pad", at: t0)
        #expect(changed)
        #expect(diagnostics.log.count == 2)
        #expect(diagnostics.state(for: stick).valueText == "rechts (x +0,60 · y +0,00)")
        // Große Änderung gegenüber dem zuletzt protokollierten Punkt (0.5, 0).
        diagnostics.ingest(.pad(x: 0.5, y: 0.5), element: "Left Thumbstick", deviceID: "pad", at: t0)
        diagnostics.ingest(.pad(x: 0, y: 0), element: "Left Thumbstick", deviceID: "pad", at: t0)

        #expect(diagnostics.log.map(\.kind) == [
            .centered,
            .moved(x: 0.5, y: 0.5),
            .moved(x: 0.5, y: 0),
            .connected,
        ])
        #expect(diagnostics.log[1].summary == "oben rechts (x +0,50 · y +0,50)")
        #expect(diagnostics.state(for: stick).activationCount == 1)
        #expect(diagnostics.state(for: stick).valueText == "–")
    }

    @Test func singleAxis() {
        var diagnostics = connected()
        diagnostics.ingest(.axis(-0.75), element: "Throttle", deviceID: "pad", at: t0)
        #expect(diagnostics.log[0].summary == "Wert -0,75")
        #expect(diagnostics.device(withID: "pad")?.elements.last?.kind == .axis)
    }
}

@Suite("Geräte und Protokoll")
struct DeviceTests {
    @Test func inputFromUnknownDeviceIsIgnored() {
        var diagnostics = connected()
        let changed = diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "other", at: t0)
        #expect(!changed)
        #expect(diagnostics.log.count == 1)
    }

    @Test func unknownElementsAreAddedWithGivenKind() {
        var diagnostics = InputDiagnostics()
        diagnostics.connect(DeviceInfo(id: "kb", name: "Tastatur", category: "Tastatur"), at: t0)
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Leertaste (HID 0x2C)", deviceID: "kb", kind: .key, at: t0)
        #expect(diagnostics.device(withID: "kb")?.elements.map(\.kind) == [.key])
    }

    @Test func disconnectReleasesActiveElementsAndReconnectKeepsCounts() {
        var diagnostics = connected()
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0)
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Extra", deviceID: "pad", at: t0)
        diagnostics.disconnect(deviceID: "pad", at: t0 + 1)

        #expect(!diagnostics.state(for: buttonA).isActive)
        #expect(diagnostics.connectedDevices.isEmpty)
        #expect(diagnostics.log[0].summary == "getrennt")
        // Getrennte Geräte nehmen keine Eingaben an.
        let changed = diagnostics.ingest(.button(isPressed: false, value: 0), element: "Button A", deviceID: "pad", at: t0 + 2)
        #expect(!changed)

        diagnostics.connect(pad(), at: t0 + 3)
        #expect(diagnostics.devices.count == 1)
        #expect(diagnostics.state(for: buttonA).activationCount == 1)
        #expect(diagnostics.device(withID: "pad")?.elements.map(\.name).contains("Extra") == true)

        // Nach dem Neuverbinden beginnt ein Druck sauber von vorn.
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0 + 4)
        #expect(diagnostics.log[0].kind == .pressed(value: 1))
    }

    @Test func logIsLimited() {
        var settings = InputDiagnostics.Settings()
        settings.logLimit = 3
        var diagnostics = InputDiagnostics(settings: settings)
        diagnostics.connect(pad(), at: t0)
        for index in 0..<4 {
            let time = t0 + Double(index)
            diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: time)
            diagnostics.ingest(.button(isPressed: false, value: 0), element: "Button A", deviceID: "pad", at: time + 0.1)
        }
        #expect(diagnostics.log.count == 3)
        #expect(diagnostics.log.map(\.id) == [9, 8, 7])
    }

    @Test func clearLogResetsCountsButKeepsDevices() {
        var diagnostics = connected()
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0)
        diagnostics.clearLog()
        #expect(diagnostics.log.isEmpty)
        #expect(diagnostics.state(for: buttonA).activationCount == 0)
        #expect(diagnostics.state(for: buttonA).isActive)
        #expect(diagnostics.devices.count == 1)
    }
}
