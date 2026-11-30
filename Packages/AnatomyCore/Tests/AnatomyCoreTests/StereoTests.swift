import Foundation
import Testing
@testable import AnatomyCore

@Suite("Stereo-Geometrie")
struct StereoLayoutTests {
    // iPhone 15 im Querformat: 2556 × 1179 Pixel, 460 ppi.
    let width = 2556.0
    let height = 1179.0

    @Test func viewportsAreCenteredUnderTheLenses() throws {
        let views = StereoLayout.viewports(drawableWidth: width, drawableHeight: height, settings: .gearVR)
        let pixelsPerMM = 460 / 25.4
        let halfSeparation = 31 * pixelsPerMM
        #expect(views.count == 2)
        let left = views[0], right = views[1]
        #expect(abs((left.x + left.width / 2) - (width / 2 - halfSeparation)) < 0.001)
        #expect(abs((right.x + right.width / 2) - (width / 2 + halfSeparation)) < 0.001)
        // Linsen näher beieinander als die Bildschirmhälften: Bilder enden an der Mitte.
        #expect(abs(left.x + left.width - width / 2) < 0.001)
        #expect(abs(right.x - width / 2) < 0.001)
        #expect(left.height == height)
        #expect(left.lensCenterV == 0.5)
    }

    @Test func wideLensSeparationIsLimitedByScreenEdge() {
        var settings = StereoSettings.gearVR
        settings.lensSeparationMM = 75
        let views = StereoLayout.viewports(drawableWidth: width, drawableHeight: height, settings: settings)
        #expect(views[0].x >= 0)
        #expect(views[1].x + views[1].width <= width + 0.001)
    }

    @Test func verticalOffsetMovesLensCenterUpAndImageCenterFollows() throws {
        var settings = StereoSettings.gearVR
        settings.verticalOffsetMM = 5
        let view = StereoLayout.viewports(drawableWidth: width, drawableHeight: height, settings: settings)[0]
        #expect(view.lensCenterV < 0.5)
        let source = try #require(StereoLayout.distortedSource(u: 0.5, v: view.lensCenterV, viewport: view, k1: 0.2, k2: 0.2))
        #expect(abs(source.u - 0.5) < 1e-9 && abs(source.v - 0.5) < 1e-9)
    }

    @Test func distortionKeepsCenterAndTopEdgeAndCutsCorners() throws {
        let view = StereoLayout.viewports(drawableWidth: width, drawableHeight: height, settings: .gearVR)[0]
        let center = try #require(StereoLayout.distortedSource(u: 0.5, v: 0.5, viewport: view, k1: 0.22, k2: 0.24))
        #expect(abs(center.u - 0.5) < 1e-9 && abs(center.v - 0.5) < 1e-9)
        let top = try #require(StereoLayout.distortedSource(u: 0.5, v: 0, viewport: view, k1: 0.22, k2: 0.24))
        #expect(abs(top.v) < 1e-9)
        // Zwischen Mitte und Rand wird gestaucht (Barrel): Quellpunkt liegt näher an der Mitte.
        let mid = try #require(StereoLayout.distortedSource(u: 0.5, v: 0.25, viewport: view, k1: 0.22, k2: 0.24))
        #expect(mid.v > 0.25)
        #expect(StereoLayout.distortedSource(u: 0, v: 0, viewport: view, k1: 0.22, k2: 0.24) == nil)
        // Ohne Koeffizienten bleibt alles, wie es ist.
        let same = try #require(StereoLayout.distortedSource(u: 0.2, v: 0.7, viewport: view, k1: 0, k2: 0))
        #expect(abs(same.u - 0.2) < 1e-9 && abs(same.v - 0.7) < 1e-9)
    }

    @Test func cameraWindowInTrueSizeAndFillMode() {
        // Kamera etwa 63° × 49° (tan 0,61 / 0,46), Auge 90° vertikal (tan 1).
        let trueSize = StereoLayout.backgroundExtent(cameraTanX: 0.61, cameraTanY: 0.46, eyeTanY: 1, aspect: 0.95)
        #expect(trueSize.y < 1 && trueSize.x < 1)
        var settings = StereoSettings.gearVR
        settings.cameraSize = .fill
        let eyeTan = StereoLayout.eyeTanY(settings: settings, cameraTanY: 0.46)
        #expect(eyeTan == 0.46)
        let fill = StereoLayout.backgroundExtent(cameraTanX: 0.61, cameraTanY: 0.46, eyeTanY: eyeTan, aspect: 0.95)
        #expect(abs(fill.y - 1) < 1e-9)
        #expect(fill.x > 1)
        settings.background = .darkRoom
        #expect(abs(StereoLayout.eyeTanY(settings: settings, cameraTanY: 0.46) - 1) < 1e-9)
    }
}

@Suite("Brillen-Einstellungen")
struct StereoSettingsEditorTests {
    @Test func navigateAndChangeValues() {
        var editor = StereoSettingsEditor(settings: .gearVR)
        #expect(editor.selected == .displayMode)
        #expect(editor.handle(.navigate(.up)) == .rejected)
        #expect(editor.handle(.confirm) == .ok)
        #expect(editor.settings.displayMode == .headset)
        while editor.selected != .ipd { editor.handle(.navigate(.down)) }
        editor.handle(.navigate(.right))
        #expect(editor.settings.ipdMM == 64.5)
        #expect(editor.rows.first { $0.isSelected }?.value == "64,5 mm")
        #expect(editor.handle(.confirm) == .rejected, "A ändert keine Zahlen")
    }

    @Test func valuesStayInRange() {
        var editor = StereoSettingsEditor(settings: .gearVR)
        while editor.selected != .k1 { editor.handle(.navigate(.down)) }
        for _ in 0..<20 { editor.handle(.navigate(.left)) }
        #expect(editor.settings.k1 == 0)
        #expect(editor.handle(.navigate(.left)) == .rejected)
    }

    @Test func gridIsNotPartOfSettingsAndResetKeepsDisplayMode() {
        var editor = StereoSettingsEditor(settings: .gearVR)
        editor.handle(.confirm)
        while editor.selected != .grid { editor.handle(.navigate(.down)) }
        editor.handle(.confirm)
        #expect(editor.showGrid)
        while editor.selected != .fieldOfView { editor.handle(.navigate(.down)) }
        editor.handle(.navigate(.right))
        editor.handle(.resetToDefaults)
        #expect(editor.settings.fieldOfViewDegrees == StereoSettings.gearVR.fieldOfViewDegrees)
        #expect(editor.settings.displayMode == .headset)
    }

    @Test func settingsDecodeWithMissingKeys() throws {
        let decoded = try JSONDecoder().decode(StereoSettings.self, from: Data(#"{"ipdMM": 61}"#.utf8))
        #expect(decoded.ipdMM == 61)
        #expect(decoded.k1 == StereoSettings.gearVR.k1)
        let roundTrip = try JSONDecoder().decode(StereoSettings.self, from: JSONEncoder().encode(decoded))
        #expect(roundTrip == decoded)
    }

    @Test func settingsBindingsUseSingleSteps() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.settings)
        #expect(interpreter.press(.dpadRight, at: .now) == [.navigate(.right)])
        #expect(interpreter.heldActions.isEmpty)
    }
}
