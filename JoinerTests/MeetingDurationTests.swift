import Foundation
import Testing
@testable import Joiner

// MARK: Shared helpers

private func utc() -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private func at(_ cal: Calendar, _ d: Int, _ h: Int, _ m: Int, _ s: Int = 0, month: Int = 3) -> Date {
    cal.date(from: DateComponents(year: 2026, month: month, day: d, hour: h, minute: m, second: s))!
}

// MARK: The editor's draft: duration, validation, "Ends at"

struct MeetingDraftDurationTests {
    private func draft(start: Date, minutes: Int = 30) -> MeetingDraft {
        var d = MeetingDraft(newMeetingAt: start)
        d.calendar = utc()
        d.title = "x"
        d.setDuration(minutes)
        return d
    }

    @Test func presetsAndAnyWholeNumberOfMinutesAreAccepted() {
        for minutes in MeetingLimits.durationPresets + [1, 7, 23, 50, 61, 719, 720] {
            var d = draft(start: at(utc(), 10, 10, 7))
            d.setDuration(minutes)
            #expect(d.durationError == nil && d.durationMinutes == minutes && d.isValid, "\(minutes)")
        }
    }

    @Test(arguments: [
        ("0", "Duration must be at least 1 minute."),
        ("-5", "Duration must be at least 1 minute."),
        ("721", "Duration can be at most 720 minutes (12 hours)."),
        ("100000", "Duration can be at most 720 minutes (12 hours)."),
        ("", "Enter the duration in whole minutes (1–720)."),
        ("   ", "Enter the duration in whole minutes (1–720)."),
        ("abc", "Duration must be a whole number of minutes (1–720)."),
        ("12.5", "Duration must be a whole number of minutes (1–720)."),
        ("1h", "Duration must be a whole number of minutes (1–720)."),
    ])
    func invalidTextShowsAClearErrorAndBlocksSaving(text: String, message: String) {
        var d = draft(start: at(utc(), 10, 10, 7))
        d.durationText = text
        #expect(d.durationError == message)
        #expect(!d.isValid)
    }

    @Test func surroundingWhitespaceIsFine() {
        var d = draft(start: at(utc(), 10, 10, 7))
        d.durationText = "  45 "
        #expect(d.durationError == nil && d.durationMinutes == 45)
    }

