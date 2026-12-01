import Foundation

/// Geführter Durchgang durch eine Region, von oberflächlich nach tief.
public struct LearnSession: Sendable {
    public let muscles: [Muscle]
    public private(set) var index = 0
    public private(set) var isolated = false
    public private(set) var finished = false

    /// - Parameter muscles: Muskeln der Region in Lernreihenfolge
    ///   (`AnatomyCatalog.muscles(inRegion:)`).
    public init(muscles: [Muscle], startAt start: Int = 0) {
        self.muscles = muscles
        index = min(max(start, 0), max(muscles.count - 1, 0))
        finished = muscles.isEmpty
    }

    public var current: Muscle? {
        finished || muscles.isEmpty ? nil : muscles[index]
    }

    /// z. B. „3 / 15“.
    public var progressText: String {
        finished ? "fertig" : "\(index + 1) / \(muscles.count)"
    }

    /// Weiter zum nächsten Muskel.
    /// - Returns: der abgeschlossene Muskel (kommt ins Abfrage-Deck), sonst `nil`.
    public mutating func next() -> Muscle? {
        guard let done = current else { return nil }
        if index + 1 < muscles.count {
            index += 1
        } else {
            finished = true
        }
        isolated = false
        return done
    }

    @discardableResult
    public mutating func previous() -> Bool {
        if finished, !muscles.isEmpty {
            finished = false
            return true
        }
        guard index > 0 else { return false }
        index -= 1
        isolated = false
        return true
    }

    public mutating func toggleIsolation() {
        guard current != nil else { return }
        isolated.toggle()
    }
}
