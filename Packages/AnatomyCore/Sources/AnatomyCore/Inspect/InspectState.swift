import Foundation

/// Lage des Modells relativ zu seinem Abstellpunkt.
public struct ModelTransform: Hashable, Sendable {
    /// Drehung um die Hochachse (Radiant).
    public var yaw: Float = 0
    /// Neigung um die Querachse aus Sicht des Betrachters (Radiant), positiv =
    /// Oberseite zum Betrachter, begrenzt auf ±`maxPitch`.
    public var pitch: Float = 0
    public var scale: Float = 1
    /// Verschiebung auf der Tischebene (x, z) in Metern.
    public var offset = SIMD2<Float>(0, 0)

    public static let maxPitch: Float = .pi / 3
    public static let scaleRange: ClosedRange<Float> = 0.25...4

    public init() {}
}

/// Zustand des Inspizieren-Modus. Reine Logik; die App zeichnet ihn in SceneKit
/// und liefert Blickziel, Zeit und Kamerarichtung.
public struct InspectState: Sendable {
    public enum Phase: Hashable, Sendable {
        /// Tischfläche suchen, Modell folgt dem Fadenkreuz.
        case placing
        case placed
    }

    public enum Feedback: Hashable, Sendable {
        case ok
        /// Aktion passt gerade nicht (z. B. kein Ziel) – die App gibt Fehler-Feedback.
        case rejected
    }

    public static let rotationSpeed: Float = .pi / 2       // 90° pro Sekunde
    public static let pitchSpeed: Float = .pi / 3          // 60° pro Sekunde
    public static let zoomFactorPerSecond: Float = 1.8
    public static let moveSpeed: Float = 0.25              // m/s

    /// Muskeln der Region, von oberflächlich nach tief.
    public let muscles: [Muscle]
    public let deepestLayer: Int

    public private(set) var phase: Phase = .placing
    /// Muskeln mit kleinerer Schicht sind ausgeblendet (1 = alle sichtbar).
    public private(set) var minLayer = 1
    public private(set) var showBones = true
    /// Ausgeblendete Muskeln, zuletzt ausgeblendeter am Ende.
    public private(set) var hidden: [String] = []
    public private(set) var isolated: String?
    public private(set) var selected: String?
    public private(set) var detailOpen = false
    public var transform = ModelTransform()

    /// - Parameter placed: `true`, wenn das Modell schon steht (z. B. nach einem Regionswechsel).
    public init(muscles: [Muscle], placed: Bool = false) {
        self.muscles = muscles
        self.deepestLayer = muscles.map(\.layer).max() ?? 1
        if placed {
            phase = .placed
        }
    }

    // MARK: Abfragen

    public func isVisible(_ muscleID: String) -> Bool {
        guard let muscle = muscles.first(where: { $0.id == muscleID }) else { return false }
        if hidden.contains(muscleID) { return false }
        if let isolated { return muscleID == isolated }
        return muscle.layer >= minLayer
    }

    public var visibleMuscles: [Muscle] {
        muscles.filter { isVisible($0.id) }
    }

    public var selectedMuscle: Muscle? {
        selected.flatMap { id in muscles.first { $0.id == id } }
    }

    /// Kurzbeschreibung der Sichtbarkeit für die Statuszeile.
    public var visibilitySummary: String {
        var parts: [String] = []
        if let isolated, let muscle = muscles.first(where: { $0.id == isolated }) {
            parts.append("nur \(muscle.latin)")
        } else if minLayer == 1 {
            parts.append("alle Schichten")
        } else if minLayer == deepestLayer {
            parts.append("nur Schicht \(minLayer)")
        } else {
            parts.append("ab Schicht \(minLayer)")
        }
        if !hidden.isEmpty {
            parts.append("\(hidden.count) ausgeblendet")
        }
        parts.append(showBones ? "Knochen an" : "Knochen aus")
        return parts.joined(separator: ", ")
    }

    // MARK: Aktionen