    @Test func aTypedValueIsNeverSilentlyClamped() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 30)
        d.durationText = "900"
        #expect(d.durationText == "900")                       // the field keeps what was typed
        #expect(d.durationError != nil)
        #expect(d.durationMinutes == 30)                       // the picker/end keep the last VALID value, not 720
        #expect(!d.isValid)
    }

    @Test func theStepperMovesByFiveFromAnyValue() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 23)
        d.stepDuration(by: MeetingLimits.durationStep)
        #expect(d.durationMinutes == 28)
        d.stepDuration(by: MeetingLimits.durationStep)
        #expect(d.durationMinutes == 33)
        d.stepDuration(by: -MeetingLimits.durationStep)
        #expect(d.durationMinutes == 28 && d.durationText == "28")
    }

    @Test func theStepperStopsAtTheLimitsInsteadOfWrapping() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 718)
        #expect(!d.canIncrementDuration)
        d.stepDuration(by: 5)
        #expect(d.durationMinutes == 718)
        d.setDuration(3)
        #expect(!d.canDecrementDuration)
        d.stepDuration(by: -5)
        #expect(d.durationMinutes == 3)
        d.setDuration(720)
        #expect(!d.canIncrementDuration && d.canDecrementDuration)
    }

    @Test func theStepperStartsFromTheLastValidValueWhileTheFieldIsInvalid() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 40)
        d.durationText = "abc"
        d.stepDuration(by: 5)
        #expect(d.durationText == "45" && d.durationError == nil)
    }

    // "Ends at" and duration stay in sync

    @Test func endsAtFollowsTheDuration() {
        let d = draft(start: at(utc(), 10, 10, 7), minutes: 23)
        #expect(d.end == at(utc(), 10, 10, 30))
        #expect(!d.endsOnNextDay)
    }

    @Test func changingEndsAtUpdatesTheDuration() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 23)
        d.setEnd(timeOf: at(utc(), 10, 11, 0))
        #expect(d.durationMinutes == 53 && d.durationText == "53")
        d.setEnd(timeOf: at(utc(), 10, 10, 8))
        #expect(d.durationMinutes == 1)
    }

    @Test func theDateOfThePickedEndTimeDoesNotMatterOnlyHourAndMinute() {
        var d = draft(start: at(utc(), 10, 10, 7))
        d.setEnd(timeOf: at(utc(), 25, 10, 37, 42))             // another day, with seconds
        #expect(d.durationMinutes == 30)
    }

    @Test func changingTheStartMovesTheEndAndKeepsTheDuration() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 23)
        d.start = at(utc(), 10, 14, 52)
        #expect(d.durationMinutes == 23 && d.end == at(utc(), 10, 15, 15))
    }

    @Test func anEndTimeBeforeTheStartMeansTheNextDay() {
        var d = draft(start: at(utc(), 10, 23, 30))
        d.setEnd(timeOf: at(utc(), 10, 0, 15))
        #expect(d.durationMinutes == 45 && d.endsOnNextDay)       // a meeting across midnight is allowed
        #expect(d.end == at(utc(), 11, 0, 15))
    }

    @Test func anEndTimeTooFarAwayIsAnErrorNotAClamp() {
        var d = draft(start: at(utc(), 10, 9, 0))
        d.setEnd(timeOf: at(utc(), 10, 8, 59))                    // 23 h 59 min later
        #expect(d.durationText == "1439" && d.durationError != nil && !d.isValid)
    }

    @Test func anEndTimeEqualToTheStartIsReportedAsZeroMinutes() {
        var d = draft(start: at(utc(), 10, 9, 0))
        d.setEnd(timeOf: at(utc(), 10, 9, 0))
        #expect(d.durationText == "0" && d.durationError == "Duration must be at least 1 minute.")
    }

    @Test func theEndKeepsTheLastValidDurationWhileTheFieldIsBeingEdited() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 23)
        d.durationText = "2"                                      // a half-typed "25"
        #expect(d.end == at(utc(), 10, 10, 9))
        d.durationText = ""
        #expect(d.end == at(utc(), 10, 10, 9) && d.durationError != nil)   // last valid (2), nothing jumps
    }

    // MARK: Start minutes

    @Test func aNewMeetingKeepsAnyStartMinuteAndDropsStraySeconds() {
        let start = at(Calendar.current, 10, 10, 7, 42)
        let d = MeetingDraft(newMeetingAt: start)
        let c = Calendar.current.dateComponents([.minute, .second], from: d.start)
        #expect(c.minute == 7 && c.second == 0)
    }

    @Test func theSavedMeetingUsesTheRealDurationAndStartMinute() {
        var d = draft(start: at(utc(), 10, 10, 7), minutes: 23)
        d.title = "Odd one"
        let m = d.makeMeeting()
        #expect(m.durationMinutes == 23)
        #expect(Calendar(identifier: .gregorian).component(.minute, from: m.start) == 7)
    }

    // MARK: Existing data

    @Test func existingMeetingsWithOddOrOldDurationsOpenAndSaveUnchanged() {
        for minutes in [7, 15, 23, 45, 50, 120] {
            let m = Meeting(title: "old", start: Date(timeIntervalSince1970: 1_700_000_000), durationMinutes: minutes)
            let d = MeetingDraft(m)
            #expect(d.durationMinutes == minutes && d.durationError == nil, "\(minutes)")
            #expect(d.makeMeeting() == m, "\(minutes)")
        }
    }

    @Test func aStoredDurationOutsideTheLimitsIsFlaggedNotRewritten() {
        let m = Meeting(title: "legacy", start: Date(timeIntervalSince1970: 1_700_000_000), durationMinutes: 900)
        let d = MeetingDraft(m)
        #expect(d.durationText == "900" && d.durationError != nil && !d.isValid)
        #expect(m.durationMinutes == 900)                          // the model and its file are untouched
    }

    @Test func oldJSONFilesWithAnyDurationLoadUnchanged() throws {
        let json = """
        [{"id":"11111111-1111-1111-1111-111111111111","title":"a","start":"2026-03-10T10:07:00Z","durationMinutes":7,
          "importance":"low","autoJoin":false,"recurrence":{"none":{}},"skippedDates":[]},
         {"id":"22222222-2222-2222-2222-222222222222","title":"b","start":"2026-03-10T11:00:00Z","durationMinutes":50,
          "importance":"low","autoJoin":false,"recurrence":{"none":{}},"skippedDates":[]},
         {"id":"33333333-3333-3333-3333-333333333333","title":"c","start":"2026-03-10T12:00:00Z","durationMinutes":900,
          "importance":"low","autoJoin":false,"recurrence":{"none":{}},"skippedDates":[]}]
        """
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let meetings = try dec.decode([Meeting].self, from: Data(json.utf8))
        #expect(meetings.map(\.durationMinutes) == [7, 50, 900])    // no validation or clamping on load
    }
}

