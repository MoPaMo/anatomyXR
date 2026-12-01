import Foundation

/// Bewertung einer Karte wie bei Anki.
public enum ReviewRating: String, Codable, CaseIterable, Hashable, Sendable {
    case again, hard, good, easy

    public var displayName: String {
        switch self {
        case .again: "Nochmal"
        case .hard: "Schwer"
        case .good: "Gut"
        case .easy: "Leicht"
        }
    }
}

/// Lernstand einer Karte (SM-2).
public struct CardSchedule: Codable, Hashable, Sendable {
    public var easeFactor: Double
    /// Aktuelles Intervall in Tagen (0 = in dieser Sitzung wiederholen).
    public var intervalDays: Double
    /// Erfolgreiche Wiederholungen in Folge.
    public var repetitions: Int
    /// Wie oft eine gelernte Karte vergessen wurde.
    public var lapses: Int
    public var due: Date
    public var lastReview: Date?

    public init(due: Date, easeFactor: Double = SM2.startEase, intervalDays: Double = 0,
                repetitions: Int = 0, lapses: Int = 0, lastReview: Date? = nil) {
        self.due = due
        self.easeFactor = easeFactor
        self.intervalDays = intervalDays
        self.repetitions = repetitions
        self.lapses = lapses
        self.lastReview = lastReview
    }

    public var isNew: Bool { lastReview == nil }
}

/// SM-2 mit Anki-Bewertungen. Regeln:
/// - **Nochmal:** Wiederholung in 1 Minute (noch in dieser Sitzung), Serie
///   beginnt neu, Leichtigkeit −0,2 (min. 1,3); war die Karte gelernt, zählt ein Fehler.
/// - **Schwer/Gut/Leicht** entsprechen SM-2-Qualität 3/4/5. Leichtigkeit nach
///   SM-2: EF + 0,1 − (5 − q)(0,08 + (5 − q) · 0,02), mindestens 1,3.
/// - Intervalle: 1. Wiederholung 1 Tag (Leicht 4); 2. Wiederholung 3/6/8 Tage;
///   danach vorheriges Intervall × 1,2 (Schwer), × EF (Gut), × EF × 1,3 (Leicht),
///   immer mindestens einen Tag mehr als vorher.
public enum SM2 {
    public static let startEase = 2.5
    public static let minimumEase = 1.3
    public static let relearnDelay: TimeInterval = 60
    private static let day: TimeInterval = 86_400

    public static func review(_ schedule: CardSchedule, rating: ReviewRating, at now: Date) -> CardSchedule {
        var next = schedule
        next.lastReview = now
        guard rating != .again else {
            if schedule.repetitions > 0 { next.lapses += 1 }
            next.repetitions = 0
            next.intervalDays = 0
            next.easeFactor = max(minimumEase, schedule.easeFactor - 0.2)
            next.due = now.addingTimeInterval(relearnDelay)
            return next
        }
        let quality: Double = rating == .hard ? 3 : rating == .good ? 4 : 5
        next.easeFactor = max(minimumEase, schedule.easeFactor + 0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02))
        let interval: Double
        switch schedule.repetitions {
        case 0:
            interval = rating == .easy ? 4 : 1
        case 1:
            interval = rating == .hard ? 3 : rating == .good ? 6 : 8
        default:
            let previous = max(schedule.intervalDays, 1)
            let factor = rating == .hard ? 1.2 : rating == .good ? next.easeFactor : next.easeFactor * 1.3
            interval = max(previous + 1, (previous * factor).rounded())
        }
        next.intervalDays = interval
        next.repetitions += 1
        next.due = now.addingTimeInterval(interval * day)
        return next
    }

    /// Kurzform des nächsten Abstands für die Bewertungsanzeige, z. B. „1 Min“, „6 T“, „2 Mon“.
    public static func nextIntervalText(_ schedule: CardSchedule, rating: ReviewRating, at now: Date) -> String {
        let seconds = review(schedule, rating: rating, at: now).due.timeIntervalSince(now)
        if seconds < 3600 { return "\(max(1, Int((seconds / 60).rounded()))) Min" }
        let days = seconds / day
        if days < 31 { return "\(Int(days.rounded())) T" }
        if days < 365 { return "\(Int((days / 30).rounded())) Mon" }
        return String(format: "%.1f J", days / 365).replacingOccurrences(of: ".", with: ",")
    }
}
