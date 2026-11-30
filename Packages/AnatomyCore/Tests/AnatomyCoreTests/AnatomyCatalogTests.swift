import Foundation
import Testing
@testable import AnatomyCore

/// Liest die echten Dateien aus AnatomyXR/Resources/Anatomy.
private func resource(_ name: String) throws -> Data {
    let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: repo.appendingPathComponent("AnatomyXR/Resources/Anatomy/\(name)"))
}

@Suite("Anatomie-Katalog")
struct AnatomyCatalogTests {
    @Test func shippedMusclesJSONIsValid() throws {
        let catalog = try AnatomyCatalog(musclesJSON: resource("muscles.json"))
        #expect(!catalog.muscles.isEmpty)
        #expect(Set(catalog.muscles.map(\.id)).count == catalog.muscles.count)
        let nodes = catalog.muscles.flatMap(\.meshNodes)
        #expect(Set(nodes).count == nodes.count, "ein Mesh-Knoten gehört zu genau einem Muskel")
        for muscle in catalog.muscles {
            #expect(!muscle.meshNodes.isEmpty, "\(muscle.id) hat keine meshNodes")
            #expect((1...3).contains(muscle.layer), "\(muscle.id): Schicht \(muscle.layer)")
            #expect(muscle.meshNodes.allSatisfy { $0.hasPrefix("FMA") })
        }
    }

    @Test func shippedBonesJSONMatchesRegions() throws {
        let catalog = try AnatomyCatalog(musclesJSON: resource("muscles.json"), bonesJSON: resource("bones.json"))
        #expect(!catalog.bones(inRegion: "schulter").isEmpty)
        let muscleNodes = Set(catalog.muscles.flatMap(\.meshNodes))
        #expect(catalog.bones.allSatisfy { !muscleNodes.contains($0.id) })
    }

    @Test func lookupByNodeAndRegionOrder() {
        let catalog = AnatomyCatalog(
            muscles: [
                Muscle(id: "tief", latin: "M. profundus", german: "Tief", region: "r", layer: 3, meshNodes: ["FMA3"]),
                Muscle(id: "oben", latin: "M. superficialis", german: "Oben", region: "r", layer: 1, meshNodes: ["FMA1", "FMA2"]),
                Muscle(id: "anders", latin: "M. alius", german: "Anders", region: "x", layer: 1, meshNodes: ["FMA9"]),
            ],
            bones: [Bone(id: "FMA100", latin: "Scapula", german: "Schulterblatt", region: "r")]
        )
        #expect(catalog.entry(forNode: "FMA2")?.latin == "M. superficialis")
        #expect(catalog.entry(forNode: "FMA100") == .bone(catalog.bones[0]))
        #expect(catalog.entry(forNode: "FMA999") == nil)
        #expect(catalog.muscles(inRegion: "r").map(\.id) == ["oben", "tief"])
    }
}

@Suite("Muskelfarben")
struct MusclePaletteTests {
    @Test func paletteWrapsAndConvertsToUnitRange() {
        let first = MusclePalette.rgb(at: 0)
        #expect(abs(first.red - 0xB3 / 255.0) < 1e-9)
        #expect(abs(first.green - 0x26 / 255.0) < 1e-9)
        #expect(MusclePalette.rgb(at: MusclePalette.colors.count) == first)
        #expect(MusclePalette.rgb(at: -1) == MusclePalette.rgb(at: MusclePalette.colors.count - 1))
    }

    @Test func neighboursInShoulderOrderDiffer() throws {
        let catalog = AnatomyCatalog(muscles: (0..<15).map {
            Muscle(id: "m\($0)", latin: "", german: "", region: "r", layer: 1, meshNodes: ["FMA\($0)"])
        })
        let colors = catalog.muscles(inRegion: "r").indices.map { MusclePalette.colors[$0 % MusclePalette.colors.count] }
        for index in colors.indices.dropFirst() {
            #expect(colors[index] != colors[index - 1])
        }
    }
}
