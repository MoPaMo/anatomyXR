import Foundation

/// Ein Muskel aus `muscles.json`. Inhaltsfelder sind ungeprüft, solange
/// `verified` false ist.
public struct Muscle: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var latin: String
    public var german: String
    public var region: String
    /// 1 = oberflächlich, höher = tiefer.
    public var layer: Int
    public var origin: String
    public var insertion: String
    public var innervation: String
    public var action: String
    /// Knotennamen (FMA-IDs) im Regions-Asset.
    public var meshNodes: [String]
    public var verified: Bool

    public init(
        id: String, latin: String, german: String, region: String, layer: Int,
        origin: String = "", insertion: String = "", innervation: String = "", action: String = "",
        meshNodes: [String], verified: Bool = false
    ) {
        self.id = id
        self.latin = latin
        self.german = german
        self.region = region
        self.layer = layer
        self.origin = origin
        self.insertion = insertion
        self.innervation = innervation
        self.action = action
        self.meshNodes = meshNodes
        self.verified = verified
    }
}

/// Ein Knochen oder Knorpel der Referenzschicht aus `bones.json`.
public struct Bone: Codable, Identifiable, Hashable, Sendable {
    /// FMA-ID, zugleich Knotenname im Asset.
    public var id: String
    public var latin: String
    public var german: String
    public var region: String

    public init(id: String, latin: String, german: String, region: String) {
        self.id = id
        self.latin = latin
        self.german = german
        self.region = region
    }
}

/// Was an einem Knoten im Asset hängt.
public enum AnatomyEntry: Hashable, Sendable {
    case muscle(Muscle)
    case bone(Bone)

    public var latin: String {
        switch self {
        case let .muscle(muscle): muscle.latin
        case let .bone(bone): bone.latin
        }
    }

    public var german: String {
        switch self {
        case let .muscle(muscle): muscle.german
        case let .bone(bone): bone.german
        }
    }
}

/// Inhalte aller Regionen; Zugriff nach Region und nach Knotenname.
public struct AnatomyCatalog: Sendable {
    public let muscles: [Muscle]
    public let bones: [Bone]
    private let byNode: [String: AnatomyEntry]

    public init(muscles: [Muscle], bones: [Bone] = []) {
        self.muscles = muscles
        self.bones = bones
        var byNode: [String: AnatomyEntry] = [:]
        for bone in bones {
            byNode[bone.id] = .bone(bone)
        }
        for muscle in muscles {
            for node in muscle.meshNodes {
                byNode[node] = .muscle(muscle)
            }
        }
        self.byNode = byNode
    }

    /// Liest `muscles.json` und, falls vorhanden, `bones.json`.
    public init(musclesJSON: Data, bonesJSON: Data? = nil) throws {
        struct MuscleFile: Decodable { let muscles: [Muscle] }
        struct BoneFile: Decodable { let bones: [Bone] }
        let decoder = JSONDecoder()
        let muscles = try decoder.decode(MuscleFile.self, from: musclesJSON).muscles
        let bones = try bonesJSON.map { try decoder.decode(BoneFile.self, from: $0).bones } ?? []
        self.init(muscles: muscles, bones: bones)
    }

    public func entry(forNode name: String) -> AnatomyEntry? {
        byNode[name]
    }

    public func muscle(withID id: String) -> Muscle? {
        muscles.first { $0.id == id }
    }

    /// Muskeln einer Region, von oberflächlich nach tief, sonst in Dateireihenfolge.
    public func muscles(inRegion region: String) -> [Muscle] {
        muscles.enumerated()
            .filter { $0.element.region == region }
            .sorted { ($0.element.layer, $0.offset) < ($1.element.layer, $1.offset) }
            .map(\.element)
    }

    public func bones(inRegion region: String) -> [Bone] {
        bones.filter { $0.region == region }
    }
}
