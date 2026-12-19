import Foundation
import Observation

/// What Settings shows and does about importing calendars. The truth about access is always the system's current status.
@MainActor
@Observable
final class CalendarsModel {
    /// True while the system prompt is waiting for an answer.
    private(set) var isAsking = false
    @ObservationIgnored private let importer: CalendarImporter
    @ObservationIgnored private let settings: AppSettings

    init(importer: CalendarImporter, settings: AppSettings) {
        self.importer = importer
        self.settings = settings
    }

    private var permission: CalendarPermission? { importer.permission }

    // MARK: Access

    func allow() async {
        guard !isAsking else { return }
        isAsking = true
        await importer.requestAccess()
        isAsking = false
    }

    func openSystemSettings() { importer.openSystemSettings() }
    func refresh() async { await importer.refresh() }

    /// The button that shows the system prompt: only while the system has not been asked.
    var showsAllow: Bool { permission == .notDetermined }
    /// The button that opens the Calendars privacy settings: whenever something there is in the way.
    var showsOpenSystemSettings: Bool { permission == .denied || permission == .addOnly || permission == .restricted }

    /// A short word for the status, used as the accessibility value.
    var statusKey: String { permission?.rawValue ?? "checking" }

    var statusText: String {
        let app = AppInfo.displayName
        let place = "System Settings > Privacy & Security > Calendars"
        switch permission {
        case nil:
            return "Checking…"
        case .notDetermined? where isAsking:
            return "Waiting for your answer to the system's question…"
        case .notDetermined?:
            return "\(app) can show upcoming events from calendars you choose. macOS will ask for full access because it has no read-only choice; \(app) only reads and never changes your calendars."
        case .granted? where calendars.isEmpty:
            return "Allowed, but there are no calendars on this Mac."
        case .granted? where chosenCount == 0:
            return "Allowed. Nothing is imported until you choose a calendar."
        case .granted?:
            return "Importing from \(chosenCount) of \(calendars.count) calendars, for the next \(CalendarImporter.daysAhead) days. Your calendars are never changed."
        case .addOnly?:
            return "\(app) may only add events, which is not enough to show them. Choose full access in \(place)."
        case .denied?:
            return "Not allowed. To import events, allow \(app) full access in \(place)."
        case .restricted?:
            return "Calendar access is blocked on this Mac, for example by Screen Time or a device profile, so you may not be able to change it in \(place)."
        }
    }

    // MARK: Choices

    var calendars: [CalendarInfo] { importer.calendars }
    var showsChoices: Bool { permission == .granted && !calendars.isEmpty }
    private var chosenCount: Int { calendars.count { isChosen($0) } }

    func isChosen(_ calendar: CalendarInfo) -> Bool { settings.importedCalendarIDs.contains(calendar.id) }
    func setChosen(_ on: Bool, _ calendar: CalendarInfo) { settings.setImported(on, calendarID: calendar.id) }

    var remindWithoutLink: Bool {
        get { settings.remindWithoutLink }
        set { settings.setRemindWithoutLink(newValue) }
    }

    /// A problem with the file that holds the user's changes to imported events.
    var errorText: String? { importer.changes.lastError }
}
