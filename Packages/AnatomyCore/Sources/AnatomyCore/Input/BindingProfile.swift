import Foundation

/// In welchem Modus eine Belegung gilt.
public enum BindingContext: String, Codable, CaseIterable, Hashable, Sendable {
    case learn, inspect, quiz, menu, settings

    public var title: String {
        switch self {
        case .learn: "Lernen"
        case .inspect: "Inspizieren"
        case .quiz: "Abfragen"
        case .menu: "Modus-Menü"
        case .settings: "Brillen-Einstellungen"
        }
    }

    public var defaults: [InputBinding] {
        switch self {
        case .learn: DefaultBindings.learn
        case .inspect: DefaultBindings.inspect
        case .quiz: DefaultBindings.quiz
        case .menu: DefaultBindings.menu
        case .settings: DefaultBindings.settings
        }
    }
}

/// Frei konfigurierbare Tastenbelegung je Modus (Belegungs-Editor).
public struct BindingProfile: Codable, Hashable, Sendable {
    /// Nur geänderte Modi; fehlende nutzen die Standardbelegung.
    private var custom: [String: [InputBinding]] = [:]

    public init() {}

    public static let standard = BindingProfile()

    public func bindings(for context: BindingContext) -> [InputBinding] {
        custom[context.rawValue] ?? context.defaults
    }

    public func isCustomized(_ context: BindingContext) -> Bool {
        custom[context.rawValue] != nil
    }

    /// Weist der Belegung an `index` eine neue Taste (und ggf. einen Modifikator) zu.
    /// Hat eine andere Belegung im selben Modus schon genau diese Kombination,
    /// tauschen beide ihre Tasten – so geht keine Aktion verloren.
    public mutating func reassign(_ context: BindingContext, index: Int, button: GameButton, modifier: GameButton?) {
        var list = bindings(for: context)
        guard list.indices.contains(index) else { return }
        let old = list[index]
        if let other = list.indices.first(where: {
            $0 != index && list[$0].button == button && list[$0].modifier == modifier && list[$0].trigger == old.trigger
        }) {
            list[other].button = old.button
            list[other].modifier = old.modifier
        }
        list[index].button = button
        list[index].modifier = modifier
        custom[context.rawValue] = list
    }

    /// Kurz ↔ lang umschalten (gehaltene Aktionen bleiben gehalten).
    /// - Returns: `false`, wenn die Kombination schon belegt ist.
    @discardableResult
    public mutating func toggleTrigger(_ context: BindingContext, index: Int) -> Bool {
        var list = bindings(for: context)
        guard list.indices.contains(index), list[index].trigger != .hold else { return false }
        var changed = list[index]
        changed.trigger = changed.trigger == .press ? .longPress : .press
        let taken = list.enumerated().contains { offset, binding in
            offset != index && binding.button == changed.button && binding.modifier == changed.modifier
                && binding.trigger == changed.trigger
        }
        guard !taken else { return false }
        list[index] = changed
        custom[context.rawValue] = list
        return true
    }

    public mutating func reset(_ context: BindingContext) {
        custom[context.rawValue] = nil
    }
}
