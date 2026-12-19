import Foundation

/// What the user has decided about calendar access.
enum CalendarPermission: String, Sendable {
    case notDetermined
    /// "Full access": the only level that lets an app read events. macOS has no read-only level.
    case granted
    /// "Add events only": not enough to import.
    case addOnly
    case denied
    /// Blocked by a profile or Screen Time: the user may not be able to change it.
    case restricted
}

/// The only seam to the calendars. It can read and nothing else. The real implementation is `SystemCalendarReader`; the unit-test
/// host and UI-test mode use `FakeCalendarReader`.
protocol CalendarReading: Sendable {
    func permission() async -> CalendarPermission
    /// Shows the system prompt if the status is not yet determined; returns the resulting status.
    func request() async -> CalendarPermission
    func calendars() async -> [CalendarInfo]
    /// Every occurrence in `window` of the events in the given calendars.
    func events(in window: Range<Date>, calendarIDs: Set<String>) async -> [CalendarEvent]
    /// Calls `handler` (on any thread) whenever something in the calendars may have changed.
    func observeChanges(_ handler: @escaping @Sendable () -> Void) -> any ObservationToken
    /// Opens System Settings > Privacy & Security > Calendars.
    @MainActor func openSystemSettings()
}
