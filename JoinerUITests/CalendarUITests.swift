import XCTest

/// Calendar import, driven with scripted calendars (`FakeCalendarReader`): the real calendars and the real permission prompt are
/// never touched. "Now" is Tuesday 2026-03-10 14:30.
final class CalendarUITests: JoinerUITestCase {
    private let today = "2026-03-10", tomorrow = "2026-03-11"

    private func launch(calendar: String, onRequest: String = "granted") {
        launch(environment: ["JOINER_UITEST_CALENDAR": calendar, "JOINER_UITEST_CALENDAR_ON_REQUEST": onRequest])
    }

    /// The sentence shown. The element's VALUE is the short status word, so `label(_:)` would return that instead.
    private var statusText: String { el("settings.calendars.status").label }

    private func toggle(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let before = isOn(id)
        el(id).click()
        XCTAssertTrue(waitUntil { self.isOn(id) != before }, "\(id) did not change", file: file, line: line)
    }

    private func openImported(_ title: String, in day: String) {
        let block = blocks(titled: title, in: day)
        XCTAssertTrue(block.waitForExistence(timeout: 5), "\(title) is not in the grid")
        block.click()
        XCTAssertTrue(el("imported.title").waitForExistence(timeout: 5), "the editor for \(title) did not open")
    }

    private func save() {
        app.buttons["imported.save"].click()
        XCTAssertTrue(waitForDisappearance(el("imported.title")))
    }

    // MARK: Settings

    func testAccessIsAskedOnlyOnRequestAndEveryCalendarIsOffUntilChosen() {
        launch(calendar: "notDetermined")
        openCalendar()                                                          // the grid is behind the week tile
        let window = openSettings()
        XCTAssertTrue(waitUntil { self.statusText.contains("no read-only choice") }, statusText)
        XCTAssertTrue(recorded("calendar-requests.txt").isEmpty, "opening Settings must not ask")
        XCTAssertFalse(el("settings.calendar.work").exists)
        shot("calendars-not-asked", of: window)

        app.buttons["settings.calendars.allow"].click()
        XCTAssertTrue(el("settings.calendar.work").waitForExistence(timeout: 5))
        XCTAssertEqual(recorded("calendar-requests.txt").count, 1)
        XCTAssertFalse(app.buttons["settings.calendars.allow"].exists)
        XCTAssertFalse(isOn("settings.calendar.work") || isOn("settings.calendar.home") || isOn("settings.remindWithoutLink"))
        XCTAssertFalse(blocks(titled: "Design review", in: today).exists, "nothing is imported before a calendar is chosen")

        toggle("settings.calendar.work")
        XCTAssertTrue(waitUntil { self.statusText.contains("1 of 2") }, statusText)
        shot("calendars-chosen", of: window)
        XCTAssertTrue(blocks(titled: "Design review", in: today).waitForExistence(timeout: 5))
        XCTAssertTrue(blocks(titled: "Daily sync", in: today).exists && blocks(titled: "Daily sync", in: tomorrow).exists)
        XCTAssertTrue(blocks(titled: "Team lunch", in: tomorrow).exists, "events without a link are shown too")
        for title in ["Declined call", "Cancelled call", "Company holiday"] {
            XCTAssertFalse(blocks(titled: title, in: today).exists, "\(title) must not be imported")
        }
        XCTAssertFalse(blocks(titled: "Dentist", in: tomorrow).exists, "that calendar was not chosen")

        toggle("settings.calendar.work")
        XCTAssertTrue(waitForDisappearance(blocks(titled: "Design review", in: today)))
    }

    func testTheChoicesSurviveARelaunch() {
        launch(calendar: "granted")
        openSettings()
        XCTAssertTrue(el("settings.calendar.home").waitForExistence(timeout: 5))
        toggle("settings.calendar.home")
        toggle("settings.remindWithoutLink")
        relaunch()
        openCalendar()                                                          // a relaunch starts with the overview again
        XCTAssertTrue(blocks(titled: "Dentist", in: tomorrow).waitForExistence(timeout: 5), "imported again at launch")
        openSettings()
        XCTAssertTrue(waitUntil { self.isOn("settings.calendar.home") && self.isOn("settings.remindWithoutLink") })
        XCTAssertFalse(isOn("settings.calendar.work"))
    }

