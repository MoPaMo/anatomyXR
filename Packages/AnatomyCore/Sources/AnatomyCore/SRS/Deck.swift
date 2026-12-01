import Foundation

/// Kartentypen laut Plan.
public enum CardType: String, Codable, CaseIterable, Hashable, Sendable {
    /// Muskel ist hervorgehoben → Namen nennen.
    case name = "A"
    /// Name wird gezeigt → Muskel mit dem Fadenkreuz finden.
    case find = "B"
    /// Muskel ist hervorgehoben → Innervation und Funktion nennen.
    case details = "C"

    public var title: String {
        switch self {
        case .name: "Wie heißt der markierte Muskel?"
        case .find: "Finde den Muskel"
        case .details: "Innervation und Funktion?"
        }
    }
}

public struct Card: Codable, Hashable, Identifiable, Sendable {
    public var muscleID: String
    public var type: CardType
    public var schedule: CardSchedule

    public init(muscleID: String, type: CardType, schedule: CardSchedule) {
        self.muscleID = muscleID
        self.type = type
        self.schedule = schedule
    }

    public var id: String { Self.id(muscleID: muscleID, type: type) }

    public static func id(muscleID: String, type: CardType) -> String {
        "\(muscleID)#\(type.rawValue)"
    }
}

/// Lernstand: gelernte Muskeln und ihre Karten. Wird in der App in SwiftData
/// gehalten und als JSON exportiert/importiert.
public struct Deck: Codable, Hashable, Sendable {
    public var schemaVersion = 1
    public private(set) var cards: [Card]
    /// Muskel-id → Zeitpunkt, an dem der Muskel im Lernen-Modus durchgegangen wurde.
    public private(set) var learnedMuscles: [String: Date]

    public init(cards: [Card] = [], learnedMuscles: [String: Date] = [:]) {
        self.cards = cards
        self.learnedMuscles = learnedMuscles
    }

    public func isLearned(_ muscleID: String) -> Bool {
        learnedMuscles[muscleID] != nil
    }

    public func card(id: String) -> Card? {
        cards.first { $0.id == id }
    }

    /// Muskel als gelernt markieren und seine drei Karten anlegen (sofort fällig).
    /// - Returns: neu angelegte Karten.
    @discardableResult
    public mutating func learn(_ muscleID: String, at now: Date) -> [Card] {
        if learnedMuscles[muscleID] == nil {
            learnedMuscles[muscleID] = now
        }
        let existing = Set(cards.map(\.id))
        let created = CardType.allCases
            .map { Card(muscleID: muscleID, type: $0, schedule: CardSchedule(due: now)) }
            .filter { !existing.contains($0.id) }
        cards += created
        return created
    }

    public mutating func update(_ card: Card) {
        if let index = cards.firstIndex(where: { $0.id == card.id }) {
            cards[index] = card
        } else {
            cards.append(card)
        }
    }

    /// Karten für eine Abfrage-Sitzung: fällige Wiederholungen (älteste zuerst),
    /// dann höchstens `newLimit` neue Karten. Nur Muskeln aus `muscleIDs`, falls angegeben.
    public func sessionCards(at now: Date, newLimit: Int, muscleIDs: Set<String>? = nil) -> [Card] {
        let pool = cards.filter { muscleIDs?.contains($0.muscleID) ?? true }
        let reviews = pool.filter { !$0.schedule.isNew && $0.schedule.due <= now }
            .sorted { $0.schedule.due < $1.schedule.due }
        let fresh = pool.filter(\.schedule.isNew).prefix(max(0, newLimit))
        return reviews + fresh
    }

    /// Fällige Karten (Wiederholungen und neue).
    public func dueCount(at now: Date, muscleIDs: Set<String>? = nil) -> Int {
        cards.filter { (muscleIDs?.contains($0.muscleID) ?? true) && ($0.schedule.isNew || $0.schedule.due <= now) }.count
    }
}
