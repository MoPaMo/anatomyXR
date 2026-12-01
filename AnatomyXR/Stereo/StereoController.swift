import ARKit
import AnatomyCore
import CoreVideo
import Metal
import MetalKit
import SceneKit
import UIKit

enum StereoError: LocalizedError {
    case noMetal
    case shaderMissing
    case missingFunction(String)

    var errorDescription: String? {
        switch self {
        case .noMetal: "Metal ist auf diesem Gerät nicht verfügbar."
        case .shaderMissing: "StereoShaders.metal.txt fehlt im App-Bundle."
        case let .missingFunction(name): "Shader-Funktion \(name) fehlt."
        }
    }
}

/// Stereo-Darstellung für die Brille. Pro Frame:
/// 1. Kamerapose von ARKit holen und die gemeinsame `AnatomyScene` weiterschalten.
/// 2. Je Auge in eine eigene Textur: Kamerafenster (oder dunkler Raum), darüber
///    die Szene aus einer um ±IPD/2 versetzten Kamera (eigener `SCNRenderer`).
/// 3. Beide Augenbilder mit Linsen-Gegenverzerrung unter die Linsenmitten.
@MainActor
final class StereoController: NSObject {
    let view: MTKView
    private let anatomyScene: AnatomyScene
    private let settings: () -> StereoSettings

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let backgroundPipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    private let textureCache: CVMetalTextureCache
    private let renderers: [SCNRenderer]
    private let eyeNodes: [SCNNode]

    private var eyeColor: [MTLTexture] = []
    private var eyeDepth: [MTLTexture] = []
    /// Kamera-Texturen der letzten Frames festhalten, bis die GPU sie sicher gelesen hat.
    private var retainedCameraTextures: [[CVMetalTexture]] = []
    private var lastTime: CFTimeInterval?

    private static let colorFormat = MTLPixelFormat.bgra8Unorm_srgb
    private static let depthFormat = MTLPixelFormat.depth32Float
    private static let roomColor = MTLClearColor(red: 0.035, green: 0.04, blue: 0.045, alpha: 1)

