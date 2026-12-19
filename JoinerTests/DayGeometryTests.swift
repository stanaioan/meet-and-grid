import Foundation
import Testing
@testable import Joiner

struct DayGeometryTests {
    private let hh: CGFloat = 52                       // the grid's hour height
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ d: Int, _ h: Int, _ m: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h, minute: m))!
    }
    private var day: Date { at(10, 0, 0) }

    @Test func aFiveMinuteMeetingIsDrawnAtItsExactTimeWithAMinimumHeight() {
        let f = DayGeometry.frame(start: at(10, 10, 7), end: at(10, 10, 12), dayStart: day, hourHeight: hh)
        #expect(abs(f.y - (10 + 7.0 / 60) * hh) < 0.001)                 // exact position: no 15-minute rounding
        #expect(f.height == DayGeometry.minBlockHeight && f.height >= 20)  // tall enough to see and click
        #expect(52.0 * 5 / 60 < f.height)                                  // proportional height would be only ~4 pt
    }

    @Test func aLongMeetingIsProportional() {
        let f = DayGeometry.frame(start: at(10, 9, 0), end: at(10, 10, 30), dayStart: day, hourHeight: hh)
        #expect(f.height == 1.5 * hh)
    }

    @Test func aShortMeetingAtTheVeryEndOfTheDayStaysInsideTheColumn() {
        let f = DayGeometry.frame(start: at(10, 23, 57), end: at(10, 23, 59), dayStart: day, hourHeight: hh)
        #expect(f.y + f.height <= hh * 24 + 0.001)
        #expect(f.height == DayGeometry.minBlockHeight)
    }

    @Test func aMeetingAcrossMidnightEndsAtTheBottomOfDayOneAndContinuesFromTheTopOfDayTwo() {
        let start = at(10, 23, 37), end = at(11, 0, 27)
        let d1 = DayGeometry.frame(start: start, end: end, dayStart: day, hourHeight: hh)
        let d2 = DayGeometry.frame(start: start, end: end, dayStart: at(11, 0, 0), hourHeight: hh)
        #expect(abs(d1.y + d1.height - hh * 24) < 0.001)                 // runs to the bottom of day one
        #expect(d1.height >= DayGeometry.minBlockHeight)
        #expect(d2.y == 0 && abs(d2.height - 27.0 / 60 * hh) < 0.001)      // 27 minutes of the next day, from the top
    }

    @Test func clickedPositionsMapToAnyFiveMinuteSlot() {
        func slot(_ minute: Int) -> Date {
            DayGeometry.time(atY: CGFloat(minute) / 60 * hh + 0.1, dayStart: day, hourHeight: hh, calendar: cal)
        }
        #expect(slot(0) == day)
        #expect(slot(7) == day.addingTimeInterval(5 * 60))               // snaps down to 5, not 15
        #expect(slot(14) == day.addingTimeInterval(10 * 60))
        #expect(slot(67) == day.addingTimeInterval(65 * 60))
        #expect(DayGeometry.time(atY: -20, dayStart: day, hourHeight: hh, calendar: cal) == day)
    }

    // Overlap

    private func occ(_ s: Date, _ minutes: Int) -> Occurrence {
        Occurrence(meetingID: UUID(), start: s, end: s.addingTimeInterval(Double(minutes * 60)))
    }
    private var minDisplay: TimeInterval { DayGeometry.minDisplayDuration(hourHeight: hh) }

    @Test func aShortMeetingInsideALongOneIsPlacedBesideIt() {
        let long = occ(at(10, 10, 0), 60), short = occ(at(10, 10, 20), 5)
        let slots = OccurrenceLayout.slots(for: [long, short], minDisplayDuration: minDisplay)
        #expect(slots.map(\.laneCount) == [2, 2] && Set(slots.map(\.lane)) == [0, 1])
    }

    @Test func twoShortMeetingsThatTouchVisuallyAreNotDrawnOnTopOfEachOther() {
        // 10:00-10:05 and 10:10-10:15 do not overlap in time, but their 22 pt blocks (~25 min) would.
        let a = occ(at(10, 10, 0), 5), b = occ(at(10, 10, 10), 5)
        let without = OccurrenceLayout.slots(for: [a, b])
        #expect(without.map(\.laneCount) == [1, 1])                       // the old behavior: same lane, drawn over each other
        let with = OccurrenceLayout.slots(for: [a, b], minDisplayDuration: minDisplay)
        #expect(with.map(\.laneCount) == [2, 2] && with[0].lane != with[1].lane)
    }

    @Test func farApartShortMeetingsKeepTheFullWidth() {
        let a = occ(at(10, 10, 0), 5), b = occ(at(10, 11, 0), 5)
        #expect(OccurrenceLayout.slots(for: [a, b], minDisplayDuration: minDisplay).map(\.laneCount) == [1, 1])
    }
}
