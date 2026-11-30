import ARKit
import AnatomyCore
import SceneKit
import UIKit

/// Szene des Inspizieren-Modus, unabhängig von der Darstellung: Mono
/// (`InspectController`, ARSCNView) und Stereo (`StereoController`) zeichnen
/// dieselbe Szene. Pro Frame liefert der Darsteller die Kamerapose; Zielen und
/// Platzieren laufen über einen Strahl aus der Kopfmitte.
@MainActor
final class InspectScene {
    let session = ARSession()
    let scene = SCNScene()
    /// Folgt der Kamera (Kopf); trägt das HUD und im Stereo-Modus die Augen.
    let headNode = SCNNode()
    private(set) var state: InspectState

    /// HUD-Maßstab: 1 = Panels in 0,5 m Abstand (Hand), 2 = 1 m (Brille).
    var hudScale: Float = 1 {
        didSet { hudRoot.scale = SCNVector3(hudScale, hudScale, hudScale) }
    }

    /// Gesetzt, solange die Brillen-Einstellungen offen sind.
    var settingsEditor: StereoSettingsEditor? {
        didSet { refreshSettingsPanel() }
    }

    private let model: AnatomyModel
    private let title: String
    private let heldActions: () -> Set<InputAction>

    // Anker (Abstellpunkt) → Skalierung → Neigung um die Modellmitte → Drehung → Modell
    private let anchorNode = SCNNode()
    private let scaleNode = SCNNode()
    private let tiltNode = SCNNode()
    private let yawNode = SCNNode()
    private var basePosition = SIMD3<Float>(0, 0, 0)

    private let hudRoot = SCNNode()
    private let crosshair = Crosshair()
    private let statusPanel = HUDPanel(alignment: .top)
    private let labelPanel = HUDPanel(alignment: .top)
    private let cardPanel = HUDPanel(alignment: .center)
    private let settingsPanel = HUDPanel(alignment: .center)
    private let gridPanel = HUDPanel(alignment: .center, renderScale: 1)

    private var isRunning = false
    private var canPlace = false
    private var gazeEntry: AnatomyEntry?
    private var placedAt: Date?

    private var appliedVisual: VisualKey?
    private var shownStatus: String?
    private var shownLabel: String?
    private var shownCard: String?

    private static let hintDuration: TimeInterval = 12

    init(catalog: AnatomyCatalog, region: String, title: String, heldActions: @escaping () -> Set<InputAction>) throws {
        model = try AnatomyModel(region: region, catalog: catalog)
        state = InspectState(muscles: catalog.muscles(inRegion: region))
        self.title = title
        self.heldActions = heldActions
        buildScene()
    }

    private func buildScene() {
        let root = scene.rootNode
        root.addChildNode(anchorNode)
        anchorNode.addChildNode(scaleNode)
        scaleNode.addChildNode(tiltNode)
        tiltNode.addChildNode(yawNode)
        yawNode.addChildNode(model.node)
        tiltNode.position = SCNVector3(0, model.height / 2, 0)
        model.node.position = SCNVector3(0, -model.height / 2, 0)
        anchorNode.isHidden = true

        root.addChildNode(headNode)
        headNode.addChildNode(hudRoot)
        crosshair.node.position = SCNVector3(0, 0, -0.5)
        statusPanel.node.position = SCNVector3(0, 0.12, -0.5)
        labelPanel.node.position = SCNVector3(0, -0.015, -0.5)
        cardPanel.node.position = SCNVector3(0, 0, -0.45)
        settingsPanel.node.position = SCNVector3(0, 0, -0.45)
        gridPanel.node.position = SCNVector3(0, 0, -0.5)
        for child in [gridPanel.node, crosshair.node, statusPanel.node, labelPanel.node, cardPanel.node, settingsPanel.node] {
            hudRoot.addChildNode(child)
        }
    }

    // MARK: Ablauf

