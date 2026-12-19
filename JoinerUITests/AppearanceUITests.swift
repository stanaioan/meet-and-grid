import XCTest

/// Settings > Appearance, checked on what is drawn: the Dashboard's background for the theme, the greeting card for a color.
/// Everything runs under the .uitest identity with its own settings suite; the real preferences are never touched.
final class AppearanceUITests: JoinerUITestCase {
    private var dashboard: XCUIElement { app.windows["dashboard.window"] }

    /// Plain window background: bottom right, under the week tile (outside the centered Settings window).
    private var backgroundPoint: CGPoint { CGPoint(x: dashboard.frame.maxX - 40, y: dashboard.frame.maxY - 40) }
    /// Plain card color: in the card's top padding, left of any text (outside the centered Settings window).
    private var cardPoint: CGPoint {
        let card = el("greeting.card").frame
        return CGPoint(x: card.minX + 40, y: card.minY + 6)
    }

    private func hex(_ role: String) -> XCUIElement { app.textFields["settings.appearance.\(role).hex"] }

    private func assertNotCovered(_ point: CGPoint, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(settingsWindow.exists && settingsWindow.frame.contains(point),
                       "Settings covers the sampled point \(point); the screen is too small for this check", file: file, line: line)
    }

    func testTheThemeSwitchesLiveBetweenLightAndDarkAndSurvivesARelaunch() {
        launch(environment: ["JOINER_UITEST_APPEARANCE": #"{"mode":"light"}"#])
        XCTAssertTrue(el("greeting.card").waitForExistence(timeout: 5))
        XCTAssertTrue(waitForColor("#F7F6F2", at: backgroundPoint, in: dashboard), "light background: \(String(describing: color(at: backgroundPoint, in: dashboard)))")

        openSettings()
        assertNotCovered(backgroundPoint)
        segment("Dark", in: "settings.appearance.theme").click()
        XCTAssertTrue(waitForColor("#1B1B19", at: backgroundPoint, in: dashboard),
                      "the Dashboard did not turn dark while Settings was open: \(String(describing: color(at: backgroundPoint, in: dashboard)))")
        XCTAssertLessThan(color(at: CGPoint(x: settingsWindow.frame.midX, y: settingsWindow.frame.maxY - 20), in: settingsWindow)?.luminance ?? 1, 0.3,
                          "Settings did not follow the theme (app-wide)")
        closeSettings()

        relaunch()
        XCTAssertTrue(el("greeting.card").waitForExistence(timeout: 5))
        XCTAssertTrue(waitForColor("#1B1B19", at: backgroundPoint, in: dashboard), "the dark theme was not kept after a relaunch")

        openSettings()
        segment("Light", in: "settings.appearance.theme").click()
        XCTAssertTrue(waitForColor("#F7F6F2", at: backgroundPoint, in: dashboard), "did not switch back to light")
    }

    func testChangingAColorAppliesLiveOnlyToThatThemeAndSurvivesARelaunch() {
        launch(environment: ["JOINER_UITEST_APPEARANCE": #"{"mode":"light"}"#])
        XCTAssertTrue(waitForColor("#E3D08C", at: cardPoint, in: dashboard), "default card: \(String(describing: color(at: cardPoint, in: dashboard)))")

        let window = openSettings()
        assertNotCovered(cardPoint)
        XCTAssertTrue(el("settings.appearance.greeting").exists, "no color picker for the greeting card")
        XCTAssertEqual(text(hex("greeting")), "#E3D08C")
        setText(hex("greeting"), "#1F4FD8")
        XCTAssertTrue(waitForColor("#1F4FD8", at: cardPoint, in: dashboard),
                      "the card did not change live: \(String(describing: color(at: cardPoint, in: dashboard)))")
        shot("appearance-color-changed", of: window)

        // An invalid value is explained and changes nothing.
        setText(hex("greeting"), "#12")
        XCTAssertTrue(el("settings.appearance.greeting.hex.error").waitForExistence(timeout: 3), "no hint for an invalid hex value")
        XCTAssertTrue(waitForColor("#1F4FD8", at: cardPoint, in: dashboard))

        // The dark theme keeps its own colors.
        segment("Dark theme", in: "settings.appearance.palette").click()
        XCTAssertTrue(waitUntil { self.text(self.hex("greeting")) == "#4C4522" }, "dark greeting shows \(text(hex("greeting")))")
        closeSettings()

        relaunch()
        XCTAssertTrue(el("greeting.card").waitForExistence(timeout: 5))
        XCTAssertTrue(waitForColor("#1F4FD8", at: cardPoint, in: dashboard), "the color was not kept after a relaunch")
    }

    func testResetToDefaultsRestoresTheFiveColorsOfBothThemesAndKeepsTheTheme() {
        launch(environment: ["JOINER_UITEST_APPEARANCE": String(format: DashboardScreenshotUITests.custom, "dark")])
        XCTAssertTrue(waitForColor("#E9D8A6", at: cardPoint, in: dashboard), "custom card: \(String(describing: color(at: cardPoint, in: dashboard)))")

        openSettings()
        XCTAssertEqual(text(hex("accent")), "#F28C28")
        let reset = app.buttons["settings.appearance.reset"]
        XCTAssertTrue(reset.isEnabled)
        reset.click()
        let darkDefaults = ["accent": "#B9C46E", "greeting": "#4C4522", "importanceLow": "#9BA0A8", "importanceMedium": "#E0A045",
                            "importanceHigh": "#EE7A66"]
        XCTAssertTrue(waitUntil { darkDefaults.allSatisfy { self.text(self.hex($0.key)) == $0.value } },
                      "dark colors after reset: \(darkDefaults.keys.map { "\($0)=\(text(hex($0)))" })")
        XCTAssertTrue(waitForColor("#4C4522", at: cardPoint, in: dashboard), "the card did not go back to its default")
        XCTAssertFalse(reset.isEnabled, "nothing left to reset")

        segment("Light theme", in: "settings.appearance.palette").click()
        let lightDefaults = ["accent": "#556419", "greeting": "#E3D08C", "importanceLow": "#5B6068", "importanceMedium": "#93560A",
                             "importanceHigh": "#AE3426"]
        XCTAssertTrue(waitUntil { lightDefaults.allSatisfy { self.text(self.hex($0.key)) == $0.value } },
                      "light colors after reset: \(lightDefaults.keys.map { "\($0)=\(text(hex($0)))" })")
        XCTAssertTrue(waitForColor("#1B1B19", at: backgroundPoint, in: dashboard), "Reset must keep the theme choice (dark)")
    }
}