    /// Verarbeitet eine einzelne Aktion.
    /// - Parameter canPlace: ob das Fadenkreuz gerade eine Fläche trifft.
    @discardableResult
    public mutating func handle(_ action: InputAction, canPlace: Bool = false) -> Feedback {
        if phase == .placing {
            switch action {
            case .confirm:
                guard canPlace else { return .rejected }
                phase = .placed
                return .ok
            case .replaceModel:
                return .ok
            default:
                return .rejected
            }
        }

        switch action {
        case .confirm:
            guard selected != nil else { return .rejected }
            detailOpen.toggle()
        case .back:
            if detailOpen {
                detailOpen = false
            } else if isolated != nil {
                isolated = nil
            } else if let last = hidden.popLast() {
                selected = last
            } else {
                return .rejected
            }
        case .hideTarget:
            guard let target = selected else { return .rejected }
            hidden.append(target)
            if isolated == target { isolated = nil }
            selected = nil
            detailOpen = false
        case .isolateTarget:
            if isolated != nil {
                isolated = nil
            } else if let target = selected {
                isolated = target
            } else {
                return .rejected
            }
        case .cycleLayers:
            isolated = nil
            minLayer = minLayer >= deepestLayer ? 1 : minLayer + 1
            dropInvisibleSelection()
        case .toggleBones:
            showBones.toggle()
        case .selectNext, .selectPrevious:
            let visible = visibleMuscles
            guard !visible.isEmpty else { return .rejected }
            let step = action == .selectNext ? 1 : -1
            if let current = selected, let index = visible.firstIndex(where: { $0.id == current }) {
                selected = visible[(index + step + visible.count) % visible.count].id
            } else {
                selected = step > 0 ? visible.first?.id : visible.last?.id
            }
        case .replaceModel:
            phase = .placing
            detailOpen = false
            transform.offset = .zero
        case .modeMenu:
            return .ok
        case .rotate, .zoomIn, .zoomOut, .move, .navigate, .resetToDefaults,
             .next, .previous, .nextRegion, .previousRegion, .rate:
            return .rejected
        }
        return .ok
    }

    /// Das Fadenkreuz zeigt auf diesen Muskel (oder auf nichts). Bei offener
    /// Detailkarte bleibt die Auswahl stehen, damit die Karte nicht springt.
    public mutating func gaze(at muscleID: String?) {
        guard phase == .placed, !detailOpen, let muscleID, isVisible(muscleID) else { return }
        selected = muscleID
    }

    /// Fortlaufende Aktionen anwenden.
    /// - Parameters:
    ///   - cameraForward: Blickrichtung der Kamera auf der Tischebene (x, z), für „Verschieben“.
    public mutating func update(held: Set<InputAction>, dt: TimeInterval, cameraForward: SIMD2<Float>) {
        guard phase == .placed, dt > 0 else { return }
        let dt = Float(dt)
        for action in held {
            switch action {
            case .rotate(.left): transform.yaw -= Self.rotationSpeed * dt
            case .rotate(.right): transform.yaw += Self.rotationSpeed * dt
            // Hoch kippt die Oberseite zum Betrachter (Blick von oben).
            case .rotate(.up): transform.pitch += Self.pitchSpeed * dt
            case .rotate(.down): transform.pitch -= Self.pitchSpeed * dt
            case .zoomIn: transform.scale *= pow(Self.zoomFactorPerSecond, dt)
            case .zoomOut: transform.scale /= pow(Self.zoomFactorPerSecond, dt)
            case let .move(direction):
                let length = (cameraForward * cameraForward).sum().squareRoot()
                guard length > 0.001 else { continue }
                let forward = cameraForward / length
                let right = SIMD2(-forward.y, forward.x)
                let delta: SIMD2<Float> = switch direction {
                case .up: forward
                case .down: -forward
                case .left: -right
                case .right: right
                }
                transform.offset += delta * Self.moveSpeed * dt
            default:
                break
            }
        }
        transform.pitch = min(max(transform.pitch, -ModelTransform.maxPitch), ModelTransform.maxPitch)
        transform.scale = min(max(transform.scale, ModelTransform.scaleRange.lowerBound), ModelTransform.scaleRange.upperBound)
    }

    private mutating func dropInvisibleSelection() {
        if let selected, !isVisible(selected) {
            self.selected = nil
            detailOpen = false
        }
    }
}
