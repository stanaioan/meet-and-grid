import XCTest

/// The first-run welcome in `-UITestMode` (`-UITestShowWelcome`; every other test starts with it already seen).
final class WelcomeUITests: JoinerUITestCase {
    private func launchWithWelcome(notifications: String = "notDetermined", extraEnvironment: [String: String] = [:]) {
        var env = ["JOINER_UITEST_NOTIFICATIONS": notifications]
        env.merge(extraEnvironment) { _, new in new }
        launch(extraArguments: ["-UITestShowWelcome"], environment: env)
        XCTAssertTrue(welcomeWindow.waitForExistence(timeout: 10), "the welcome did not appear on first run")
    }

    private func tap(_ id: String) { app.buttons[id].click() }
    private func title() -> String { label("welcome.title") }

    func testTheWelcomeAppearsOnFirstRunAndWalksThroughThreeSteps() {
        launchWithWelcome()
        XCTAssertTrue(title().hasPrefix("Welcome to "), title())
        XCTAssertEqual(label("welcome.progress"), "Step 1 of 3")
        XCTAssertFalse(app.buttons["welcome.back"].isEnabled, "Back must be disabled on the first step")
        XCTAssertTrue(el("welcome.about.intro").exists)
        shot("welcome-1-about", of: welcomeWindow)

        tap("welcome.continue")
        XCTAssertEqual(label("welcome.progress"), "Step 2 of 3")
        XCTAssertEqual(title(), "Meeting reminders")
        XCTAssertTrue(app.buttons["welcome.back"].isEnabled)
        shot("welcome-2-notifications", of: welcomeWindow)

        tap("welcome.continue")
        XCTAssertEqual(label("welcome.progress"), "Step 3 of 3")
        XCTAssertEqual(title(), "Start when you log in?")
        XCTAssertTrue(app.buttons["welcome.done"].exists && !app.buttons["welcome.continue"].exists)
        shot("welcome-3-launch-at-login", of: welcomeWindow)

        tap("welcome.back")
        XCTAssertEqual(label("welcome.progress"), "Step 2 of 3")
    }

    func testThePermissionIsExplainedFirstAndAskedOnlyWhenTheUserPressesTheButton() {
        launchWithWelcome()
        tap("welcome.continue")
        XCTAssertEqual(value("welcome.notifications.status"), "not-determined")
        XCTAssertTrue(el("welcome.notifications.status").label.contains("needs your permission"))
        // Viewing the explanation, going back and forth: the system is never asked.
        tap("welcome.back"); tap("welcome.continue")
        XCTAssertTrue(recorded("notification-requests.txt").isEmpty, "the permission was requested without a click")

        app.buttons["welcome.notifications.allow"].click()
        XCTAssertTrue(waitUntil { self.value("welcome.notifications.status") == "allowed" })
        XCTAssertEqual(recorded("notification-requests.txt"), ["request"])
        XCTAssertFalse(app.buttons["welcome.notifications.allow"].exists)
    }

    func testAnAlreadyAllowedPermissionIsReportedAndNeverAskedAgain() {
        launchWithWelcome(notifications: "allowed")
        tap("welcome.continue")
        XCTAssertTrue(waitUntil { self.value("welcome.notifications.status") == "allowed" })
        XCTAssertFalse(app.buttons["welcome.notifications.allow"].exists, "an allowed permission must not offer the prompt")
        XCTAssertFalse(app.buttons["welcome.notifications.openSystemSettings"].exists)
        tap("welcome.continue"); tap("welcome.done")
        XCTAssertTrue(recorded("notification-requests.txt").isEmpty, "nothing may be requested when already allowed")
    }

    func testADeniedPermissionOffersSystemSettingsInsteadOfAPrompt() {
        launchWithWelcome(notifications: "denied")
        tap("welcome.continue")
        XCTAssertTrue(waitUntil { self.value("welcome.notifications.status") == "denied" })
        XCTAssertFalse(app.buttons["welcome.notifications.allow"].exists)
        app.buttons["welcome.notifications.openSystemSettings"].click()
        XCTAssertTrue(waitUntil { self.recorded("system-settings-opened.txt") == ["opened"] })
        XCTAssertTrue(recorded("notification-requests.txt").isEmpty)
        shot("welcome-2-denied", of: welcomeWindow)
    }

    func testLaunchAtLoginIsAnUncheckedOptionAndNothingIsRegisteredUnlessTheUserChecksIt() {
        launchWithWelcome()
        tap("welcome.continue"); tap("welcome.continue")
        XCTAssertFalse(isOn("welcome.launchAtLogin"), "Launch at login must start unchecked")
        tap("welcome.done")
        XCTAssertTrue(waitForDisappearance(welcomeWindow))
        XCTAssertTrue(recorded("login-item-calls.txt").isEmpty, "finishing the welcome must not register the login item")

        // Opted in on purpose: only then does it register.
        app.terminate()
        launchEnvironment = [:]
        launch(extraArguments: ["-UITestShowWelcome"], environment: ["JOINER_UITEST_NOTIFICATIONS": "allowed"])
        XCTAssertTrue(welcomeWindow.waitForExistence(timeout: 10))
        tap("welcome.continue"); tap("welcome.continue")
        el("welcome.launchAtLogin").click()
        XCTAssertTrue(waitUntil { self.isOn("welcome.launchAtLogin") })
        XCTAssertEqual(recorded("login-item-calls.txt"), ["register"])
    }

    func testTheWelcomeIsShownOnlyOnceAcrossLaunches() {
        launchWithWelcome(notifications: "allowed")
        tap("welcome.continue"); tap("welcome.continue"); tap("welcome.done")
        XCTAssertTrue(waitForDisappearance(welcomeWindow), "Done did not close the welcome")
        relaunch()
        XCTAssertFalse(welcomeWindow.waitForExistence(timeout: 3), "the welcome came back on the second launch")
    }

    func testClosingTheWelcomeEarlyCountsAsSeen() {
        launchWithWelcome()
        welcomeWindow.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(waitForDisappearance(welcomeWindow), "Cmd+W did not close the welcome")
        XCTAssertTrue(recorded("notification-requests.txt").isEmpty, "closing must not trigger the permission prompt")
        relaunch()
        XCTAssertFalse(welcomeWindow.waitForExistence(timeout: 3), "a closed welcome must not nag on the next launch")
    }

    func testTheWelcomeCanBeOpenedAgainFromSettingsAtTheFirstStep() {
        launch()                                                                 // the welcome has been seen
        XCTAssertFalse(welcomeWindow.exists)
        openSettings()
        el("settings.showWelcome").click()
        XCTAssertTrue(welcomeWindow.waitForExistence(timeout: 10), "Show welcome again did nothing")
        XCTAssertEqual(label("welcome.progress"), "Step 1 of 3")
    }

    func testTheWelcomeLeadsToSettingsFromTheLastStep() {
        launchWithWelcome(notifications: "allowed")
        tap("welcome.continue"); tap("welcome.continue")
        tap("welcome.openSettings")
        XCTAssertTrue(settingsWindow.waitForExistence(timeout: 10))
    }
}
