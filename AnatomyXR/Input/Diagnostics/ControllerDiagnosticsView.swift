import AnatomyCore
import SwiftUI
import UIKit

/// Meilenstein 1: zeigt jede empfangene Controller-Eingabe live an.
struct ControllerDiagnosticsView: View {
    @Environment(ControllerMonitor.self) private var monitor
    @State private var report: ReportText?

    var body: some View {
        let diagnostics = monitor.diagnostics
        let lastEvent = diagnostics.lastElementEvent

        List {
            Section {
                LastInputView(event: lastEvent, element: lastEvent.flatMap { element(for: $0, in: diagnostics) })
            }

            Section("Geräte") {
                if diagnostics.devices.isEmpty {
                    Text("Kein Controller verbunden. Controller unter Einstellungen › Bluetooth koppeln; er erscheint dann automatisch hier.")
                        .foregroundStyle(.secondary)
                }
                ForEach(diagnostics.devices) { device in
                    DeviceRow(device: device)
                }
            }

            ForEach(diagnostics.connectedDevices) { device in
                Section("Elemente – \(device.name)") {
                    ForEach(device.elements) { element in
                        let key = ElementKey(deviceID: device.id, element: element.name)
                        let isLast = lastEvent?.deviceID == device.id && lastEvent?.element == element.name
                        ElementRow(element: element, state: diagnostics.state(for: key), isHighlighted: isLast)
                    }
                }
            }

            Section("Protokoll (neueste zuerst)") {
                if diagnostics.log.isEmpty {
                    Text("Noch keine Eingaben.")
                        .foregroundStyle(.secondary)
                }
                ForEach(diagnostics.log) { event in
                    LogRow(event: event)
                }
            }
        }
        .navigationTitle("Controller-Diagnose")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Leeren", systemImage: "trash") {
                    monitor.clearLog()
                }
                Button("Bericht", systemImage: "doc.text") {
                    report = ReportText(text: monitor.report())
                }
            }
        }
        .sheet(item: $report) { report in
            ReportView(text: report.text)
        }
        .onAppear {
            monitor.start()
            // In der Brille zählen Gamepad-Eingaben nicht als Berührung.
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func element(for event: InputEvent, in diagnostics: InputDiagnostics) -> ElementInfo? {
        diagnostics.device(withID: event.deviceID)?.elements.first { $0.name == event.element }
    }
}

private struct ReportText: Identifiable {
    let id = UUID()
    let text: String
}

// MARK: - Zeilen

private struct LastInputView: View {
    let event: InputEvent?
    let element: ElementInfo?

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: element.map(ElementSymbol.name(for:)) ?? "gamecontroller")
                .font(.system(size: 44))
                .frame(width: 64)
                .foregroundStyle(event == nil ? Color.secondary : Color.accentColor)
            VStack(alignment: .leading, spacing: 4) {
                if let event, let name = event.element {
                    Text(name)
                        .font(.title2.bold())
                    Text(event.summary)
                        .font(.headline)
                    Text(event.deviceName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Drücke eine Taste am Controller")
                        .font(.headline)
                    Text("Die zuletzt erkannte Eingabe erscheint hier groß.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct DeviceRow: View {
    let device: DeviceInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(device.name)
                    .font(.headline)
                Spacer()
                Label(device.isConnected ? "verbunden" : "getrennt",
                      systemImage: device.isConnected ? "checkmark.circle.fill" : "xmark.circle")
                    .font(.caption)
                    .foregroundStyle(device.isConnected ? Color.green : Color.secondary)
            }
            Text("Kategorie: \(device.category)")
            if !device.profiles.isEmpty {
                Text("Profile: \(device.profiles.joined(separator: ", "))")
            }
            if let battery = device.battery {
                Text("Akku: \(battery)")
            }
        }
        .font(.subheadline)
    }
}

private struct ElementRow: View {
    let element: ElementInfo
    let state: ElementState
    let isHighlighted: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: ElementSymbol.name(for: element))
                .font(.title2)
                .frame(width: 36)
                .foregroundStyle(state.isActive ? Color.accentColor : Color.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text(element.name)
                    .font(.body.weight(state.isActive ? .bold : .regular))
                if let localized = element.localizedName, localized != element.name {
                    Text(localized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                let aliases = element.aliases.filter { $0 != element.name }
                if !aliases.isEmpty {
                    Text("Aliase: \(aliases.joined(separator: ", "))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if element.isBoundToSystemGesture {
                    Label("Systemgeste – nicht belegen", systemImage: "exclamationmark.triangle")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(state.valueText)
                    .font(.callout.monospacedDigit())
                    .multilineTextAlignment(.trailing)
                Text("\(state.activationCount)×")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .listRowBackground(isHighlighted || state.isActive ? Color.accentColor.opacity(0.18) : nil)
    }
}

private struct LogRow: View {
    let event: InputEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(InputFormat.clockTime(event.time, timeZone: .current))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(event.deviceName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline) {
                if let element = event.element {
                    Text(element)
                        .font(.callout.bold())
                }
                Text(event.summary)
                    .font(.callout)
            }
        }
    }
}

/// SF-Symbol für ein Element; das Framework liefert für bekannte
/// Controller passende Symbole (z. B. `a.circle`).
private enum ElementSymbol {
    static func name(for element: ElementInfo) -> String {
        if let symbol = element.symbolName { return symbol }
        return switch element.kind {
        case .button: "circle.circle"
        case .axis: "arrow.left.and.right"
        case .directionPad: "dpad"
        case .touchpad: "hand.point.up.left"
        case .key: "keyboard"
        case .other: "questionmark.circle"
        }
    }
}

// MARK: - Bericht

private struct ReportView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Diagnose-Bericht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Kopieren", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = text
                    }
                    ShareLink(item: text)
                }
            }
        }
    }
}