// MARK: Nothing downstream assumes 15-minute steps

struct OddDurationBehaviourTests {
    // Recurrence expansion

    @Test func occurrenceEndIsExactlyStartPlusTheRealDurationForAnyStartMinute() {
        let cal = utc()
        for minutes in [1, 7, 23, 50, 61, 719, 720] {
            for startMinute in [0, 1, 7, 14, 29, 59] {
                let m = Meeting(title: "x", start: at(cal, 10, 9, startMinute), durationMinutes: minutes)
                let o = RecurrenceExpander.occurrences(of: m, in: at(cal, 10, 0, 0)..<at(cal, 12, 0, 0), calendar: cal)
                #expect(o.count == 1 && o[0].end.timeIntervalSince(o[0].start) == Double(minutes * 60), "\(minutes)@\(startMinute)")
            }
        }
    }

    @Test func recurringOddMeetingKeepsItsWallClockMinuteAndLengthAcrossDST() {
        var ny = Calendar(identifier: .gregorian)
        ny.timeZone = TimeZone(identifier: "America/New_York")!                // DST starts 2026-03-08
        let m = Meeting(title: "x", start: at(ny, 7, 10, 7), durationMinutes: 23, recurrence: .daily)
        let occ = RecurrenceExpander.occurrences(of: m, in: at(ny, 7, 0, 0)..<at(ny, 10, 0, 0), calendar: ny)
        #expect(occ.count == 3)
        for o in occ {
            let c = ny.dateComponents([.hour, .minute], from: o.start)
            #expect(c.hour == 10 && c.minute == 7)
            #expect(o.end.timeIntervalSince(o.start) == 23 * 60)
        }
    }

    @Test func aMeetingAcrossMidnightIsInBothDaysRanges() {
        let cal = utc()
        let m = Meeting(title: "late", start: at(cal, 10, 23, 37), durationMinutes: 50)    // ends 00:27
        let day1 = RecurrenceExpander.occurrences(of: m, in: at(cal, 10, 0, 0)..<at(cal, 11, 0, 0), calendar: cal)
        let day2 = RecurrenceExpander.occurrences(of: m, in: at(cal, 11, 0, 0)..<at(cal, 12, 0, 0), calendar: cal)
        #expect(day1.count == 1 && day2.count == 1 && day1[0] == day2[0])
        #expect(day1[0].end == at(cal, 11, 0, 27))
    }

    // Reminders

