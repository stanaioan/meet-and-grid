import Foundation
@testable import Joiner

/// Events around a fixed "now": Wednesday 2026-03-11 08:00 UTC.
enum CalendarFixtures {
    static let now = Date(timeIntervalSince1970: 1_773_216_000)
    static let window = now..<now.addingTimeInterval(14 * 24 * 3600)
    static let meet = "https://meet.google.com/abc-defg-hij"
    static let zoom = "https://example.zoom.us/j/123456789?pwd=abc"

    static func hours(_ h: Double) -> Date { now.addingTimeInterval(h * 3600) }

    static func event(
        _ id: String, in calendar: String = "work", title: String? = nil, at start: Date = hours(2), minutes: Double = 30,
        occurrence: Date? = nil, location: String? = nil, notes: String? = nil
    ) -> CalendarEvent {
        CalendarEvent(
            externalID: id, calendarID: calendar, occurrenceDate: occurrence, title: title ?? "title of \(id)",
            start: start, end: start.addingTimeInterval(minutes * 60), location: location, notes: notes)
    }
}
