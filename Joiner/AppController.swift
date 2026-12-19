import AppKit
import SwiftUI
import Foundation

/// Owns the long-lived objects and keeps the schedulers fed with meeting changes.
@MainActor
final class AppController {
    let viewModel: MeetingsViewModel
    let preflight: PreflightSession
    let settings: AppSettings
    let appearance: AppearanceSettings
    let loginItem: LoginItemModel
    let notificationPermission: NotificationPermissionModel
    let diagnostics: DiagnosticsModel
    let calendarImport: CalendarImporter
    let calendars: CalendarsModel
    private var settingsWindow: HostedWindowController?
    private var welcomeWindow: HostedWindowController?
    let welcome: WelcomeModel
    private let restorer: PreflightBackgroundRestorer
    #if DEBUG
    private let watchdog: MainThreadWatchdog
    #endif
    private let reminders: ReminderScheduler
    private var reminderTask: Task<Void, Never>?
    private let autoJoin: AutoJoinScheduler
    private let opener: any LinkOpening
    private let usesRealSystemServices: Bool
    private var panel: CountdownPanelController!
    private var pill: PillPanelController!
    private var hotKey: GlobalHotKey?
    private let shortcut = ShortcutSetting.load()
    private let notificationPresenter: NotificationPresenter
    private var observers: [NSObjectProtocol] = []
    private var housekeeping: Timer?
    private var ticker: Timer?
    /// Occurrences that asked for a pre-flight session; the session is released when the last one is cancelled.
    private var preflightOwners: Set<String> = []

    init(environment: AppEnvironment = .make()) {
        // The local diagnostics log (never uploaded). Not in the unit-test host: its tests install their own sinks.
        #if DEBUG
        let logsToDisk = !TestHost.isActive
        #else
        let logsToDisk = true
        #endif
        if logsToDisk, let dir = try? JoinerPaths.supportDirectory() {
            DiagnosticLog.current = DiagnosticLog(directory: dir.appendingPathComponent("diagnostics", isDirectory: true))
        }
        // Before any notification can be delivered: without this delegate macOS hides reminders while this app is the
        // active app. The center keeps only a weak reference, so `notificationPresenter` retains it.
        let presenter = NotificationPresenter()
        notificationPresenter = presenter
        if environment.usesRealSystemServices {
            LaunchTiming.measure("notification delegate") { UNUserNotificationCenterBridge.setDelegate(presenter) }
        }

        let defaults = AppDefaults.make()
        let settings = AppSettings(defaults: defaults)
        self.settings = settings
        let appearance = AppearanceSettings(defaults: defaults)
        self.appearance = appearance
        AppAppearance.apply(appearance.mode)                     // every window follows Settings > Appearance
        appearance.onModeChanged = { [appearance] in AppAppearance.apply(appearance.mode) }
        // Reads the status only (a synchronous system call): it never registers by itself.
        loginItem = LaunchTiming.measure("login item status") { LoginItemModel(service: environment.loginItem) }
        notificationPermission = NotificationPermissionModel(service: environment.notificationPermission)
        diagnostics = DiagnosticsModel(pasteboard: environment.pasteboard)
        welcome = WelcomeModel(settings: settings)
        #if DEBUG
        // Debug-only: `-ResetWelcome` forgets that the welcome was shown, so it appears again at this launch.
        if ProcessInfo.processInfo.arguments.contains("-ResetWelcome") {
            settings.resetWelcome()
            // Also what scripts/check-release.sh looks for: the 13-byte flag is built into instructions, not stored as text.
            NSLog("-ResetWelcome: the welcome will be shown again at this launch")
        }
        #endif

        let url = (try? JSONMeetingStore.defaultFileURL())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("joiner-meetings.json")
        let clock = environment.clock
        let calendar = Calendar.current
        opener = environment.opener
        usesRealSystemServices = environment.usesRealSystemServices
        viewModel = LaunchTiming.measure("meetings file") {
            MeetingsViewModel(store: JSONMeetingStore(fileURL: url), clock: clock, calendar: calendar)
        }
        reminders = ReminderScheduler(notifications: environment.notifications, clock: clock, calendar: calendar)
        let overridesURL = (try? JSONCalendarOverrideStore.defaultFileURL())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("joiner-calendar-overrides.json")
        calendarImport = CalendarImporter(
            reader: environment.calendar, settings: settings,
            changes: ImportedEventChanges(store: JSONCalendarOverrideStore(fileURL: overridesURL)), viewModel: viewModel)
        calendars = CalendarsModel(importer: calendarImport, settings: settings)

        let audio = environment.audio
        let logger = OSPreflightLogger()
        let stateURL = (try? JSONPreflightStateStore.defaultFileURL())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("joiner-preflight-state.json")
        let stateStore = JSONPreflightStateStore(fileURL: stateURL)
        let records = PreflightRecords(store: stateStore, logger: logger)
        let restorer = PreflightBackgroundRestorer(audio: audio, records: records, clock: clock, logger: logger)
        self.restorer = restorer
        #if DEBUG
        let dog = MainThreadWatchdog(logger: logger)
        dog.start()
        watchdog = dog
        #endif
        preflight = PreflightSession(
            audio: audio, cameras: environment.cameras, records: records, restorer: restorer,
            worker: QueueAudioWorker(), clock: clock, logger: logger)

        let vm = viewModel
        autoJoin = AutoJoinScheduler(
            meetings: { vm.allMeetings }, clock: clock, calendar: calendar,
            opener: opener, ledger: UserDefaultsJoinLedger(defaults: defaults),
            timings: { [settings] in settings.autoJoinTimings })
        panel = CountdownPanelController(clock: clock, session: preflight) { [autoJoin, weak self] id in
            autoJoin.cancel(occurrenceID: id)
            self?.refreshPanel()
        }

        pill = PillPanelController(session: preflight)
        if environment.usesRealSystemServices {
            hotKey = GlobalHotKey(logger: logger) { [preflight] in preflight.toggleMute() }
        }

        // Safety nets first: before anything can mute, make sure a previous crash is cleaned up
        // and that signals restore the mic.
        if environment.usesRealSystemServices {
            PreflightSignalHandler.install(store: stateStore, audio: audio, logger: logger)
        }

        // Everything that must survive a stuck main thread runs on the restorer's own queue:
        // device-list listener, end+5min deadline, retained-record retries, launch recovery.
        let session = preflight
        restorer.start(callbacks: .init(
            inputsChanged: { device in Task { @MainActor in session.inputsChanged(defaultDevice: device) } },
            deadlineRestored: { uid in Task { @MainActor in session.deadlineRestored(uid: uid) } },
            externalUnmute: { uid in Task { @MainActor in session.externalUnmuteDetected(uid: uid) } }))
        // Asynchronous, with per-call timeouts. A restore here means the previous run stopped unexpectedly.
        restorer.recoverOnLaunch { report in Task { @MainActor in session.noteLaunchRecovery(report) } }
        // The menu's "Pending restore" lines follow the records, whichever thread changes them.
        records.onChange { Task { @MainActor in session.refreshPending() } }

        autoJoin.onEvent = { [weak self] event in self?.handle(event) }
        start()
    }

