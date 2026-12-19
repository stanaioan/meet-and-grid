/// What a NEW meeting's "Pre-flight" toggle starts as. A meeting's own toggle always wins once it exists.
enum PreflightDefault: String, CaseIterable, Identifiable, Sendable {
    /// On exactly when Auto-join is on (until the user touches the toggle). The original behaviour.
    case followAutoJoin
    case alwaysOn
    case alwaysOff

    var id: String { rawValue }

    var label: String {
        switch self {
        case .followAutoJoin: "Follow Auto-join"
        case .alwaysOn: "Always on"
        case .alwaysOff: "Always off"
        }
    }

    /// The starting value, given whether Auto-join is on.
    func value(autoJoin: Bool) -> Bool {
        switch self {
        case .followAutoJoin: autoJoin
        case .alwaysOn: true
        case .alwaysOff: false
        }
    }

    /// One line of help shown under the picker.
    var help: String {
        switch self {
        case .followAutoJoin: "New meetings mute the microphone only if Auto-join is on for them."
        case .alwaysOn: "New meetings always start with Pre-flight on, whether or not Auto-join is on."
        case .alwaysOff: "New meetings always start with Pre-flight off. You can still turn it on per meeting."
        }
    }
}
