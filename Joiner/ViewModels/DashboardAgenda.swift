import Foundation

/// What the Dashboard lists under the greeting card. Pure: everything comes from the meetings, `now` and the calendar.
///
/// - Today: every occurrence on today's date (also one that began yesterday and is still running), as in the popover.
/// - Weekly: the NEXT 7 DAYS, starting tomorrow, rolling. Unlike the popover's "This week" (which ends with the calendar week and is
///   empty on a Sunday), it is never empty by design on a weekend. An occurrence is listed on the day it starts.
enum DashboardAgenda {
    static let weeklyDays = 7

    struct Day: Equatable, Identifiable {
        let date: Date                 // start of the day
        let occurrences: [Occurrence]
        var id: Date { date }
    }

    @MainActor
    static func today(in viewModel: MeetingsViewModel, now: Date) -> [Occurrence] {
        viewModel.occurrences(onDayOf: now)
    }

    @MainActor
    static func nextSevenDays(in viewModel: MeetingsViewModel, now: Date) -> [Day] {
        let calendar = viewModel.calendar
        guard let range = weeklyRange(now: now, calendar: calendar) else { return [] }
        let starting = viewModel.occurrences(in: range).filter { range.contains($0.start) }
        let byDay = Dictionary(grouping: starting) { calendar.startOfDay(for: $0.start) }
        return byDay.keys.sorted().map { Day(date: $0, occurrences: byDay[$0] ?? []) }
    }

    /// Tomorrow 00:00 up to (not including) 00:00 seven days later, in calendar days (a DST change keeps whole days).
    static func weeklyRange(now: Date, calendar: Calendar) -> Range<Date>? {
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: 1, to: today),
              let end = calendar.date(byAdding: .day, value: 1 + weeklyDays, to: today) else { return nil }
        return first..<end
    }
}
