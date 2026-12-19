enum Importance: String, Codable, CaseIterable, Sendable, Comparable {
    case low, medium, high

    private var rank: Int {
        switch self {
        case .low: 0
        case .medium: 1
        case .high: 2
        }
    }

    static func < (lhs: Importance, rhs: Importance) -> Bool { lhs.rank < rhs.rank }
}
