import Foundation
import Testing
@testable import AnatomyCore

private let t0 = Date(timeIntervalSince1970: 1_000)

@Suite("Tasteninterpreter")
struct ButtonInterpreterTests {
    @Test func buttonWithoutLongBindingFiresOnPress() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.inspect)
        #expect(interpreter.press(.a, at: t0) == [.confirm])
        #expect(interpreter.release(.a, at: t0 + 0.1) == [])
    }

    @Test func shortPressFiresOnRelease() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.inspect)
        #expect(interpreter.press(.x, at: t0) == [])
        #expect(interpreter.tick(at: t0 + 0.2) == [])
        #expect(interpreter.release(.x, at: t0 + 0.2) == [.hideTarget])
    }

    @Test func longPressFiresWhileHeldAndOnlyOnce() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.inspect)
        _ = interpreter.press(.menu, at: t0)
        #expect(interpreter.tick(at: t0 + 0.3) == [])
        #expect(interpreter.tick(at: t0 + 0.6) == [.replaceModel])
        #expect(interpreter.tick(at: t0 + 0.9) == [])
        #expect(interpreter.release(.menu, at: t0 + 1) == [])
    }

    @Test func longPressWithoutTickFiresOnRelease() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.inspect)
        _ = interpreter.press(.y, at: t0)
        #expect(interpreter.release(.y, at: t0 + 0.7) == [.toggleBones])
    }

    @Test func directionPadHoldRotatesAndModifiersSwitchMeaning() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.inspect)
        #expect(interpreter.press(.dpadUp, at: t0) == [])
        #expect(interpreter.heldActions == [.rotate(.up)])
        _ = interpreter.press(.leftShoulder, at: t0)
        #expect(interpreter.heldActions == [.zoomIn])
        _ = interpreter.release(.leftShoulder, at: t0)
        _ = interpreter.press(.rightShoulder, at: t0)
        #expect(interpreter.heldActions == [.move(.up)])
        _ = interpreter.release(.dpadUp, at: t0)
        #expect(interpreter.heldActions.isEmpty)
    }

    @Test func modifierWithoutComboFallsBackToPlainBinding() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.inspect)
        _ = interpreter.press(.leftShoulder, at: t0)
        #expect(interpreter.press(.a, at: t0) == [.confirm])
    }

    @Test func repeatedPressIsIgnoredAndResetClearsEverything() {
        var interpreter = ButtonInterpreter(bindings: DefaultBindings.inspect)
        #expect(interpreter.press(.b, at: t0) == [.back])
        #expect(interpreter.press(.b, at: t0) == [])
        _ = interpreter.press(.dpadLeft, at: t0)
        interpreter.reset()
        #expect(interpreter.held.isEmpty)
        #expect(interpreter.heldActions.isEmpty)
        #expect(interpreter.release(.b, at: t0) == [])
    }

    @Test func directionPadMapping() {
        #expect(GameButton.directionPadButtons(x: 0, y: 1) == [.dpadUp])
        #expect(GameButton.directionPadButtons(x: -1, y: 1) == [.dpadUp, .dpadLeft])
        #expect(GameButton.directionPadButtons(x: 0.2, y: -0.1).isEmpty)
        #expect(GameButton(elementName: "Button Options") == .options)
        #expect(GameButton(elementName: "Direction Pad") == nil)
    }
}
