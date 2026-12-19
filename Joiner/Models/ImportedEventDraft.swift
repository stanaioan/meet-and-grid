/// Editable state for an imported event: only what the app adds to it. Title, time and link belong to the calendar.
struct ImportedEventDraft: Equatable {
    let key: CalendarEventKey
    let hasLink: Bool
    var importance: Importance
    var autoJoin: Bool {
        // Pre-flight follows Auto-join until it is set by hand, as for the user's own meetings.
        didSet { if !preflightIsExplicit, !preflightTouched { preflight = preflightDefault.value(autoJoin: autoJoin) } }
    }
    private(set) var preflight: Bool
    var scope: ChangeScope

    private let original: Meeting
    private let preflightDefault: PreflightDefault
    private let preflightIsExplicit: Bool
    private var preflightTouched = false

    init(_ imported: ImportedMeeting, preflightDefault: PreflightDefault) {
        key = imported.key
        original = imported.meeting
        hasLink = imported.meeting.link != nil
        importance = imported.meeting.importance
        autoJoin = imported.meeting.autoJoin
        preflight = imported.meeting.preflight
        preflightIsExplicit = imported.preflightIsExplicit
        self.preflightDefault = preflightDefault
        scope = imported.key.isRecurring ? .series : .event
    }

    mutating func setPreflight(_ value: Bool) {
        preflight = value
        preflightTouched = true
    }

    /// Only what was changed in this edit, so saving for the whole series never spreads a setting one event had on its own.
    var change: EventChange {
        EventChange(importance: importance == original.importance ? nil : importance,
                    autoJoin: autoJoin == original.autoJoin ? nil : autoJoin,
                    preflight: preflightTouched ? preflight : nil)
    }
}