    init(scene: AnatomyScene, settings: @escaping () -> StereoSettings) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw StereoError.noMetal
        }
        guard let url = Bundle.main.url(forResource: "StereoShaders.metal", withExtension: "txt") else {
            throw StereoError.shaderMissing
        }
        let library = try device.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
        func function(_ name: String) throws -> MTLFunction {
            guard let function = library.makeFunction(name: name) else { throw StereoError.missingFunction(name) }
            return function
        }

        let background = MTLRenderPipelineDescriptor()
        background.vertexFunction = try function("background_vertex")
        background.fragmentFunction = try function("background_fragment")
        background.colorAttachments[0].pixelFormat = Self.colorFormat
        let composite = MTLRenderPipelineDescriptor()
        composite.vertexFunction = try function("fullscreen_vertex")
        composite.fragmentFunction = try function("composite_fragment")
        composite.colorAttachments[0].pixelFormat = Self.colorFormat

        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
        guard let cache else { throw StereoError.noMetal }

        var renderers: [SCNRenderer] = []
        var eyeNodes: [SCNNode] = []
        for _ in 0..<2 {
            let camera = SCNCamera()
            camera.zNear = 0.05   // gute Tiefenauflösung gegen Flimmern
            camera.zFar = 20
            camera.projectionDirection = .vertical
            let node = SCNNode()
            node.camera = camera
            scene.headNode.addChildNode(node)
            let renderer = SCNRenderer(device: device, options: nil)
            renderer.scene = scene.scene
            renderer.pointOfView = node
            renderer.autoenablesDefaultLighting = true
            renderers.append(renderer)
            eyeNodes.append(node)
        }

        self.device = device
        self.queue = queue
        self.backgroundPipeline = try device.makeRenderPipelineState(descriptor: background)
        self.compositePipeline = try device.makeRenderPipelineState(descriptor: composite)
        self.textureCache = cache
        self.renderers = renderers
        self.eyeNodes = eyeNodes
        self.anatomyScene = scene
        self.settings = settings

        view = MTKView(frame: .zero, device: device)
        view.colorPixelFormat = Self.colorFormat
        view.depthStencilPixelFormat = .invalid
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.preferredFramesPerSecond = 60
        view.enableSetNeedsDisplay = false
        view.isPaused = true
        super.init()
        view.delegate = self
    }

    func start() {
        anatomyScene.resume()
        lastTime = nil
        view.isPaused = false
    }

    func stop() {
        view.isPaused = true
        anatomyScene.pause()
    }

    // MARK: Frame

    private func render() {
        let settings = settings()
        let now = CACurrentMediaTime()
        let dt = lastTime.map { now - $0 } ?? 0
        lastTime = now
        guard let frame = anatomyScene.session.currentFrame else { return }

        let interface = view.window?.windowScene?.interfaceOrientation ?? .landscapeRight
        let orientation: UIInterfaceOrientation = interface.isLandscape ? interface : .landscapeRight
        // ARSCNView setzt im Mono-Modus das Kamerabild als Szenenhintergrund; hier zeichnen wir es selbst.
        anatomyScene.scene.background.contents = nil
        anatomyScene.hudScale = Float(settings.hudDistanceM / 0.5)
        anatomyScene.step(dt: dt, cameraTransform: frame.camera.viewMatrix(for: orientation).inverse)

        guard let drawable = view.currentDrawable,
              let finalPass = view.currentRenderPassDescriptor,
              let commandBuffer = queue.makeCommandBuffer() else { return }

        let size = view.drawableSize
        let viewports = StereoLayout.viewports(drawableWidth: Double(size.width), drawableHeight: Double(size.height),
                                               settings: settings)
        guard prepareEyeTextures(width: Int(viewports[0].width), height: Int(viewports[0].height)) else { return }

        // Blickwinkel: Kamera aus den Intrinsics, Auge aus den Einstellungen.
        let resolution = frame.camera.imageResolution
        let intrinsics = frame.camera.intrinsics
        let cameraTanX = Double(resolution.width) / (2 * Double(intrinsics[0][0]))
        let cameraTanY = Double(resolution.height) / (2 * Double(intrinsics[1][1]))
        let eyeTanY = StereoLayout.eyeTanY(settings: settings, cameraTanY: cameraTanY)
        let fieldOfView = 2 * atan(eyeTanY) * 180 / .pi
        let camera = settings.background == .camera ? cameraTextures(frame.capturedImage) : nil
        let toImage = frame.displayTransform(for: orientation, viewportSize: resolution).inverted()

        for eye in 0..<2 {
            let viewport = viewports[eye]
            let side: Float = eye == 0 ? -1 : 1
            eyeNodes[eye].simdPosition = SIMD3(side * Float(settings.ipdMM / 2000), 0, 0)
            eyeNodes[eye].camera?.fieldOfView = CGFloat(fieldOfView)

            let backgroundPass = MTLRenderPassDescriptor()
            backgroundPass.colorAttachments[0].texture = eyeColor[eye]
            backgroundPass.colorAttachments[0].loadAction = .clear
            backgroundPass.colorAttachments[0].clearColor = settings.background == .camera
                ? MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1) : Self.roomColor
            backgroundPass.colorAttachments[0].storeAction = .store
            if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: backgroundPass) {
                if let camera {
                    let extent = StereoLayout.backgroundExtent(cameraTanX: cameraTanX, cameraTanY: cameraTanY,
                                                               eyeTanY: eyeTanY, aspect: viewport.aspect)
                    var uniforms = BackgroundUniforms(
                        halfExtent: SIMD2(Float(extent.x), Float(extent.y)),
                        transformRow0: SIMD2(Float(toImage.a), Float(toImage.c)),
                        transformRow1: SIMD2(Float(toImage.b), Float(toImage.d)),
                        translation: SIMD2(Float(toImage.tx), Float(toImage.ty))
                    )
                    encoder.setRenderPipelineState(backgroundPipeline)
                    encoder.setVertexBytes(&uniforms, length: MemoryLayout<BackgroundUniforms>.stride, index: 0)
                    encoder.setFragmentTexture(camera.luma, index: 0)
                    encoder.setFragmentTexture(camera.chroma, index: 1)
                    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                }
                encoder.endEncoding()
            }

            let scenePass = MTLRenderPassDescriptor()
            scenePass.colorAttachments[0].texture = eyeColor[eye]
            scenePass.colorAttachments[0].loadAction = .load
            scenePass.colorAttachments[0].storeAction = .store
            scenePass.depthAttachment.texture = eyeDepth[eye]
            scenePass.depthAttachment.loadAction = .clear
            scenePass.depthAttachment.clearDepth = 1
            scenePass.depthAttachment.storeAction = .dontCare
            renderers[eye].render(
                atTime: now,
                viewport: CGRect(x: 0, y: 0, width: viewport.width, height: viewport.height),
                commandBuffer: commandBuffer,
                passDescriptor: scenePass
            )
        }

        finalPass.colorAttachments[0].loadAction = .clear
        finalPass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: finalPass) {
            encoder.setRenderPipelineState(compositePipeline)
            for eye in 0..<2 {
                let viewport = viewports[eye]
                encoder.setViewport(MTLViewport(originX: viewport.x, originY: viewport.y,
                                                width: viewport.width, height: viewport.height, znear: 0, zfar: 1))
                var uniforms = CompositeUniforms(
                    lensCenter: SIMD2(Float(viewport.lensCenterU), Float(viewport.lensCenterV)),
                    aspect: Float(viewport.aspect),
                    k1: Float(settings.k1),
                    k2: Float(settings.k2),
                    distortion: settings.distortionEnabled ? 1 : 0
                )
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<CompositeUniforms>.stride, index: 0)
                encoder.setFragmentTexture(eyeColor[eye], index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
            encoder.endEncoding()
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    /// Augen-Texturen in Viewport-Größe; neu anlegen, wenn sich die Größe ändert.
    private func prepareEyeTextures(width: Int, height: Int) -> Bool {
        guard width > 0, height > 0 else { return false }
        if let first = eyeColor.first, first.width == width, first.height == height {
            return true
        }
        let color = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.colorFormat, width: width, height: height, mipmapped: false)
        color.usage = [.renderTarget, .shaderRead]
        color.storageMode = .private
        let depth = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.depthFormat, width: width, height: height, mipmapped: false)
        depth.usage = [.renderTarget]
        depth.storageMode = .private
        let colors = (0..<2).compactMap { _ in device.makeTexture(descriptor: color) }
        let depths = (0..<2).compactMap { _ in device.makeTexture(descriptor: depth) }
        guard colors.count == 2, depths.count == 2 else { return false }
        eyeColor = colors
        eyeDepth = depths
        return true
    }

    /// Y- und CbCr-Ebene des Kamerabilds als Metal-Texturen.
    private func cameraTextures(_ buffer: CVPixelBuffer) -> (luma: MTLTexture, chroma: MTLTexture)? {
        guard CVPixelBufferGetPlaneCount(buffer) >= 2,
              let luma = cvTexture(buffer, plane: 0, format: .r8Unorm),
              let chroma = cvTexture(buffer, plane: 1, format: .rg8Unorm),
              let lumaTexture = CVMetalTextureGetTexture(luma),
              let chromaTexture = CVMetalTextureGetTexture(chroma) else { return nil }
        retainedCameraTextures.append([luma, chroma])
        if retainedCameraTextures.count > 3 {
            retainedCameraTextures.removeFirst()
        }
        return (lumaTexture, chromaTexture)
    }

    private func cvTexture(_ buffer: CVPixelBuffer, plane: Int, format: MTLPixelFormat) -> CVMetalTexture? {
        var texture: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, textureCache, buffer, nil, format,
            CVPixelBufferGetWidthOfPlane(buffer, plane), CVPixelBufferGetHeightOfPlane(buffer, plane),
            plane, &texture
        )
        return status == kCVReturnSuccess ? texture : nil
    }
}

extension StereoController: MTKViewDelegate {
    nonisolated func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    nonisolated func draw(in view: MTKView) {
        MainActor.assumeIsolated {
            render()
        }
    }
}

// Speicherlayout wie in StereoShaders.metal.txt.
private struct BackgroundUniforms {
    var halfExtent: SIMD2<Float>
    var transformRow0: SIMD2<Float>
    var transformRow1: SIMD2<Float>
    var translation: SIMD2<Float>
}

private struct CompositeUniforms {
    var lensCenter: SIMD2<Float>
    var aspect: Float
    var k1: Float
    var k2: Float
    var distortion: Float
}
