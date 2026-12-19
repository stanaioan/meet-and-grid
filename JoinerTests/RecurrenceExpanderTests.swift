import Foundation
import Testing
@testable import Joiner

struct RecurrenceExpanderTests {
    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private func date(_ cal: Calendar, _ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func localTimes(_ occ: [Occurrence], _ cal: Calendar) -> [String] {
        occ.map {
            let c = cal.dateComponents([.month, .day, .hour, .minute], from: $0.start)
            return String(format: "%02d-%02d %02d:%02d", c.month!, c.day!, c.hour!, c.minute!)
        }
    }

    @Test func nonRecurringInsideAndOutsideRange() {
        let cal = calendar("UTC")
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 10, 9), durationMinutes: 60)
        let inRange = date(cal, 2026, 3, 9)..<date(cal, 2026, 3, 11)
        let outRange = date(cal, 2026, 3, 11)..<date(cal, 2026, 3, 12)
        #expect(RecurrenceExpander.occurrences(of: m, in: inRange, calendar: cal).count == 1)
        #expect(RecurrenceExpander.occurrences(of: m, in: outRange, calendar: cal).isEmpty)
    }

    @Test func overlappingRangeEdgeIsIncluded() {
        let cal = calendar("UTC")
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 10, 23, 30), durationMinutes: 60)
        let range = date(cal, 2026, 3, 11)..<date(cal, 2026, 3, 12)
        #expect(RecurrenceExpander.occurrences(of: m, in: range, calendar: cal).count == 1)
    }

    @Test func dailyDoesNotStartBeforeMeetingStart() {
        let cal = calendar("UTC")
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 10, 9), recurrence: .daily)
        let range = date(cal, 2026, 3, 8)..<date(cal, 2026, 3, 13)
        #expect(localTimes(RecurrenceExpander.occurrences(of: m, in: range, calendar: cal), cal)
                == ["03-10 09:00", "03-11 09:00", "03-12 09:00"])
    }

    @Test func weeklySelectedWeekdays() {
        let cal = calendar("UTC")
        // 2026-03-02 is a Monday.
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 2, 10),
                        recurrence: .weekly([.monday, .wednesday]))
        let range = date(cal, 2026, 3, 2)..<date(cal, 2026, 3, 9)
        #expect(localTimes(RecurrenceExpander.occurrences(of: m, in: range, calendar: cal), cal)
                == ["03-02 10:00", "03-04 10:00"])
    }

    @Test func weeklyEmptySetUsesStartWeekday() {
        let cal = calendar("UTC")
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 4, 10), recurrence: .weekly([]))
        let range = date(cal, 2026, 3, 1)..<date(cal, 2026, 3, 16)
        #expect(localTimes(RecurrenceExpander.occurrences(of: m, in: range, calendar: cal), cal)
                == ["03-04 10:00", "03-11 10:00"])
    }

    @Test func skippedDatesAreExcluded() {
        let cal = calendar("UTC")
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 10, 9), recurrence: .daily,
                        skippedDates: [CalendarDay(year: 2026, month: 3, day: 11)])
        let range = date(cal, 2026, 3, 10)..<date(cal, 2026, 3, 13)
        #expect(localTimes(RecurrenceExpander.occurrences(of: m, in: range, calendar: cal), cal)
                == ["03-10 09:00", "03-12 09:00"])
    }

    @Test func skippedNonRecurringIsExcluded() {
        let cal = calendar("UTC")
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 10, 9),
                        skippedDates: [CalendarDay(year: 2026, month: 3, day: 10)])
        let range = date(cal, 2026, 3, 9)..<date(cal, 2026, 3, 12)
        #expect(RecurrenceExpander.occurrences(of: m, in: range, calendar: cal).isEmpty)
    }

    // MARK: DST

    @Test func dailyKeepsWallClockAcrossSpringForward() {
        let cal = calendar("America/New_York")   // DST starts 2026-03-08
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 7, 9), recurrence: .daily)
        let range = date(cal, 2026, 3, 7)..<date(cal, 2026, 3, 10)
        let occ = RecurrenceExpander.occurrences(of: m, in: range, calendar: cal)
        #expect(localTimes(occ, cal) == ["03-07 09:00", "03-08 09:00", "03-09 09:00"])
        // Real elapsed time between Mar 7 and Mar 8 is 23h.
        #expect(occ[1].start.timeIntervalSince(occ[0].start) == 23 * 3600)
    }

    @Test func dailyKeepsWallClockAcrossFallBack() {
        let cal = calendar("America/New_York")   // DST ends 2026-11-01
        let m = Meeting(title: "a", start: date(cal, 2026, 10, 31, 9), recurrence: .daily)
        let range = date(cal, 2026, 10, 31)..<date(cal, 2026, 11, 3)
        let occ = RecurrenceExpander.occurrences(of: m, in: range, calendar: cal)
        #expect(localTimes(occ, cal) == ["10-31 09:00", "11-01 09:00", "11-02 09:00"])
        #expect(occ[1].start.timeIntervalSince(occ[0].start) == 25 * 3600)
    }

    @Test func nonexistentLocalTimeMovesForward() {
        let cal = calendar("America/New_York")
        // 02:30 does not exist on 2026-03-08.
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 7, 2, 30), recurrence: .daily)
        let range = date(cal, 2026, 3, 8)..<date(cal, 2026, 3, 9)
        let occ = RecurrenceExpander.occurrences(of: m, in: range, calendar: cal)
        #expect(occ.count == 1)
        let c = cal.dateComponents([.hour], from: occ[0].start)
        #expect(c.hour == 3)
    }

    @Test func weeklyAcrossDSTInEurope() {
        let cal = calendar("Europe/Bucharest")   // DST starts 2026-03-29
        let m = Meeting(title: "a", start: date(cal, 2026, 3, 23, 14), recurrence: .weekly([]))
        let range = date(cal, 2026, 3, 22)..<date(cal, 2026, 4, 8)
        #expect(localTimes(RecurrenceExpander.occurrences(of: m, in: range, calendar: cal), cal)
                == ["03-23 14:00", "03-30 14:00", "04-06 14:00"])
    }

    @Test func multipleMeetingsAreSortedByStart() {
        let cal = calendar("UTC")
        let a = Meeting(title: "a", start: date(cal, 2026, 3, 10, 12))
        let b = Meeting(title: "b", start: date(cal, 2026, 3, 10, 8))
        let range = date(cal, 2026, 3, 10)..<date(cal, 2026, 3, 11)
        let occ = RecurrenceExpander.occurrences(of: [a, b], in: range, calendar: cal)
        #expect(occ.map(\.meetingID) == [b.id, a.id])
    }
}
