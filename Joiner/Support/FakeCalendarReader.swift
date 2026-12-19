#if DEBUG
import Foundation

/// Scripted calendars for the unit tests and `-UITestMode`. `JOINER_UITEST_CALENDAR` is the starting permission (a
/// `CalendarPermission` raw value, default "notDetermined") and `JOINER_UITEST_CALENDAR_ON_REQUEST` what the "system prompt"
/// answers (default "granted"). Prompts and opens of System Settings are recorded in the scratch directory
/// (`calendar-requests.txt`, `calendar-settings-opened.txt`).
final class FakeCalendarReader: CalendarReading, @unchecked Sendable {
    private let lock = NSLock()
    private var current: CalendarPermission
    private let answer: CalendarPermission
    private var allCalendars: [CalendarInfo]
    private var allEvents: [CalendarEvent]
    private var handlers: [UUID: @Sendable () -> Void] = [:]
    private var requests = 0
    private var reads: [Set<String>] = []
    private let directory: URL?
    /// Runs in the middle of every read of events (a test uses it to change something meanwhile).
    nonisolated(unsafe) var duringRead: (@MainActor @Sendable () -> Void)?

    init(permission: CalendarPermission = .notDetermined, answer: CalendarPermission = .granted,
         calendars: [CalendarInfo] = [], events: [CalendarEvent] = [], recordingIn directory: URL? = nil) {
        current = permission
        self.answer = answer
        allCalendars = calendars
        allEvents = events
        self.directory = directory
    }

    // MARK: For tests

    var requestCount: Int { lock.withLock { requests } }
    /// The calendars of every read of events so far.
    var eventReads: [Set<String>] { lock.withLock { reads } }
    var observerCount: Int { lock.withLock { handlers.count } }
    func set(permission: CalendarPermission) { lock.withLock { current = permission } }
    func set(events: [CalendarEvent]) { lock.withLock { allEvents = events } }
    func announceChange() { for handler in lock.withLock({ Array(handlers.values) }) { handler() } }

    // MARK: CalendarReading

    func permission() async -> CalendarPermission { lock.withLock { current } }

    func request() async -> CalendarPermission {
        record("request", in: "calendar-requests.txt")
        return lock.withLock {
            requests += 1
            if current == .notDetermined { current = answer }
            return current
        }
    }

    func calendars() async -> [CalendarInfo] { lock.withLock { current == .granted ? allCalendars : [] } }

    func events(in window: Range<Date>, calendarIDs: Set<String>) async -> [CalendarEvent] {
        await duringRead?()
        return lock.withLock {
            reads.append(calendarIDs)
            guard current == .granted else { return [] }
            return allEvents.filter { calendarIDs.contains($0.calendarID) && $0.start < window.upperBound && $0.end > window.lowerBound }
        }
    }

    func observeChanges(_ handler: @escaping @Sendable () -> Void) -> any ObservationToken {
        let id = UUID()
        lock.withLock { handlers[id] = handler }
        return Token { [weak self] in self?.lock.withLock { _ = self?.handlers.removeValue(forKey: id) } }
    }

    @MainActor func openSystemSettings() { record("opened", in: "calendar-settings-opened.txt") }

    private func record(_ line: String, in name: String) {
        guard let directory else { return }
        FakeNotificationPermission.append(line, to: directory.appendingPathComponent(name))
    }

    private final class Token: ObservationToken, @unchecked Sendable {
        private let onCancel: @Sendable () -> Void
        init(_ onCancel: @escaping @Sendable () -> Void) { self.onCancel = onCancel }
        func cancel() { onCancel() }
    }
}

// MARK: The scene for UI tests

extension FakeCalendarReader {
    static func fromEnvironment(recordingIn directory: URL, now: Date) -> FakeCalendarReader {
        func parse(_ key: String, _ fallback: CalendarPermission) -> CalendarPermission {
            ProcessInfo.processInfo.environment[key].flatMap(CalendarPermission.init(rawValue:)) ?? fallback
        }
        return FakeCalendarReader(
            permission: parse("JOINER_UITEST_CALENDAR", .notDetermined), answer: parse("JOINER_UITEST_CALENDAR_ON_REQUEST", .granted),
            calendars: [CalendarInfo(id: "work", title: "Work", account: "Office"), CalendarInfo(id: "home", title: "Home", account: "iCloud")],
            events: sceneEvents(now: now), recordingIn: directory)
    }

    /// Today: one event with a link, one occurrence of a daily series, and three that must not be imported. Tomorrow: the series
    /// again and events without a link.
    private static func sceneEvents(now: Date) -> [CalendarEvent] {
        let today = Calendar.current.startOfDay(for: now)
        func event(_ id: String, _ calendar: String, _ title: String, day: Int, hour: Int, minutes: Int = 30, series: Bool = false,
                   location: String? = nil) -> CalendarEvent {
            let date = Calendar.current.date(byAdding: .day, value: day, to: today) ?? today
            let start = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: date) ?? date
            return CalendarEvent(externalID: id, calendarID: calendar, occurrenceDate: series ? start : nil, title: title,
                                 start: start, end: start.addingTimeInterval(TimeInterval(minutes * 60)), location: location)
        }
        var declined = event("declined", "work", "Declined call", day: 0, hour: 17)
        declined.isDeclined = true
        var cancelled = event("cancelled", "work", "Cancelled call", day: 0, hour: 18)
        cancelled.isCancelled = true
        var allDay = event("all-day", "work", "Company holiday", day: 0, hour: 0, minutes: 24 * 60)
        allDay.isAllDay = true
        let series = (0..<7).map { event("sync", "work", "Daily sync", day: $0, hour: 16, series: true, location: "https://zoom.us/j/123456789") }
        return series + [
            declined, cancelled, allDay,
            event("review", "work", "Design review", day: 0, hour: 15, location: "https://meet.google.com/abc-defg-hij"),
            event("lunch", "work", "Team lunch", day: 1, hour: 14),
            event("dentist", "home", "Dentist", day: 1, hour: 15),
        ]
    }
}
#endif
