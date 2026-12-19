import CryptoKit
import Foundation

/// Identity of one imported occurrence, stable across re-imports: the calendar server's id for the event plus, for a recurring
/// event, the date the occurrence was originally scheduled for. So a moved event or occurrence keeps its identity, and the same
/// event seen through two calendars is one event. Ids are hashed: they can contain e-mail addresses, and end up in a file.
struct CalendarEventKey: Hashable, Sendable {
    /// The same for every occurrence of a recurring event.
    let seriesID: String
    let occurrenceDate: Date?

    /// A changed occurrence of a series carries the series' id plus this suffix.
    private static let detachedMarker = "/RID="

    init(externalID: String, occurrenceDate: Date?) {
        let base = externalID.range(of: Self.detachedMarker).map { String(externalID[..<$0.lowerBound]) } ?? externalID
        seriesID = SHA256.hash(data: Data(base.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        self.occurrenceDate = occurrenceDate
    }

    var isRecurring: Bool { occurrenceDate != nil }

    /// The key used in the file with the user's changes.
    var storageKey: String { occurrenceDate.map { "\(seriesID)@\(Int($0.timeIntervalSince1970))" } ?? seriesID }

    /// The id of the `Meeting` shown for this occurrence: always the same for the same key.
    var meetingID: UUID {
        var b = Array(SHA256.hash(data: Data(storageKey.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x80      // UUID version 8 (custom) and variant bits
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// `CalendarEvent.occurrenceDate` from what the calendar reports: nil unless the event belongs to a series.
    static func occurrenceDate(
        externalID: String, hasRecurrenceRules: Bool, isDetached: Bool, reported: Date?, start: Date
    ) -> Date? {
        guard hasRecurrenceRules || isDetached || externalID.contains(detachedMarker) else { return nil }
        return reported ?? start
    }
}
