/// Matches `Calendar.component(.weekday)`: 1 = Sunday ... 7 = Saturday.
enum Weekday: Int, Codable, CaseIterable, Sendable, Comparable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.rawValue < rhs.rawValue }
}

enum Recurrence: Codable, Hashable, Sendable {
    case none
    case daily
    /// An empty set means "the weekday of the meeting's start date".
    case weekly(Set<Weekday>)
}
