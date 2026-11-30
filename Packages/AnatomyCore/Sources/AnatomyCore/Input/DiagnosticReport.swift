import Foundation

extension InputDiagnostics {
    /// Textbericht zum Teilen: Geräte, benutzte Elemente und das Protokoll
    /// in zeitlicher Reihenfolge.
    public func report(generatedAt date: Date, timeZone: TimeZone) -> String {
        var lines = [
            "AnatomyXR – Controller-Diagnose",
            "Erstellt: \(InputFormat.dateTime(date, timeZone: timeZone))",
            "",
            "GERÄTE",
        ]

        if devices.isEmpty {
            lines.append("(keine)")
        }
        for device in devices {
            lines.append("• \(device.name) – \(device.isConnected ? "verbunden" : "getrennt")")
            lines.append("  Kategorie: \(device.category)")
            if !device.profiles.isEmpty {
                lines.append("  Profile: \(device.profiles.joined(separator: ", "))")
            }
            if let battery = device.battery {
                lines.append("  Akku: \(battery)")
            }
        }

        for device in devices {
            let used = device.elements.filter { state(for: key(device, $0)).activationCount > 0 }
            lines.append("")
            lines.append("ELEMENTE: \(device.name) (\(used.count) von \(device.elements.count) benutzt)")
            for element in device.elements {
                lines.append("  " + elementLine(element, state: state(for: key(device, element))))
            }
        }

        lines.append("")
        lines.append("PROTOKOLL (älteste zuerst, \(log.count) Einträge)")
        for event in log.reversed() {
            lines.append(event.line(timeZone: timeZone))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func key(_ device: DeviceInfo, _ element: ElementInfo) -> ElementKey {
        ElementKey(deviceID: device.id, element: element.name)
    }

    private func elementLine(_ element: ElementInfo, state: ElementState) -> String {
        var details = ["\(state.activationCount)×", element.kind.displayName]
        if let localized = element.localizedName, localized != element.name {
            details.append("Name: \(localized)")
        }
        let aliases = element.aliases.filter { $0 != element.name }
        if !aliases.isEmpty {
            details.append("Aliase: \(aliases.joined(separator: ", "))")
        }
        if let symbol = element.symbolName {
            details.append("Symbol: \(symbol)")
        }
        if element.isAnalog {
            details.append("analog")
        }
        if element.isBoundToSystemGesture {
            details.append("Systemgeste")
        }
        let marker = state.activationCount > 0 ? "✓" : "·"
        return "\(marker) \(element.name) – \(details.joined(separator: " – "))"
    }
}
