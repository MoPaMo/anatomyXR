import AnatomyCore
import SceneKit
import SwiftUI
import UIKit

/// Ein Text-Panel als Fläche in der 3D-Szene (nicht als 2D-Overlay), damit es
/// später im Stereo-Modus für beide Augen richtig erscheint. Der Inhalt ist
/// eine SwiftUI-View, die als Textur gerendert wird.
@MainActor
final class HUDPanel {
    enum Alignment {
        case top, center, bottom
    }

    /// Wird vom Besitzer positioniert (relativ zur Kamera).
    let node = SCNNode()
    private let planeNode = SCNNode()
    private let plane = SCNPlane(width: 0.1, height: 0.05)
    private let alignment: Alignment
    private let renderScale: CGFloat

    /// Meter je SwiftUI-Punkt: 300 pt ergeben 15 cm.
    static let metersPerPoint: CGFloat = 0.0005

    /// - Parameter renderScale: Pixel je Punkt der Textur (große Panels kleiner rendern).
    init(alignment: Alignment = .center, renderScale: CGFloat = 3) {
        self.alignment = alignment
        self.renderScale = renderScale
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        material.diffuse.contents = UIColor.clear
        plane.materials = [material]
        planeNode.geometry = plane
        planeNode.renderingOrder = 1000
        node.addChildNode(planeNode)
        node.isHidden = true
    }

    func show<Content: View>(_ content: Content) {
        let renderer = ImageRenderer(content: content)
        renderer.scale = renderScale
        guard let image = renderer.uiImage else { return }
        plane.width = image.size.width * Self.metersPerPoint
        plane.height = image.size.height * Self.metersPerPoint
        plane.firstMaterial?.diffuse.contents = image
        let half = Float(plane.height / 2)
        planeNode.position = switch alignment {
        case .top: SCNVector3(0, -half, 0)
        case .center: SCNVector3(0, 0, 0)
        case .bottom: SCNVector3(0, half, 0)
        }
        node.isHidden = false
    }

    func hide() {
        node.isHidden = true
    }
}

/// Fadenkreuz in Blickrichtung; gold, wenn es auf einem Muskel liegt.
@MainActor
final class Crosshair {
    let node = SCNNode()
    private let material = SCNMaterial()
    private var targeted = false

    init() {
        material.lightingModel = .constant
        material.diffuse.contents = UIColor.white
        material.readsFromDepthBuffer = false
        material.writesToDepthBuffer = false
        let ring = SCNTorus(ringRadius: 0.005, pipeRadius: 0.0007)
        ring.materials = [material]
        let ringNode = SCNNode(geometry: ring)
        ringNode.eulerAngles.x = .pi / 2
        let dot = SCNSphere(radius: 0.0008)
        dot.materials = [material]
        let dotNode = SCNNode(geometry: dot)
        for child in [ringNode, dotNode] {
            child.renderingOrder = 2000
            node.addChildNode(child)
        }
    }

    func setTargeted(_ value: Bool) {
        guard value != targeted else { return }
        targeted = value
        material.diffuse.contents = value ? AnatomyModel.highlightColor : UIColor.white
    }
}

// MARK: - Inhalte der Panels

private struct HUDBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.72)))
    }
}

private let unverifiedColor = Color(red: 1.0, green: 0.82, blue: 0.35)

/// Statuszeile oben: Region, Sichtbarkeit, Hinweise.
struct HUDStatusView: View {
    let title: String
    let detail: String
    let hint: String?

    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 18, weight: .semibold))
            Text(detail).font(.system(size: 15))
            if let hint {
                Text(hint)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize()
        .modifier(HUDBackground())
    }
}

/// Kurzes Label unter dem Fadenkreuz.
struct HUDLabelView: View {
    let entry: AnatomyEntry

    var body: some View {
        VStack(spacing: 3) {
            Text(entry.latin).font(.system(size: 24, weight: .semibold, design: .serif))
            Text(entry.german).font(.system(size: 16))
            switch entry {
            case let .muscle(muscle) where !muscle.verified:
                Text("Inhalte unbestätigt")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(unverifiedColor)
            case .bone:
                Text("Knochen")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.7))
            default:
                EmptyView()
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize()
        .modifier(HUDBackground())
    }
}

/// Detailkarte zum ausgewählten Muskel.
struct HUDDetailCard: View {
    let muscle: Muscle

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(muscle.latin).font(.system(size: 28, weight: .semibold, design: .serif))
                Text(muscle.german).font(.system(size: 17)).foregroundStyle(.white.opacity(0.8))
            }
            if !muscle.verified {
                Text("Unbestätigt – Inhalte noch nicht mit dem Lehrbuch geprüft")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(unverifiedColor)
            }
            row("Ursprung", muscle.origin)
            row("Ansatz", muscle.insertion)
            row("Innervation", muscle.innervation)
            row("Funktion", muscle.action)
            Text("A oder B schließt die Karte")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
        }
        .frame(width: 440, alignment: .leading)
        .modifier(HUDBackground())
    }

    private func row(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
            Text(text)
                .font(.system(size: 15))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Brillen-Einstellungen: Zeilen mit Wert, ausgewählte Zeile hervorgehoben.
struct HUDSettingsCard: View {
    let rows: [StereoSettingsEditor.Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Brillen-Einstellungen")
                .font(.system(size: 24, weight: .semibold))
                .padding(.bottom, 4)
            ForEach(rows, id: \.item) { row in
                HStack {
                    Text(row.label)
                    Spacer(minLength: 24)
                    Text(row.isSelected ? "‹ \(row.value) ›" : row.value)
                        .monospacedDigit()
                }
                .font(.system(size: 17, weight: row.isSelected ? .semibold : .regular))
                .foregroundStyle(row.isSelected ? Color.black : Color.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(row.isSelected ? Color(red: 1.0, green: 0.76, blue: 0.1) : Color.clear)
                )
            }
            Text("Steuerkreuz ↑↓ wählen, ←→ ändern · A umschalten · Y lang: Standardwerte · B oder Menü: weiter")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .frame(width: 420, alignment: .leading)
        .modifier(HUDBackground())
    }
}

/// Testgitter zum Kalibrieren: gerade Linien sollen in der Brille gerade
/// aussehen und beide Augenbilder deckungsgleich sein.
struct HUDGridView: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 50
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            var y: CGFloat = 0
            while y <= size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += step
            }
            context.stroke(path, with: .color(.white.opacity(0.8)), lineWidth: 2)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            context.fill(Path(ellipseIn: CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16)),
                         with: .color(Color(red: 1.0, green: 0.76, blue: 0.1)))
        }
        .frame(width: 1000, height: 1000)
    }
}
