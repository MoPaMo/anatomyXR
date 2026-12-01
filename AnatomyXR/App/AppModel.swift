import AnatomyCore
import Foundation
import Observation

/// Verbindet Eingaben, Modi, Darstellung, Inhalte und Lernstand der App.
@MainActor
@Observable
final class AppModel {
    enum Screen {
        /// 3D-Szene (Hand oder Brille) mit HUD.
        case scene
        /// Verwaltung am iPhone: Lernstand, Belegung, Diagnose, Über.
        case manage
    }

    private(set) var screen: Screen = .scene
    private(set) var mainMode: AppMode = .inspect
    private(set) var menu: ModeMenu?
    private(set) var learn: LearnSession?
    private(set) var quiz: QuizSession?
    /// Belegungs-Editor wartet auf einen Tastendruck für (Modus, Zeile).
    private(set) var capturing: (context: BindingContext, index: Int)?
    /// Gesetzt, wenn Inhalte oder Modell nicht geladen werden konnten.
    let loadError: String?
    /// Gesetzt, wenn die Stereo-Darstellung nicht eingerichtet werden konnte.
    let stereoError: String?

    let hub: ControllerHub
    let monitor: ControllerMonitor
    let router: InputRouter
    let settings: StereoSettingsStore
    let bindings: BindingProfileStore
    let deck: DeckStore
    let regions: [RegionInfo]
    let catalog: AnatomyCatalog?
    let scene: AnatomyScene?
    let mono: MonoController?
    let stereo: StereoController?
    private var editor: StereoSettingsEditor?
    private let feedback = InputFeedback()

    private static let regionKey = "region"
    private static let newCardsPerSession = 10

