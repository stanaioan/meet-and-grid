import Foundation
import Testing
@testable import Joiner

/// Settings > Appearance: what is stored, where, and what is never stored or reported.
@MainActor
struct AppearanceSettingsTests {
    private let purple = RGBColor(hex: "#6A2C91")!
    private let teal = RGBColor(hex: "#1F7A78")!

    @Test func defaultsComeFromTheTokens() {
        let s = AppearanceSettings(defaults: .temporary())
        #expect(s.mode == .system && !s.hasCustomColors)
        #expect(s.palette(for: .light) == DesignTokens.Palettes.light)
        #expect(s.palette(for: .dark) == DesignTokens.Palettes.dark)
    }

    @Test func eachThemeHasItsOwnColorsAndOnlyTheFiveRolesChange() {
        let d = UserDefaults.temporary()
        let s = AppearanceSettings(defaults: d)
        s.setColor(purple, for: .greeting, variant: .light)
        s.setColor(teal, for: .importanceHigh, variant: .dark)
        #expect(s.color(.greeting, for: .light) == purple)
        #expect(s.color(.greeting, for: .dark) == DesignTokens.Palettes.dark.greeting, "a light-theme color must not leak into dark")
        #expect(s.color(.importanceHigh, for: .dark) == teal)
        #expect(s.palette(for: .light).background == DesignTokens.Palettes.light.background)
        #expect(s.palette(for: .light).textPrimary == DesignTokens.Palettes.light.textPrimary)

        let again = AppearanceSettings(defaults: d)                              // "relaunch"
        #expect(again.color(.greeting, for: .light) == purple && again.color(.importanceHigh, for: .dark) == teal)
    }

    @Test func choosingTheDefaultColorStoresNoOverride() {
        let s = AppearanceSettings(defaults: .temporary())
        s.setColor(purple, for: .accent, variant: .light)
        #expect(s.isCustomized(.accent, for: .light))
        s.setColor(DesignTokens.Palettes.light.accent, for: .accent, variant: .light)
        #expect(!s.isCustomized(.accent, for: .light) && !s.hasCustomColors)
    }

    @Test func resetClearsTheColorsOfBothThemesAndKeepsTheThemeChoice() {
        let d = UserDefaults.temporary()
        let s = AppearanceSettings(defaults: d)
        s.setMode(.dark)
        for role in ColorRole.allCases {
            s.setColor(purple, for: role, variant: .light)
            s.setColor(teal, for: role, variant: .dark)
        }
        s.resetColors()
        #expect(s.mode == .dark && !s.hasCustomColors)
        #expect(s.palette(for: .light) == DesignTokens.Palettes.light && s.palette(for: .dark) == DesignTokens.Palettes.dark)
        let again = AppearanceSettings(defaults: d)
        #expect(again.mode == .dark && !again.hasCustomColors)
    }

    @Test func theModeIsStoredAndReported() {
        let d = UserDefaults.temporary()
        let s = AppearanceSettings(defaults: d)
        var calls = 0
        s.onModeChanged = { calls += 1 }
        s.setMode(.light)
        s.setMode(.light)                                                           // no change, no call
        s.setMode(.dark)
        #expect(calls == 2)
        #expect(AppearanceSettings(defaults: d).mode == .dark)
    }

    @Test func unreadableOrUnknownStoredValuesFallBackToTheDefaults() {
        let d = UserDefaults.temporary()
        d.set("not json", forKey: AppearanceSettings.key)
        #expect(AppearanceSettings(defaults: d).preferences == AppearancePreferences())
        d.set(##"{"mode":"sepia","light":{"greeting":"#12345","accent":"#335577","background":"#000000"},"dark":{"nope":"#FFFFFF"}}"##,
              forKey: AppearanceSettings.key)
        let s = AppearanceSettings(defaults: d)
        #expect(s.mode == .system)
        #expect(s.preferences.light == [.accent: RGBColor(hex: "#335577")!], "only valid colors of known roles are kept")
        #expect(s.preferences.dark.isEmpty)
    }

    @Test func storedAsOneSmallJSONStringUnderItsOwnKey() throws {
        let d = UserDefaults.temporary()
        let s = AppearanceSettings(defaults: d)
        s.setMode(.dark)
        s.setColor(purple, for: .greeting, variant: .light)
        let stored = try #require(d.string(forKey: AppearanceSettings.key))
        #expect(stored == ##"{"dark":{},"light":{"greeting":"#6A2C91"},"mode":"dark"}"##)
        #expect(AppearancePreferences(json: stored) == s.preferences)
    }

    /// Copy diagnostics is built from the log only; appearance changes are never logged, so they cannot appear there.
    @Test func appearanceNeverReachesCopyDiagnostics() throws {
        let dir = TestHost.dataDirectory.appendingPathComponent("diag-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let log = DiagnosticLog(directory: dir)
        let previous = DiagnosticLog.current
        DiagnosticLog.current = log
        defer { DiagnosticLog.current = previous }
        log.append(category: "preflight", "a line from before")

        let s = AppearanceSettings(defaults: .temporary())
        s.setMode(.dark)
        s.setColor(purple, for: .greeting, variant: .dark)
        s.resetColors()
        s.setColor(teal, for: .accent, variant: .light)

        let text = DiagnosticsReport.current(log: log).text
        #expect(text.contains("a line from before"))
        for needle in ["6A2C91", "1F7A78", "appearance", AppearanceSettings.key] {
            #expect(!text.lowercased().contains(needle.lowercased()), "\(needle) is in the diagnostics")
        }
    }
}

/// Which theme's colors Settings edits first: the theme in effect.
struct AppearanceSectionChoiceTests {
    @Test func theEditedColorsFollowTheThemeInEffect() {
        #expect(AppearanceSection.variant(for: .light, systemIsDark: true) == .light)
        #expect(AppearanceSection.variant(for: .dark, systemIsDark: false) == .dark)
        #expect(AppearanceSection.variant(for: .system, systemIsDark: true) == .dark)
        #expect(AppearanceSection.variant(for: .system, systemIsDark: false) == .light)
    }
}
