import Foundation
@testable import Joiner

/// Meetings around a fixed "now" for the Dashboard's logic: Tuesday 2026-03-10 14:30 UTC, weeks start on Monday.
@MainActor
enum DashboardFixtures {
    final class Store: MeetingStore, @unchecked Sendable {
        var meetings: [Meeting] = []
        func load() throws -> [Meeting] { meetings }
        func save(_ meetings: [Meeting], allowEmpty: Bool) throws { self.meetings = meetings }
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2
        return c
    }

    static func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 3) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    static let now = date(10, 14, 30)

    static func viewModel(_ meetings: [Meeting], now: Date = now) -> (MeetingsViewModel, FakeClock) {
        let store = Store()
        store.meetings = meetings
        let clock = FakeClock(now)
        return (MeetingsViewModel(store: store, clock: clock, calendar: calendar), clock)
    }
}
