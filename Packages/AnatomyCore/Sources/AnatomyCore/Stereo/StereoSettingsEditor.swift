import Foundation

/// Bearbeiten der Brillen-Einstellungen mit dem Controller: Steuerkreuz hoch/
/// runter wählt eine Zeile, links/rechts ändert den Wert, A schaltet um.
public struct StereoSettingsEditor: Sendable {
    public enum Item: String, CaseIterable, Sendable {
        case displayMode, background, cameraSize, grid
        case ipd, lensSeparation, verticalOffset, fieldOfView
        case distortion, k1, k2, hudDistance
    }

    public struct Row: Hashable, Sendable {
        public var item: Item
        public var label: String
        public var value: String
        public var isSelected: Bool
    }

    private static let toggles: Set<Item> = [.displayMode, .background, .cameraSize, .grid, .distortion]

    public private(set) var settings: StereoSettings
    public private(set) var selected: Item = .displayMode
    /// Testgitter zum Kalibrieren der Verzerrung (wird nicht gespeichert).
    public private(set) var showGrid = false

    public init(settings: StereoSettings) {
        self.settings = settings
    }

    public var rows: [Row] {
        Item.allCases.map { Row(item: $0, label: label($0), value: value($0), isSelected: $0 == selected) }
    }

    /// - Returns: `.rejected`, wenn sich nichts ändern ließ (z. B. Grenze erreicht).
    @discardableResult
    public mutating func handle(_ action: InputAction) -> InspectState.Feedback {
        switch action {
        case .navigate(.up): return moveSelection(-1)
        case .navigate(.down): return moveSelection(1)
        case .navigate(.left): return change(selected, by: -1)
        case .navigate(.right): return change(selected, by: 1)
        case .confirm:
            // A schaltet nur Ein/Aus-Zeilen um; Zahlen ändern sich nur mit links/rechts.
            return Self.toggles.contains(selected) ? change(selected, by: 1) : .rejected
        case .resetToDefaults:
            let display = settings.displayMode
            settings = .gearVR
            settings.displayMode = display
            return .ok
        default: return .rejected
        }
    }

    private mutating func moveSelection(_ step: Int) -> InspectState.Feedback {
        let items = Item.allCases
        guard let index = items.firstIndex(of: selected) else { return .rejected }
        let next = index + step
        guard items.indices.contains(next) else { return .rejected }
        selected = items[next]
        return .ok
    }

    private mutating func change(_ item: Item, by step: Int) -> InspectState.Feedback {
        let before = settings
        let gridBefore = showGrid
        let s = Double(step)
        switch item {
        case .displayMode: settings.displayMode = settings.displayMode == .hand ? .headset : .hand
        case .background: settings.background = settings.background == .camera ? .darkRoom : .camera
        case .cameraSize: settings.cameraSize = settings.cameraSize == .trueSize ? .fill : .trueSize
        case .grid: showGrid.toggle()
        case .ipd: settings.ipdMM = Self.adjust(settings.ipdMM, by: 0.5 * s, in: 50...75)
        case .lensSeparation: settings.lensSeparationMM = Self.adjust(settings.lensSeparationMM, by: 0.5 * s, in: 50...75)
        case .verticalOffset: settings.verticalOffsetMM = Self.adjust(settings.verticalOffsetMM, by: 0.5 * s, in: -15...15)
        case .fieldOfView: settings.fieldOfViewDegrees = Self.adjust(settings.fieldOfViewDegrees, by: 2 * s, in: 60...120)
        case .distortion: settings.distortionEnabled.toggle()
        case .k1: settings.k1 = Self.adjust(settings.k1, by: 0.02 * s, in: 0...1)
        case .k2: settings.k2 = Self.adjust(settings.k2, by: 0.02 * s, in: 0...1)
        case .hudDistance: settings.hudDistanceM = Self.adjust(settings.hudDistanceM, by: 0.1 * s, in: 0.5...3)
        }
        return settings != before || showGrid != gridBefore ? .ok : .rejected
    }

    /// Schritt mit Rundung (vermeidet 0,30000000000000004) und Grenzen.
    private static func adjust(_ value: Double, by step: Double, in range: ClosedRange<Double>) -> Double {
        let next = ((value + step) * 1000).rounded() / 1000
        return min(max(next, range.lowerBound), range.upperBound)
    }

    private func label(_ item: Item) -> String {
        switch item {
        case .displayMode: "Anzeige"
        case .background: "Hintergrund"
        case .cameraSize: "Kamerabild"
        case .grid: "Testgitter"
        case .ipd: "Augenabstand"
        case .lensSeparation: "Linsenabstand"
        case .verticalOffset: "Linsenhöhe"
        case .fieldOfView: "Sichtfeld"
        case .distortion: "Linsenentzerrung"
        case .k1: "Verzerrung k1"
        case .k2: "Verzerrung k2"
        case .hudDistance: "Text-Abstand"
        }
    }

    private func value(_ item: Item) -> String {
        func mm(_ v: Double) -> String { Self.decimal(v, digits: 1) + " mm" }
        switch item {
        case .displayMode: return settings.displayMode == .hand ? "Hand" : "Brille"
        case .background: return settings.background == .camera ? "Kamerabild" : "VR-Raum"
        case .cameraSize: return settings.cameraSize == .trueSize ? "echte Größe" : "bildfüllend"
        case .grid: return showGrid ? "an" : "aus"
        case .ipd: return mm(settings.ipdMM)
        case .lensSeparation: return mm(settings.lensSeparationMM)
        case .verticalOffset: return mm(settings.verticalOffsetMM)
        case .fieldOfView: return Self.decimal(settings.fieldOfViewDegrees, digits: 0) + "°"
        case .distortion: return settings.distortionEnabled ? "an" : "aus"
        case .k1: return Self.decimal(settings.k1, digits: 2)
        case .k2: return Self.decimal(settings.k2, digits: 2)
        case .hudDistance: return Self.decimal(settings.hudDistanceM, digits: 1) + " m"
        }
    }

    private static func decimal(_ value: Double, digits: Int) -> String {
        String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",")
    }
}
