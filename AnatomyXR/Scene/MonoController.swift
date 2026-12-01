import ARKit
import SceneKit
import UIKit

/// Mono-Darstellung (iPhone in der Hand): ARSCNView zeigt Kamerabild und die
/// gemeinsame `InspectScene`. Die Logik steckt in der Szene.
@MainActor
final class InspectController: NSObject {
    let sceneView = ARSCNView(frame: .zero)
    private let inspectScene: InspectScene
    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?

    init(scene: InspectScene) {
        inspectScene = scene
        super.init()
        sceneView.session = scene.session
        sceneView.scene = scene.scene
        sceneView.autoenablesDefaultLighting = true
        sceneView.automaticallyUpdatesLighting = true
    }

    func start() {
        inspectScene.hudScale = 1
        inspectScene.resume()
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
        inspectScene.pause()
    }

    @objc private func step(_ link: CADisplayLink) {
        let dt = lastTimestamp.map { link.timestamp - $0 } ?? 0
        lastTimestamp = link.timestamp
        guard let camera = sceneView.pointOfView else { return }
        inspectScene.step(dt: dt, cameraTransform: camera.simdWorldTransform)
    }
}
