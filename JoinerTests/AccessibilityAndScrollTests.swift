import Foundation
import Testing
@testable import Joiner

struct AccessibilityTextTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ d: Int, _ h: Int, _ m: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h, minute: m))!
    }

    @Test func formatsAreLocaleIndependentAndZeroPadded() {
        #expect(AccessibilityText.dateTime(at(10, 15, 3), calendar: cal) == "2026-03-10 15:03")
        #expect(AccessibilityText.dateTime(at(5, 0, 7), calendar: cal) == "2026-03-05 00:07")
        #expect(AccessibilityText.time(at(10, 9, 5), calendar: cal) == "09:05")
        #expect(AccessibilityText.timeRange(at(10, 23, 50), at(11, 0, 20), calendar: cal) == "23:50–00:20")
        #expect(AccessibilityText.dayKey(at(10, 1, 0), calendar: cal) == "2026-03-10")
    }

    @Test func theEditorPickersReadTheDraftsStartAndEnd() {
        var d = MeetingDraft(newMeetingAt: at(10, 15, 3))
        d.calendar = cal
        d.setDuration(7)
        #expect(AccessibilityText.dateTime(d.start, calendar: cal).hasSuffix("15:03"))
        #expect(AccessibilityText.time(d.end, calendar: cal) == "15:10")
    }
}

@MainActor
struct GridInitialScrollTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: h, minute: m))! }

    @Test func theGridOpensOneHourAboveNowAndNeverBeforeMidnight() {
        #expect(CalendarGridView.initialScrollHour(now: at(10, 30), calendar: cal) == 9)
        #expect(CalendarGridView.initialScrollHour(now: at(15, 59), calendar: cal) == 14)
        #expect(CalendarGridView.initialScrollHour(now: at(0, 15), calendar: cal) == 0)
        #expect(CalendarGridView.initialScrollHour(now: at(23, 50), calendar: cal) == 22)
    }
}
