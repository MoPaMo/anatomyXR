import AnatomyCore
import Foundation
import Observation

/// Verbindet Eingaben, Modi und Inhalte der App.
@MainActor
@Observable
final class AppModel {
    enum Mode {
        case inspect
        case diagnostics
    }

    private(set) var mode: Mode = .inspect
    /// Gesetzt, wenn Inhalte oder Modell nicht geladen werden konnten.
    let loadError: String?

    let hub: ControllerHub
    let monitor: ControllerMonitor
    let router: InputRouter
    let inspect: InspectController?
    private let feedback = InputFeedback()

    init() {
        let hub = ControllerHub()
        self.hub = hub
        monitor = ControllerMonitor(hub: hub)
        let router = InputRouter(hub: hub, bindings: DefaultBindings.inspect)
        self.router = router

        var inspect: InspectController?
        var loadError: String?
        do {
            let catalog = try Self.loadCatalog()
            inspect = try InspectController(catalog: catalog, region: "schulter", title: "Schulter") { [weak router] in
                router?.heldActions ?? []
            }
        } catch {
            loadError = error.localizedDescription
        }
        self.inspect = inspect
        self.loadError = loadError

        router.onAction = { [weak self] action in
            self?.handle(action)
        }
        hub.start()
    }

    func show(_ mode: Mode) {
        guard mode != self.mode else { return }
        self.mode = mode
        router.reset()
    }

    /// Einzelaktion vom Controller oder per Touch.
    func handle(_ action: InputAction) {
        if action == .modeMenu {
            show(mode == .inspect ? .diagnostics : .inspect)
            feedback.success()
            return
        }
        guard mode == .inspect, let inspect else { return }
        switch inspect.perform(action) {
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
