import XCTest

/// The Settings window, driven in `-UITestMode`: the login item, notification permission and the pasteboard are scripted
/// doubles (see `FakeLoginItem`, `FakeNotificationPermission`, `FilePasteboard`), so nothing real is ever changed.
final class SettingsUITests: JoinerUITestCase {
    func testSettingsOpensFromTheToolbarAndShowsEverySectionWithItsDefaults() {
        launch(environment: ["JOINER_UITEST_NOTIFICATIONS": "allowed"])
        let window = openSettings()
        for id in ["settings.launchAtLogin", "settings.countdown", "settings.grace", "settings.preflightDefault",
                   "settings.preflightDefault.help", "settings.shortcut", "settings.restoreMic",
                   "settings.notifications.status", "settings.version", "settings.copyDiagnostics", "settings.deleteLogs",
                   "settings.showWelcome"] {
            XCTAssertTrue(el(id).exists, "\(id) is missing from Settings")
        }
        XCTAssertFalse(isOn("settings.launchAtLogin"), "Launch at login must be OFF by default")
        XCTAssertEqual(value("settings.countdown"), "15")
        XCTAssertEqual(value("settings.grace"), "60")
        XCTAssertEqual(value("settings.preflightDefault"), "followAutoJoin")
        XCTAssertTrue(label("settings.preflightDefault.help").contains("only if Auto-join is on"), label("settings.preflightDefault.help"))
        XCTAssertEqual(label("settings.shortcut"), "⌃⌥M")
        XCTAssertFalse(app.buttons["settings.launchAtLogin.openSystemSettings"].exists)
        XCTAssertTrue(recorded("login-item-calls.txt").isEmpty, "opening Settings must not touch the login item")
        shot("settings-defaults", of: window)
    }

    func testCommandCommaOpensSettingsFromTheDashboardAndOnlyOneWindowExists() {
        launch()
        XCTAssertFalse(settingsWindow.exists)
        app.windows["dashboard.window"].typeKey(",", modifierFlags: .command)
        XCTAssertTrue(settingsWindow.waitForExistence(timeout: 10), "Cmd+, did not open Settings")
        app.windows["dashboard.window"].buttons["toolbar.settings"].click()       // again: the same window, not a second one
        XCTAssertEqual(app.windows.matching(identifier: "settings.window").count, 1)
    }

    // MARK: Launch at login

    func testLaunchAtLoginChangesOnlyWhenTheUserFlipsTheSwitch() {
        launch()
        openSettings()
        XCTAssertFalse(isOn("settings.launchAtLogin"))
        XCTAssertTrue(recorded("login-item-calls.txt").isEmpty)
        el("settings.launchAtLogin").click()
        XCTAssertTrue(waitUntil { self.isOn("settings.launchAtLogin") })
        XCTAssertEqual(recorded("login-item-calls.txt"), ["register"])
        XCTAssertTrue(label("settings.launchAtLogin.explanation").contains("starts automatically"))
        el("settings.launchAtLogin").click()
        XCTAssertTrue(waitUntil { !self.isOn("settings.launchAtLogin") })
        XCTAssertEqual(recorded("login-item-calls.txt"), ["register", "unregister"])
    }

