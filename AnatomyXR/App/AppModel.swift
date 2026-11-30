import AnatomyCore
import Foundation
import Observation

/// Verbindet Eingaben, Modi, Darstellung und Inhalte der App.
@MainActor
@Observable
final class AppModel {
    enum Mode {
        case inspect
        case headsetSettings
        case diagnostics
    }

    private(set) var mode: Mode = .inspect
    /// Gesetzt, wenn Inhalte oder Modell nicht geladen werden konnten.
    let loadError: String?
    /// Gesetzt, wenn die Stereo-Darstellung nicht eingerichtet werden konnte.
    let stereoError: String?

    let hub: ControllerHub
    let monitor: ControllerMonitor
    let router: InputRouter
    let settings: StereoSettingsStore
    let scene: InspectScene?
    let mono: InspectController?
    let stereo: StereoController?
    private var editor: StereoSettingsEditor?
    private let feedback = InputFeedback()

    init() {
        let hub = ControllerHub()
        self.hub = hub
        monitor = ControllerMonitor(hub: hub)
        let router = InputRouter(hub: hub, bindings: DefaultBindings.inspect)
        self.router = router
        let settings = StereoSettingsStore()
        self.settings = settings

        var scene: InspectScene?
        var loadError: String?
        do {
            scene = try InspectScene(catalog: Self.loadCatalog(), region: "schulter", title: "Schulter") { [weak router] in
                router?.heldActions ?? []
            }
        } catch {
            loadError = error.localizedDescription
        }
        var stereo: StereoController?
        var stereoError: String?
        if let scene {
            do {
                stereo = try StereoController(scene: scene) { settings.value }
            } catch {
                stereoError = error.localizedDescription
            }
        }
        self.scene = scene
        mono = scene.map { InspectController(scene: $0) }
        self.stereo = stereo
        self.loadError = loadError
        self.stereoError = stereoError

        router.onAction = { [weak self] action in
            self?.handle(action)
        }
        hub.start()
    }

    /// Brille gewählt und verfügbar?
    var usesHeadset: Bool {
        settings.value.displayMode == .headset && stereo != nil
    }

    func show(_ mode: Mode) {
        guard mode != self.mode else { return }
        self.mode = mode
        if mode == .headsetSettings {
            let editor = StereoSettingsEditor(settings: settings.value)
            self.editor = editor
            scene?.settingsEditor = editor
            router.bindings = DefaultBindings.settings
        } else {
            editor = nil
            scene?.settingsEditor = nil
            router.bindings = DefaultBindings.inspect
        }
    }

    func setDisplayMode(_ displayMode: StereoSettings.DisplayMode) {
        settings.value.displayMode = displayMode
        if editor != nil {
            let editor = StereoSettingsEditor(settings: settings.value)
            self.editor = editor
            scene?.settingsEditor = editor
        }
    }

    /// Einzelaktion vom Controller oder per Touch.
    /// Menü schaltet durch: Modell › Brillen-Einstellungen › Diagnose › Modell.
    func handle(_ action: InputAction) {
        switch mode {
        case .inspect:
            if action == .modeMenu {
                show(.headsetSettings)
                feedback.success()
            } else if let scene {
                report(scene.perform(action))
            }
        case .headsetSettings:
            switch action {
            case .modeMenu:
                show(.diagnostics)
                feedback.success()
            case .back:
                show(.inspect)
                feedback.success()
            default:
                guard var editor else { return }
                let result = editor.handle(action)
                self.editor = editor
                settings.value = editor.settings
                scene?.settingsEditor = editor
                report(result)
            }
        case .diagnostics:
            if action == .modeMenu {
                show(.inspect)
                feedback.success()
            }
        }
    }

    private func report(_ result: InspectState.Feedback) {
        switch result {
        case .ok: feedback.success()
        case .rejected: feedback.failure()
        }
    }

    private static func loadCatalog(bundle: Bundle = .main) throws -> AnatomyCatalog {
        guard let muscles = bundle.url(forResource: "muscles", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "muscles.json fehlt im App-Bundle."])
        }
        let bones = bundle.url(forResource: "bones", withExtension: "json")
        return try AnatomyCatalog(
            musclesJSON: Data(contentsOf: muscles),
            bonesJSON: bones.map { try Data(contentsOf: $0) }
        )
    }
}
