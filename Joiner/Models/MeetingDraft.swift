import Foundation

enum MeetingLimits {
    static let minDuration = 1
    static let maxDuration = 720
    static let durationStep = 5
    static let durationPresets = [15, 30, 45, 60, 90]
}

/// Editable form state for a meeting, kept separate from the view so it can be tested.
struct MeetingDraft: Equatable {
    enum RecurrenceKind: String, CaseIterable, Identifiable {
        case none = "Does not repeat", daily = "Daily", weekly = "Weekly"
        var id: String { rawValue }
    }

    var id: UUID
    var title: String
    var start: Date
    /// What the user typed (or a preset / stepper / "Ends at" wrote). Validated, never silently clamped.
    var durationText: String {
        didSet { if let n = parsedDuration, (MeetingLimits.minDuration...MeetingLimits.maxDuration).contains(n) { lastValidDuration = n } }
    }
    /// The last duration that passed validation: the "Ends at" picker keeps showing something sensible
    /// while the text field holds an invalid value.
    private(set) var lastValidDuration: Int
    var calendar: Calendar = .current
    var linkText: String
    var importance: Importance
    var autoJoin: Bool {
        // Pre-flight follows Auto-join until the user sets it by hand.
        didSet { if !preflightTouched { preflight = autoJoin } }
    }
    var preflight: Bool
    private(set) var preflightTouched: Bool
    var recurrenceKind: RecurrenceKind
    var weekdays: Set<Weekday>
    var skippedDates: Set<CalendarDay>

    init(newMeetingAt start: Date, preflightDefault: PreflightDefault = .followAutoJoin) {
        id = UUID()
        title = ""
        // Whole minutes: no stray seconds from "now" or from a click position.
        self.start = Calendar.current.dateInterval(of: .minute, for: start)?.start ?? start
        durationText = "30"
        lastValidDuration = 30
        linkText = ""
        importance = .medium
        autoJoin = false
        switch preflightDefault {
        case .followAutoJoin: preflight = false; preflightTouched = false      // follows Auto-join until touched
        case .alwaysOn: preflight = true; preflightTouched = true
        case .alwaysOff: preflight = false; preflightTouched = true
        }
        recurrenceKind = .none
        weekdays = []
        skippedDates = []
    }

    init(_ m: Meeting) {
        id = m.id
        title = m.title
        start = m.start
        durationText = String(m.durationMinutes)
        lastValidDuration = m.durationMinutes
        linkText = m.link?.absoluteString ?? ""
        importance = m.importance
        autoJoin = m.autoJoin
        preflight = m.preflight
        preflightTouched = true
        skippedDates = m.skippedDates
        switch m.recurrence {
        case .none: recurrenceKind = .none; weekdays = []
        case .daily: recurrenceKind = .daily; weekdays = []
        case .weekly(let days): recurrenceKind = .weekly; weekdays = days
        }
    }

    /// Trimmed link as an http(s) URL; a bare "zoom.us/j/1" gets "https://". Empty -> nil.
    var link: URL? {
        let text = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let candidate = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host?.isEmpty == false
        else { return nil }
        return url
    }

    var isLinkValid: Bool {
        linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || link != nil
    }

    // MARK: Duration

    /// The typed duration as a whole number, if it is one (range is checked separately).
    var parsedDuration: Int? { Int(durationText.trimmingCharacters(in: .whitespaces)) }

    /// A clear message instead of silently clamping; nil when the duration is fine.
    var durationError: String? {
        let text = durationText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return "Enter the duration in whole minutes (\(MeetingLimits.minDuration)–\(MeetingLimits.maxDuration))." }
        guard let n = parsedDuration else { return "Duration must be a whole number of minutes (\(MeetingLimits.minDuration)–\(MeetingLimits.maxDuration))." }
        if n < MeetingLimits.minDuration { return "Duration must be at least \(MeetingLimits.minDuration) minute." }
        if n > MeetingLimits.maxDuration { return "Duration can be at most \(MeetingLimits.maxDuration) minutes (\(MeetingLimits.maxDuration / 60) hours)." }
        return nil
    }

    /// The duration in effect: the typed one if valid, otherwise the last valid one.
    var durationMinutes: Int { durationError == nil ? (parsedDuration ?? lastValidDuration) : lastValidDuration }

    mutating func setDuration(_ minutes: Int) { durationText = String(minutes) }

    var canIncrementDuration: Bool { durationMinutes + MeetingLimits.durationStep <= MeetingLimits.maxDuration }
    var canDecrementDuration: Bool { durationMinutes - MeetingLimits.durationStep >= MeetingLimits.minDuration }

    /// Stepper: moves by 5 minutes from the duration in effect; never leaves 1...720.
    mutating func stepDuration(by delta: Int) {
        let next = durationMinutes + delta
        guard (MeetingLimits.minDuration...MeetingLimits.maxDuration).contains(next) else { return }
        setDuration(next)
    }

    /// When the meeting ends (start + the duration in effect).
    var end: Date { start.addingTimeInterval(TimeInterval(durationMinutes * 60)) }

    var endsOnNextDay: Bool { !calendar.isDate(end, inSameDayAs: start) }

    /// "Ends at" picker: only its hour and minute count. A time earlier than the start means the next day
    /// (a meeting across midnight); the same time as the start means 0 minutes, which is reported as an error.
    mutating func setEnd(timeOf picked: Date) {
        let time = calendar.dateComponents([.hour, .minute], from: picked)
        let startMinute = calendar.dateInterval(of: .minute, for: start)?.start ?? start
        guard var candidate = calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: startMinute) else { return }
        if candidate < startMinute, let next = calendar.date(byAdding: .day, value: 1, to: candidate) { candidate = next }
        setDuration(Int((candidate.timeIntervalSince(startMinute) / 60).rounded()))
    }

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && durationError == nil && isLinkValid
            && (!autoJoin || link != nil)
    }

    mutating func setPreflight(_ value: Bool) {
        preflight = value
        preflightTouched = true
    }

    var recurrence: Recurrence {
        switch recurrenceKind {
        case .none: .none
        case .daily: .daily
        case .weekly: .weekly(weekdays)
        }
    }

    func makeMeeting() -> Meeting {
        Meeting(
            id: id, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            start: start, durationMinutes: durationMinutes, link: link,
            importance: importance, autoJoin: autoJoin, preflight: preflight,
            recurrence: recurrence, skippedDates: skippedDates)
    }
}
