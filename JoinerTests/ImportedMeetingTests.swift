import Foundation
import Testing
@testable import Joiner

@MainActor
struct ImportedMeetingTests {
    private typealias F = CalendarFixtures

    private func imported(_ event: CalendarEvent, _ overrides: CalendarOverrides = .init(), preflight: PreflightDefault = .followAutoJoin) -> ImportedMeeting {
        ImportedMeeting(CalendarEventSelection([event], window: F.window).items[0], overrides: overrides, preflightDefault: preflight)
    }

    // MARK: Defaults

    @Test func anImportedEventStartsAtMediumWithAutoJoinOff() {
        let m = imported(F.event("a", title: " Planning ", minutes: 45, location: F.meet)).meeting
        #expect(m.title == "Planning" && m.importance == .medium && !m.autoJoin && !m.preflight)
        #expect(m.durationMinutes == 45 && m.recurrence == .none && m.service == .meet)
        #expect(imported(F.event("b", title: "  ")).meeting.title == "(No title)")
    }

    @Test func withoutALinkAutoJoinStaysOffEvenIfTheSeriesHasItOn() {
        var o = CalendarOverrides()
        let event = F.event("s", occurrence: F.hours(2))
        o.apply(EventChange(autoJoin: true), to: CalendarEventKey(externalID: "s", occurrenceDate: F.hours(2)), start: F.hours(2), scope: .series)
        #expect(!imported(event, o).meeting.autoJoin)
        var linked = event; linked.notes = F.zoom
        #expect(imported(linked, o).meeting.autoJoin)
    }

    @Test func preflightFollowsTheDefaultFromSettingsUntilChanged() {
        #expect(imported(F.event("a"), preflight: .alwaysOn).meeting.preflight)
        var o = CalendarOverrides()
        o.apply(EventChange(preflight: false), to: CalendarEventKey(externalID: "a", occurrenceDate: nil), start: F.hours(2), scope: .event)
        #expect(!imported(F.event("a"), o, preflight: .alwaysOn).meeting.preflight)
    }

    // MARK: Editing

    @Test func theDefaultScopeIsTheWholeSeriesAndASingleEventHasNone() {
        #expect(ImportedEventDraft(imported(F.event("s", occurrence: F.hours(2))), preflightDefault: .followAutoJoin).scope == .series)
        #expect(ImportedEventDraft(imported(F.event("a")), preflightDefault: .followAutoJoin).scope == .event)
    }

    @Test func aDraftReportsOnlyWhatWasChanged() {
        var d = ImportedEventDraft(imported(F.event("a", location: F.meet)), preflightDefault: .followAutoJoin)
        #expect(d.change.isEmpty)
        d.autoJoin = true
        #expect(d.preflight)                                                    // shown as following Auto-join ...
        #expect(d.change == EventChange(autoJoin: true))                        // ... but not stored as a choice
        d.setPreflight(false)
        #expect(d.change == EventChange(autoJoin: true, preflight: false))      // now it is one
        d.autoJoin = false
        d.importance = .high
        #expect(d.change == EventChange(importance: .high, preflight: false))
    }

    // MARK: Next to the user's own meetings

    private final class CountingStore: MeetingStore, @unchecked Sendable {
        var meetings: [Meeting]; var saves = 0
        init(_ meetings: [Meeting]) { self.meetings = meetings }
        func load() throws -> [Meeting] { meetings }
        func save(_ meetings: [Meeting], allowEmpty: Bool) throws { self.meetings = meetings; saves += 1 }
    }

    @Test func importingNeverWritesOrChangesTheUsersOwnMeetings() {
        let own = Meeting(title: "mine", start: F.hours(3))
        let store = CountingStore([own])
        let vm = MeetingsViewModel(store: store, clock: FakeClock(F.now))
        var changes = 0
        vm.onMeetingsChanged = { changes += 1 }
        let event = imported(F.event("a", location: F.meet))
        vm.setImported([event])
        #expect(vm.occurrences(in: F.window).compactMap { vm.meeting(for: $0)?.title } == ["title of a", "mine"])
        vm.setImported([event])                                                 // the same again: nothing to reschedule
        #expect(changes == 1)
        var edited = event.meeting; edited.title = "hijack"
        vm.update(edited); vm.delete(id: edited.id); vm.skip(vm.occurrences(in: F.window)[0])
        #expect(store.saves == 0 && vm.meetings == [own] && vm.imported == [event])
        vm.setImported([])
        #expect(vm.allMeetings == [own] && store.saves == 0)
    }

    @Test func remindersLeaveOutImportedEventsWithoutALinkUnlessWanted() {
        let vm = MeetingsViewModel(store: CountingStore([Meeting(title: "own without link", start: F.hours(3))]), clock: FakeClock(F.now))
        vm.setImported([imported(F.event("linked", location: F.meet)), imported(F.event("plain"))])
        func reminded(_ flag: Bool) -> Set<String> {
            Set(ReminderPlanner.plan(meetings: vm.meetingsForReminders(remindWithoutLink: flag), now: F.now, calendar: .current).map(\.title))
        }
        #expect(reminded(false) == ["own without link", "title of linked"])
        #expect(reminded(true) == ["own without link", "title of linked", "title of plain"])
    }
}