    // MARK: Pre-flight triggers

    private func handle(_ event: AutoJoinEvent) {
        switch event {
        case .countdownStarted(let meeting, let occurrence), .willJoin(let meeting, let occurrence):
            if meeting.preflight { startPreflight(meeting, occurrence) }
        case .cancelled(let id), .withdrawn(let id):
            guard preflightOwners.remove(id) != nil else { return }
            if preflightOwners.isEmpty { preflight.release(.countdownCancelled) }
        }
    }

    private func startPreflight(_ meeting: Meeting, _ occurrence: Occurrence) {
        preflightOwners.insert(occurrence.id)
        preflight.begin(title: meeting.title, meetingEnd: occurrence.end)
    }

    /// The Join button in the popover: pre-flight first (mute), then open the link; never joined twice.
    func join(_ meeting: Meeting, _ occurrence: Occurrence) {
        guard let link = meeting.link else { return }
        autoJoin.markJoinedManually(occurrenceID: occurrence.id)
        if meeting.preflight { startPreflight(meeting, occurrence) }
        opener.open(link)
        refreshPanel()
    }

    /// Menu item "Restore microphone now". Runs on the worker; the menu shows "Restoring…" until `completion`.
    func restoreMicrophoneNow(completion: @escaping @MainActor (String) -> Void) {
        preflightOwners.removeAll()
        preflight.restoreNow { report in completion(report.userMessage) }
    }

    // MARK: Windows

    var shortcutDisplay: String { shortcut.displayString }

    /// The one Settings window: from the popover, the Dashboard toolbar, Cmd+, and the welcome.
    func openSettings() {
        if settingsWindow == nil {
            settingsWindow = HostedWindowController(
                identifier: "settings.window", title: "\(AppInfo.displayName) Settings", size: SettingsView.size
            ) { [unowned self] in AnyView(SettingsView(controller: self)) }
        }
        settingsWindow?.show()
    }

    /// At launch: the welcome is shown once, on every install (also one that already has meetings).
    func showWelcomeIfNeeded() {
        #if DEBUG
        if TestHost.isActive { return }      // the unit-test host is the app: no windows from it
        #endif
        if !settings.welcomeCompleted { showWelcome() }
    }

