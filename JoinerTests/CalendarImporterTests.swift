import Foundation
import Testing
@testable import Joiner

extension RecordingLogger: CalendarLogging {}

@MainActor
struct CalendarImporterTests {
    private typealias F = CalendarFixtures

    private final class OwnStore: MeetingStore, @unchecked Sendable {
        var meetings: [Meeting]; var saves = 0
        init(_ meetings: [Meeting]) { self.meetings = meetings }
        func load() throws -> [Meeting] { meetings }
        func save(_ meetings: [Meeting], allowEmpty: Bool) throws { self.meetings = meetings; saves += 1 }
    }
    private final class OverridesInMemory: CalendarOverrideStore, @unchecked Sendable {
        var saved = CalendarOverrides(); var saves = 0
        func load() throws -> CalendarOverrides { saved }
        func save(_ overrides: CalendarOverrides) throws { saved = overrides; saves += 1 }
    }

    @MainActor private final class Rig {
        let reader: FakeCalendarReader, settings: AppSettings, vm: MeetingsViewModel, importer: CalendarImporter
        let own = OwnStore([Meeting(title: "mine", start: CalendarFixtures.hours(40))])
        let overrides = OverridesInMemory(), clock = FakeClock(CalendarFixtures.now), logger = RecordingLogger()

        init(_ events: [CalendarEvent] = [], permission: CalendarPermission = .granted, chosen: [String] = ["work"], settleDelay: Duration = .zero) {
            settings = AppSettings(defaults: .temporary())
            for id in chosen { settings.setImported(true, calendarID: id) }
            reader = FakeCalendarReader(
                permission: permission,
                calendars: [CalendarInfo(id: "work", title: "Work", account: "Office"), CalendarInfo(id: "home", title: "Secret Home", account: "iCloud")],
                events: events)
            vm = MeetingsViewModel(store: own, clock: clock, calendar: Calendar(identifier: .gregorian))
            importer = CalendarImporter(reader: reader, settings: settings, changes: ImportedEventChanges(store: overrides),
                                        viewModel: vm, logger: logger, settleDelay: settleDelay)
        }

        var titles: [String] { vm.imported.map(\.meeting.title) }
        func occurrence(_ index: Int) -> Occurrence {
            let m = vm.imported[index].meeting
            return Occurrence(meetingID: m.id, start: m.start, end: m.start.addingTimeInterval(1800))
        }
        func edit(_ index: Int, scope: ChangeScope? = nil, _ change: (inout ImportedEventDraft) -> Void) {
            var draft = ImportedEventDraft(vm.imported[index], preflightDefault: settings.preflightDefault)
            if let scope { draft.scope = scope }
            change(&draft)
            importer.save(draft, for: occurrence(index))
        }
    }

    // MARK: Permission

    @Test func nothingIsAskedOrReadUntilTheUserActs() async {
        let r = Rig([F.event("a")], permission: .notDetermined, chosen: [])
        await r.importer.refresh()
        #expect(r.importer.permission == .notDetermined && r.reader.requestCount == 0 && r.reader.eventReads.isEmpty)
        await r.importer.requestAccess()
        #expect(r.reader.requestCount == 1 && r.importer.permission == .granted && r.importer.calendars.count == 2)
        #expect(r.reader.eventReads.isEmpty && r.vm.imported.isEmpty)           // allowed, but no calendar chosen yet
    }

    @Test(arguments: [CalendarPermission.denied, .restricted, .addOnly, .notDetermined])
    func withoutFullAccessNothingIsImported(_ permission: CalendarPermission) async {
        let r = Rig([F.event("a")], permission: permission)
        await r.importer.refresh()
        #expect(r.importer.permission == permission && r.importer.calendars.isEmpty && r.vm.imported.isEmpty)
        #expect(r.reader.eventReads.isEmpty && r.vm.allMeetings.map(\.title) == ["mine"])
    }

    @Test func losingAccessRemovesImportedEventsAndGettingItBackRestoresTheUsersChanges() async {
        let r = Rig([F.event("a", location: F.meet)])
        await r.importer.refresh()
        r.edit(0) { $0.autoJoin = true }
        r.reader.set(permission: .denied)
        await r.importer.refresh()
        #expect(r.vm.imported.isEmpty && r.own.meetings.count == 1 && r.own.saves == 0)
        r.reader.set(permission: .granted)
        await r.importer.refresh()
        #expect(r.vm.imported.first?.meeting.autoJoin == true)
    }

    // MARK: Choosing calendars

    @Test func onlyTheChosenCalendarsAreReadAndUncheckingRemovesTheirEvents() async {
        let r = Rig([F.event("a"), F.event("b", in: "home")])
        await r.importer.refresh()
        #expect(r.titles == ["title of a"] && r.reader.eventReads == [["work"]])
        r.settings.setImported(true, calendarID: "home")
        await r.importer.refresh()
        #expect(Set(r.titles) == ["title of a", "title of b"])
        r.settings.setImported(false, calendarID: "home"); r.settings.setImported(false, calendarID: "work")
        await r.importer.refresh()
        #expect(r.vm.imported.isEmpty && r.vm.meetings.count == 1)
    }

    @Test func aChoiceMadeDuringAReadIsNotOverwrittenByItsResult() async {
        let r = Rig([F.event("a"), F.event("b", in: "home")])
        r.reader.duringRead = { [settings = r.settings, reader = r.reader] in
            reader.duringRead = nil
            settings.setImported(false, calendarID: "work"); settings.setImported(true, calendarID: "home")
        }
        await r.importer.refresh()
        #expect(r.titles == ["title of b"])
    }

