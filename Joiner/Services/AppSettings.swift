import Foundation
import Observation

/// User settings, persisted in UserDefaults. The defaults object is injectable, so tests (and live checks and UI tests, which use
/// a dedicated suite) never touch the real preferences. Invalid stored values fall back to the defaults, and invalid new values are
/// rejected rather than stored.
///
/// "Launch at login" is NOT stored here: its truth is the system's login-item status (`LoginItemControlling`).
@MainActor
@Observable
final class AppSettings {
    enum Key {
        static let countdownLead = "joiner.settings.autoJoinCountdownSeconds"
        static let lateGrace = "joiner.settings.autoJoinLateWakeGraceSeconds"
        static let preflightDefault = "joiner.settings.preflightDefault"
        static let welcomeCompleted = "joiner.settings.welcomeCompleted"
        static let importedCalendars = "joiner.settings.importedCalendars"
        static let remindWithoutLink = "joiner.settings.remindWithoutLink"
    }

    private(set) var countdownLeadSeconds: Int
    private(set) var lateWakeGraceSeconds: Int
    private(set) var preflightDefault: PreflightDefault
    private(set) var welcomeCompleted: Bool
    /// The calendars the user chose to import from. Empty (no import) until they choose one.
    private(set) var importedCalendarIDs: Set<String>
    /// Reminders for imported events that have no join link.
    private(set) var remindWithoutLink: Bool
    /// Called after a change that affects imported events or their reminders.
    @ObservationIgnored var onImportSettingsChanged: (() -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        #if DEBUG
        TestHost.forbidRealPreferences(defaults)
        #endif
        self.defaults = defaults
        countdownLeadSeconds = Self.stored(defaults, Key.countdownLead, options: AutoJoinConfig.countdownOptions,
                                           fallback: Int(AutoJoinConfig.countdownLead))
        lateWakeGraceSeconds = Self.stored(defaults, Key.lateGrace, options: AutoJoinConfig.graceOptions,
                                           fallback: Int(AutoJoinConfig.lateGrace))
        preflightDefault = defaults.string(forKey: Key.preflightDefault).flatMap(PreflightDefault.init(rawValue:)) ?? .followAutoJoin
        welcomeCompleted = defaults.bool(forKey: Key.welcomeCompleted)
        importedCalendarIDs = Set(defaults.stringArray(forKey: Key.importedCalendars) ?? [])
        remindWithoutLink = defaults.bool(forKey: Key.remindWithoutLink)
    }

    /// The timings the scheduler should use for the NEXT occurrence that enters its countdown.
    var autoJoinTimings: AutoJoinTimings {
        AutoJoinTimings(countdownLead: TimeInterval(countdownLeadSeconds), lateGrace: TimeInterval(lateWakeGraceSeconds))
    }

    // MARK: Changes (each returns false and changes nothing if the value is not one of the offered choices)

    @discardableResult
    func setCountdownLead(_ seconds: Int) -> Bool {
        guard AutoJoinConfig.countdownOptions.contains(seconds) else { return false }
        countdownLeadSeconds = seconds
        defaults.set(seconds, forKey: Key.countdownLead)
        return true
    }

    @discardableResult
    func setLateWakeGrace(_ seconds: Int) -> Bool {
        guard AutoJoinConfig.graceOptions.contains(seconds) else { return false }
        lateWakeGraceSeconds = seconds
        defaults.set(seconds, forKey: Key.lateGrace)
        return true
    }

    func setPreflightDefault(_ value: PreflightDefault) {
        preflightDefault = value
        defaults.set(value.rawValue, forKey: Key.preflightDefault)
        onImportSettingsChanged?()
    }

    func setImported(_ on: Bool, calendarID: String) {
        if on { importedCalendarIDs.insert(calendarID) } else { importedCalendarIDs.remove(calendarID) }
        defaults.set(importedCalendarIDs.sorted(), forKey: Key.importedCalendars)
        onImportSettingsChanged?()
    }

    func setRemindWithoutLink(_ on: Bool) {
        remindWithoutLink = on
        defaults.set(on, forKey: Key.remindWithoutLink)
        onImportSettingsChanged?()
    }

    func setWelcomeCompleted(_ value: Bool) {
        welcomeCompleted = value
        defaults.set(value, forKey: Key.welcomeCompleted)
    }

    /// Forgets that the welcome was shown (used by Settings and by the Debug-only reset).
    func resetWelcome() { setWelcomeCompleted(false) }

    // MARK: Helpers

    private static func stored(_ defaults: UserDefaults, _ key: String, options: [Int], fallback: Int) -> Int {
        guard defaults.object(forKey: key) != nil else { return fallback }
        let value = defaults.integer(forKey: key)
        return options.contains(value) ? value : fallback
    }
}
