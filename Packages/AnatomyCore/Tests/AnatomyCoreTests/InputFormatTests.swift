import Foundation
import Testing
@testable import AnatomyCore

@Suite("Formatierung")
struct InputFormatTests {
    @Test func numbers() {
        #expect(InputFormat.number(0.5) == "+0,50")
        #expect(InputFormat.number(-0.256) == "-0,26")
        #expect(InputFormat.number(-0.001) == "+0,00")
        #expect(InputFormat.number(0.73, signed: false) == "0,73")
        #expect(InputFormat.seconds(0.4167) == "0,42 s")
    }

    @Test(arguments: [
        (Float(1), Float(0), "rechts"),
        (1, 1, "oben rechts"),
        (0, 1, "oben"),
        (-1, 1, "oben links"),
        (-1, 0, "links"),
        (-1, -1, "unten links"),
        (0, -1, "unten"),
        (1, -1, "unten rechts"),
        (0.9, -0.3, "rechts"),
    ])
    func directions(x: Float, y: Float, expected: String) {
        #expect(InputFormat.direction(x: x, y: y) == expected)
    }

    @Test func restPositionHasNoDirection() {
        #expect(InputFormat.direction(x: 0.1, y: 0.1) == nil)
        #expect(InputFormat.padValue(x: 0, y: 0) == "Ruhelage (x +0,00 · y +0,00)")
    }

    @Test func clockTimeRoundsToMilliseconds() throws {
        let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
        let date = Date(timeIntervalSince1970: 1_764_497_521.234)
        #expect(InputFormat.clockTime(date, timeZone: berlin) == "11:12:01.234")
        #expect(InputFormat.dateTime(date, timeZone: berlin) == "30.11.2025 11:12:01")
        let almostNext = Date(timeIntervalSince1970: 1_764_497_521.9996)
        #expect(InputFormat.clockTime(almostNext, timeZone: berlin) == "11:12:02.000")
    }

    @Test func hidKeyNames() {
        #expect(HIDKeyNames.displayName(for: 0x04) == "A (HID 0x04)")
        #expect(HIDKeyNames.displayName(for: 0x1E) == "1 (HID 0x1E)")
        #expect(HIDKeyNames.displayName(for: 0x27) == "0 (HID 0x27)")
        #expect(HIDKeyNames.displayName(for: 0x3A) == "F1 (HID 0x3A)")
        #expect(HIDKeyNames.displayName(for: 0x4F) == "Pfeil rechts (HID 0x4F)")
        #expect(HIDKeyNames.displayName(for: 0x2C) == "Leertaste (HID 0x2C)")
        #expect(HIDKeyNames.displayName(for: 0x99) == "Taste HID 0x99")
    }
}

@Suite("Bericht")
struct DiagnosticReportTests {
    @Test func reportListsDevicesElementsAndChronologicalLog() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let t0 = Date(timeIntervalSince1970: 1_764_497_521)
        var diagnostics = InputDiagnostics()
        diagnostics.connect(DeviceInfo(
            id: "pad",
            name: "Xbox Wireless Controller",
            category: "Xbox One",
            profiles: ["extendedGamepad", "microGamepad"],
            battery: "80 %, entlädt",
            elements: [
                ElementInfo(name: "Button A", kind: .button, localizedName: "A", symbolName: "a.circle", aliases: ["Button A"]),
                ElementInfo(name: "Button Home", kind: .button, isBoundToSystemGesture: true),
            ]
        ), at: t0)
        diagnostics.ingest(.button(isPressed: true, value: 1), element: "Button A", deviceID: "pad", at: t0 + 1)
        diagnostics.ingest(.button(isPressed: false, value: 0), element: "Button A", deviceID: "pad", at: t0 + 1.25)

        let report = diagnostics.report(generatedAt: t0 + 2, timeZone: utc)
        #expect(report == """
            AnatomyXR – Controller-Diagnose
            Erstellt: 30.11.2025 10:12:03

            GERÄTE
            • Xbox Wireless Controller – verbunden
              Kategorie: Xbox One
              Profile: extendedGamepad, microGamepad
              Akku: 80 %, entlädt

            ELEMENTE: Xbox Wireless Controller (1 von 2 benutzt)
              ✓ Button A – 1× – Taste – Name: A – Symbol: a.circle
              · Button Home – 0× – Taste – Systemgeste

            PROTOKOLL (älteste zuerst, 3 Einträge)
            10:12:01.000  Xbox Wireless Controller  verbunden
            10:12:02.000  Xbox Wireless Controller  Button A  gedrückt
            10:12:02.250  Xbox Wireless Controller  Button A  losgelassen nach 0,25 s

            """)
    }
}