    @Test func remindersUseTheRealStartMinuteNotAGrid() {
        let cal = utc()
        let now = at(cal, 10, 8, 0)
        let high = Meeting(title: "x", start: at(cal, 10, 10, 7), durationMinutes: 23, importance: .high)
        #expect(ReminderPlanner.plan(meetings: [high], now: now, calendar: cal).map(\.fireDate)
                == [at(cal, 10, 9, 57), at(cal, 10, 10, 7)])
        let medium = Meeting(title: "x", start: at(cal, 10, 10, 7), durationMinutes: 23, importance: .medium)
        #expect(ReminderPlanner.plan(meetings: [medium], now: now, calendar: cal).map(\.fireDate) == [at(cal, 10, 10, 2)])
        let recurring = Meeting(title: "x", start: at(cal, 10, 10, 7), durationMinutes: 50, importance: .high, recurrence: .daily)
        let plan = ReminderPlanner.plan(meetings: [recurring], now: now, calendar: cal)
        #expect(plan.prefix(4).map(\.fireDate) == [at(cal, 10, 9, 57), at(cal, 10, 10, 7), at(cal, 11, 9, 57), at(cal, 11, 10, 7)])
    }

    // Auto-join

    @MainActor
    @Test func autoJoinFiresAtTheExactOddMinuteAndOnlyOnce() {
        final class Clk: Clock, @unchecked Sendable { var now: Date; init(_ d: Date) { now = d } }
        @MainActor final class Spy: LinkOpening { var opened: [URL] = []; func open(_ u: URL) { opened.append(u) } }
        let cal = utc()
        let link = URL(string: "https://meet.google.com/odd")!
        let m = Meeting(title: "x", start: at(cal, 10, 10, 7), durationMinutes: 23, link: link, autoJoin: true)
        let clock = Clk(at(cal, 10, 10, 6, 30))
        let spy = Spy()
        let s = AutoJoinScheduler(meetings: { [m] }, clock: clock, calendar: cal, opener: spy, ledger: InMemoryJoinLedger())
        s.tick()
        #expect(s.countdown == nil)                                                 // 30 s before: no countdown yet
        clock.now = at(cal, 10, 10, 6, 46)                                          // 14 s before: countdown
        s.tick()
        #expect(s.countdown?.startsAt == at(cal, 10, 10, 7) && spy.opened.isEmpty)
        clock.now = at(cal, 10, 10, 6, 59)
        s.tick()
        #expect(spy.opened.isEmpty)
        clock.now = at(cal, 10, 10, 7, 0)                                           // exactly 10:07:00
        s.tick(); s.tick()
        #expect(spy.opened == [link])
    }

    // Pre-flight "end + 5 minutes"

    @MainActor
    @Test func preflightReleasesFiveMinutesAfterTheRealEndOfAnOddMeeting() {
        let cal = utc()
        let audio = FakeAudioInput([FakeAudioInput.device("mic", name: "Mic")])
        let store = InMemoryStateStore()
        let clock = FakeClock(at(cal, 10, 10, 6, 50))
        let rig = SessionRig(audio: audio, camera: FakeCamera(.off), store: store, clock: clock, logger: RecordingLogger())
        let m = Meeting(title: "Odd", start: at(cal, 10, 10, 7), durationMinutes: 23, preflight: true)
        let occurrence = RecurrenceExpander.occurrences(of: m, in: at(cal, 10, 0, 0)..<at(cal, 11, 0, 0), calendar: cal)[0]
        #expect(occurrence.end == at(cal, 10, 10, 30))

        rig.session.begin(title: m.title, meetingEnd: occurrence.end)               // what AppController does
        #expect(store.stored.first?.endsAt == at(cal, 10, 10, 35))                  // 10:07 + 23 min + 5 min

        clock.set(at(cal, 10, 10, 34, 59))
        rig.restorer.checkDeadlines()
        #expect(audio.mutedValue("mic") == true)                                    // not before 10:35:00
        clock.set(at(cal, 10, 10, 35, 0))
        rig.restorer.checkDeadlines()
        #expect(audio.mutedValue("mic") == false && store.stored.isEmpty)
    }
}
