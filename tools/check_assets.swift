// Prüft die Anatomie-Assets so, wie die App sie sieht: lädt jede Region mit
// SceneKit und gleicht die Knotennamen mit muscles.json ab.
//
//     swift tools/check_assets.swift [AnatomyXR/Resources/Anatomy]
//
// Läuft nur auf macOS (SceneKit). Exit-Code 1 bei Fehlern.
import Foundation
import SceneKit

struct MuscleFile: Decodable {
    let muscles: [Muscle]
}

struct Muscle: Decodable {
    let id: String
    let latin: String
    let region: String
    let layer: Int
    let meshNodes: [String]
    let verified: Bool
}

let directory = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AnatomyXR/Resources/Anatomy")
var failures: [String] = []

let file: MuscleFile
do {
    file = try JSONDecoder().decode(MuscleFile.self, from: Data(contentsOf: directory.appendingPathComponent("muscles.json")))
} catch {
    print("FEHLER: muscles.json nicht lesbar: \(error)")
    exit(1)
}

let ids = file.muscles.map(\.id)
if Set(ids).count != ids.count {
    failures.append("muscles.json enthält doppelte ids")
}
let verifiedCount = file.muscles.filter(\.verified).count
print("muscles.json: \(file.muscles.count) Muskeln, davon \(verifiedCount) als geprüft markiert")

for region in Set(file.muscles.map(\.region)).sorted() {
    let url = directory.appendingPathComponent("\(region).usdz")
    let scene: SCNScene
    do {
        scene = try SCNScene(url: url, options: nil)
    } catch {
        failures.append("\(region).usdz lässt sich mit SceneKit nicht laden: \(error)")
        continue
    }

    var nodes: [String: SCNNode] = [:]
    var triangles = 0
    var meshCount = 0
    var low = SCNVector3(Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude)
    var high = SCNVector3(-Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude)
    scene.rootNode.enumerateHierarchy { node, _ in
        if let name = node.name {
            nodes[name] = node
        }
        guard let geometry = node.geometry else { return }
        meshCount += 1
        triangles += geometry.elements.reduce(0) { $0 + $1.primitiveCount }
        // Ecken der lokalen Box in Weltkoordinaten (inkl. Verschiebung der Wurzel).
        let (a, b) = node.boundingBox
        for x in [a.x, b.x] {
            for y in [a.y, b.y] {
                for z in [a.z, b.z] {
                    let p = node.convertPosition(SCNVector3(x, y, z), to: nil)
                    low = SCNVector3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
                    high = SCNVector3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
                }
            }
        }
    }
    guard meshCount > 0 else {
        failures.append("\(region).usdz enthält keine Geometrie")
        continue
    }

    let size = SCNVector3(high.x - low.x, high.y - low.y, high.z - low.z)
    print("""
        \(region).usdz: \(meshCount) Meshes, \(triangles) Dreiecke
          Größe B × H × T: \(String(format: "%.3f × %.3f × %.3f m", Double(size.x), Double(size.y), Double(size.z)))
          Unterkante y = \(String(format: "%.3f", Double(low.y))), Mitte x/z = \(String(format: "%.3f / %.3f", Double(low.x + high.x) / 2, Double(low.z + high.z) / 2))
        """)

    // Ausrichtung: Y oben (höchste Ausdehnung), Region steht auf y = 0.
    if !(size.y > size.x && size.y > size.z) {
        failures.append("\(region): Höhe (Y) ist nicht die größte Ausdehnung – Achsen vertauscht?")
    }
    if abs(Double(low.y)) > 0.01 {
        failures.append("\(region): Unterkante liegt nicht bei y = 0")
    }

    for muscle in file.muscles where muscle.region == region {
        let missing = muscle.meshNodes.filter { nodes[$0] == nil }
        let status = missing.isEmpty ? "ok" : "FEHLT: \(missing.joined(separator: ", "))"
        print("  L\(muscle.layer) \(muscle.latin.padding(toLength: 24, withPad: " ", startingAt: 0)) \(muscle.meshNodes.joined(separator: ", ")) – \(status)")
        if !missing.isEmpty {
            failures.append("\(muscle.id): Knoten \(missing.joined(separator: ", ")) fehlen in \(region).usdz")
        }
        for name in muscle.meshNodes {
            guard let node = nodes[name] else { continue }
            if node.geometry == nil && node.childNodes.allSatisfy({ $0.geometry == nil }) {
                failures.append("\(muscle.id): Knoten \(name) hat keine Geometrie")
            }
        }
    }
}

if failures.isEmpty {
    print("Assets in Ordnung.")
} else {
    failures.forEach { print("FEHLER: \($0)") }
    exit(1)
}
