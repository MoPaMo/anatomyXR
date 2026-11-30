import AnatomyCore
import Foundation
import Observation

/// Aktuelle Brillen-Einstellungen, in den UserDefaults gespeichert. Der
/// Stereo-Renderer liest sie pro Frame, die Oberfläche beobachtet sie.
@MainActor
@Observable
final class StereoSettingsStore {
    var value: StereoSettings {
        didSet { save() }
    }

    private static let key = "stereoSettings"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let stored = try? JSONDecoder().decode(StereoSettings.self, from: data) {
            value = stored
        } else {
            value = .gearVR
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
