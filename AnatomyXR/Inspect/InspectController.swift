import ARKit
import AnatomyCore
import SceneKit
import UIKit

/// Inspizieren-Modus (mono): AR-Ansicht, Modell auf einer Fläche abstellen,
/// mit dem Controller drehen/zoomen/verschieben, Muskeln per Fadenkreuz
/// anvisieren. Die Logik steckt in `InspectState`, hier wird nur gezeichnet.
@MainActor
final class InspectController: NSObject {
    let sceneView = ARSCNView(frame: .zero)
    private(set) var state: InspectState

    private let model: AnatomyModel
    private let title: String
    private let heldActions: () -> Set<InputAction>

    // Anker (Abstellpunkt) → Skalierung → Neigung um die Modellmitte → Drehung → Modell
    private let anchorNode = SCNNode()
    private let scaleNode = SCNNode()
    private let tiltNode = SCNNode()
    private let yawNode = SCNNode()
    private var basePosition = SIMD3<Float>(0, 0, 0)

    // HUD, an der Kamera befestigt
    private let hudRoot = SCNNode()
    private let crosshair = Crosshair()
    private let statusPanel = HUDPanel(alignment: .top)
    private let labelPanel = HUDPanel(alignment: .top)
    private let cardPanel = HUDPanel(alignment: .center)

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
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
        super.init()
        buildScene()
    }

    private func buildScene() {
        sceneView.scene = SCNScene()
        sceneView.autoenablesDefaultLighting = true
        sceneView.automaticallyUpdatesLighting = true

        sceneView.scene.rootNode.addChildNode(anchorNode)
        anchorNode.addChildNode(scaleNode)
        scaleNode.addChildNode(tiltNode)
        tiltNode.addChildNode(yawNode)
        yawNode.addChildNode(model.node)
        tiltNode.position = SCNVector3(0, model.height / 2, 0)
        model.node.position = SCNVector3(0, -model.height / 2, 0)
        anchorNode.isHidden = true

        crosshair.node.position = SCNVector3(0, 0, -0.5)
        statusPanel.node.position = SCNVector3(0, 0.12, -0.5)
        labelPanel.node.position = SCNVector3(0, -0.015, -0.5)
        cardPanel.node.position = SCNVector3(0, 0, -0.45)
        for child in [crosshair.node, statusPanel.node, labelPanel.node, cardPanel.node] {
            hudRoot.addChildNode(child)
        }
    }

    // MARK: Ablauf

    func start() {
        guard ARWorldTrackingConfiguration.isSupported else { return }
        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]
        configuration.environmentTexturing = .automatic
        sceneView.session.run(configuration)
        if displayLink == nil {
            let link = CADisplayLink(target: self, selector: #selector(step(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = nil
        sceneView.session.pause()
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

    @objc private func step(_ link: CADisplayLink) {
        let dt = lastTimestamp.map { link.timestamp - $0 } ?? 0
        lastTimestamp = link.timestamp

        guard let camera = sceneView.pointOfView else { return }
        if hudRoot.parent == nil {
            camera.addChildNode(hudRoot)
        }
        let front = camera.simdWorldFront
        let forward = SIMD2<Float>(front.x, front.z)

        if state.phase == .placing {
            updatePlacementPreview(camera: camera)
        } else {
            anchorNode.isHidden = false
            anchorNode.opacity = 1
        }

        state.update(held: heldActions(), dt: dt, cameraForward: forward)
        applyTransform(cameraForward: forward)

        gazeEntry = state.phase == .placed ? gazeTarget() : nil
        if case let .muscle(muscle)? = gazeEntry {
            state.gaze(at: muscle.id)
        }
        refreshVisuals()
    }

    // MARK: Platzieren

    private func updatePlacementPreview(camera: SCNNode) {
        guard let hit = raycastFromCenter() else {
            canPlace = false
            anchorNode.isHidden = true
            return
        }
        canPlace = true
        basePosition = hit
        anchorNode.isHidden = false
        anchorNode.opacity = 0.55
        // Vorderseite des Modells (+Z) zum Betrachter drehen.
        let toCamera = camera.simdWorldPosition - hit
        if toCamera.x * toCamera.x + toCamera.z * toCamera.z > 0.0001 {
            state.transform.yaw = atan2(toCamera.x, toCamera.z)
        }
    }

    private var screenCenter: CGPoint {
        CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY)
    }

    private func raycastFromCenter() -> SIMD3<Float>? {
        guard let query = sceneView.raycastQuery(from: screenCenter, allowing: .estimatedPlane, alignment: .horizontal),
              let result = sceneView.session.raycast(query).first else { return nil }
        let column = result.worldTransform.columns.3
        return SIMD3(column.x, column.y, column.z)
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

    private func gazeTarget() -> AnatomyEntry? {
        let hits = sceneView.hitTest(screenCenter, options: [
            .rootNode: model.node,
            .ignoreHiddenNodes: true,
            .searchMode: SCNHitTestSearchMode.closest.rawValue,
        ])
        return hits.first.flatMap { model.entry(for: $0.node) }
    }

    private func refreshVisuals() {
        let visual = VisualKey(state)
        if visual != appliedVisual {
            model.apply(state)
            appliedVisual = visual
        }

        var onMuscle = false
        if case .muscle? = gazeEntry {
            onMuscle = true
        }
        crosshair.setTargeted(onMuscle)
        crosshair.node.isHidden = state.detailOpen

        let (statusDetail, hint) = statusText()
        let statusKey = "\(statusDetail)|\(hint ?? "")"
        if statusKey != shownStatus {
            statusPanel.show(HUDStatusView(title: "Inspizieren – \(title)", detail: statusDetail, hint: hint))
            shownStatus = statusKey
        }

        // Label: was das Fadenkreuz trifft, sonst der zuletzt ausgewählte Muskel.
        let labelEntry: AnatomyEntry? = state.detailOpen ? nil : (gazeEntry ?? state.selectedMuscle.map { .muscle($0) })
        let labelKey = labelEntry.map { "\($0.latin)|\($0.german)" } ?? ""
        if labelKey != shownLabel {
            if let labelEntry {
                labelPanel.show(HUDLabelView(entry: labelEntry))
            } else {
                labelPanel.hide()
            }
            shownLabel = labelKey
        }

        let cardKey = state.detailOpen ? (state.selected ?? "") : ""
        if cardKey != shownCard {
            if state.detailOpen, let muscle = state.selectedMuscle {
                cardPanel.show(HUDDetailCard(muscle: muscle))
            } else {
                cardPanel.hide()
            }
            shownCard = cardKey
        }
    }

    private func statusText() -> (String, String?) {
        switch state.phase {
        case .placing:
            return canPlace
                ? ("Fläche gefunden – A drücken zum Abstellen", nil)
                : ("Tischfläche anvisieren …", "iPhone langsam über die Fläche bewegen")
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