    func resume() {
        guard !isRunning, ARWorldTrackingConfiguration.isSupported else { return }
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]
        configuration.environmentTexturing = .automatic
        session.run(configuration)
        isRunning = true
    }

    func pause() {
        guard isRunning else { return }
        session.pause()
        isRunning = false
    }

    /// Einzelaktion vom Controller oder per Touch.
    func perform(_ action: InputAction) -> InspectState.Feedback {
        let wasPlacing = state.phase == .placing
        let result = state.handle(action, canPlace: canPlace)
        if wasPlacing, state.phase == .placed {
            placedAt = .now
        }
        return result
    }

    /// Einmal pro Frame aufrufen.
    /// - Parameter cameraTransform: Kamera → Welt, Achsen passend zur Bildschirm-
    ///   ausrichtung (x rechts, y oben, Blick entlang −z).
    func step(dt: TimeInterval, cameraTransform: simd_float4x4) {
        headNode.simdTransform = cameraTransform
        let position = SIMD3(cameraTransform.columns.3.x, cameraTransform.columns.3.y, cameraTransform.columns.3.z)
        let forward3 = -SIMD3(cameraTransform.columns.2.x, cameraTransform.columns.2.y, cameraTransform.columns.2.z)
        let forward = SIMD2<Float>(forward3.x, forward3.z)

        if state.phase == .placing {
            updatePlacementPreview(origin: position, direction: forward3)
        } else {
            anchorNode.isHidden = false
            anchorNode.opacity = 1
        }

        if settingsEditor == nil {
            state.update(held: heldActions(), dt: dt, cameraForward: forward)
        }
        applyTransform(cameraForward: forward)

        gazeEntry = state.phase == .placed && settingsEditor == nil ? gazeTarget(origin: position, direction: forward3) : nil
        if case let .muscle(muscle)? = gazeEntry {
            state.gaze(at: muscle.id)
        }
        refreshVisuals()
    }

    // MARK: Platzieren und Zielen

    private func updatePlacementPreview(origin: SIMD3<Float>, direction: SIMD3<Float>) {
        let query = ARRaycastQuery(origin: origin, direction: direction, allowing: .estimatedPlane, alignment: .horizontal)
        guard let result = session.raycast(query).first else {
            canPlace = false
            anchorNode.isHidden = true
            return
        }
        let column = result.worldTransform.columns.3
        let hit = SIMD3(column.x, column.y, column.z)
        canPlace = true
        basePosition = hit
        anchorNode.isHidden = false
        anchorNode.opacity = 0.55
        // Vorderseite des Modells (+Z) zum Betrachter drehen.
        let toCamera = origin - hit
        if toCamera.x * toCamera.x + toCamera.z * toCamera.z > 0.0001 {
            state.transform.yaw = atan2(toCamera.x, toCamera.z)
        }
    }

    private func gazeTarget(origin: SIMD3<Float>, direction: SIMD3<Float>) -> AnatomyEntry? {
        let from = model.node.simdConvertPosition(origin, from: nil)
        let to = model.node.simdConvertPosition(origin + direction * 5, from: nil)
        let hits = model.node.hitTestWithSegment(
            from: SCNVector3(from.x, from.y, from.z),
            to: SCNVector3(to.x, to.y, to.z),
            options: [
                SCNHitTestOption.ignoreHiddenNodes.rawValue: true,
                SCNHitTestOption.searchMode.rawValue: SCNHitTestSearchMode.closest.rawValue,
            ]
        )
        return hits.first.flatMap { model.entry(for: $0.node) }
    }

    // MARK: Darstellung

    private func applyTransform(cameraForward: SIMD2<Float>) {
        let transform = state.transform
        anchorNode.simdPosition = basePosition + SIMD3(transform.offset.x, 0, transform.offset.y)
        scaleNode.simdScale = SIMD3(repeating: transform.scale)
        yawNode.simdEulerAngles = SIMD3(0, transform.yaw, 0)
        // Neigen um die waagrechte Achse quer zur Blickrichtung: „hoch“ kippt
        // die Oberseite immer zum Betrachter, egal wie das Modell gedreht ist.
        let length = simd_length(cameraForward)
        let right = length > 0.001
            ? SIMD3<Float>(-cameraForward.y / length, 0, cameraForward.x / length)
            : SIMD3<Float>(1, 0, 0)
        tiltNode.simdOrientation = simd_quatf(angle: transform.pitch, axis: right)
    }

    private func refreshVisuals() {
        let visual = VisualKey(state)
        if visual != appliedVisual {
            model.apply(state)
            appliedVisual = visual
        }

        let inSettings = settingsEditor != nil
        var onMuscle = false
        if case .muscle? = gazeEntry {
            onMuscle = true
        }
        crosshair.setTargeted(onMuscle)
        crosshair.node.isHidden = state.detailOpen || inSettings

        let (statusDetail, hint) = statusText()
        let statusKey = "\(inSettings)|\(statusDetail)|\(hint ?? "")"
        if statusKey != shownStatus {
            if inSettings {
                statusPanel.hide()
            } else {
                statusPanel.show(HUDStatusView(title: "Inspizieren – \(title)", detail: statusDetail, hint: hint))
            }
            shownStatus = statusKey
        }

        // Label: was das Fadenkreuz trifft, sonst der zuletzt ausgewählte Muskel.
        let labelEntry: AnatomyEntry? = state.detailOpen || inSettings
            ? nil : (gazeEntry ?? state.selectedMuscle.map { .muscle($0) })
        let labelKey = labelEntry.map { "\($0.latin)|\($0.german)" } ?? ""
        if labelKey != shownLabel {
            if let labelEntry {
                labelPanel.show(HUDLabelView(entry: labelEntry))
            } else {
                labelPanel.hide()
            }
            shownLabel = labelKey
        }

        let cardKey = state.detailOpen && !inSettings ? (state.selected ?? "") : ""
        if cardKey != shownCard {
            if !cardKey.isEmpty, let muscle = state.selectedMuscle {
                cardPanel.show(HUDDetailCard(muscle: muscle))
            } else {
                cardPanel.hide()
            }
            shownCard = cardKey
        }
    }

    private func refreshSettingsPanel() {
        guard let editor = settingsEditor else {
            settingsPanel.hide()
            gridPanel.hide()
            return
        }
        settingsPanel.show(HUDSettingsCard(rows: editor.rows))
        if editor.showGrid {
            if gridPanel.node.isHidden {
                gridPanel.show(HUDGridView())
            }
        } else {
            gridPanel.hide()
        }
    }

    private func statusText() -> (String, String?) {
        switch state.phase {
        case .placing:
            return canPlace
                ? ("Fläche gefunden – A drücken zum Abstellen", nil)
                : ("Tischfläche anvisieren …", "Kopf bzw. iPhone langsam über die Fläche bewegen")
        case .placed:
            let showHint = placedAt.map { Date.now.timeIntervalSince($0) < Self.hintDuration } ?? false
            return (state.visibilitySummary,
                    showHint ? "Steuerkreuz drehen · LB + Kreuz zoomen · RB + Kreuz verschieben" : nil)
        }
    }
}

/// Was sich auf Sichtbarkeit und Hervorhebung auswirkt.
private struct VisualKey: Equatable {
    var selected: String?
    var hidden: [String]
    var isolated: String?
    var minLayer: Int
    var showBones: Bool

    init(_ state: InspectState) {
        selected = state.selected
        hidden = state.hidden
        isolated = state.isolated
        minLayer = state.minLayer
        showBones = state.showBones
    }
}
