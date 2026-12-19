import Foundation

struct Meeting: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var title: String
    var start: Date
    var durationMinutes: Int
    var link: URL?
    var importance: Importance
    var autoJoin: Bool
    /// Pre-flight (mute the microphone around the meeting). Defaults to `autoJoin`.
    var preflight: Bool
    var recurrence: Recurrence
    /// Days whose occurrence is skipped: never shown, notified or auto-joined.
    var skippedDates: Set<CalendarDay>

    /// Derived from `link`; not stored.
    var service: MeetingService {
        link.map(ServiceDetector.detect) ?? .other
    }

    init(
        id: UUID = UUID(),
        title: String,
        start: Date,
        durationMinutes: Int = 30,
        link: URL? = nil,
        importance: Importance = .medium,
        autoJoin: Bool = false,
        preflight: Bool? = nil,
        recurrence: Recurrence = .none,
        skippedDates: Set<CalendarDay> = []
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.durationMinutes = durationMinutes
        self.link = link
        self.importance = importance
        self.autoJoin = autoJoin
        self.preflight = preflight ?? autoJoin
        self.recurrence = recurrence
        self.skippedDates = skippedDates
    }

    // MARK: Codable (backward compatible: files written before `preflight` existed still load)

    private enum CodingKeys: String, CodingKey {
        case id, title, start, durationMinutes, link, importance, autoJoin, preflight, recurrence, skippedDates
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let autoJoin = try c.decode(Bool.self, forKey: .autoJoin)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            title: try c.decode(String.self, forKey: .title),
            start: try c.decode(Date.self, forKey: .start),
            durationMinutes: try c.decode(Int.self, forKey: .durationMinutes),
            link: try c.decodeIfPresent(URL.self, forKey: .link),
            importance: try c.decode(Importance.self, forKey: .importance),
            autoJoin: autoJoin,
            preflight: try c.decodeIfPresent(Bool.self, forKey: .preflight),   // missing -> follows autoJoin
            recurrence: try c.decode(Recurrence.self, forKey: .recurrence),
            skippedDates: try c.decodeIfPresent(Set<CalendarDay>.self, forKey: .skippedDates) ?? [])
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(start, forKey: .start)
        try c.encode(durationMinutes, forKey: .durationMinutes)
        try c.encodeIfPresent(link, forKey: .link)
        try c.encode(importance, forKey: .importance)
        try c.encode(autoJoin, forKey: .autoJoin)
        try c.encode(preflight, forKey: .preflight)
        try c.encode(recurrence, forKey: .recurrence)
        try c.encode(skippedDates, forKey: .skippedDates)
    }
}
