import Foundation

/// Eine Körperregion aus `regions.json` (von der Pipeline geschrieben).
public struct RegionInfo: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    /// Dateiname des USDZ ohne Endung.
    public var asset: String
    public var order: Int
    public var heightMeters: Double

    public init(id: String, title: String, asset: String, order: Int, heightMeters: Double) {
        self.id = id
        self.title = title
        self.asset = asset
        self.order = order
        self.heightMeters = heightMeters
    }

    /// Startgröße beim Laden: große Regionen (Bein ~1 m) so verkleinern, dass
    /// sie auf einen Tisch passen; kleine bleiben in Originalgröße.
    public var initialScale: Float {
        heightMeters > 0.6 ? Float(0.6 / heightMeters) : 1
    }

    public static func decodeList(_ data: Data) throws -> [RegionInfo] {
        struct File: Decodable { let regions: [RegionInfo] }
        return try JSONDecoder().decode(File.self, from: data).regions.sorted { ($0.order, $0.id) < ($1.order, $1.id) }
    }
}
