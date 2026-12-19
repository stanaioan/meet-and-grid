import Foundation

/// Pure expansion of meetings into occurrences. Recurring meetings keep their
/// local wall-clock time across DST changes; a time that does not exist on a given
/// day (spring-forward gap) moves to the next valid time.
enum RecurrenceExpander {
    /// Safety cap on scanned days, so a huge range can't hang the app.
    private static let maxDays = 3660

    /// Occurrences overlapping `range` (half-open), sorted by start. Skipped days are excluded.
    static func occurrences(
        of meeting: Meeting, in range: Range<Date>, calendar: Calendar
    ) -> [Occurrence] {
        let duration = TimeInterval(meeting.durationMinutes * 60)

        func make(_ start: Date) -> Occurrence? {
            let end = start.addingTimeInterval(duration)
            guard end > range.lowerBound, start < range.upperBound else { return nil }
            guard !meeting.skippedDates.contains(CalendarDay(start, calendar: calendar)) else { return nil }
            return Occurrence(meetingID: meeting.id, start: start, end: end)
        }

        let weekdays: Set<Int>
        switch meeting.recurrence {
        case .none:
            return make(meeting.start).map { [$0] } ?? []
        case .daily:
            weekdays = Set(1...7)
        case .weekly(let selected):
            weekdays = selected.isEmpty
                ? [calendar.component(.weekday, from: meeting.start)]
                : Set(selected.map(\.rawValue))
        }

        let time = calendar.dateComponents([.hour, .minute, .second], from: meeting.start)
        let firstDay = calendar.startOfDay(for: meeting.start)
        // Start one day early: an occurrence may begin the day before and run past midnight.
        let rangeFirstDay = calendar.date(
            byAdding: .day, value: -1, to: calendar.startOfDay(for: range.lowerBound)) ?? range.lowerBound
        var day = max(firstDay, rangeFirstDay)

        var result: [Occurrence] = []
        var scanned = 0
        while day < range.upperBound, scanned < maxDays {
            defer {
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
                scanned += 1
            }
            guard weekdays.contains(calendar.component(.weekday, from: day)),
                  let start = calendar.date(
                    bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0,
                    of: day, matchingPolicy: .nextTime),
                  start >= meeting.start,
                  let occurrence = make(start)
            else { continue }
            result.append(occurrence)
        }
        return result.sorted { $0.start < $1.start }
    }

    /// Occurrences of all meetings overlapping `range`, sorted by start.
    static func occurrences(
        of meetings: [Meeting], in range: Range<Date>, calendar: Calendar
    ) -> [Occurrence] {
        meetings.flatMap { occurrences(of: $0, in: range, calendar: calendar) }
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }
}
