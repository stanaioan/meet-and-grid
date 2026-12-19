import Foundation

/// The auto-join timings in force.
struct AutoJoinTimings: Equatable, Sendable {
    /// The countdown panel is shown only during this many seconds before the start.
    var countdownLead: TimeInterval
    /// If the app wakes up late, it still joins within this many seconds after the start;
    /// after that the meeting counts as missed.
    var lateGrace: TimeInterval
}

/// Defaults and the choices offered in Settings. The values in force come from `AppSettings`.
enum AutoJoinConfig {
    static let countdownLead: TimeInterval = 15
    static let lateGrace: TimeInterval = 60
    static let defaults = AutoJoinTimings(countdownLead: countdownLead, lateGrace: lateGrace)

    static let countdownOptions = [10, 15, 30]       // seconds
    static let graceOptions = [30, 60, 120]          // seconds
    static let maxCountdownLead = TimeInterval(countdownOptions.max() ?? 30)
    static let maxLateGrace = TimeInterval(graceOptions.max() ?? 120)
}
