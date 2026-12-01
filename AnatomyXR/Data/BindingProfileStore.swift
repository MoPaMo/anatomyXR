import AnatomyCore
import Foundation
import Observation

/// Tastenbelegung je Modus, in den UserDefaults gespeichert.
@MainActor
@Observable
final class BindingProfileStore {
    var profile: BindingProfile {
        didSet { save() }
    }

    private static let key = "bindingProfile"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let stored = try? JSONDecoder().decode(BindingProfile.self, from: data) {
            profile = stored
        } else {
            profile = .standard
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
