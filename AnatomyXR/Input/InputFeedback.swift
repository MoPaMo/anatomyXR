import AudioToolbox
import UIKit

/// Kurzes Feedback für jede erkannte Aktion – in der Brille sieht man den
/// Controller nicht.
@MainActor
final class InputFeedback {
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let notification = UINotificationFeedbackGenerator()

    /// Systemklang „Tock“ (Tastaturklick); folgt dem Stummschalter.
    private static let clickSound: SystemSoundID = 1104

    func success() {
        impact.impactOccurred()
        AudioServicesPlaySystemSound(Self.clickSound)
    }

    func failure() {
        notification.notificationOccurred(.error)
    }
}
