import Foundation
import Testing
@testable import Joiner

private final class TestClock: Clock, @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

@MainActor
private final class SpyOpener: LinkOpening {
    var opened: [URL] = []
    func open(_ url: URL) { opened.append(url) }
}

@MainActor
struct AutoJoinSchedulerTests {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private let t0 = Date(timeIntervalSince1970: 1_780_000_000)
    private let link = URL(string: "https://meet.google.com/abc")!

    private func make(
        _ meetings: [Meeting], now: Date
    ) -> (AutoJoinScheduler, TestClock, SpyOpener) {
        let clock = TestClock(now)
        let opener = SpyOpener()
        let s = AutoJoinScheduler(
            meetings: { meetings }, clock: clock, calendar: cal,
            opener: opener, ledger: InMemoryJoinLedger())
        return (s, clock, opener)
    }

    private func meeting(startingIn seconds: TimeInterval, autoJoin: Bool = true,
                         recurrence: Recurrence = .none, skipped: Set<CalendarDay> = []) -> Meeting {
        Meeting(title: "Standup", start: t0.addingTimeInterval(seconds), link: link,
                autoJoin: autoJoin, recurrence: recurrence, skippedDates: skipped)
    }

    private let lead = AutoJoinConfig.countdownLead
    private let grace = AutoJoinConfig.lateGrace

    @Test func noCountdownBeforeLeadTime() {
        let (s, clock, o) = make([meeting(startingIn: 120)], now: t0)
        s.tick()
        #expect(s.countdown == nil)
        clock.now = t0.addingTimeInterval(120 - lead - 1)   // just outside the window
        s.tick()
        #expect(s.countdown == nil)
        #expect(o.opened.isEmpty)
    }

    @Test func countdownAppearsInLastSecondsThenJoinsOnce() {
        let (s, clock, o) = make([meeting(startingIn: 120)], now: t0)
        clock.now = t0.addingTimeInterval(120 - lead)
        s.tick()
        #expect(s.countdown?.title == "Standup")
        #expect(o.opened.isEmpty)

        clock.now = t0.addingTimeInterval(119)
        s.tick()
        #expect(s.countdown != nil && o.opened.isEmpty)

        clock.now = t0.addingTimeInterval(120)
        s.tick()
        #expect(o.opened == [link])
        #expect(s.countdown == nil)

        for extra in [121.0, 130, 150, 180 + grace] {
            clock.now = t0.addingTimeInterval(extra)
            s.tick()
        }
        #expect(o.opened.count == 1)
    }

    @Test func cancelPreventsJoin() throws {
        let (s, clock, o) = make([meeting(startingIn: lead)], now: t0)
        s.tick()
        let id = try #require(s.countdown?.occurrenceID)
        s.cancel(occurrenceID: id)
        #expect(s.countdown == nil)
        clock.now = t0.addingTimeInterval(lead)
        s.tick()
        clock.now = t0.addingTimeInterval(lead + 1)
        s.tick()
        #expect(o.opened.isEmpty)
    }

    @Test func autoJoinOffNeverJoins() {
        let (s, clock, o) = make([meeting(startingIn: lead / 2, autoJoin: false)], now: t0)
        s.tick()
        clock.now = t0.addingTimeInterval(lead / 2 + 1)
        s.tick()
        #expect(s.countdown == nil && o.opened.isEmpty)
    }

    @Test func wakeWithinGraceStillJoinsOnce() {
        let (s, clock, o) = make([meeting(startingIn: lead)], now: t0)
        s.tick()
        clock.now = t0.addingTimeInterval(lead + grace - 1)   // woke almost at the end of the grace window
        s.tick()
        s.tick()
        #expect(o.opened.count == 1)
    }

    @Test func wakeAfterGraceDoesNotJoin() {
        let (s, clock, o) = make([meeting(startingIn: lead)], now: t0)
        s.tick()
        clock.now = t0.addingTimeInterval(lead + grace + 1)
        s.tick()
        #expect(o.opened.isEmpty && s.countdown == nil)
    }

