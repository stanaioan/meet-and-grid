import Foundation

/// Decides which events are imported: no all-day, cancelled or declined ones, and every occurrence once.
struct CalendarEventSelection: Equatable {
    struct Item: Equatable {
        let key: CalendarEventKey
        let event: CalendarEvent
        let link: URL?
    }

    /// Sorted by start.
    private(set) var items: [Item] = []
    private(set) var skippedAllDay = 0
    private(set) var skippedCancelled = 0
    private(set) var skippedDeclined = 0

    init(_ events: [CalendarEvent], window: Range<Date>) {
        let timed = events.filter { $0.end >= $0.start && $0.start < window.upperBound && max($0.end, $0.start + 1) > window.lowerBound }
        skippedAllDay = timed.count(where: \.isAllDay)

        var copies: [CalendarEventKey: [Item]] = [:]
        for event in Self.separatingRepeatedIDs(timed.filter { !$0.isAllDay }) {
            let key = CalendarEventKey(externalID: event.externalID, occurrenceDate: event.occurrenceDate)
            let link = MeetingLinkExtractor.link(url: event.url, location: event.location, notes: event.notes)
            copies[key, default: []].append(Item(key: key, event: event, link: link))
        }
        for group in copies.values {
            // The same event can be visible through several calendars (a colleague's, a shared one). Declined or cancelled in one
            // of them means that for all of them.
            if group.contains(where: \.event.isDeclined) { skippedDeclined += 1; continue }
            if group.contains(where: \.event.isCancelled) { skippedCancelled += 1; continue }
            // A copy with the link wins (a shared calendar may show only "Busy"); then a fixed order, so it never flips.
            let best = group.min { ($0.link == nil ? 1 : 0, $0.event.calendarID) < ($1.link == nil ? 1 : 0, $1.event.calendarID) }
            if let best { items.append(best) }
        }
        items.sort { ($0.event.start, $0.key.storageKey) < ($1.event.start, $1.key.storageKey) }
    }

    /// Safety net: events in ONE calendar that share an id without being marked as a series would hide each other. Their start
    /// time tells them apart.
    private static func separatingRepeatedIDs(_ events: [CalendarEvent]) -> [CalendarEvent] {
        let single = events.filter { $0.occurrenceDate == nil }
        let repeated = Dictionary(grouping: single) { [$0.calendarID, $0.externalID] }.filter { Set($0.value.map(\.start)).count > 1 }
        guard !repeated.isEmpty else { return events }
        let ids = Set(repeated.keys.map { $0[1] })
        return events.map { event in
            guard event.occurrenceDate == nil, ids.contains(event.externalID) else { return event }
            var separated = event
            separated.occurrenceDate = event.start
            return separated
        }
    }
}
