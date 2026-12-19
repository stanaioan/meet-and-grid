import Foundation
import Testing
@testable import Joiner

@MainActor
struct CalendarsModelTests {
    private final class NoMeetings: MeetingStore { func load() throws -> [Meeting] { [] }; func save(_: [Meeting], allowEmpty: Bool) throws {} }
    private struct NoOverrides: CalendarOverrideStore { func load() throws -> CalendarOverrides { .init() }; func save(_: CalendarOverrides) throws {} }

    private func make(_ permission: CalendarPermission, answer: CalendarPermission = .granted, calendars: Int = 2) -> (CalendarsModel, FakeCalendarReader, AppSettings) {
        let settings = AppSettings(defaults: .temporary())
        let reader = FakeCalendarReader(permission: permission, answer: answer,
                                        calendars: (0..<calendars).map { CalendarInfo(id: "c\($0)", title: "Calendar \($0)", account: "A") })
        let importer = CalendarImporter(reader: reader, settings: settings, changes: ImportedEventChanges(store: NoOverrides()),
                                        viewModel: MeetingsViewModel(store: NoMeetings(), clock: FakeClock(CalendarFixtures.now)), logger: RecordingLogger())
        return (CalendarsModel(importer: importer, settings: settings), reader, settings)
    }

    @Test(arguments: [
        (CalendarPermission.notDetermined, "no read-only choice", true, false), (.granted, "until you choose", false, false),
        (.addOnly, "only add events", false, true), (.denied, "Not allowed", false, true), (.restricted, "blocked", false, true),
    ])
    func everyStateHasItsTextAndButtons(_ permission: CalendarPermission, _ text: String, _ allow: Bool, _ open: Bool) async {
        let (m, reader, _) = make(permission)
        #expect(m.statusKey == "checking" && !m.showsAllow && !m.showsOpenSystemSettings)
        await m.refresh()
        #expect(m.statusText.contains(text) && m.statusKey == permission.rawValue)
        #expect(m.showsAllow == allow && m.showsOpenSystemSettings == open && m.showsChoices == (permission == .granted))
        #expect(reader.requestCount == 0)
    }

    @Test(arguments: [CalendarPermission.granted, .denied])
    func allowingAsksOnceAndShowsTheAnswer(_ answer: CalendarPermission) async {
        let (m, reader, _) = make(.notDetermined, answer: answer)
        await m.refresh()
        await m.allow()
        #expect(reader.requestCount == 1 && m.statusKey == answer.rawValue && !m.isAsking && !m.showsAllow)
    }

    @Test func everyCalendarIsOffUntilChosenAndTheChoiceIsStored() async {
        let (m, _, settings) = make(.granted)
        await m.refresh()
        #expect(m.calendars.count == 2 && !m.calendars.contains(where: m.isChosen))
        m.setChosen(true, m.calendars[1])
        #expect(m.isChosen(m.calendars[1]) && settings.importedCalendarIDs == ["c1"] && m.statusText.contains("1 of 2"))
        #expect(!m.remindWithoutLink)
        m.remindWithoutLink = true
        #expect(settings.remindWithoutLink)
    }

    @Test func aMacWithoutCalendarsIsExplained() async {
        let (m, _, _) = make(.granted, calendars: 0)
        await m.refresh()
        #expect(m.statusText.contains("no calendars") && !m.showsChoices)
    }
}
