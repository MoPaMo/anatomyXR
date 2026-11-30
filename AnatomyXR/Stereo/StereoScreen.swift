import MetalKit
import SwiftUI

/// Bettet die Stereo-Darstellung (MTKView) in SwiftUI ein.
struct StereoScreen: UIViewRepresentable {
    let controller: StereoController

    func makeUIView(context: Context) -> MTKView {
        controller.view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}
}
