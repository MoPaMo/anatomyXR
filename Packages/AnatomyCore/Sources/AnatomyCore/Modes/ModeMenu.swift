import Foundation

/// Hauptmodi der App.
public enum AppMode: String, Codable, CaseIterable, Hashable, Sendable {
    case learn, inspect, quiz

    public var title: String {
        switch self {
        case .learn: "Lernen"
        case .inspect: "Inspizieren"
        case .quiz: "Abfragen"
        }
    }
}

/// Modus-Menü in der Brille (Menü-Taste): Modus wählen, Region wechseln,
/// Brillen-Einstellungen und Verwaltung öffnen.
public struct ModeMenu: Sendable {
    public enum Item: String, CaseIterable, Hashable, Sendable {
        case learn, inspect, quiz, region, headset, manage
    }

    public enum Outcome: Hashable, Sendable {
        case none
        case rejected
        case close
        case choose(Item)
        case regionChanged(String)
    }

    public struct Row: Hashable, Sendable {
        public var item: Item
        public var label: String
        public var value: String
        public var isSelected: Bool
    }

    public let regions: [RegionInfo]
    public private(set) var regionIndex: Int
    public private(set) var selected: Item
    /// Fällige Karten der aktuellen Region (Anzeige).
    public var dueCount: Int

    public init(regions: [RegionInfo], currentRegion: String, currentMode: AppMode, dueCount: Int = 0) {
        self.regions = regions
        regionIndex = regions.firstIndex { $0.id == currentRegion } ?? 0
        selected = Item(rawValue: currentMode.rawValue) ?? .inspect
        self.dueCount = dueCount
    }

    public var region: RegionInfo? {
        regions.indices.contains(regionIndex) ? regions[regionIndex] : nil
    }

    public var rows: [Row] {
        Item.allCases.map { item in
            let (label, value): (String, String) = switch item {
            case .learn: ("Lernen", "")
            case .inspect: ("Inspizieren", "")
            case .quiz: ("Abfragen", dueCount == 1 ? "1 Karte fällig" : "\(dueCount) Karten fällig")
            case .region: ("Region", region?.title ?? "–")
            case .headset: ("Brillen-Einstellungen", "")
            case .manage: ("Lernstand & Belegung", "am iPhone")
            }
            return Row(item: item, label: label, value: value, isSelected: item == selected)
        }
    }

    public mutating func handle(_ action: InputAction) -> Outcome {
        let items = Item.allCases
        switch action {
        case .navigate(.up), .navigate(.down):
            guard let index = items.firstIndex(of: selected) else { return .rejected }
            let next = index + (action == .navigate(.up) ? -1 : 1)
            guard items.indices.contains(next) else { return .rejected }
            selected = items[next]
            return .none
        case .navigate(.left), .navigate(.right):
            guard selected == .region, regions.count > 1 else { return .rejected }
            let step = action == .navigate(.left) ? -1 : 1
            regionIndex = (regionIndex + step + regions.count) % regions.count
            return .regionChanged(regions[regionIndex].id)
        case .confirm:
            return selected == .region ? .close : .choose(selected)
        case .back, .modeMenu:
            return .close
        default:
            return .rejected
        }
    }
}