    @Test func skippedOccurrenceNeverCountsDownOrJoins() {
        let startDay = CalendarDay(t0.addingTimeInterval(lead), calendar: cal)
        let m = meeting(startingIn: lead, recurrence: .daily, skipped: [startDay])
        let (s, clock, o) = make([m], now: t0)
        s.tick()
        #expect(s.countdown == nil)
        clock.now = t0.addingTimeInterval(lead + 1)
        s.tick()
        #expect(o.opened.isEmpty)
    }

    @Test func recurringMeetingJoinsEachDayOnce() {
        let (s, clock, o) = make([meeting(startingIn: lead, recurrence: .daily)], now: t0)
        for day in 0..<2 {
            for sec in stride(from: 0.0, through: lead + 10, by: 5) {
                clock.now = t0.addingTimeInterval(Double(day) * 86_400 + sec)
                s.tick()
            }
        }
        #expect(o.opened.count == 2)
    }

    @Test func deletedMeetingClearsCountdown() {
        let clock = TestClock(t0)
        var list = [meeting(startingIn: lead / 2)]
        let s = AutoJoinScheduler(meetings: { list }, clock: clock, calendar: cal,
                                  opener: SpyOpener(), ledger: InMemoryJoinLedger())
        s.tick()
        #expect(s.countdown != nil)
        list = []
        s.tick()
        #expect(s.countdown == nil)
    }

    @Test func ledgerPreventsDoubleJoinAcrossSchedulerInstances() {
        let clock = TestClock(t0.addingTimeInterval(lead))
        let ledger = InMemoryJoinLedger()
        let m = meeting(startingIn: lead)
        let o1 = SpyOpener(), o2 = SpyOpener()
        AutoJoinScheduler(meetings: { [m] }, clock: clock, calendar: cal, opener: o1, ledger: ledger).tick()
        AutoJoinScheduler(meetings: { [m] }, clock: clock, calendar: cal, opener: o2, ledger: ledger).tick()
        #expect(o1.opened.count == 1 && o2.opened.isEmpty)
    }
}

// MARK: Events (used by Pre-flight)

@MainActor
private final class EventLog {
    var lines: [String] = []
    func record(_ e: AutoJoinEvent, opener: SpyOpener) {
        switch e {
        case .countdownStarted: lines.append("countdown")
        case .willJoin: lines.append("willJoin(opened=\(opener.opened.count))")
        case .cancelled: lines.append("cancelled")
        case .withdrawn: lines.append("withdrawn")
        }
    }
}

extension AutoJoinSchedulerTests {
    private func observed(_ meetings: [Meeting], now: Date) -> (AutoJoinScheduler, TestClock, SpyOpener, EventLog) {
        let (s, clock, opener) = make(meetings, now: now)
        let log = EventLog()
        s.onEvent = { [unowned log, unowned opener] in log.record($0, opener: opener) }
        return (s, clock, opener, log)
    }

    @Test func countdownStartedFiresOncePerOccurrenceThenWillJoinBeforeOpening() {
        let (s, clock, _, log) = observed([meeting(startingIn: lead)], now: t0)
        s.tick(); s.tick(); s.tick()
        #expect(log.lines == ["countdown"])
        clock.now = t0.addingTimeInterval(lead)
        s.tick(); s.tick()
        #expect(log.lines == ["countdown", "willJoin(opened=0)"])   // fired BEFORE the link opened
    }

