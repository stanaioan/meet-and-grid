import XCTest

/// Screenshots of the Dashboard in both themes, with the default colors and with custom ones (the scripted appearance is the same
/// JSON Settings > Appearance stores). Fixed clock: Tuesday 2026-03-10 14:30. Fakes only: no real data, calendar or microphone.
final class DashboardScreenshotUITests: JoinerUITestCase {
    static let meetings: [SeedMeeting] = [
        SeedMeeting(title: "Standup", start: "2026-03-10T09:00:00", minutes: 15, importance: "high",
                    link: "https://example.zoom.us/j/123456789", autoJoin: true),
        SeedMeeting(title: "Budget check", start: "2026-03-10T11:00:00", minutes: 30),
        SeedMeeting(title: "Design review", start: "2026-03-10T15:00:00", minutes: 45,
                    link: "https://meet.google.com/abc-defg-hij", autoJoin: true),
        SeedMeeting(title: "Vendor call", start: "2026-03-10T16:30:00", minutes: 30, importance: "low",
                    link: "https://teams.microsoft.com/l/meetup-join/abc"),
        SeedMeeting(title: "Sprint planning", start: "2026-03-11T10:00:00", minutes: 60, importance: "high",
                    link: "https://meet.google.com/abc-defg-hij"),
        SeedMeeting(title: "Lunch with Ana", start: "2026-03-12T13:00:00", minutes: 60, importance: "low"),
        SeedMeeting(title: "Run club", start: "2026-03-14T10:00:00", minutes: 60, importance: "low"),
        SeedMeeting(title: "Quarterly review", start: "2026-03-16T09:30:00", minutes: 90, importance: "high",
                    link: "https://example.zoom.us/j/987654321", autoJoin: true),
        SeedMeeting(title: "One-on-one", start: "2026-03-17T15:00:00", minutes: 30,
                    link: "https://meet.google.com/abc-defg-hij"),
    ]

    /// Custom colors chosen to exercise the contrast rule: a dark card in the light theme and a pale card in the dark theme.
    static let custom = ##"""
        {"mode":"%@","light":{"accent":"#8E3B9E","greeting":"#2F4858","importanceLow":"#4E8D7C","importanceMedium":"#3A6EA5","importanceHigh":"#C2185B"},"dark":{"accent":"#F28C28","greeting":"#E9D8A6","importanceLow":"#7FB7A4","importanceMedium":"#8AB4F8","importanceHigh":"#FF80AB"}}
        """##

    private func launchDashboard(mode: String, customColors: Bool) {
        let appearance = customColors ? String(format: Self.custom, mode) : #"{"mode":"\#(mode)"}"#
        launch(meetings: Self.meetings, environment: ["JOINER_UITEST_APPEARANCE": appearance])
    }

    private var dashboard: XCUIElement { app.windows["dashboard.window"] }

    func testLightThemeWithDefaultColors() {
        launchDashboard(mode: "light", customColors: false)
        shot("dashboard-light-default", of: dashboard)
        openCalendar()
        shot("calendar-light-default", of: dashboard)
    }

    func testDarkThemeWithDefaultColors() {
        launchDashboard(mode: "dark", customColors: false)
        shot("dashboard-dark-default", of: dashboard)
        openCalendar()
        shot("calendar-dark-default", of: dashboard)
    }

    func testLightThemeWithCustomColors() {
        launchDashboard(mode: "light", customColors: true)
        shot("dashboard-light-custom", of: dashboard)
        openCalendar()
        shot("calendar-light-custom", of: dashboard)
    }

    func testDarkThemeWithCustomColors() {
        launchDashboard(mode: "dark", customColors: true)
        shot("dashboard-dark-custom", of: dashboard)
        openCalendar()
        shot("calendar-dark-custom", of: dashboard)
    }

    /// Settings > Appearance in both themes, with custom colors (the previews show the text switching to stay readable).
    func testAppearanceSettingsInBothThemes() {
        launchDashboard(mode: "dark", customColors: true)
        let window = openSettings()
        let reset = app.buttons["settings.appearance.reset"]
        for _ in 0..<6 where !reset.isHittable { window.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -200) }
        shot("settings-appearance-dark-custom", of: window)
        segment("Light", in: "settings.appearance.theme").click()
        XCTAssertTrue(waitUntil { self.text(self.app.textFields["settings.appearance.greeting.hex"]) == "#2F4858" })
        shot("settings-appearance-light-custom", of: window)
    }
}
