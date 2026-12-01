import ARKit
import AnatomyCore
import SceneKit
import SwiftUI
import UIKit

/// Gemeinsame Szene aller Modi, unabhängig von der Darstellung: Mono
/// (`MonoController`, ARSCNView) und Stereo (`StereoController`) zeichnen
/// dieselbe Szene. Pro Frame liefert der Darsteller die Kamerapose; Zielen und
/// Platzieren laufen über einen Strahl aus der Kopfmitte.
@MainActor
final class AnatomyScene {
    /// Was die Szene gerade zeigt; die Sitzungen gehören dem `AppModel`.
    enum Presentation {
        case inspect
        case learn(LearnSession)
        case quiz(QuizSession)
    }

    let session = ARSession()
    let scene = SCNScene()
    /// Folgt der Kamera (Kopf); trägt das HUD und im Stereo-Modus die Augen.
    let headNode = SCNNode()
    private(set) var state: InspectState
    private(set) var model: AnatomyModel
    /// Muskel unter dem Fadenkreuz im letzten Frame.
    private(set) var gazedMuscleID: String?

    var presentation: Presentation = .inspect
    /// HUD-Maßstab: 1 = Panels in 0,5 m Abstand (Hand), 2 = 1 m (Brille).
    var hudScale: Float = 1 {
        didSet { hudRoot.scale = SCNVector3(hudScale, hudScale, hudScale) }
    }
    /// Gesetzt, solange die Brillen-Einstellungen offen sind.
    var settingsEditor: StereoSettingsEditor? {
        didSet { refreshOverlay() }
    }
    /// Gesetzt, solange das Modus-Menü offen ist.
    var menu: ModeMenu? {
        didSet { refreshOverlay() }
    }

    private let catalog: AnatomyCatalog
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
    private let overlayPanel = HUDPanel(alignment: .center)
    private let gridPanel = HUDPanel(alignment: .center, renderScale: 1)

    private var isRunning = false
    private var canPlace = false
    private var gazeEntry: AnatomyEntry?
    private var placedAt: Date?

    private var appliedAppearance: ModelAppearance?
    private var shownStatus: String?
    private var shownLabel: String?
    private var shownCard: String?

    private static let hintDuration: TimeInterval = 12

    init(catalog: AnatomyCatalog, region: RegionInfo, heldActions: @escaping () -> Set<InputAction>) throws {
        self.catalog = catalog
        self.heldActions = heldActions
        model = try AnatomyModel(region: region, catalog: catalog)
        state = InspectState(muscles: catalog.muscles(inRegion: region.id))
        state.transform.scale = region.initialScale
        buildScene()
    }

    var region: RegionInfo { model.region }

    private func buildScene() {
        let root = scene.rootNode
        root.addChildNode(anchorNode)
        anchorNode.addChildNode(scaleNode)
        scaleNode.addChildNode(tiltNode)
        tiltNode.addChildNode(yawNode)
        attachModel()
        anchorNode.isHidden = true

        root.addChildNode(headNode)
        headNode.addChildNode(hudRoot)
        crosshair.node.position = SCNVector3(0, 0, -0.5)
        statusPanel.node.position = SCNVector3(0, 0.12, -0.5)
        labelPanel.node.position = SCNVector3(0, -0.015, -0.5)
        cardPanel.node.position = SCNVector3(0, 0, -0.45)
        overlayPanel.node.position = SCNVector3(0, 0, -0.44)
        gridPanel.node.position = SCNVector3(0, 0, -0.5)
        for child in [gridPanel.node, crosshair.node, statusPanel.node, labelPanel.node, cardPanel.node, overlayPanel.node] {
            hudRoot.addChildNode(child)
        }
    }

    private func attachModel() {
        yawNode.addChildNode(model.node)
        tiltNode.position = SCNVector3(0, model.height / 2, 0)
        model.node.position = SCNVector3(0, -model.height / 2, 0)
    }

