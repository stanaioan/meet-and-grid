import XCTest

/// The Dashboard's own parts: greeting card, Today and Weekly, the calendar tile. Fixed clock (Tuesday 2026-03-10 14:30 unless a
/// test says otherwise), seeded meetings, fake microphone and a stub that records links instead of opening them.
final class DashboardUITests: JoinerUITestCase {
    private var meetings: [SeedMeeting] { DashboardScreenshotUITests.meetings }

    /// The texts of the status chips on the greeting card.
    private var chipTexts: [String] {
        el("greeting.preflight").descendants(matching: .any).matching(identifier: "status.chip").allElementsBoundByIndex.map(\.label)
    }

    func testTheGreetingCardShowsTheNextMeetingWithItsCountdownAndJoinOpensItsLink() {
        launch(meetings: meetings)
        XCTAssertTrue(el("greeting.card").waitForExistence(timeout: 5))
        XCTAssertEqual(label("greeting.title"), "Good afternoon")
        XCTAssertEqual(label("greeting.next.title"), "Design review")
        XCTAssertEqual(label("greeting.countdown"), "Starts in 30:00")
        XCTAssertTrue(el("greeting.autoJoin").exists, "Design review auto-joins")
        XCTAssertEqual(chipTexts, ["Mic: muted when the countdown starts", "Camera: checked during pre-flight"])

        app.buttons["greeting.join"].click()
        XCTAssertTrue(waitUntil { self.recorded("opened-links.txt") == ["https://meet.google.com/abc-defg-hij"] },
                      "Join did not open the meeting link: \(recorded("opened-links.txt"))")
        // Joining starts pre-flight (fake microphone): the card now shows the live mic chip.
        XCTAssertTrue(waitUntil(10) { self.chipTexts.first?.hasPrefix("Mic: muted by") == true },
                      "the live mic chip did not appear after Join: \(chipTexts)")
    }

    func testANextMeetingWithoutALinkHasNothingToJoin() {
        launch(now: "2026-03-10T10:45:00", meetings: meetings)                // next: Budget check at 11:00, no link
        XCTAssertTrue(el("greeting.card").waitForExistence(timeout: 5))
        XCTAssertEqual(label("greeting.title"), "Good morning")
        XCTAssertEqual(label("greeting.next.title"), "Budget check")
        XCTAssertTrue(el("greeting.noLink").exists)
        XCTAssertFalse(app.buttons["greeting.join"].exists)
    }

    func testWithNothingPlannedTheCardSaysSo() {
        launch(now: "2026-03-10T19:30:00")
        XCTAssertTrue(el("greeting.empty").waitForExistence(timeout: 5))
        XCTAssertEqual(label("greeting.title"), "Good evening")
        XCTAssertFalse(el("greeting.preflight").exists)
    }

    // MARK: Today and Weekly

    private func rows(_ id: String, in container: String) -> [XCUIElement] {
        el(container).descendants(matching: .any).matching(identifier: id).allElementsBoundByIndex
    }

    private func row(titled title: String, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    func testTodayAndWeeklyListTheMeetingsWithTimeImportanceAutoJoinAndNoLink() {
        launch(meetings: meetings)
        XCTAssertTrue(el("today.section").waitForExistence(timeout: 5))
        let today = rows("today.row", in: "today.section")
        XCTAssertEqual(today.map(\.label), ["Standup", "Budget check", "Design review", "Vendor call"])
        let values = today.map { ($0.value as? String) ?? "" }
        XCTAssertTrue(values[0].hasPrefix("09:00–09:15, high importance") && values[0].contains("auto-join"), values[0])
        XCTAssertTrue(values[1].contains("no link"), values[1])
        XCTAssertTrue(values[3].hasPrefix("16:30–17:00, low importance") && !values[3].contains("no link"), values[3])

        // Weekly: the next 7 days from tomorrow (Wed 11 ... Tue 17), grouped by day, days without meetings left out.
        for day in ["2026-03-11", "2026-03-12", "2026-03-14", "2026-03-16", "2026-03-17"] {
            XCTAssertTrue(el("weekly.day.\(day)").exists, "no group for \(day)")
        }
        XCTAssertFalse(el("weekly.day.2026-03-10").exists || el("weekly.day.2026-03-13").exists || el("weekly.day.2026-03-18").exists)
        XCTAssertEqual(rows("weekly.row", in: "weekly.section").map(\.label),
                       ["Sprint planning", "Lunch with Ana", "Run club", "Quarterly review", "One-on-one"])
        XCTAssertTrue(((row(titled: "Lunch with Ana", "weekly.row").value as? String) ?? "").contains("no link"))
    }

    func testOnASundayWeeklyShowsTheComingWeek() {
        launch(now: "2026-03-15T10:00:00", meetings: meetings)                // Sunday: the calendar week is over
        XCTAssertTrue(el("weekly.section").waitForExistence(timeout: 5))
        XCTAssertFalse(el("weekly.empty").exists, "Weekly must not be empty on a weekend")
        XCTAssertEqual(rows("weekly.row", in: "weekly.section").map(\.label), ["Quarterly review", "One-on-one"])
    }

    func testWithNothingPlannedBothListsSaySo() {
        launch(now: "2026-03-10T19:30:00")
        XCTAssertTrue(el("today.empty").waitForExistence(timeout: 5))
        XCTAssertEqual(label("weekly.empty"), "Nothing planned in the next 7 days")
    }

    func testClickingARowOpensItsEditor() {
        launch(meetings: meetings)
        let budget = row(titled: "Budget check", "today.row")
        XCTAssertTrue(budget.waitForExistence(timeout: 5))
        budget.click()
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 5), "the editor did not open from Today")
        XCTAssertEqual(text(editorTitle), "Budget check")
        app.buttons["editor.cancel"].click()
        XCTAssertTrue(waitForDisappearance(editorTitle))

