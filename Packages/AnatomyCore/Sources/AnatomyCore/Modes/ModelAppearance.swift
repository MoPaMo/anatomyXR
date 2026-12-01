import Foundation

/// Was am Modell zu sehen ist: sichtbare Muskeln, Hervorhebung, Abblenden.
/// Die App überträgt das 1:1 auf SceneKit.
public struct ModelAppearance: Hashable, Sendable {
    public var visible: Set<String>
    public var highlighted: String?
    /// Nicht hervorgehobene Muskeln halbtransparent (Lernen, Abfragen).
    public var dimOthers: Bool
    public var showBones: Bool

    public init(visible: Set<String>, highlighted: String?, dimOthers: Bool, showBones: Bool) {
        self.visible = visible
        self.highlighted = highlighted
        self.dimOthers = dimOthers
        self.showBones = showBones
    }

    public static func inspect(_ state: InspectState) -> ModelAppearance {
        ModelAppearance(visible: Set(state.visibleMuscles.map(\.id)), highlighted: state.selected,
                        dimOthers: false, showBones: state.showBones)
    }

    /// Lernen: aktueller Muskel farbig hervorgehoben, Rest halbtransparent;
    /// isoliert nur der aktuelle Muskel. Der aktuelle Muskel bleibt immer sichtbar.
    public static func learn(_ state: InspectState, session: LearnSession) -> ModelAppearance {
        guard let current = session.current?.id else { return inspect(state) }
        let visible: Set<String> = session.isolated
            ? [current]
            : Set(state.visibleMuscles.map(\.id)).union([current])
        return ModelAppearance(visible: visible, highlighted: current, dimOthers: true, showBones: state.showBones)
    }

    /// Abfragen: Typ A/C zeigen den gefragten Muskel hervorgehoben (Rest
    /// halbtransparent, damit auch tiefe Muskeln sichtbar sind). Typ B zeigt bis
    /// zum Aufdecken nur den gerade anvisierten Muskel, danach den richtigen.
    public static func quiz(_ state: InspectState, session: QuizSession) -> ModelAppearance {
        let visible = Set(state.visibleMuscles.map(\.id))
        guard let card = session.current else { return inspect(state) }
        if card.type == .find, session.phase == .question {
            return ModelAppearance(visible: visible, highlighted: state.selected, dimOthers: false, showBones: state.showBones)
        }
        return ModelAppearance(visible: visible.union([card.muscleID]), highlighted: card.muscleID,
                               dimOthers: true, showBones: state.showBones)
    }
}