    @Test func cancelFiresCancelledAndNeverJoins() throws {
        let (s, clock, o, log) = observed([meeting(startingIn: lead)], now: t0)
        s.tick()
        s.cancel(occurrenceID: try #require(s.countdown?.occurrenceID))
        clock.now = t0.addingTimeInterval(lead + 1)
        s.tick()
        #expect(log.lines == ["countdown", "cancelled"] && o.opened.isEmpty)
    }

    @Test func deletedMeetingDuringCountdownIsWithdrawn() {
        let clock = TestClock(t0)
        var list = [meeting(startingIn: lead / 2)]
        let s = AutoJoinScheduler(meetings: { list }, clock: clock, calendar: cal,
                                  opener: SpyOpener(), ledger: InMemoryJoinLedger())
        let log = EventLog()
        let opener = SpyOpener()
        s.onEvent = { log.record($0, opener: opener) }
        s.tick()
        list = []
        s.tick(); s.tick()
        #expect(log.lines == ["countdown", "withdrawn"])
    }

    @Test func lateWakeJoinsWithWillJoinEvenWithoutCountdown() {
        let (s, clock, o, log) = observed([meeting(startingIn: lead)], now: t0)
        clock.now = t0.addingTimeInterval(lead + 5)      // woke after the start, within grace
        s.tick()
        #expect(log.lines == ["willJoin(opened=0)"] && o.opened.count == 1)
    }

    @Test func manualJoinPreventsASecondAutoJoin() throws {
        let (s, clock, o, log) = observed([meeting(startingIn: lead)], now: t0)
        s.tick()
        let id = try #require(s.countdown?.occurrenceID)
        s.markJoinedManually(occurrenceID: id)           // user pressed Join during the countdown
        #expect(s.countdown == nil)
        clock.now = t0.addingTimeInterval(lead + 1)
        s.tick()
        #expect(o.opened.isEmpty)                        // the manual join is the controller's; auto-join stays out
        #expect(log.lines == ["countdown"])
    }
}

struct RecoveryMessageTests {
    @Test func messages() {
        #expect(RecoveryReport().userMessage == "Nothing to restore.")
        #expect(RecoveryReport(restored: ["Mic"]).userMessage.contains("restored"))
        #expect(RecoveryReport(deferred: ["Jabra"]).userMessage.contains("Jabra"))
    }
}

// MARK: Configurable timings (Settings) and the mid-countdown rule

private final class TimingsBox: @unchecked Sendable {
    var value: AutoJoinTimings
    init(_ v: AutoJoinTimings) { value = v }
}

extension AutoJoinSchedulerTests {
    private func configurable(
        _ meetings: [Meeting], now: Date, timings: TimingsBox
    ) -> (AutoJoinScheduler, TestClock, SpyOpener, EventLog) {
        let clock = TestClock(now)
        let opener = SpyOpener()
        let s = AutoJoinScheduler(
            meetings: { meetings }, clock: clock, calendar: cal, opener: opener, ledger: InMemoryJoinLedger(),
            timings: { timings.value })
        let log = EventLog()
        s.onEvent = { [log, opener] in log.record($0, opener: opener) }   // strong: tests may discard their copies
        return (s, clock, opener, log)
    }

    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    @Test(arguments: AutoJoinConfig.countdownOptions)
    func theCountdownStartsExactlyTheChosenNumberOfSecondsBeforeTheStart(lead: Int) {
        let box = TimingsBox(AutoJoinTimings(countdownLead: TimeInterval(lead), lateGrace: 60))
        let (s, clock, _, _) = configurable([meeting(startingIn: 100)], now: at(100 - Double(lead) - 2), timings: box)
        s.tick()
        #expect(s.countdown == nil)                                            // 2 s before the window
        clock.now = at(100 - Double(lead))
        s.tick()
        #expect(s.countdown != nil)                                            // exactly at the window
    }

    @Test(arguments: AutoJoinConfig.graceOptions)
    func aLateWakeJoinsWithinTheChosenGraceAndNotAfter(grace: Int) {
        let box = TimingsBox(AutoJoinTimings(countdownLead: 15, lateGrace: TimeInterval(grace)))
        let (s, clock, opener, _) = configurable([meeting(startingIn: 100)], now: at(0), timings: box)
        clock.now = at(100 + Double(grace) + 1)                                // woke just beyond the grace
        s.tick()
        #expect(opener.opened.isEmpty)
        let (s2, clock2, opener2, _) = configurable([meeting(startingIn: 100)], now: at(0), timings: box)
        clock2.now = at(100 + Double(grace) - 1)                               // woke just inside it
        s2.tick()
        #expect(opener2.opened.count == 1)
    }