    func testEveryStateWithoutAccessIsExplainedAndLeadsToSystemSettings() {
        for (state, text) in [("denied", "Not allowed"), ("restricted", "blocked"), ("addOnly", "only add events")] {
            launch(calendar: state)
            let window = openSettings()
            XCTAssertTrue(waitUntil { self.statusText.contains(text) }, "\(state): \(statusText)")
            XCTAssertFalse(app.buttons["settings.calendars.allow"].exists || el("settings.calendar.work").exists)
            shot("calendars-\(state)", of: window)
            let opened = recorded("calendar-settings-opened.txt").count
            app.buttons["settings.calendars.openSystemSettings"].click()
            XCTAssertTrue(waitUntil { self.recorded("calendar-settings-opened.txt").count == opened + 1 }, state)
            XCTAssertTrue(recorded("calendar-requests.txt").isEmpty, "\(state): must not ask again")
            app.terminate()
        }
    }

    func testRefusingTheSystemPromptIsExplained() {
        launch(calendar: "notDetermined", onRequest: "denied")
        openSettings()
        XCTAssertTrue(app.buttons["settings.calendars.allow"].waitForExistence(timeout: 5))
        app.buttons["settings.calendars.allow"].click()
        XCTAssertTrue(waitUntil { self.statusText.contains("Not allowed") })
        XCTAssertTrue(app.buttons["settings.calendars.openSystemSettings"].exists)
        XCTAssertTrue(app.windows["dashboard.window"].exists)
    }

    // MARK: Changing imported events

    private func launchWithWorkCalendar() {
        launch(calendar: "granted")
        openSettings()
        XCTAssertTrue(el("settings.calendar.work").waitForExistence(timeout: 5))
        toggle("settings.calendar.work")
        closeSettings()
        openCalendar()                                                          // the grid is behind the week tile
    }

    func testASeriesChangeAppliesToEveryOccurrenceAndSurvivesARelaunch() {
        launchWithWorkCalendar()
        openImported("Daily sync", in: today)
        XCTAssertEqual(label("imported.link"), "Zoom")
        XCTAssertFalse(isOn("imported.autoJoin"), "auto-join is off by default")
        shot("imported-series-editor")
        toggle("imported.autoJoin")
        XCTAssertTrue(isOn("imported.preflight"), "pre-flight follows auto-join")
        save()                                                                  // default: all events in this series
        openImported("Daily sync", in: tomorrow)
        XCTAssertTrue(isOn("imported.autoJoin"))
        app.radioButtons["This event"].click()
        toggle("imported.autoJoin")
        save()

        relaunch()
        openCalendar()                                                          // a relaunch starts with the overview again
        openImported("Daily sync", in: today)
        XCTAssertTrue(isOn("imported.autoJoin"), "the series keeps its setting")
        app.buttons["imported.cancel"].click()
        openImported("Daily sync", in: tomorrow)
        XCTAssertFalse(isOn("imported.autoJoin"), "this event keeps its own")
        XCTAssertTrue(el("imported.ownChanges").exists)
        XCTAssertNil(recordedText("meetings.json"), "imported events never reach the user's own meetings file")
        XCTAssertFalse((recordedText("calendar-overrides.json") ?? "Daily").contains("Daily"), "the file with changes holds no titles")
    }

    func testAnEventWithoutALinkHasNothingToJoin() {
        launchWithWorkCalendar()
        openImported("Team lunch", in: tomorrow)
        XCTAssertEqual(label("imported.link"), "No meeting link")
        XCTAssertTrue(label("imported.noLink").contains("no reminder"))
        XCTAssertFalse(el("imported.autoJoin").exists || el("imported.scope").exists)
        shot("imported-no-link-editor")
        app.buttons["imported.cancel"].click()
    }
}
