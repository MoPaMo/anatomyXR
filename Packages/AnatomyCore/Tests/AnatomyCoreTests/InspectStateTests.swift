import Foundation
import Testing
@testable import AnatomyCore

private let muscles = [
    Muscle(id: "delta", latin: "M. deltoideus", german: "Deltamuskel", region: "schulter", layer: 1, meshNodes: ["FMA1"]),
    Muscle(id: "trapez", latin: "M. trapezius", german: "Kapuzenmuskel", region: "schulter", layer: 1, meshNodes: ["FMA2"]),
    Muscle(id: "supra", latin: "M. supraspinatus", german: "Obergrätenmuskel", region: "schulter", layer: 2, meshNodes: ["FMA3"]),
    Muscle(id: "sub", latin: "M. subscapularis", german: "Unterschulterblattmuskel", region: "schulter", layer: 3, meshNodes: ["FMA4"]),
]

private func placed() -> InspectState {
    var state = InspectState(muscles: muscles)
    state.handle(.confirm, canPlace: true)
    return state
}

@Suite("Inspizieren: Platzieren")
struct InspectPlacementTests {
    @Test func confirmNeedsASurface() {
        var state = InspectState(muscles: muscles)
        #expect(state.handle(.confirm, canPlace: false) == .rejected)
        #expect(state.phase == .placing)
        #expect(state.handle(.confirm, canPlace: true) == .ok)
        #expect(state.phase == .placed)
    }

    @Test func otherActionsAreRejectedWhilePlacing() {
        var state = InspectState(muscles: muscles)
        #expect(state.handle(.hideTarget) == .rejected)
        state.gaze(at: "delta")
        #expect(state.selected == nil)
    }

    @Test func replaceReturnsToPlacingAndResetsOffset() {
        var state = placed()
        state.transform.offset = SIMD2(0.3, 0.1)
        state.transform.yaw = 1
        state.handle(.replaceModel)
        #expect(state.phase == .placing)
        #expect(state.transform.offset == .zero)
        #expect(state.transform.yaw == 1)
    }
}

@Suite("Inspizieren: Auswahl und Sichtbarkeit")
struct InspectSelectionTests {
    @Test func gazeSelectsAndDetailCardFreezesSelection() {
        var state = placed()
        state.gaze(at: "delta")
        #expect(state.selected == "delta")
        state.gaze(at: nil)
        #expect(state.selected == "delta", "Auswahl bleibt, wenn das Fadenkreuz ins Leere zeigt")
        #expect(state.handle(.confirm) == .ok)
        #expect(state.detailOpen)
        state.gaze(at: "trapez")
        #expect(state.selected == "delta")
        state.handle(.back)
        #expect(!state.detailOpen)
        state.gaze(at: "trapez")
        #expect(state.selected == "trapez")
    }

    @Test func confirmWithoutTargetIsRejected() {
        var state = placed()
        #expect(state.handle(.confirm) == .rejected)
    }

    @Test func hideAndBringBack() {
        var state = placed()
        state.gaze(at: "delta")
        state.handle(.hideTarget)
        #expect(!state.isVisible("delta"))
        #expect(state.selected == nil)
        state.gaze(at: "delta")
        #expect(state.selected == nil, "ausgeblendete Muskeln sind nicht anvisierbar")
        state.handle(.back)
        #expect(state.isVisible("delta"))
        #expect(state.selected == "delta")
        #expect(state.handle(.back) == .rejected)
    }

    @Test func isolateTogglesAndBackEndsIt() {
        var state = placed()
        state.gaze(at: "supra")
        state.handle(.isolateTarget)
        #expect(state.visibleMuscles.map(\.id) == ["supra"])
        #expect(state.visibilitySummary.hasPrefix("nur M. supraspinatus"))
        state.handle(.back)
        #expect(state.isolated == nil)
        state.handle(.isolateTarget)
        state.handle(.isolateTarget)
        #expect(state.isolated == nil)
    }

    @Test func layersCycleAndDropHiddenSelection() {
        var state = placed()
        state.gaze(at: "delta")
        state.handle(.confirm)
        state.handle(.cycleLayers)
        #expect(state.minLayer == 2)
        #expect(state.visibleMuscles.map(\.id) == ["supra", "sub"])
        #expect(state.selected == nil)
        #expect(!state.detailOpen)
        #expect(state.visibilitySummary == "ab Schicht 2, Knochen an")
        state.handle(.cycleLayers)
        #expect(state.visibilitySummary == "nur Schicht 3, Knochen an")
        state.handle(.cycleLayers)
        #expect(state.minLayer == 1)
    }

    @Test func stepThroughVisibleMuscles() {
        var state = placed()
        state.handle(.selectNext)
        #expect(state.selected == "delta")
        state.handle(.selectPrevious)
        #expect(state.selected == "sub")
        state.handle(.cycleLayers)
        state.handle(.selectNext)
        state.handle(.selectNext)
        #expect(state.selected == "sub")
        state.handle(.selectNext)
        #expect(state.selected == "supra")
    }

    @Test func bonesToggle() {
        var state = placed()
        state.handle(.toggleBones)
        #expect(!state.showBones)
        #expect(state.visibilitySummary.hasSuffix("Knochen aus"))
    }
}

@Suite("Inspizieren: Bewegen")
struct InspectTransformTests {
    @Test func rotateZoomAndClamp() {
        var state = placed()
        state.update(held: [.rotate(.right)], dt: 1, cameraForward: SIMD2(0, -1))
        #expect(abs(state.transform.yaw - .pi / 2) < 0.0001)
        state.update(held: [.rotate(.up)], dt: 10, cameraForward: SIMD2(0, -1))
        #expect(state.transform.pitch == ModelTransform.maxPitch)
        state.update(held: [.zoomIn], dt: 1, cameraForward: SIMD2(0, -1))
        #expect(abs(state.transform.scale - InspectState.zoomFactorPerSecond) < 0.0001)
        state.update(held: [.zoomOut], dt: 100, cameraForward: SIMD2(0, -1))
        #expect(state.transform.scale == ModelTransform.scaleRange.lowerBound)
    }

    @Test func moveIsRelativeToCamera() {
        var state = placed()
        // Kamera blickt entlang −Z: „hoch“ schiebt vom Betrachter weg, „rechts“ nach +X.
        state.update(held: [.move(.up)], dt: 1, cameraForward: SIMD2(0, -1))
        #expect(abs(state.transform.offset.y + InspectState.moveSpeed) < 0.0001)
        state.update(held: [.move(.right)], dt: 1, cameraForward: SIMD2(0, -2))
        #expect(abs(state.transform.offset.x - InspectState.moveSpeed) < 0.0001)
    }

    @Test func nothingMovesWhilePlacing() {
        var state = InspectState(muscles: muscles)
        state.update(held: [.rotate(.left)], dt: 1, cameraForward: SIMD2(0, -1))
        #expect(state.transform == ModelTransform())
    }
}
