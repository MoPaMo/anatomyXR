import ARKit
import SwiftUI

/// Bettet die AR-Ansicht des Inspizieren-Modus in SwiftUI ein.
struct InspectScreen: UIViewRepresentable {
    let controller: InspectController

    func makeUIView(context: Context) -> ARSCNView {
        controller.sceneView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}
