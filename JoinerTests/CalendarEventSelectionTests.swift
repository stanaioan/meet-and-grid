import Foundation
import Testing
@testable import Joiner

struct CalendarEventSelectionTests {
    private typealias F = CalendarFixtures
    private func select(_ events: [CalendarEvent]) -> CalendarEventSelection { CalendarEventSelection(events, window: F.window) }

    @Test func allDayCancelledAndDeclinedEventsAreSkippedAndCounted() {
        var allDay = F.event("a"); allDay.isAllDay = true
        var cancelled = F.event("b"); cancelled.isCancelled = true
        var declined = F.event("c"); declined.isDeclined = true
        let s = select([allDay, cancelled, declined, F.event("d")])
        #expect(s.items.map(\.event.externalID) == ["d"])
        #expect(s.skippedAllDay == 1 && s.skippedCancelled == 1 && s.skippedDeclined == 1)
    }

    @Test func everyOccurrenceOfARecurringEventIsSeparate() {
        let days = [2.0, 26, 50].map(F.hours)
        let s = select(days.map { F.event("standup", at: $0, occurrence: $0) })
        #expect(s.items.count == 3)
        #expect(Set(s.items.map(\.key.meetingID)).count == 3)
        #expect(Set(s.items.map(\.key.seriesID)).count == 1)
        #expect(s.items.map(\.event.start) == days)
    }

    @Test func theIdentitySurvivesMovingAnEventOrAnOccurrence() {
        let single = select([F.event("one", at: F.hours(2))]).items[0].key
        #expect(select([F.event("one", at: F.hours(30))]).items[0].key == single)
        let original = F.hours(26)
        let before = select([F.event("series", at: original, occurrence: original)]).items[0].key
        // A moved occurrence keeps its original date, and the calendar adds a suffix to its id.
        let after = select([F.event("series/RID=123", at: F.hours(28), occurrence: original)]).items[0].key
        #expect(after == before && after.meetingID == before.meetingID)
    }

    @Test func theSameEventInTwoCalendarsAppearsOnceAndTheCopyWithTheLinkWins() {
        let busy = F.event("x", in: "a-shared", title: "Busy")
        let mine = F.event("x", in: "work", title: "Planning", location: F.meet)
        for events in [[busy, mine], [mine, busy]] {
            let s = select(events)
            #expect(s.items.count == 1)
            #expect(s.items[0].event.title == "Planning" && s.items[0].link?.absoluteString == F.meet)
        }
        var declined = mine; declined.isDeclined = true
        #expect(select([busy, declined]).items.isEmpty)          // declined in my calendar: not imported through the shared one
    }

    @Test func unmarkedRepeatsInOneCalendarDoNotHideEachOther() {
        let s = select([F.event("odd", at: F.hours(2)), F.event("odd", at: F.hours(5))])
        #expect(s.items.count == 2 && Set(s.items.map(\.key)).count == 2)
    }

    @Test func onlyEventsInTheWindowAreKeptIncludingOneAlreadyRunning() {
        let s = select([
            F.event("over", at: F.hours(-2)), F.event("running", at: F.hours(-0.25)), F.event("zero", at: F.hours(1), minutes: 0),
            F.event("late", at: F.window.upperBound),
        ])
        #expect(s.items.map(\.event.externalID) == ["running", "zero"])
    }

    @Test func onlyEventsOfASeriesGetAnOccurrenceDate() {
        func date(_ id: String, rules: Bool = false, detached: Bool = false, reported: Date? = F.hours(1)) -> Date? {
            CalendarEventKey.occurrenceDate(externalID: id, hasRecurrenceRules: rules, isDetached: detached, reported: reported, start: F.hours(3))
        }
        #expect(date("a") == nil)
        #expect(date("a", rules: true) == F.hours(1) && date("a", detached: true) == F.hours(1) && date("a/RID=5") == F.hours(1))
        #expect(date("a", rules: true, reported: nil) == F.hours(3))
    }

    @Test func keysRevealNothingAboutTheEventId() {
        let key = CalendarEventKey(externalID: "jane@example.com", occurrenceDate: F.hours(1))
        #expect(!key.storageKey.contains("jane") && !key.storageKey.contains("example"))
        #expect(key == CalendarEventKey(externalID: "jane@example.com", occurrenceDate: F.hours(1)))
    }
}