        let lunch = row(titled: "Lunch with Ana", "weekly.row")
        lunch.click()
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 5), "the editor did not open from Weekly")
        XCTAssertEqual(text(editorTitle), "Lunch with Ana")
        app.buttons["editor.cancel"].click()
    }

    // MARK: Calendar tile

    private var dashboard: XCUIElement { app.windows["dashboard.window"] }

    func testTheCalendarTileExpandsInPlaceAndCollapsesWithCloseAndWithEscape() {
        launch(meetings: meetings)
        let tile = el("calendar.tile")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertEqual(tile.value as? String, "7 meetings this week")
        XCTAssertFalse(column("2026-03-10").exists, "the grid must be behind the tile until it is opened")
        let tileFrame = tile.frame
        XCTAssertGreaterThan(tileFrame.minX, dashboard.frame.midX, "the tile belongs top right")

        openCalendar()
        let expanded = el("calendar.expanded")
        XCTAssertTrue(dashboard.frame.insetBy(dx: -1, dy: -1).contains(expanded.frame), "the calendar is not inside the window")
        XCTAssertGreaterThan(expanded.frame.width, dashboard.frame.width - 2, "the calendar does not fill the window")
        XCTAssertTrue(blocks(titled: "Design review", in: "2026-03-10").exists, "the full calendar shows the meetings")
        XCTAssertFalse(el("calendar.tile").exists || el("greeting.card").exists, "the covered overview must not be reachable")
        XCTAssertEqual(app.buttons.matching(identifier: "toolbar.new").count, 1)
        XCTAssertEqual(app.buttons.matching(identifier: "toolbar.settings").count, 1)

        app.buttons["calendar.close"].click()
        XCTAssertTrue(waitForDisappearance(expanded), "Close did not collapse the calendar")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForStableFrame(tile))
        XCTAssertEqual(tile.frame, tileFrame, "the tile did not return to its place")
        XCTAssertTrue(el("greeting.card").exists)

        openCalendar()
        dashboard.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(waitForDisappearance(expanded), "Escape did not collapse the calendar")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
    }

    func testTheExpandedCalendarStillEditsAndCreatesMeetings() {
        launch(meetings: meetings)
        openCalendar()
        let review = blocks(titled: "Design review", in: "2026-03-10")
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        review.click()
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(text(editorTitle), "Design review")
        app.buttons["editor.cancel"].click()
        XCTAssertTrue(waitForDisappearance(editorTitle))
        XCTAssertTrue(el("calendar.expanded").exists, "closing the editor must keep the calendar open")
        // Escape in the editor cancels the editor only, not the calendar behind it.
        openNewMeetingEditor()
        editorTitle.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(waitForDisappearance(editorTitle))
        XCTAssertTrue(el("calendar.expanded").exists, "Escape in the editor closed the calendar too")
    }

    // MARK: Window size

    /// Laid out at exactly the minimum content size (800 x 560). Synthetic drags do not resize this window (tried: corner and
    /// edges), so the window is opened at that size; that macOS stops a user's resize there is not covered by a test.
    func testAtTheMinimumWindowSizeNothingOverlapsAndTheCalendarStillFits() {
        launch(meetings: meetings, environment: ["JOINER_UITEST_WINDOW_SIZE": "800x560"])
        XCTAssertTrue(el("calendar.tile").waitForExistence(timeout: 5))
        let window = dashboard.frame
        XCTAssertEqual(window.width, 800, accuracy: 1, "the window was not opened at the minimum width: \(window)")

        let card = el("greeting.card").frame, tile = el("calendar.tile").frame
        XCTAssertLessThanOrEqual(card.maxX, tile.minX, "card \(card) overlaps tile \(tile)")
        XCTAssertGreaterThanOrEqual(card.width, 420 - 1, "the card column is narrower than its minimum")
        XCTAssertTrue(window.contains(card) && window.contains(tile), "a part is outside the window: \(card) \(tile) in \(window)")
        shot("dashboard-minimum-size", of: dashboard)

        openCalendar()
        let expanded = el("calendar.expanded").frame
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(expanded), "the calendar does not fit the window: \(expanded) in \(window)")
        for day in 9...15 { XCTAssertTrue(el("grid.header.2026-03-\(String(format: "%02d", day))").isHittable, "day \(day) is not visible") }
        shot("calendar-minimum-size", of: dashboard)
    }
}
