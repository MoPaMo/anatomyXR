import ARKit
import SwiftUI

/// Bettet die AR-Ansicht des Inspizieren-Modus in SwiftUI ein.
struct MonoScreen: UIViewRepresentable {
    let controller: MonoController

    func makeUIView(context: Context) -> ARSCNView {
        controller.sceneView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}
