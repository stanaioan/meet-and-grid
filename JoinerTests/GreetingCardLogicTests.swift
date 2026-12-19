import Foundation
import Testing
@testable import Joiner

/// The greeting card's logic: greeting by time of day, which meeting is "next", the countdown text and the pre-flight chips.
@MainActor
struct GreetingCardLogicTests {
    private typealias F = DashboardFixtures
    private let link = URL(string: "https://meet.google.com/abc-defg-hij")!

    @Test func theGreetingFollowsTheTimeOfDayAndNeverNamesAnyone() {
        let expected: [(Int, Int, String)] = [
            (0, 0, "Good evening"), (4, 59, "Good evening"), (5, 0, "Good morning"), (11, 59, "Good morning"),
            (12, 0, "Good afternoon"), (17, 59, "Good afternoon"), (18, 0, "Good evening"), (23, 59, "Good evening"),
        ]
        for (h, m, text) in expected {
            #expect(Greeting.text(at: F.date(10, h, m), calendar: F.calendar) == text, "\(h):\(m)")
        }
    }

    @Test func nothingWithinSevenDaysMeansNoNextMeeting() {
        let (vm, _) = F.viewModel([Meeting(title: "Far away", start: F.date(18, 9))])
        #expect(NextMeeting.find(in: vm, now: F.now) == nil)
        let (empty, _) = F.viewModel([])
        #expect(NextMeeting.find(in: empty, now: F.now) == nil)
    }

    @Test func theEarliestUpcomingMeetingIsNext() {
        let (vm, _) = F.viewModel([
            Meeting(title: "Later", start: F.date(10, 17)),
            Meeting(title: "Past", start: F.date(10, 9)),
            Meeting(title: "Soon", start: F.date(10, 15)),
            Meeting(title: "Tomorrow", start: F.date(11, 9)),
        ])
        #expect(NextMeeting.find(in: vm, now: F.now)?.meeting.title == "Soon")
    }

    @Test func aMeetingInProgressComesFirstTheMostRecentlyStartedOne() {
        let (vm, _) = F.viewModel([
            Meeting(title: "Workshop", start: F.date(10, 9), durationMinutes: 720),    // 09:00-21:00, the longest allowed
            Meeting(title: "Call", start: F.date(10, 14), durationMinutes: 60),        // 14:00-15:00
            Meeting(title: "Soon", start: F.date(10, 14, 45)),
        ])
        let next = NextMeeting.find(in: vm, now: F.now)
        #expect(next?.meeting.title == "Call")
        #expect(next?.isInProgress(at: F.now) == true)
        // Once the call is over, the long workshop is still in progress.
        #expect(NextMeeting.find(in: vm, now: F.date(10, 15, 30))?.meeting.title == "Workshop")
    }

    @Test func aSkippedOccurrenceIsNeverNext() {
        var daily = Meeting(title: "Daily", start: F.date(9, 15), recurrence: .daily)
        daily.skippedDates.insert(CalendarDay(F.date(10, 15), calendar: F.calendar))
        let (vm, _) = F.viewModel([daily])
        let next = NextMeeting.find(in: vm, now: F.now)
        #expect(next?.occurrence.start == F.date(11, 15))
    }

    @Test func theCountdownShowsSecondsOnlyInTheLastHour() {
        let (vm, _) = F.viewModel([Meeting(title: "Soon", start: F.date(10, 15))])
        let next = NextMeeting.find(in: vm, now: F.now)!
        #expect(CountdownText.text(for: next, now: F.now, calendar: F.calendar) == "Starts in 30:00")
        #expect(CountdownText.text(for: next, now: F.date(10, 14, 59).addingTimeInterval(59.2), calendar: F.calendar) == "Starts in 00:01")
        #expect(CountdownText.text(for: next, now: F.date(10, 13, 0), calendar: F.calendar) == "Starts in 2 h")
        #expect(CountdownText.text(for: next, now: F.date(10, 12, 55), calendar: F.calendar) == "Starts in 2 h 05 min")
        #expect(CountdownText.text(for: next, now: F.date(10, 15, 10), calendar: F.calendar) == "Now · ends in 20 min")
    }

    @Test func aMeetingOnAnotherDayShowsItsDay() {
        let (vm, _) = F.viewModel([Meeting(title: "Tomorrow", start: F.date(11, 9)), Meeting(title: "Friday", start: F.date(13, 9))])
        let tomorrow = NextMeeting.find(in: vm, now: F.now)!
        let time = tomorrow.occurrence.start.formatted(date: .omitted, time: .shortened)
        #expect(CountdownText.text(for: tomorrow, now: F.now, calendar: F.calendar) == "Tomorrow at " + time)
        let friday = NextMeeting(meeting: vm.meetings[1], occurrence: vm.occurrences(onDayOf: F.date(13, 9))[0])
        #expect(CountdownText.text(for: friday, now: F.now, calendar: F.calendar).hasSuffix(" at " + time))
        #expect(!CountdownText.text(for: friday, now: F.now, calendar: F.calendar).hasPrefix("Tomorrow"))
    }

    @Test func durationsAndClockAreRoundedUp() {
        #expect(CountdownText.clock(0) == "00:00" && CountdownText.clock(0.1) == "00:01" && CountdownText.clock(3599) == "59:59")
        #expect(CountdownText.duration(1) == "1 min" && CountdownText.duration(3600) == "1 h" && CountdownText.duration(3601) == "1 h 01 min")
    }

    @Test func outsideASessionTheChipsSayWhatWillHappen() {
        let manual = Meeting(title: "A", start: F.date(10, 15), link: link, autoJoin: false, preflight: true)
        let auto = Meeting(title: "B", start: F.date(10, 15), link: link, autoJoin: true)
        let off = Meeting(title: "C", start: F.date(10, 15), link: link, preflight: false)
        #expect(DashboardPreflightStatus.chips(session: nil, camera: .unavailable, next: manual).map(\.text)
                == ["Mic: muted when you join", "Camera: checked during pre-flight"])
        #expect(DashboardPreflightStatus.chips(session: nil, camera: .unavailable, next: auto).first?.text == "Mic: muted when the countdown starts")
        #expect(DashboardPreflightStatus.chips(session: nil, camera: .unavailable, next: off).map(\.text) == ["Pre-flight off for this meeting"])
        #expect(DashboardPreflightStatus.chips(session: nil, camera: .unavailable, next: nil).isEmpty)
    }

    @Test func duringASessionTheChipsAreTheLiveOnes() {
        let info = PreflightSessionInfo(title: "A", since: F.now, endsAt: F.date(10, 16), device: nil, originalMuted: false,
                                        heldMuted: true, mic: .mutedByJoiner)
        let chips = DashboardPreflightStatus.chips(session: info, camera: .on, next: nil)
        #expect(chips == [PreflightChips.mic(.mutedByJoiner), PreflightChips.camera(.on)])
    }
}
