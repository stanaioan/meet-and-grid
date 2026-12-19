import Foundation

/// What the small week tile shows: the seven days of the current week (the calendar's first weekday), today marked, and per day
/// the importance of each meeting that starts that day, in order. Pure.
struct CalendarTileSummary: Equatable {
    struct Day: Equatable, Identifiable {
        let date: Date
        let isToday: Bool
        let importances: [Importance]
        var id: Date { date }
    }

    let days: [Day]
    var meetingCount: Int { days.reduce(0) { $0 + $1.importances.count } }

    @MainActor
    static func make(viewModel: MeetingsViewModel, now: Date) -> CalendarTileSummary {
        let calendar = viewModel.calendar
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return CalendarTileSummary(days: []) }
        let occurrences = viewModel.occurrences(in: week.start..<week.end)
        let days = (0..<7).compactMap { offset -> Day? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: week.start) else { return nil }
            let importances = occurrences
                .filter { calendar.isDate($0.start, inSameDayAs: date) }
                .compactMap { viewModel.meeting(for: $0)?.importance }
            return Day(date: date, isToday: calendar.isDate(date, inSameDayAs: now), importances: importances)
        }
        return CalendarTileSummary(days: days)
    }
}