    init() {
        let hub = ControllerHub()
        self.hub = hub
        monitor = ControllerMonitor(hub: hub)
        let bindings = BindingProfileStore()
        self.bindings = bindings
        let router = InputRouter(hub: hub, bindings: bindings.profile.bindings(for: .inspect))
        self.router = router
        let settings = StereoSettingsStore()
        self.settings = settings
        deck = DeckStore()

        var catalog: AnatomyCatalog?
        var regions: [RegionInfo] = []
        var scene: AnatomyScene?
        var loadError: String?
        do {
            catalog = try Self.loadCatalog()
            regions = try Self.loadRegions()
            let saved = UserDefaults.standard.string(forKey: Self.regionKey)
            guard let start = regions.first(where: { $0.id == saved }) ?? regions.first, let catalog else {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "regions.json enthält keine Region."])
            }
            scene = try AnatomyScene(catalog: catalog, region: start) { [weak router] in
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
        self.catalog = catalog
        self.regions = regions
        self.scene = scene
        mono = scene.map { MonoController(scene: $0) }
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

    var region: RegionInfo? { scene?.region }

    /// Fällige Karten der aktuellen Region.
    var dueCount: Int {
        deck.deck.dueCount(at: .now, muscleIDs: regionMuscleIDs)
    }

    private var regionMuscleIDs: Set<String> {
        guard let catalog, let region else { return [] }
        return Set(catalog.muscles(inRegion: region.id).map(\.id))
    }

    // MARK: Modi

    func show(_ screen: Screen) {
        guard screen != self.screen else { return }
        self.screen = screen
        cancelCapture()
        updateBindings()
    }

    func setDisplayMode(_ displayMode: StereoSettings.DisplayMode) {
        settings.value.displayMode = displayMode
        if editor != nil {
            openSettings()
        }
    }

    func switchMain(to mode: AppMode) {
        mainMode = mode
        switch mode {
        case .learn: startLearn()
        case .quiz: startQuiz()
        case .inspect: break
        }
        syncScene()
    }

    private func startLearn() {
        guard let catalog, let region else { return }
        let muscles = catalog.muscles(inRegion: region.id)
        let firstNew = muscles.firstIndex { !deck.deck.isLearned($0.id) } ?? 0
        learn = LearnSession(muscles: muscles, startAt: firstNew)
    }

    private func startQuiz() {
        quiz = QuizSession(cards: deck.deck.sessionCards(at: .now, newLimit: Self.newCardsPerSession,
                                                         muscleIDs: regionMuscleIDs))
    }

    private func openMenu() {
        guard let region else { return }
        menu = ModeMenu(regions: regions, currentRegion: region.id, currentMode: mainMode, dueCount: dueCount)
        syncScene()
    }

    private func closeMenu() {
        menu = nil
        syncScene()
    }

    private func openSettings() {
        editor = StereoSettingsEditor(settings: settings.value)
        syncScene()
    }

    private func closeSettings() {
        editor = nil
        syncScene()
    }

    private func loadRegion(_ id: String) {
        guard let scene, let target = regions.first(where: { $0.id == id }) else { return }
        do {
            try scene.load(region: target)
            UserDefaults.standard.set(id, forKey: Self.regionKey)
            switch mainMode {
            case .learn: startLearn()
            case .quiz: startQuiz()
            case .inspect: break
            }
            menu?.dueCount = dueCount
            syncScene()
            feedback.success()
        } catch {
            feedback.failure()
        }
    }

    private func stepRegion(_ step: Int) {
        guard let region, let index = regions.firstIndex(where: { $0.id == region.id }), regions.count > 1 else {
            feedback.failure()
            return
        }
        loadRegion(regions[(index + step + regions.count) % regions.count].id)
    }

    /// Zustand an Szene und Tastenbelegung weitergeben.
    private func syncScene() {
        guard let scene else { return }
        scene.menu = menu
        scene.settingsEditor = editor
        switch mainMode {
        case .inspect: scene.presentation = .inspect
        case .learn: scene.presentation = learn.map { .learn($0) } ?? .inspect
        case .quiz: scene.presentation = quiz.map { .quiz($0) } ?? .inspect
        }
        updateBindings()
    }

    private func updateBindings() {
        let context: BindingContext = if menu != nil {
            .menu
        } else if editor != nil {
            .settings
        } else {
            switch mainMode {
            case .learn: .learn
            case .inspect: .inspect
            case .quiz: .quiz
            }
        }
        let next = bindings.profile.bindings(for: context)
        if router.bindings != next {
            router.bindings = next
        }
    }

    // MARK: Eingaben

    /// Einzelaktion vom Controller oder per Touch.
    func handle(_ action: InputAction) {
        guard screen == .scene else {
            // Verwaltung am iPhone: nur Menü führt zurück zur Szene.
            if action == .modeMenu {
                show(.scene)
                feedback.success()
            }
            return
        }
        if menu != nil {
            handleMenu(action)
        } else if editor != nil {
            handleSettings(action)
        } else if action == .modeMenu {
            openMenu()
            feedback.success()
        } else if let scene, scene.state.phase == .placing {
            // Erst abstellen: A bzw. „Weiter“ stellt das Modell ab.
            let placing: InputAction = action == .next ? .confirm : action
            report(scene.perform(placing))
        } else {
            switch mainMode {
            case .inspect: if let scene { report(scene.perform(action)) }
            case .learn: handleLearn(action)
            case .quiz: handleQuiz(action)
            }
        }
    }

    private func handleMenu(_ action: InputAction) {
        guard var menu else { return }
        let outcome = menu.handle(action)
        self.menu = menu
        switch outcome {
        case .none:
            syncScene()
            feedback.success()
        case .rejected:
            feedback.failure()
        case .close:
            closeMenu()
            feedback.success()
        case let .regionChanged(id):
            loadRegion(id)
        case let .choose(item):
            self.menu = nil
            switch item {
            case .learn: switchMain(to: .learn)
            case .inspect: switchMain(to: .inspect)
            case .quiz: switchMain(to: .quiz)
            case .headset: openSettings()
            case .manage:
                syncScene()
                show(.manage)
            case .region: syncScene()
            }
            feedback.success()
        }
    }

    private func handleSettings(_ action: InputAction) {
        guard var editor else { return }
        switch action {
        case .modeMenu:
            closeSettings()
            openMenu()
            feedback.success()
        case .back:
            closeSettings()
            feedback.success()
        default:
            let result = editor.handle(action)
            self.editor = editor
            settings.value = editor.settings
            syncScene()
            report(result)
        }
    }

    private func handleLearn(_ action: InputAction) {
        guard var session = learn, let scene else { return }
        var result = InspectState.Feedback.ok
        switch action {
        case .next:
            if let done = session.next() {
                deck.learn(done.id)
            } else {
                result = .rejected
            }
        case .previous:
            result = session.previous() ? .ok : .rejected
        case .isolateTarget:
            session.toggleIsolation()
        case .nextRegion:
            stepRegion(1)
            return
        case .previousRegion:
            stepRegion(-1)
            return
        default:
            result = scene.perform(action)
        }
        learn = session
        syncScene()
        report(result)
    }

    private func handleQuiz(_ action: InputAction) {
        guard var session = quiz, let scene else { return }
        var result = InspectState.Feedback.ok
        switch (session.phase, action) {
        case (.finished, .confirm):
            startQuiz()
            syncScene()
            report(quiz?.phase == .finished ? .rejected : .ok)
            return
        case (.question, .confirm):
            session.reveal(chosenMuscle: scene.gazedMuscleID)
        // Vor dem Aufdecken wirken B/X/Y wie beim Inspizieren.
        case (.question, .rate(.again)):
            result = scene.perform(.back)
        case (.question, .rate(.hard)):
            result = scene.perform(.hideTarget)
        case (.question, .rate(.easy)):
            result = scene.perform(.cycleLayers)
        case (.answer, .confirm):
            if let card = session.rate(session.defaultRating, at: .now) { deck.update(card) }
        case let (.answer, .rate(rating)):
            if let card = session.rate(rating, at: .now) { deck.update(card) }
        default:
            result = scene.perform(action)
        }
        quiz = session
        syncScene()
        report(result)
    }

    private func report(_ result: InspectState.Feedback) {
        switch result {
        case .ok: feedback.success()
        case .rejected: feedback.failure()
        }
    }

    // MARK: Belegungs-Editor

    /// Nächsten Tastendruck für diese Zeile aufnehmen.
    func startCapture(_ context: BindingContext, index: Int) {
        capturing = (context, index)
        router.captureNextPress = { [weak self] button, modifier in
            guard let self, let target = self.capturing else { return }
            self.bindings.profile.reassign(target.context, index: target.index, button: button, modifier: modifier)
            self.capturing = nil
            self.updateBindings()
            self.feedback.success()
        }
    }

    func cancelCapture() {
        capturing = nil
        router.captureNextPress = nil
    }

    func toggleTrigger(_ context: BindingContext, index: Int) -> Bool {
        let changed = bindings.profile.toggleTrigger(context, index: index)
        updateBindings()
        return changed
    }

    func resetBindings(_ context: BindingContext) {
        bindings.profile.reset(context)
        updateBindings()
    }

    // MARK: Laden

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

    private static func loadRegions(bundle: Bundle = .main) throws -> [RegionInfo] {
        guard let url = bundle.url(forResource: "regions", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "regions.json fehlt im App-Bundle."])
        }
        return try RegionInfo.decodeList(Data(contentsOf: url))
    }
}