    /// Also reachable from Settings ("Show welcome again"); always starts at the first step.
    func showWelcome() {
        if welcomeWindow == nil {
            welcomeWindow = HostedWindowController(
                identifier: "welcome.window", title: "Welcome to \(AppInfo.displayName)", size: WelcomeView.size
            ) { [unowned self] in AnyView(WelcomeView(model: welcome, controller: self)) }
            welcomeWindow?.onClose = { [weak self] in
                guard let self, !self.settings.welcomeCompleted else { return }
                self.welcome.finish()                      // closing counts as seen: it does not come back by itself
            }
        }
        welcome.restart()
        welcomeWindow?.show()
    }

    var welcomeIsOpenForTesting: Bool { welcomeWindow?.isVisible ?? false }

    // MARK: Quit

    /// True if quitting has to restore the microphone first (a session holds it, or a record exists).
    var needsRestoreBeforeQuit: Bool { preflight.isHoldingMute || preflight.hasRecords }

    /// Restores the microphone on the worker, then calls `completion` exactly once (also after `limit` seconds,
    /// so a wedged device can never keep the app from quitting).
    func prepareForQuit(limit: TimeInterval = 4, completion: @escaping @MainActor () -> Void) {
        var done = false
        let finish: @MainActor () -> Void = {
            guard !done else { return }
            done = true
            completion()
        }
        preflight.prepareForQuit(completion: finish)
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { MainActor.assumeIsolated { finish() } }
    }

    // MARK: Lifecycle

    private func start() {   // (the notification permission prompt is NOT here: see the welcome)
        welcome.onFinished = { [weak self] in self?.welcomeWindow?.close() }
        viewModel.onMeetingsChanged = { [weak self] in self?.meetingsChanged() }

        // The system permission prompt is never shown from here: only the welcome or Settings can ask, after explaining it.
        // Reminders are scheduled now, and again as soon as the user allows them.
        Task { [weak self, notificationPermission] in
            await notificationPermission.refresh()
            self?.rescheduleReminders()
        }
        notificationPermission.onBecameAllowed = { [weak self] in self?.rescheduleReminders() }

        settings.onImportSettingsChanged = { [weak self] in
            guard let self else { return }
            calendarImport.show()                       // the pre-flight default may have changed
            rescheduleReminders()                       // ... or which events get reminders
            refreshCalendars()                          // ... or the chosen calendars
        }
        calendarImport.start()                          // asks for nothing: without access it only notes that

        // Sleep/wake and clock/timezone changes invalidate computed fire times.
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.systemTimeMayHaveChanged() } })
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSSystemClockDidChange, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.systemTimeMayHaveChanged() } })
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor in self?.systemTimeMayHaveChanged() } })

        // 1 s tick drives the countdown, the join and pre-flight (auto-restore, camera polling).
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.secondTick() }
        }

        // Slide the 7-day reminder horizon forward.
        housekeeping = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.meetingsChanged()
                self?.refreshCalendars()                // the window of imported events slides too
            }
        }
    }

    private func refreshCalendars() { Task { [calendarImport] in await calendarImport.refresh() } }

    /// One at a time: two overlapping runs could leave a reminder of the older plan behind.
    private func rescheduleReminders() {
        reminderTask = Task { [reminders, viewModel, settings, previous = reminderTask] in
            await previous?.value
            await reminders.reschedule(meetings: viewModel.meetingsForReminders(remindWithoutLink: settings.remindWithoutLink))
        }
    }

    private func secondTick() {
        tickAutoJoin()
        preflight.tick()
        if !preflight.isActive { preflightOwners.removeAll() }
        refreshPill()   // after the tick: auto-restore at end+5min hides the pill and frees the shortcut
    }

    private func tickAutoJoin() {
        autoJoin.tick()
        refreshPanel()
    }

    private func refreshPanel() {
        panel.update(autoJoin.countdown)
        refreshPill()
    }

    /// The pill shows while a session is active, except when the countdown panel (with its own chips) is up.
    private func refreshPill() {
        pill.update(visible: preflight.isActive && autoJoin.countdown == nil)
        hotKey?.setEnabled(preflight.isActive, setting: shortcut)
    }

    private func meetingsChanged() {
        tickAutoJoin()
        rescheduleReminders()
    }

    private func systemTimeMayHaveChanged() {
        meetingsChanged()   // also re-ticks auto-join, so a wake right at start still joins
        refreshCalendars()            // events may have changed while asleep
        preflight.tick()              // wake after end+5min releases the mic
        restorer.requestRetry(reason: "system wake")   // a headset may have come back while asleep
    }
}
