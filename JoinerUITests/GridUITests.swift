import XCTest

/// Creating, reopening and editing meetings, and how the week/day grid draws short, overlapping and midnight meetings (tests 4-7).
final class GridUITests: JoinerUITestCase {
    private let day = "2026-03-10"
    private let nextDay = "2026-03-11"

    func testASevenMinuteMeetingAt1503CanBeCreatedPositionedReopenedAndEdited() {
        launch()
        openCalendar()                                                          // the grid is behind the week tile
        openNewMeetingEditor()
        editorTitle.click(); editorTitle.typeText("Seven")
        setTime(of: "editor.start", hour: 15, minute: 3)
        setText(durationField, "7")
        XCTAssertEqual(timeText(of: "editor.start"), "15:03")
        XCTAssertTrue(waitForPicker("editor.end", "15:10"), "end picker shows \(pickerValue("editor.end"))")
        shot("4-editor-seven-minutes")
        saveButton.click()

        let block = blocks(titled: "Seven", in: day)
        XCTAssertTrue(block.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(block.value as? String, "15:03–15:10")
        assertBlock(block, in: column(day), atMinutes: 15 * 60 + 3)           // the exact minute, no rounding to 15
        XCTAssertGreaterThanOrEqual(block.frame.height, 20)                     // minimum height: visible even at 7 minutes
        shot("4-grid-seven-minutes")

        // Reopen and edit.
        block.click()
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 10))
        XCTAssertEqual(text(editorTitle), "Seven")
        XCTAssertEqual(text(durationField), "7")
        XCTAssertEqual(timeText(of: "editor.start"), "15:03")
        setText(durationField, "12")
        saveButton.click()
        let edited = blocks(titled: "Seven", in: day)
        XCTAssertTrue(edited.waitForExistence(timeout: 10))
        XCTAssertEqual(edited.value as? String, "15:03–15:15")
        shot("4-grid-after-edit")
    }

    func testAFiveMinuteMeetingIsVisibleAndClickableAndOverlappingShortMeetingsSitSideBySide() {
        launch(now: "2026-03-10T10:30:00", meetings: [
            SeedMeeting(title: "Five", start: "2026-03-10T09:07:00", minutes: 5, importance: "high"),
            SeedMeeting(title: "Alpha", start: "2026-03-10T11:07:00", minutes: 5),
            SeedMeeting(title: "Bravo", start: "2026-03-10T11:10:00", minutes: 6, importance: "low"),
        ])
        openCalendar()                                                          // the grid is behind the week tile
        // The header row must be compact: it was once stretched into a huge empty band that pushed the grid off screen.
        let header = el("grid.header.\(day)")
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertLessThan(header.frame.height, 80, "day header is \(header.frame.height) pt tall")
        XCTAssertLessThan(header.frame.minY - app.windows["dashboard.window"].frame.minY, 160, "header starts far below the toolbar")
        // Week view is the default.
        let five = blocks(titled: "Five", in: day)
        XCTAssertTrue(five.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(five.isHittable, "a 5-minute meeting must be visible and clickable")
        XCTAssertGreaterThanOrEqual(five.frame.height, 20)
        assertBlock(five, in: column(day), atMinutes: 9 * 60 + 7)

        let alpha = blocks(titled: "Alpha", in: day), bravo = blocks(titled: "Bravo", in: day)
        XCTAssertTrue(alpha.exists && bravo.exists)
        XCTAssertTrue(alpha.isHittable && bravo.isHittable)
        // Overlapping in time (11:07-11:12 and 11:10-11:16): side by side, not on top of each other.
        let (left, right) = alpha.frame.minX <= bravo.frame.minX ? (alpha, bravo) : (bravo, alpha)
        XCTAssertLessThanOrEqual(left.frame.maxX, right.frame.minX + 1.5, "overlapping meetings are drawn on top of each other")
        shot("5-week-short-and-overlapping")

        five.click()                                                            // clickable: opens the editor
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 10))
        XCTAssertEqual(text(editorTitle), "Five")
        XCTAssertEqual(text(durationField), "5")
        app.buttons["editor.cancel"].click()
    }

    func testAMeetingAcrossMidnightShowsTheNoticeAndIsDrawnOnBothDays() {
        launch(now: "2026-03-10T22:00:00")                                    // the grid scrolls to 21:00
        openCalendar()                                                          // the grid is behind the week tile
        openNewMeetingEditor()
        editorTitle.click(); editorTitle.typeText("Late call")
        setTime(of: "editor.start", hour: 23, minute: 50)
        chip(30).click()
        XCTAssertTrue(el("editor.endsNextDay").waitForExistence(timeout: 5), "no 'Ends the next day' notice")
        XCTAssertTrue(waitForPicker("editor.end", "00:20"), "end picker shows \(pickerValue("editor.end"))")
        shot("6-editor-ends-next-day")
        saveButton.click()

        let first = blocks(titled: "Late call", in: day)
        let second = blocks(titled: "Late call", in: nextDay)
        XCTAssertTrue(first.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(second.exists, "the continuation on the next day is missing")
        XCTAssertEqual(first.value as? String, "23:50–00:20")
        // Day one: only 10 minutes remain, shorter than the minimum height, so the block is drawn minimum-height and
        // sits at the bottom edge of the column rather than hanging over it.
        assertBlockEndsAtBottom(first, of: column(day))
        assertBlock(second, in: column(nextDay), atMinutes: 0)                  // continues from the top of the next day
        XCTAssertTrue(first.isHittable)
        shot("6-grid-midnight")
    }

    func testTheGridOpensOneHourAboveNow() {
        // now = 10:30, so the grid must open at 09:00: a 09:15 meeting is on screen, one at 08:15 is scrolled out above
        // the top, and one at 18:30 is on screen (it would be below the fold if the grid were left at midnight).
        launch(now: "2026-03-10T10:30:00", meetings: [
            SeedMeeting(title: "Above", start: "2026-03-10T08:15:00", minutes: 10),
            SeedMeeting(title: "Top", start: "2026-03-10T09:15:00", minutes: 10),
            SeedMeeting(title: "Evening", start: "2026-03-10T18:30:00", minutes: 10),
        ])
        openCalendar()                                                          // the grid is behind the week tile
        let top = blocks(titled: "Top", in: day), evening = blocks(titled: "Evening", in: day), above = blocks(titled: "Above", in: day)
        XCTAssertTrue(top.waitForExistence(timeout: 10))
        XCTAssertTrue(evening.exists && above.exists)

        // isHittable cannot tell "scrolled out of the viewport" from "visible" (off-screen blocks keep their frames),
        // so compare against the visible frame of the grid's scroll view.
        let viewport = app.windows["dashboard.window"].scrollViews.allElementsBoundByIndex.map(\.frame).max { $0.height < $1.height }
        XCTAssertNotNil(viewport, "the grid's scroll view is not exposed")
        guard let viewport else { return }

        // The scroll happens a moment after launch: wait until the 09:15 block sits 15 minutes (13 pt) below the top.
        var offset: CGFloat = .nan
        let settled = (0..<60).contains { _ in
            offset = top.frame.minY - viewport.minY
            if abs(offset - 15.0 / 60 * 52) < 4 { return true }
            Thread.sleep(forTimeInterval: 0.1)
            return false
        }
        XCTAssertTrue(settled, "the grid did not open at 09:00: the 09:15 block is \(offset) pt below the top of the viewport (expected 13)")
        XCTAssertLessThanOrEqual(above.frame.maxY, viewport.minY + 1, "the 08:15 meeting should be scrolled out above the top")
        XCTAssertLessThanOrEqual(evening.frame.maxY, viewport.maxY, "the 18:30 meeting should be inside the viewport")
        XCTAssertTrue(evening.isHittable)
        shot("8-grid-opens-near-now")
    }

    func testMeetingsSurviveQuitAndRelaunch() {
        launch()
        openCalendar()                                                          // the grid is behind the week tile
        openNewMeetingEditor()
        editorTitle.click(); editorTitle.typeText("Persistent")
        setText(durationField, "23")
        saveButton.click()
        XCTAssertTrue(blocks(titled: "Persistent", in: day).waitForExistence(timeout: 10))
        shot("7-before-relaunch")

        XCTAssertTrue(FileManager.default.fileExists(atPath: dataDir.appendingPathComponent("meetings.json").path),
                      "meetings.json was not written to the scratch directory")
        relaunch()
        openCalendar()                                                          // a relaunch starts with the overview again
        let again = blocks(titled: "Persistent", in: day)
        XCTAssertTrue(again.waitForExistence(timeout: 10), "the meeting is gone after relaunch: \(app.debugDescription)")
        XCTAssertTrue((again.value as? String)?.hasSuffix("15:23") == true, "wrong end after relaunch: \(String(describing: again.value))")
        shot("7-after-relaunch")
    }
}
