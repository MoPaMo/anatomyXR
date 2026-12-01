import Foundation

/// Eine Abfrage-Sitzung wie bei Anki: Frage › Aufdecken › Bewerten.
public struct QuizSession: Sendable {
    public enum Phase: Hashable, Sendable {
        case question
        /// Aufgedeckt. Bei „Finden“ (Typ B) mit dem gewählten Muskel und der
        /// daraus vorgeschlagenen Bewertung.
        case answer(chosenMuscle: String?, suggested: ReviewRating?)
        case finished
    }

    public private(set) var queue: [Card]
    public private(set) var phase: Phase
    public private(set) var reviewed = 0
    /// Typ-B-Karten, bei denen der richtige Muskel gefunden wurde.
    public private(set) var found = 0

    public init(cards: [Card]) {
        queue = cards
        phase = cards.isEmpty ? .finished : .question
    }

    public var current: Card? {
        phase == .finished ? nil : queue.first
    }

    public var remaining: Int { queue.count }

    /// Aufdecken. Bei Typ B prüft die Sitzung den mit dem Fadenkreuz gewählten Muskel.
    @discardableResult
    public mutating func reveal(chosenMuscle: String?) -> Bool {
        guard phase == .question, let card = current else { return false }
        if card.type == .find {
            let correct = chosenMuscle == card.muscleID
            if correct { found += 1 }
            phase = .answer(chosenMuscle: chosenMuscle, suggested: correct ? .good : .again)
        } else {
            phase = .answer(chosenMuscle: nil, suggested: nil)
        }
        return true
    }

    /// Bewertung nach dem Aufdecken. Bei „Nochmal“ kommt die Karte am Ende der
    /// Sitzung noch einmal.
    /// - Returns: die aktualisierte Karte zum Speichern, sonst `nil`.
    public mutating func rate(_ rating: ReviewRating, at now: Date) -> Card? {
        guard case .answer = phase, !queue.isEmpty else { return nil }
        var card = queue.removeFirst()
        card.schedule = SM2.review(card.schedule, rating: rating, at: now)
        reviewed += 1
        if rating == .again {
            queue.append(card)
        }
        phase = queue.isEmpty ? .finished : .question
        return card
    }

    /// Vorgeschlagene Bewertung (Typ B) oder „Gut“.
    public var defaultRating: ReviewRating {
        if case let .answer(_, suggested?) = phase { return suggested }
        return .good
    }
}