    func testWhenTheSystemNeedsApprovalSettingsSaysSoAndOpensLoginItems() {
        launch(environment: ["JOINER_UITEST_LOGIN_ITEM": "requiresApproval"])
        let window = openSettings()
        el("settings.launchAtLogin").click()
        XCTAssertTrue(waitUntil { self.isOn("settings.launchAtLogin") })
        XCTAssertTrue(label("settings.launchAtLogin.explanation").contains("Login Items"), label("settings.launchAtLogin.explanation"))
        let open = app.buttons["settings.launchAtLogin.openSystemSettings"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        shot("settings-login-needs-approval", of: window)
        open.click()
        XCTAssertTrue(waitUntil { self.recorded("login-item-calls.txt").contains("openSystemSettings") })
    }

    func testAFailureToRegisterIsShownAndTheSwitchStaysOff() {
        launch(environment: ["JOINER_UITEST_LOGIN_ITEM": "fail"])
        let window = openSettings()
        el("settings.launchAtLogin").click()
        XCTAssertTrue(waitUntil { self.label("settings.launchAtLogin.explanation").contains("Couldn't turn on Launch at login") },
                      label("settings.launchAtLogin.explanation"))
        XCTAssertFalse(isOn("settings.launchAtLogin"))
        shot("settings-login-failed", of: window)
    }

    func testAMissingAppIsExplainedWhenSettingsOpens() {
        launch(environment: ["JOINER_UITEST_LOGIN_ITEM": "notFound"])
        openSettings()
        XCTAssertTrue(label("settings.launchAtLogin.explanation").contains("Applications folder"), label("settings.launchAtLogin.explanation"))
        XCTAssertFalse(isOn("settings.launchAtLogin"))
    }

    // MARK: Auto-join and pre-flight

    func testTheAutoJoinTimingsAreSavedAndSurviveARelaunch() {
        launch()
        openSettings()
        choose("30 seconds", in: "settings.countdown")
        XCTAssertTrue(waitUntil { self.value("settings.countdown") == "30" })
        choose("120 seconds", in: "settings.grace")
        XCTAssertTrue(waitUntil { self.value("settings.grace") == "120" })
        relaunch()
        openSettings()
        XCTAssertEqual(value("settings.countdown"), "30")
        XCTAssertEqual(value("settings.grace"), "120")
    }

    func testThePreflightDefaultHasOneLineOfHelpThatFollowsTheChoiceAndDecidesNewMeetings() {
        launch()
        let window = openSettings()
        let radios = app.radioButtons
        XCTAssertTrue(radios["Follow Auto-join"].exists && radios["Always on"].exists && radios["Always off"].exists,
                      "the three choices must be visible at once: \(radios.allElementsBoundByIndex.map(\.label))")
        radios["Always on"].click()
        XCTAssertTrue(waitUntil { self.label("settings.preflightDefault.help").contains("always start with Pre-flight on") },
                      label("settings.preflightDefault.help"))
        shot("settings-preflight-always-on", of: window)

        closeSettings()
        openNewMeetingEditor()
        XCTAssertTrue(isOn("editor.preflight"), "a new meeting must start with Pre-flight on")
        XCTAssertFalse(isOn("editor.autoJoin"), "...independently of Auto-join")
        app.buttons["editor.cancel"].click()

        openSettings()
        app.radioButtons["Always off"].click()
        XCTAssertTrue(waitUntil { self.label("settings.preflightDefault.help").contains("always start with Pre-flight off") })
        closeSettings()
        openNewMeetingEditor()
        XCTAssertFalse(isOn("editor.preflight"))
        el("editor.autoJoin").click()
        XCTAssertFalse(isOn("editor.preflight"), "Always off must not follow Auto-join")
    }

    func testRestoreMicrophoneIsReachableFromSettings() {
        launch()
        openSettings()
        el("settings.restoreMic").click()
        XCTAssertTrue(el("settings.restoreMic.message").waitForExistence(timeout: 10), "no result message after Restore microphone now")
    }

    // MARK: Notifications

    func testNotificationStatusIsShownForEveryPermissionWithTheRightButtons() {
        let cases: [(env: String, key: String, allow: Bool, open: Bool)] = [
            ("allowed", "allowed", false, false), ("alertsOff", "alerts-off", false, true),
            ("denied", "denied", false, true), ("notDetermined", "not-determined", true, false),
        ]
        for c in cases {
            launchEnvironment = [:]
            launch(environment: ["JOINER_UITEST_NOTIFICATIONS": c.env])
            let window = openSettings()
            XCTAssertTrue(waitUntil { self.value("settings.notifications.status") == c.key }, "\(c.env): \(value("settings.notifications.status"))")
            XCTAssertEqual(app.buttons["settings.notifications.allow"].exists, c.allow, c.env)
            XCTAssertEqual(app.buttons["settings.notifications.openSystemSettings"].exists, c.open, c.env)
            shot("settings-notifications-\(c.env)", of: window)
            XCTAssertTrue(recorded("notification-requests.txt").isEmpty, "\(c.env): opening Settings must never show the system prompt")
            app.terminate()
            try? FileManager.default.removeItem(at: dataDir.appendingPathComponent("system-settings-opened.txt"))
        }
    }

    func testWhenDeniedTheButtonOpensSystemSettingsNotifications() {
        launch(environment: ["JOINER_UITEST_NOTIFICATIONS": "denied"])
        openSettings()
        // This element carries an explicit value (the status key), so its text is the label.
        XCTAssertTrue(el("settings.notifications.status").label.contains("System Settings"), el("settings.notifications.status").label)
        app.buttons["settings.notifications.openSystemSettings"].click()
        XCTAssertTrue(waitUntil { self.recorded("system-settings-opened.txt") == ["opened"] })
        XCTAssertTrue(recorded("notification-requests.txt").isEmpty, "a denied permission must never be asked again")
    }

    func testAllowingFromSettingsAsksOnceAndUpdatesTheStatus() {
        launch(environment: ["JOINER_UITEST_NOTIFICATIONS": "notDetermined"])
        openSettings()
        app.buttons["settings.notifications.allow"].click()
        XCTAssertTrue(waitUntil { self.value("settings.notifications.status") == "allowed" })
        XCTAssertEqual(recorded("notification-requests.txt"), ["request"])
        XCTAssertFalse(app.buttons["settings.notifications.allow"].exists)
    }

    // MARK: Diagnostics

    func testDiagnosticsAreShownBeforeCopyingCopiedExactlyAsShownAndCanBeDeleted() {
        launch()
        let window = openSettings()
        el("settings.restoreMic").click()                                         // writes a few lines to the local log
        XCTAssertTrue(el("settings.restoreMic.message").waitForExistence(timeout: 10))

        el("settings.copyDiagnostics").click()
        let preview = el("settings.diagnostics.preview")
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "no preview before copying")
        XCTAssertNil(recordedText("pasteboard.txt"), "showing the preview must copy nothing")
        let shown = (preview.value as? String) ?? preview.label
        XCTAssertTrue(shown.contains("diagnostics"), shown)
        XCTAssertTrue(shown.contains("App:") && shown.contains("macOS:"), shown)
        XCTAssertTrue(shown.contains("== preflight") && shown.contains("== reminders"), shown)
        XCTAssertTrue(shown.contains("Contains no meeting titles or links"), shown)
        shot("settings-diagnostics-preview", of: window)

        app.buttons["settings.diagnostics.cancel"].click()                       // cancel: still nothing copied
        XCTAssertTrue(waitForDisappearance(preview))
        XCTAssertNil(recordedText("pasteboard.txt"))

        el("settings.copyDiagnostics").click()
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let again = (preview.value as? String) ?? preview.label
        app.buttons["settings.diagnostics.copy"].click()
        XCTAssertTrue(waitUntil { self.recordedText("pasteboard.txt") != nil })
        XCTAssertEqual(recordedText("pasteboard.txt"), again, "the copy must be exactly the previewed text")
        XCTAssertEqual(label("settings.diagnostics.message"), "Diagnostics copied.")

        // The local log exists, and "Delete diagnostic logs" asks first and then removes it.
        let logFile = dataDir.appendingPathComponent("diagnostics/diagnostics.log")
        XCTAssertTrue(FileManager.default.fileExists(atPath: logFile.path), "the diagnostic log was not written")
        el("settings.deleteLogs").click()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "no confirmation before deleting")
        XCTAssertTrue(FileManager.default.fileExists(atPath: logFile.path), "deleted without confirmation")
        confirm.click()
        XCTAssertTrue(waitUntil { self.label("settings.diagnostics.message") == "Diagnostic logs deleted." })
        XCTAssertFalse(FileManager.default.fileExists(atPath: logFile.path))
        XCTAssertTrue(label("settings.diagnostics.size").contains("No diagnostic logs"), label("settings.diagnostics.size"))
    }

    func testTheVersionIsShown() {
        launch()
        openSettings()
        XCTAssertTrue(label("settings.version").range(of: #"^\d+(\.\d+)* \(\d+\)$"#, options: .regularExpression) != nil, label("settings.version"))
    }
}
