import Foundation
import Observation

enum CalendarMode: String, CaseIterable, Identifiable {
    case week = "Week"
    case day = "Day"
    var id: String { rawValue }
}

/// Which dates the Dashboard shows. Pure navigation state, no meeting data.
@MainActor
@Observable
final class CalendarViewModel {
    var mode: CalendarMode = .week
    private(set) var anchor: Date
    let calendar: Calendar

    init(anchor: Date, calendar: Calendar = .current) {
        self.anchor = anchor
        self.calendar = calendar
    }

    var visibleDays: [Date] {
        switch mode {
        case .day:
            return [calendar.startOfDay(for: anchor)]
        case .week:
            guard let week = calendar.dateInterval(of: .weekOfYear, for: anchor) else {
                return [calendar.startOfDay(for: anchor)]
            }
            return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
        }
    }

    var visibleRange: Range<Date> {
        let days = visibleDays
        let first = days.first ?? anchor
        let last = calendar.date(byAdding: .day, value: 1, to: days.last ?? anchor) ?? anchor
        return first..<last
    }

    var title: String {
        let days = visibleDays
        switch mode {
        case .day:
            return anchor.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        case .week:
            guard let first = days.first, let last = days.last else { return "" }
            return first.formatted(.dateTime.day().month(.abbreviated)) + " – "
                + last.formatted(.dateTime.day().month(.abbreviated).year())
        }
    }

    func next() { shift(by: 1) }
    func previous() { shift(by: -1) }
    func goToToday(now: Date) { anchor = now }
    func show(day: Date) { anchor = day; mode = .day }

    private func shift(by n: Int) {
        let component: Calendar.Component = mode == .week ? .weekOfYear : .day
        anchor = calendar.date(byAdding: component, value: n, to: anchor) ?? anchor
    }
}