    @Test func aShorterCountdownChosenMidCountdownDoesNotWithdrawOrChangeTheActiveOne() {
        let box = TimingsBox(AutoJoinTimings(countdownLead: 15, lateGrace: 60))
        let (s, clock, opener, log) = configurable([meeting(startingIn: 100)], now: at(86), timings: box)
        s.tick()
        #expect(s.countdown != nil)                                            // counting down (14 s left)
        box.value = AutoJoinTimings(countdownLead: 10, lateGrace: 60)          // the user picks 10 s in Settings
        clock.now = at(88)                                                     // 12 s left: outside the NEW lead
        s.tick()
        #expect(s.countdown != nil)                                            // still counting down
        #expect(log.lines == ["countdown"])                                    // and never withdrawn (that would release pre-flight)
        clock.now = at(100)
        s.tick()
        #expect(opener.opened.count == 1)                                      // still joins at the start
    }

    @Test func aLongerCountdownChosenMidCountdownDoesNotRestartIt() {
        let box = TimingsBox(AutoJoinTimings(countdownLead: 15, lateGrace: 60))
        let (s, clock, _, log) = configurable([meeting(startingIn: 100)], now: at(86), timings: box)
        s.tick()
        box.value = AutoJoinTimings(countdownLead: 30, lateGrace: 60)
        clock.now = at(90)
        s.tick(); s.tick()
        #expect(log.lines == ["countdown"])                                    // announced once, not again
    }

    @Test func aShorterGraceChosenMidCountdownDoesNotDropTheActiveMeeting() {
        let box = TimingsBox(AutoJoinTimings(countdownLead: 15, lateGrace: 60))
        let (s, clock, opener, _) = configurable([meeting(startingIn: 100)], now: at(90), timings: box)
        s.tick()                                                               // countdown active with grace 60
        box.value = AutoJoinTimings(countdownLead: 15, lateGrace: 30)          // grace lowered to 30 mid-countdown
        clock.now = at(100 + 45)                                               // woke 45 s late: beyond 30, inside the frozen 60
        s.tick()
        #expect(opener.opened.count == 1)                                      // the active meeting keeps its grace
    }

    @Test func newSettingsApplyToTheNextMeetingThatEntersItsCountdown() {
        let box = TimingsBox(AutoJoinTimings(countdownLead: 15, lateGrace: 60))
        let a = meeting(startingIn: 100), b = meeting(startingIn: 600)
        let (s, clock, _, _) = configurable([a, b], now: at(90), timings: box)
        s.tick()                                                               // A is counting down with lead 15
        box.value = AutoJoinTimings(countdownLead: 30, lateGrace: 60)          // changed while A is active
        clock.now = at(100)
        s.tick()                                                               // A joins
        clock.now = at(600 - 35)
        s.tick()
        #expect(s.countdown == nil)                                            // B: 35 s before, outside 30
        clock.now = at(600 - 28)
        s.tick()
        #expect(s.countdown != nil)                                            // B uses the NEW 30 s lead
    }

    @Test func aChangeMadeBeforeAMeetingEntersItsCountdownAppliesToIt() {
        let box = TimingsBox(AutoJoinTimings(countdownLead: 15, lateGrace: 60))
        let (s, clock, _, _) = configurable([meeting(startingIn: 100)], now: at(50), timings: box)
        s.tick()
        #expect(s.countdown == nil)
        box.value = AutoJoinTimings(countdownLead: 30, lateGrace: 60)          // not counting down yet: free to change
        clock.now = at(75)                                                     // 25 s before
        s.tick()
        #expect(s.countdown != nil)
    }
}
