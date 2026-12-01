import AnatomyCore
import Foundation
import Observation
import SwiftData

/// Eine Karte mit ihrem Lernstand (SwiftData).
@Model
final class CardRecord {
    @Attribute(.unique) var cardID: String
    var muscleID: String
    var typeRaw: String
    var easeFactor: Double
    var intervalDays: Double
    var repetitions: Int
    var lapses: Int
    var due: Date
    var lastReview: Date?

    init(card: Card) {
        cardID = card.id
        muscleID = card.muscleID
        typeRaw = card.type.rawValue
        easeFactor = card.schedule.easeFactor
        intervalDays = card.schedule.intervalDays
        repetitions = card.schedule.repetitions
        lapses = card.schedule.lapses
        due = card.schedule.due
        lastReview = card.schedule.lastReview
    }

    func apply(_ card: Card) {
        easeFactor = card.schedule.easeFactor
        intervalDays = card.schedule.intervalDays
        repetitions = card.schedule.repetitions
        lapses = card.schedule.lapses
        due = card.schedule.due
        lastReview = card.schedule.lastReview
    }

    var card: Card? {
        guard let type = CardType(rawValue: typeRaw) else { return nil }
        return Card(muscleID: muscleID, type: type, schedule: CardSchedule(
            due: due, easeFactor: easeFactor, intervalDays: intervalDays,
            repetitions: repetitions, lapses: lapses, lastReview: lastReview))
    }
}

/// Ein im Lernen-Modus durchgegangener Muskel (SwiftData).
@Model
final class LearnedMuscleRecord {
    @Attribute(.unique) var muscleID: String
    var learnedAt: Date

    init(muscleID: String, learnedAt: Date) {
        self.muscleID = muscleID
        self.learnedAt = learnedAt
    }
}

/// Lernstand der App: hält das `Deck` aus AnatomyCore und spiegelt jede
/// Änderung in SwiftData. Export/Import als JSON.
@MainActor
@Observable
final class DeckStore {
    private(set) var deck = Deck()
    /// Gesetzt, wenn der Speicher nicht geöffnet werden konnte (Lernstand dann nur im Speicher).
    private(set) var storageError: String?

    private let container: ModelContainer?
    @ObservationIgnored private var cardRecords: [String: CardRecord] = [:]
    @ObservationIgnored private var learnedRecords: [String: LearnedMuscleRecord] = [:]

    init() {
        do {
            container = try ModelContainer(for: CardRecord.self, LearnedMuscleRecord.self)
        } catch {
            container = nil
            storageError = error.localizedDescription
        }
        load()
    }

    private var context: ModelContext? { container?.mainContext }

    private func load() {
        guard let context else { return }
        do {
            let cards = try context.fetch(FetchDescriptor<CardRecord>())
            let learned = try context.fetch(FetchDescriptor<LearnedMuscleRecord>())
            cardRecords = Dictionary(cards.map { ($0.cardID, $0) }, uniquingKeysWith: { first, _ in first })
            learnedRecords = Dictionary(learned.map { ($0.muscleID, $0) }, uniquingKeysWith: { first, _ in first })
            deck = Deck(cards: cards.compactMap(\.card).sorted { $0.id < $1.id },
                        learnedMuscles: Dictionary(learned.map { ($0.muscleID, $0.learnedAt) }, uniquingKeysWith: { first, _ in first }))
        } catch {
            storageError = error.localizedDescription
        }
    }

    /// Muskel im Lernen-Modus abgeschlossen: Karten anlegen.
    func learn(_ muscleID: String) {
        let created = deck.learn(muscleID, at: .now)
        guard let context else { return }
        if learnedRecords[muscleID] == nil, let date = deck.learnedMuscles[muscleID] {
            let record = LearnedMuscleRecord(muscleID: muscleID, learnedAt: date)
            context.insert(record)
            learnedRecords[muscleID] = record
        }
        for card in created {
            let record = CardRecord(card: card)
            context.insert(record)
            cardRecords[card.id] = record
        }
        save()
    }

    /// Bewertete Karte speichern.
    func update(_ card: Card) {
        deck.update(card)
        guard let context else { return }
        if let record = cardRecords[card.id] {
            record.apply(card)
        } else {
            let record = CardRecord(card: card)
            context.insert(record)
            cardRecords[card.id] = record
        }
        save()
    }

    func exportJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(deck)
    }

    /// Ersetzt den gesamten Lernstand.
    func importJSON(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let imported = try decoder.decode(Deck.self, from: data)
        replace(with: imported)
    }

    func reset() {
        replace(with: Deck())
    }

    private func replace(with newDeck: Deck) {
        if let context {
            for record in cardRecords.values { context.delete(record) }
            for record in learnedRecords.values { context.delete(record) }
            cardRecords = [:]
            learnedRecords = [:]
            for card in newDeck.cards {
                let record = CardRecord(card: card)
                context.insert(record)
                cardRecords[card.id] = record
            }
            for (muscleID, date) in newDeck.learnedMuscles {
                let record = LearnedMuscleRecord(muscleID: muscleID, learnedAt: date)
                context.insert(record)
                learnedRecords[muscleID] = record
            }
            save()
        }
        deck = newDeck
    }

    private func save() {
        do {
            try context?.save()
        } catch {
            storageError = error.localizedDescription
        }
    }
}
