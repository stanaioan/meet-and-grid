import Foundation

/// A calendar the user can choose to import from.
struct CalendarInfo: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    /// The account it belongs to ("iCloud", "Work", ...).
    let account: String
}

/// A plain copy of one occurrence of a calendar event: everything the import needs and nothing tied to EventKit.
struct CalendarEvent: Equatable, Sendable {
    var externalID: String
    var calendarID: String
    /// For an occurrence of a recurring event: when it was ORIGINALLY scheduled. It stays the same when the occurrence is moved.
    /// nil for an event that does not repeat.
    var occurrenceDate: Date?
    var title: String
    var start: Date
    var end: Date
    var isAllDay = false
    var isCancelled = false
    /// The user declined the invitation.
    var isDeclined = false
    var url: URL?
    var location: String?
    var notes: String?
}
