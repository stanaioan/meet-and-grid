import Foundation
import Testing
@testable import Joiner

struct ReminderPlannerTests {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h, minute: m))!
    }

    @Test func lowHasNoReminders() {
        let m = Meeting(title: "a", start: at(10, 12), importance: .low)
        #expect(ReminderPlanner.plan(meetings: [m], now: at(10, 8), calendar: cal).isEmpty)
    }

    @Test func mediumFiveMinutesBefore() {
        let m = Meeting(title: "a", start: at(10, 12), importance: .medium)
        let plan = ReminderPlanner.plan(meetings: [m], now: at(10, 8), calendar: cal)
        #expect(plan.map(\.fireDate) == [at(10, 11, 55)])
    }

    @Test func highTenBeforeAndAtStart() {
        let m = Meeting(title: "a", start: at(10, 12), importance: .high)
        let plan = ReminderPlanner.plan(meetings: [m], now: at(10, 8), calendar: cal)
        #expect(plan.map(\.fireDate) == [at(10, 11, 50), at(10, 12)])
    }

    @Test func pastRemindersAreDropped() {
        let m = Meeting(title: "a", start: at(10, 12), importance: .high)
        let plan = ReminderPlanner.plan(meetings: [m], now: at(10, 11, 55), calendar: cal)
        #expect(plan.map(\.fireDate) == [at(10, 12)])
    }

    @Test func skippedOccurrencesNeverNotify() {
        let m = Meeting(title: "a", start: at(10, 12), importance: .high, recurrence: .daily,
                        skippedDates: [CalendarDay(year: 2026, month: 3, day: 11)])
        let plan = ReminderPlanner.plan(meetings: [m], now: at(10, 8), calendar: cal)
        let days = Set(plan.map { cal.component(.day, from: $0.fireDate) })
        #expect(days.contains(10) && days.contains(12))
        #expect(!days.contains(11))
    }

    @Test func capsAtMaxAndIdsAreUnique() {
        let meetings = (0..<10).map {
            Meeting(title: "m\($0)", start: at(10, 12), importance: .high, recurrence: .daily)
        }
        let plan = ReminderPlanner.plan(meetings: meetings, now: at(10, 8), calendar: cal)
        #expect(plan.count == ReminderPlanner.maxReminders)
        #expect(Set(plan.map(\.id)).count == plan.count)
    }
}
