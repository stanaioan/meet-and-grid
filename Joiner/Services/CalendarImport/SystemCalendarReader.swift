import EventKit

/// The user's real calendars, READ ONLY: the only file that may use EventKit, and it may not contain a call that writes (a test
/// scans for both). EventKit's calls block, so all of them run on one background queue. The store is opened only when needed: an
/// app whose user never turns the import on never opens it.
final class SystemCalendarReader: CalendarReading, @unchecked Sendable {
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Calendars")!

    private let queue = DispatchQueue(label: "com.stana.Joiner.calendar", qos: .utility)
    private var openedStore: EKEventStore?      // only used on `queue`

    init() {
        #if DEBUG
        TestHost.forbid("the real calendars")
        #endif
    }

    private var store: EKEventStore {
        #if DEBUG
        TestHost.forbid("the real calendars")
        #endif
        if let openedStore { return openedStore }
        let new = EKEventStore()
        openedStore = new
        return new
    }

    private func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { done in queue.async { done.resume(returning: work()) } }
    }

    private static func currentPermission() -> CalendarPermission {
        CalendarPermission(EKEventStore.authorizationStatus(for: .event))
    }

    func permission() async -> CalendarPermission { await onQueue { Self.currentPermission() } }

    func request() async -> CalendarPermission {
        await withCheckedContinuation { done in
            queue.async {
                guard Self.currentPermission() == .notDetermined else { return done.resume(returning: Self.currentPermission()) }
                self.store.requestFullAccessToEvents { _, _ in
                    self.queue.async {
                        self.openedStore = nil      // opened before access was granted: start with a fresh one
                        done.resume(returning: Self.currentPermission())
                    }
                }
            }
        }
    }

    func calendars() async -> [CalendarInfo] {
        await onQueue {
            guard Self.currentPermission() == .granted else { return [] }
            return self.store.calendars(for: .event).filter { $0.type != .birthday }.map {
                CalendarInfo(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "")
            }
        }
    }

    func events(in window: Range<Date>, calendarIDs: Set<String>) async -> [CalendarEvent] {
        await onQueue {
            guard Self.currentPermission() == .granted else { return [] }
            let chosen = self.store.calendars(for: .event).filter { calendarIDs.contains($0.calendarIdentifier) }
            guard !chosen.isEmpty else { return [] }      // an empty list must never come to mean "all calendars"
            let predicate = self.store.predicateForEvents(withStart: window.lowerBound, end: window.upperBound, calendars: chosen)
            return self.store.events(matching: predicate).map(CalendarEvent.init)
        }
    }

    func observeChanges(_ handler: @escaping @Sendable () -> Void) -> any ObservationToken {
        StoreObservation(NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: nil) { _ in handler() })
    }

    @MainActor func openSystemSettings() { SystemURL.open(Self.settingsURL) }

    private final class StoreObservation: ObservationToken, @unchecked Sendable {
        private let token: any NSObjectProtocol
        init(_ token: any NSObjectProtocol) { self.token = token }
        func cancel() { NotificationCenter.default.removeObserver(token) }
    }
}

extension CalendarPermission {
    init(_ status: EKAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .fullAccess: self = .granted
        case .writeOnly: self = .addOnly
        case .restricted: self = .restricted
        case .denied: self = .denied
        @unknown default: self = .denied
        }
    }
}

private extension CalendarEvent {
    init(_ event: EKEvent) {
        let externalID: String = event.calendarItemExternalIdentifier ?? event.calendarItemIdentifier
        let start: Date = event.startDate
        self.init(
            externalID: externalID, calendarID: event.calendar?.calendarIdentifier ?? "",
            occurrenceDate: CalendarEventKey.occurrenceDate(
                externalID: externalID, hasRecurrenceRules: event.hasRecurrenceRules, isDetached: event.isDetached,
                reported: event.occurrenceDate, start: start),
            title: event.title ?? "", start: start, end: event.endDate, isAllDay: event.isAllDay,
            isCancelled: event.status == .canceled,
            isDeclined: event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false,
            url: event.url, location: event.location, notes: event.notes)
    }
}