    // MARK: Re-imports

    @Test func eventsAreUpdatedInPlaceMovedAndRemovedWithTheCalendar() async {
        let r = Rig([F.event("a", at: F.hours(2)), F.event("b", at: F.hours(3))])
        await r.importer.refresh()
        let id = r.vm.imported[0].meeting.id
        r.reader.set(events: [F.event("a", title: "renamed", at: F.hours(5), minutes: 60, location: F.zoom)])
        await r.importer.refresh()
        #expect(r.vm.imported.count == 1)
        let m = r.vm.imported[0].meeting
        #expect(m.id == id && m.title == "renamed" && m.start == F.hours(5) && m.durationMinutes == 60 && m.service == .zoom)
        r.reader.set(events: [])
        await r.importer.refresh()
        #expect(r.vm.allMeetings.map(\.title) == ["mine"] && r.own.saves == 0)
    }

    @Test func theUsersChangesSurviveReimportsMovesAndATemporaryDisappearance() async {
        let r = Rig([F.event("a", location: F.meet)])
        await r.importer.refresh()
        r.edit(0) { $0.importance = .high; $0.autoJoin = true }
        for events in [[F.event("a", location: F.meet)], [F.event("a", at: F.hours(9), location: F.zoom)], [], [F.event("a", location: F.meet)]] {
            r.reader.set(events: events)
            await r.importer.refresh()
            for m in r.vm.imported.map(\.meeting) { #expect(m.importance == .high && m.autoJoin && m.preflight) }
            #expect(r.vm.imported.count == events.count)
        }
        #expect(r.overrides.saved.events.count == 1)
    }

    @Test func aSeriesChangeReachesNextWeeksOccurrenceAndAnEventChangeDoesNot() async {
        func weekly(_ weeks: Range<Int>) -> [CalendarEvent] {
            weeks.map { F.hours(2 + Double($0) * 168) }.map { F.event("sync", at: $0, occurrence: $0, location: F.zoom) }
        }
        let r = Rig(weekly(0..<2))
        await r.importer.refresh()
        r.edit(0) { $0.autoJoin = true }                                         // default scope: the whole series
        r.edit(0, scope: .event) { $0.importance = .low }
        #expect(r.vm.imported.map(\.meeting.autoJoin) == [true, true] && r.vm.imported.map(\.hasOwnChanges) == [true, false])
        r.clock.advance(7 * 24 * 3600)
        r.reader.set(events: weekly(1..<3))
        await r.importer.refresh()
        #expect(r.vm.imported.map(\.meeting.autoJoin) == [true, true])           // week 3 was never edited
        #expect(r.vm.imported.map(\.meeting.importance) == [.medium, .medium])
    }

    @Test func anUnchangedRefreshWritesAndAnnouncesNothing() async {
        let r = Rig([F.event("a")])
        await r.importer.refresh()
        var announcements = 0
        r.vm.onMeetingsChanged = { announcements += 1 }
        let lines = r.logger.all.count
        await r.importer.refresh()
        #expect(announcements == 0 && r.overrides.saves == 0 && r.logger.all.count == lines)
    }

    // MARK: Changes announced by the calendar

    @Test func aBurstOfChangesLeadsToOneRead() async {
        let r = Rig([F.event("a")], settleDelay: .milliseconds(300))
        r.importer.start()
        await wait { r.titles == ["title of a"] }
        let reads = r.reader.eventReads.count
        r.reader.set(events: [F.event("a"), F.event("b", at: F.hours(3))])
        for _ in 0..<10 { r.reader.announceChange() }
        await wait { r.vm.imported.count == 2 }
        try? await Task.sleep(for: .milliseconds(500))
        #expect(r.vm.imported.count == 2 && r.reader.eventReads.count == reads + 1)
    }

    private func wait(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    // MARK: Auto-join

    private final class Opener: LinkOpening { var opened: [String] = []; func open(_ url: URL) { opened.append(url.absoluteString) } }

    @Test func importedEventsAreJoinedOnlyAfterTheUserTurnsAutoJoinOn() async {
        let r = Rig([F.event("a", at: F.hours(1), location: F.meet), F.event("b", at: F.hours(2), location: F.zoom)])
        await r.importer.refresh()
        r.edit(1) { $0.autoJoin = true }
        let opener = Opener()
        let scheduler = AutoJoinScheduler(meetings: { r.vm.allMeetings }, clock: r.clock, calendar: .current, opener: opener, ledger: InMemoryJoinLedger())
        for start in [F.hours(1), F.hours(2)] { r.clock.set(start); scheduler.tick(); scheduler.tick() }
        #expect(opener.opened == [F.zoom])
    }

    // MARK: Privacy

    @Test func logsHoldCountsButNoTitlesCalendarNamesOrLinks() async {
        var declined = F.event("c", title: "Secret dinner"); declined.isDeclined = true
        let r = Rig([F.event("a", title: "Secret plan", location: F.meet), F.event("b", in: "home", title: "Secret visit"), declined], chosen: ["work", "home"])
        await r.importer.refresh()
        #expect(r.logger.contains("events=2 joinable=1") && r.logger.contains("declined=1"))
        #expect(!r.logger.contains("Secret") && !r.logger.contains("http") && !r.logger.contains("Work"))
        #expect(DiagnosticsReport.categories.contains("calendar"))
    }
}