    /// Andere Region laden; Abstellpunkt und Drehung bleiben, die Größe startet neu.
    func load(region: RegionInfo) throws {
        guard region.id != model.region.id else { return }
        let next = try AnatomyModel(region: region, catalog: catalog)
        model.node.removeFromParentNode()
        model = next
        attachModel()
        var transform = state.transform
        transform.scale = region.initialScale
        state = InspectState(muscles: catalog.muscles(inRegion: region.id), placed: state.phase == .placed)
        state.transform = transform
        appliedAppearance = nil
        shownLabel = nil
        shownCard = nil
        shownStatus = nil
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

    /// Aktion auf Modell und Sichtbarkeit (Platzieren, Schichten, Ausblenden …).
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

        let overlayOpen = settingsEditor != nil || menu != nil
        if !overlayOpen {
            state.update(held: heldActions(), dt: dt, cameraForward: forward)
        }
        applyTransform(cameraForward: forward)

        gazeEntry = state.phase == .placed && !overlayOpen ? gazeTarget(origin: position, direction: forward3) : nil
        if case let .muscle(muscle)? = gazeEntry {
            gazedMuscleID = muscle.id
        } else {
            gazedMuscleID = nil
        }
        // Auswahl per Blick nur dort, wo sie nichts verrät.
        switch presentation {
        case .inspect:
            state.gaze(at: gazedMuscleID)
        case let .quiz(quiz) where quiz.current?.type == .find && quiz.phase == .question:
            state.gaze(at: gazedMuscleID)
        default:
            break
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

    private var appearance: ModelAppearance {
        switch presentation {
        case .inspect: .inspect(state)
        case let .learn(session): .learn(state, session: session)
        case let .quiz(session): .quiz(state, session: session)
        }
    }

    private func refreshVisuals() {
        let look = appearance
        if look != appliedAppearance {
            model.apply(look)
            appliedAppearance = look
        }

        let overlayOpen = settingsEditor != nil || menu != nil
        var onMuscle = false
        if case .muscle? = gazeEntry {
            onMuscle = true
        }
        crosshair.setTargeted(onMuscle)

        let content = hudContent(overlayOpen: overlayOpen)
        crosshair.node.isHidden = overlayOpen || content.hideCrosshair

        let statusKey = "\(overlayOpen)|\(content.status.title)|\(content.status.detail)|\(content.status.hint ?? "")"
        if statusKey != shownStatus {
            if overlayOpen {
                statusPanel.hide()
            } else {
                statusPanel.show(HUDStatusView(title: content.status.title, detail: content.status.detail, hint: content.status.hint))
            }
            shownStatus = statusKey
        }

        let labelKey = content.label.map { "\($0.latin)|\($0.german)" } ?? ""
        if labelKey != shownLabel {
            if let label = content.label {
                labelPanel.show(HUDLabelView(entry: label))
            } else {
                labelPanel.hide()
            }
            shownLabel = labelKey
        }

        if content.card.key != shownCard {
            if let view = content.card.view {
                cardPanel.show(view)
            } else {
                cardPanel.hide()
            }
            shownCard = content.card.key
        }
    }

    /// HUD-Inhalt je Modus.
    private func hudContent(overlayOpen: Bool) -> HUDContent {
        if state.phase == .placing {
            return HUDContent(status: placingStatus(), label: nil, card: .none, hideCrosshair: false)
        }
        if overlayOpen {
            return HUDContent(status: Status(title: "", detail: ""), label: nil, card: .none, hideCrosshair: true)
        }
        switch presentation {
        case .inspect:
            let showHint = placedAt.map { Date.now.timeIntervalSince($0) < Self.hintDuration } ?? false
            let status = Status(title: "Inspizieren – \(region.title)", detail: state.visibilitySummary,
                                hint: showHint ? "Steuerkreuz drehen · LB + Kreuz zoomen · RB + Kreuz verschieben" : nil)
            let label: AnatomyEntry? = state.detailOpen ? nil : (gazeEntry ?? state.selectedMuscle.map { .muscle($0) })
            var card = CardContent.none
            if state.detailOpen, let muscle = state.selectedMuscle {
                card = CardContent(key: "detail|\(muscle.id)", view: AnyView(HUDDetailCard(muscle: muscle)))
            }
            return HUDContent(status: status, label: label, card: card, hideCrosshair: state.detailOpen)

        case let .learn(session):
            let status = Status(title: "Lernen – \(region.title)", detail: session.progressText,
                                hint: session.isolated ? "isoliert" : nil)
            let card = CardContent(key: "learn|\(session.current?.id ?? "fertig")|\(session.progressText)",
                                   view: AnyView(HUDLearnCard(muscle: session.current, progress: session.progressText,
                                                              count: session.muscles.count)))
            return HUDContent(status: status, label: nil, card: card, hideCrosshair: true)

        case let .quiz(session):
            let status = Status(title: "Abfragen – \(region.title)",
                                detail: session.phase == .finished ? "fertig" : "noch \(session.remaining)")
            let muscle = session.current.flatMap { catalog.muscle(withID: $0.muscleID) }
            var chosen: Muscle?
            if case let .answer(chosenID?, _) = session.phase {
                chosen = catalog.muscle(withID: chosenID)
            }
            let key = "quiz|\(session.current?.id ?? "-")|\(session.phase)|\(session.reviewed)"
            let card = CardContent(key: key, view: AnyView(HUDQuizCard(
                card: session.current, phase: session.phase, muscle: muscle, chosen: chosen,
                reviewed: session.reviewed, now: .now)))
            let aiming = session.current?.type == .find && session.phase == .question
            return HUDContent(status: status, label: nil, card: card, hideCrosshair: !aiming)
        }
    }

    private func placingStatus() -> Status {
        canPlace
            ? Status(title: region.title, detail: "Fläche gefunden – A drücken zum Abstellen")
            : Status(title: region.title, detail: "Tischfläche anvisieren …",
                     hint: "Kopf bzw. iPhone langsam über die Fläche bewegen")
    }

    private func refreshOverlay() {
        if let editor = settingsEditor {
            overlayPanel.show(HUDSettingsCard(rows: editor.rows))
            if editor.showGrid {
                if gridPanel.node.isHidden {
                    gridPanel.show(HUDGridView())
                }
            } else {
                gridPanel.hide()
            }
        } else if let menu {
            gridPanel.hide()
            overlayPanel.show(HUDMenuCard(rows: menu.rows))
        } else {
            gridPanel.hide()
            overlayPanel.hide()
        }
    }
}

private struct Status {
    var title: String
    var detail: String
    var hint: String?
}

private struct CardContent {
    var key: String
    var view: AnyView?

    static var none: CardContent { CardContent(key: "", view: nil) }
}

private struct HUDContent {
    var status: Status
    var label: AnatomyEntry?
    var card: CardContent
    var hideCrosshair: Bool
}
