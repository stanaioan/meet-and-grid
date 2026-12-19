import Foundation
import Observation

/// Keeps the imported events up to date: reads the chosen calendars, applies the user's changes and hands the result to
/// `MeetingsViewModel`. Never shows the system prompt by itself, and reads no events until a calendar is chosen.
@MainActor
@Observable
final class CalendarImporter {
    static let daysAhead = 14

    /// nil until the first check has finished.
    private(set) var permission: CalendarPermission?
    private(set) var calendars: [CalendarInfo] = []
    let changes: ImportedEventChanges

    @ObservationIgnored private let reader: any CalendarReading
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let viewModel: MeetingsViewModel
    @ObservationIgnored private let logger: any CalendarLogging
    /// A sync announces many changes in a row: wait until they settle, then read once.
    @ObservationIgnored private let settleDelay: Duration

    @ObservationIgnored private var items: [CalendarEventSelection.Item] = []
    @ObservationIgnored private var isRefreshing = false
    @ObservationIgnored private var refreshAgain = false
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var observation: (any ObservationToken)?
    @ObservationIgnored private var lastLog = ""

    init(reader: any CalendarReading, settings: AppSettings, changes: ImportedEventChanges, viewModel: MeetingsViewModel,
         logger: any CalendarLogging = OSCalendarLogger(), settleDelay: Duration = .seconds(1)) {
        self.reader = reader
        self.settings = settings
        self.changes = changes
        self.viewModel = viewModel
        self.logger = logger
        self.settleDelay = settleDelay
    }

    func start() {
        observation = reader.observeChanges { [weak self] in Task { @MainActor in self?.calendarsMayHaveChanged() } }
        Task { await refresh() }
    }

    private func calendarsMayHaveChanged() {
        settling?.cancel()
        settling = Task { [weak self, settleDelay] in
            try? await Task.sleep(for: settleDelay)
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    // MARK: User actions

    /// The only way to the system prompt: the button in Settings.
    func requestAccess() async {
        _ = await reader.request()
        await refresh()
    }

    func openSystemSettings() { reader.openSystemSettings() }

    func save(_ draft: ImportedEventDraft, for occurrence: Occurrence) {
        changes.apply(draft.change, to: draft.key, start: occurrence.start, scope: draft.scope)
        show()
    }

    // MARK: Importing

    /// Reads permission, calendars and events again. A call during a running refresh makes that one run once more.
    func refresh() async {
        guard !isRefreshing else { refreshAgain = true; return }
        isRefreshing = true
        repeat {
            refreshAgain = false
            await readOnce()
        } while refreshAgain
        isRefreshing = false
    }

    private func readOnce() async {
        let current = await reader.permission()
        permission = current
        calendars = await reader.calendars().sorted { ($0.account, $0.title, $0.id) < ($1.account, $1.title, $1.id) }
        let chosen = settings.importedCalendarIDs
        guard current == .granted, !chosen.isEmpty else {
            items = []
            log("import: access=\(current.rawValue) chosen=\(chosen.count)")
            return show()
        }
        let now = viewModel.clock.now
        let end = viewModel.calendar.date(byAdding: .day, value: Self.daysAhead, to: now) ?? now
        // From the start of today, so the popover's "Today" list is complete.
        let window = viewModel.calendar.startOfDay(for: now)..<end
        let events = await reader.events(in: window, calendarIDs: chosen)
        let selection = await Task.detached { CalendarEventSelection(events, window: window) }.value     // searches long texts
        guard chosen == settings.importedCalendarIDs else { refreshAgain = true; return }                 // the choice changed meanwhile
        items = selection.items
        changes.update(seen: items, now: now)
        log("""
            import: access=granted chosen=\(chosen.count) events=\(items.count) joinable=\(items.count { $0.link != nil }) \
            skipped: all-day=\(selection.skippedAllDay) cancelled=\(selection.skippedCancelled) declined=\(selection.skippedDeclined)
            """)
        show()
    }

    /// Applies the user's changes and the current settings to the events read last.
    func show() {
        viewModel.setImported(items.map {
            ImportedMeeting($0, overrides: changes.overrides, preflightDefault: settings.preflightDefault)
        })
    }

    /// Refreshes are frequent: only a different result is worth a line.
    private func log(_ line: String) {
        guard line != lastLog else { return }
        lastLog = line
        logger.log(line)
    }
}
