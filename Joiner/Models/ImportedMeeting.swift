import Foundation

/// A calendar event as the app shows it: a `Meeting` (never saved with the user's own meetings) plus its calendar identity.
struct ImportedMeeting: Equatable, Sendable {
    let key: CalendarEventKey
    let meeting: Meeting
    /// This occurrence has settings of its own, besides those of its series.
    let hasOwnChanges: Bool
    /// Pre-flight was set by the user; otherwise it follows the default from Settings.
    let preflightIsExplicit: Bool

    init(_ item: CalendarEventSelection.Item, overrides: CalendarOverrides, preflightDefault: PreflightDefault) {
        let change = overrides.change(for: item.key)
        let autoJoin = item.link != nil && change.autoJoin == true        // nothing to join without a link
        let title = item.event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        key = item.key
        meeting = Meeting(
            id: item.key.meetingID, title: title.isEmpty ? "(No title)" : title, start: item.event.start,
            durationMinutes: max(1, Int((item.event.end.timeIntervalSince(item.event.start) / 60).rounded())),
            link: item.link, importance: change.importance ?? .medium, autoJoin: autoJoin,
            preflight: change.preflight ?? preflightDefault.value(autoJoin: autoJoin))
        hasOwnChanges = item.key.isRecurring && overrides.hasOwnChanges(item.key)
        preflightIsExplicit = change.preflight != nil
    }
}
