import XCTest

/// Duration chips, stepper, numeric field, validation and "Ends at" (tests 1-3).
final class EditorDurationUITests: JoinerUITestCase {
    // With the fixed clock 14:30 the "+" button proposes 15:00, 30 minutes.

    func testChipsSelectAndShowAsSelectedStepperMovesByFiveAndFieldAcceptsAnyMinute() {
        launch()
        openNewMeetingEditor()
        shot("1-editor-defaults")

        // Default 30: exactly one chip is selected, reported through the accessibility VALUE.
        XCTAssertTrue(isSelected(chip(30)))
        for m in [15, 45, 60, 90] { XCTAssertFalse(isSelected(chip(m)), "chip \(m) should not be selected") }
        XCTAssertEqual(text(durationField), "30")

        for m in [15, 45, 60, 90, 30] {
            chip(m).click()
            XCTAssertTrue(isSelected(chip(m)), "chip \(m) not selected after click")
            XCTAssertEqual(text(durationField), "\(m)")
            for other in [15, 30, 45, 60, 90] where other != m { XCTAssertFalse(isSelected(chip(other))) }
        }

        // Any whole number 1-720 is accepted: no error, Save enabled, and no chip is selected for odd values.
        for value in ["1", "7", "23", "50", "61", "719", "720"] {
            setText(durationField, value)
            XCTAssertEqual(text(durationField), value)
            XCTAssertFalse(durationError.exists, "unexpected error for \(value)")
            editorTitle.click(); editorTitle.typeText("x")   // a title, so Save depends only on the duration
            XCTAssertTrue(saveButton.isEnabled, "Save disabled for \(value)")
            editorTitle.typeKey("a", modifierFlags: .command); editorTitle.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
            for m in [15, 30, 45, 60, 90] { XCTAssertFalse(isSelected(chip(m)), "chip \(m) selected for \(value)") }
        }

        // The stepper moves by 5 from an odd value.
        setText(durationField, "23")
        let stepper = el("editor.duration.stepper")
        let up = stepper.descendants(matching: .incrementArrow).firstMatch
        let down = stepper.descendants(matching: .decrementArrow).firstMatch
        up.click();   XCTAssertEqual(text(durationField), "28")
        up.click();   XCTAssertEqual(text(durationField), "33")
        down.click(); XCTAssertEqual(text(durationField), "28")
        shot("1-editor-stepper")
    }

    func testInvalidDurationsShowAnInlineErrorDisableSaveAndAreNeverClamped() {
        launch()
        openNewMeetingEditor()
        editorTitle.click(); editorTitle.typeText("Validation")
        let cases: [(String, String)] = [
            ("0", "at least 1 minute"), ("-5", "at least 1 minute"), ("721", "at most 720"),
            ("", "Enter the duration"), ("12.5", "whole number"), ("abc", "whole number"),
        ]
        for (input, expectedFragment) in cases {
            setText(durationField, input)
            XCTAssertTrue(durationError.waitForExistence(timeout: 3), "no inline error for '\(input)'")
            XCTAssertTrue(text(durationError).contains(expectedFragment), "error for '\(input)': \(text(durationError))")
            XCTAssertFalse(saveButton.isEnabled, "Save is enabled for '\(input)'")
            XCTAssertEqual(text(durationField), input, "'\(input)' was silently changed to '\(text(durationField))'")
        }
        setText(durationField, "900")
        XCTAssertEqual(text(durationField), "900")       // 900 is NOT clamped to 720
        XCTAssertFalse(saveButton.isEnabled)
        shot("2-validation-error")

        setText(durationField, "45")                     // fixing it clears the error and re-enables Save
        XCTAssertFalse(durationError.exists)
        XCTAssertTrue(saveButton.isEnabled)
    }

    func testEndsAtStaysInSyncWithTheDurationInBothDirections() {
        launch()
        openNewMeetingEditor()
        editorTitle.click(); editorTitle.typeText("Sync")
        XCTAssertEqual(timeText(of: "editor.start"), "15:00")
        XCTAssertTrue(waitForPicker("editor.end", "15:30"))                // 15:00 + 30

        chip(60).click()
        XCTAssertTrue(waitForPicker("editor.end", "16:00"), "duration -> end: \(pickerValue("editor.end"))")
        setText(durationField, "23")
        XCTAssertTrue(waitForPicker("editor.end", "15:23"), "duration -> end: \(pickerValue("editor.end"))")

        setTime(of: "editor.end", hour: 15, minute: 45)                    // end -> duration
        XCTAssertEqual(text(durationField), "45")                          // end -> duration
        XCTAssertTrue(isSelected(chip(45)))

        // An end earlier than the start means the next day: 15:00 -> 02:00 = 11 h = 660 min, a meeting across midnight.
        setTime(of: "editor.end", hour: 2, minute: 0)
        XCTAssertEqual(text(durationField), "660")
        XCTAssertTrue(el("editor.endsNextDay").exists)
        XCTAssertFalse(durationError.exists)
        shot("3-ends-next-day")

        // An end equal to the start is 0 minutes: reported as an error, not clamped.
        setTime(of: "editor.end", hour: 15, minute: 0, expectEcho: false)
        XCTAssertEqual(text(durationField), "0")
        XCTAssertTrue(durationError.exists && text(durationError).contains("at least 1 minute"))
        XCTAssertFalse(saveButton.isEnabled)
    }
}
