import AnatomyCore
import SceneKit
import UIKit

enum AnatomyModelError: LocalizedError {
    case missingAsset(String)

    var errorDescription: String? {
        switch self {
        case let .missingAsset(name): "Asset \(name).usdz fehlt im App-Bundle."
        }
    }
}

/// Eine geladene Region (z. B. Schulter) mit Zugriff auf die Knoten je Muskel.
@MainActor
final class AnatomyModel {
    /// Wurzel des Assets; die Region steht auf y = 0 und ist horizontal zentriert.
    let node = SCNNode()
    /// Höhe der Region in Metern (unskaliert).
    let height: Float

    private let catalog: AnatomyCatalog
    private var muscleNodes: [String: [SCNNode]] = [:]
    private var boneNodes: [SCNNode] = []

    static let highlightColor = UIColor(red: 1.0, green: 0.76, blue: 0.1, alpha: 1)

    let region: RegionInfo

    init(region: RegionInfo, catalog: AnatomyCatalog, bundle: Bundle = .main) throws {
        guard let url = bundle.url(forResource: region.asset, withExtension: "usdz") else {
            throw AnatomyModelError.missingAsset(region.asset)
        }
        self.region = region
        let scene = try SCNScene(url: url, options: nil)
        // Lokale Referenz: Closures dürfen `self` vor Ende der Initialisierung nicht fangen.
        let root = node
        for child in scene.rootNode.childNodes {
            root.addChildNode(child)
        }
        self.catalog = catalog

        for (index, muscle) in catalog.muscles(inRegion: region.id).enumerated() {
            let nodes = muscle.meshNodes.compactMap { root.childNode(withName: $0, recursively: true) }
            // Eigene Materialkopien je Muskel: eigene Farbe (Grenzen zu Nachbarn
            // sichtbar) und einzeln hervorhebbar.
            let rgb = MusclePalette.rgb(at: index)
            let color = UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
            for meshNode in nodes {
                guard let geometry = meshNode.geometry?.copy() as? SCNGeometry else { continue }
                geometry.materials = geometry.materials.compactMap { $0.copy() as? SCNMaterial }
                for material in geometry.materials {
                    material.diffuse.contents = color
                }
                meshNode.geometry = geometry
            }
            muscleNodes[muscle.id] = nodes
        }
        boneNodes = catalog.bones(inRegion: region.id).compactMap { root.childNode(withName: $0.id, recursively: true) }
        height = Self.verticalExtent(of: root)
    }

    /// Muskel oder Knochen zu einem getroffenen Knoten (sucht auch in Elternknoten).
    func entry(for hitNode: SCNNode) -> AnatomyEntry? {
        var current: SCNNode? = hitNode
        while let candidate = current, candidate !== node {
            if let name = candidate.name, let entry = catalog.entry(forNode: name) {
                return entry
            }
            current = candidate.parent
        }
        return nil
    }

    /// Sichtbarkeit, Hervorhebung und Abblenden übernehmen.
    func apply(_ appearance: ModelAppearance) {
        for (id, nodes) in muscleNodes {
            let visible = appearance.visible.contains(id)
            let highlighted = appearance.highlighted == id
            let dimmed = appearance.dimOthers && !highlighted
            for meshNode in nodes {
                meshNode.isHidden = !visible
                for material in meshNode.geometry?.materials ?? [] {
                    material.emission.contents = highlighted ? Self.highlightColor : UIColor.black
                    material.emission.intensity = highlighted ? 0.55 : 0
                    material.transparency = dimmed ? 0.22 : 1
                    // Halbtransparente Muskeln sollen dahinterliegende nicht verdecken.
                    material.writesToDepthBuffer = !dimmed
                }
            }
        }
        for boneNode in boneNodes {
            boneNode.isHidden = !appearance.showBones
        }
    }

    /// Senkrechte Ausdehnung aller Geometrien relativ zu `root`.
    private static func verticalExtent(of root: SCNNode) -> Float {
        var low = Float.greatestFiniteMagnitude
        var high = -Float.greatestFiniteMagnitude
        root.enumerateHierarchy { child, _ in
            guard child.geometry != nil else { return }
            let (a, b) = child.boundingBox
            for y in [a.y, b.y] {
                for (x, z) in [(a.x, a.z), (b.x, b.z), (a.x, b.z), (b.x, a.z)] {
                    let p = child.convertPosition(SCNVector3(x, y, z), to: root)
                    low = min(low, Float(p.y))
                    high = max(high, Float(p.y))
                }
            }
        }
        return high > low ? high - low : 0.5
    }
}
