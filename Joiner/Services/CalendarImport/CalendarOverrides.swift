import Foundation

/// The user's changes to imported events, per event and per series. Contains no titles, links or calendar names: only hashed ids,
/// dates and the three settings.
struct CalendarOverrides: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var change: EventChange
        /// Start of the latest event this entry was used for; decides when it is forgotten.
        var lastStart: Date
    }

    static let keepEvents: TimeInterval = 60 * 24 * 3600
    /// Longer than a year, so a yearly series is not forgotten in between.
    static let keepSeries: TimeInterval = 400 * 24 * 3600

    private(set) var version = 1
    /// By `CalendarEventKey.storageKey`.
    private(set) var events: [String: Entry] = [:]
    /// By `CalendarEventKey.seriesID`.
    private(set) var series: [String: Entry] = [:]

    /// An event's own settings win over those of its series.
    func change(for key: CalendarEventKey) -> EventChange {
        let own = events[key.storageKey]?.change ?? EventChange()
        return key.isRecurring ? own.over(series[key.seriesID]?.change ?? EventChange()) : own
    }

    func hasOwnChanges(_ key: CalendarEventKey) -> Bool { events[key.storageKey] != nil }

    mutating func apply(_ change: EventChange, to key: CalendarEventKey, start: Date, scope: ChangeScope) {
        guard !change.isEmpty else { return }
        guard key.isRecurring, scope == .series else {
            events[key.storageKey] = Entry(change: change.over(events[key.storageKey]?.change ?? EventChange()), lastStart: start)
            return
        }
        series[key.seriesID] = Entry(change: change.over(series[key.seriesID]?.change ?? EventChange()), lastStart: start)
        // "All events" means all: what was just set replaces the same setting on single events. Their other settings stay.
        for (id, entry) in events where id.hasPrefix(key.seriesID + "@") {
            let rest = entry.change.removing(change)
            events[id] = rest.isEmpty ? nil : Entry(change: rest, lastStart: entry.lastStart)
        }
    }

    /// Notes which events still exist and forgets entries of events long past. An event that is merely missing from the calendar
    /// (a sync in progress, a calendar switched off) keeps its entry.
    mutating func update(seen items: [CalendarEventSelection.Item], now: Date) {
        for item in items {
            if let last = events[item.key.storageKey]?.lastStart, last < item.event.start {
                events[item.key.storageKey]?.lastStart = item.event.start
            }
            if item.key.isRecurring, let last = series[item.key.seriesID]?.lastStart, last < item.event.start {
                series[item.key.seriesID]?.lastStart = item.event.start
            }
        }
        events = events.filter { $0.value.lastStart > now.addingTimeInterval(-Self.keepEvents) }
        series = series.filter { $0.value.lastStart > now.addingTimeInterval(-Self.keepSeries) }
    }
}
