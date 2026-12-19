/// What the user changed on an imported event. nil = not changed: the default, or the series' setting, applies.
struct EventChange: Codable, Equatable, Sendable {
    var importance: Importance?
    var autoJoin: Bool?
    var preflight: Bool?

    var isEmpty: Bool { self == EventChange() }

    /// This change, with the gaps filled from `other`.
    func over(_ other: EventChange) -> EventChange {
        EventChange(importance: importance ?? other.importance, autoJoin: autoJoin ?? other.autoJoin, preflight: preflight ?? other.preflight)
    }

    /// This change without the fields that `other` sets.
    func removing(_ other: EventChange) -> EventChange {
        EventChange(importance: other.importance == nil ? importance : nil,
                    autoJoin: other.autoJoin == nil ? autoJoin : nil,
                    preflight: other.preflight == nil ? preflight : nil)
    }
}

/// Which events a change applies to.
enum ChangeScope: String, CaseIterable, Identifiable, Sendable {
    case series = "All events in this series"
    case event = "This event"
    var id: String { rawValue }
}
