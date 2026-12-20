import XCTest

/// The app's name where the user sees it: windows, the app menu, the menu bar item and its popover. The expected name is the
/// UITest configuration's `APP_DISPLAY_NAME`. Fakes only: the popover's notice comes from a scripted crash record for the fake microphone.
final class AppNameUITests: JoinerUITestCase {
    private static let name = "Meet & Grid UITest"

    func testTheWindowsAndTheAppMenuShowTheName() throws {
        launch(meetings: DashboardScreenshotUITests.meetings)
        let dashboard = app.windows["dashboard.window"]
        XCTAssertEqual(dashboard.title, Self.name)
        XCTAssertTrue(app.menuBars.menuBarItems[Self.name].exists, "the app menu has another name")
        shot("name-dashboard", of: dashboard)

        let settings = openSettings()
        XCTAssertEqual(settings.title, "\(Self.name) Settings")
        shot("name-settings", of: settings)
        try assertNoOldName()
    }

    func testTheMenuBarItemAndItsPopoverShowTheName() throws {
        let record = """
            [{"deviceUID":"uitest-mic","deviceName":"UI Test Microphone","originalMuted":false,"heldMuted":true,
              "since":"2026-03-10T09:00:00Z","endsAt":"2026-03-10T09:30:00Z","meetingTitle":"Standup"}]
            """
        try record.write(to: dataDir.appendingPathComponent("preflight-state.json"), atomically: true, encoding: .utf8)
        launch(meetings: DashboardScreenshotUITests.meetings)

        let item = app.menuBars.statusItems.firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no menu bar item")
        XCTAssertTrue([item.label, item.title].contains(Self.name), "menu bar item: label '\(item.label)', title '\(item.title)'")
        try XCTSkipUnless(item.isHittable, "the menu bar has no room for the item (it is hidden)")
        item.click()

        let quit = app.buttons["popover.quit"]
        XCTAssertTrue(quit.waitForExistence(timeout: 5), "the popover did not open")
        let notice = "\(Self.name) restored your microphone after an unexpected stop"
        let shown = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", notice, notice)).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 5), "the recovery notice is missing or has another name")
        let popover = [app.windows, app.dialogs, app.popovers].map { $0.containing(.button, identifier: "popover.quit").firstMatch }
            .first { $0.exists }
        shot("name-popover", of: try XCTUnwrap(popover, "the popover's window was not found"))
        try assertNoOldName()
    }

    /// Nothing the user can read or hear (titles, labels, values, placeholders; menus included) contains the old name. Accessibility
    /// identifiers are internal and not checked. Neither is the Apple menu: its Recent Items list this Mac's files ("Joiner.xcodeproj").
    private func assertNoOldName(file: StaticString = #filePath, line: UInt = #line) throws {
        var visible: [String] = [], elements = 0
        func visit(_ e: XCUIElementSnapshot, in path: String) {
            if e.elementType == .menuBarItem, e.title == "Apple" { return }
            elements += 1
            for text in [e.title, e.label, e.value as? String ?? "", e.placeholderValue ?? ""] where text.contains("Joiner") {
                visible.append("'\(text)' in \(path)")
            }
            let here = e.title.isEmpty ? path : "\(path) > \(e.title)"
            e.children.forEach { visit($0, in: here) }
        }
        visit(try app.snapshot(), in: "app")
        XCTAssertGreaterThan(elements, 50, "the snapshot is too small to prove anything", file: file, line: line)
        XCTAssertTrue(visible.isEmpty, "the old name is still visible: \(visible)", file: file, line: line)
    }
}
