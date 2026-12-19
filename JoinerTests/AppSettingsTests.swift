import Foundation
import Testing
@testable import Joiner

@MainActor
struct AppSettingsTests {
    /// A private, empty UserDefaults suite: nothing here can touch the real preferences.
    private func suite() -> UserDefaults { .temporary() }

    @Test func defaultsWhenNothingIsStored() {
        let d = suite()
        let s = AppSettings(defaults: d)
        #expect(s.countdownLeadSeconds == 15 && s.lateWakeGraceSeconds == 60)
        #expect(s.preflightDefault == .followAutoJoin && !s.welcomeCompleted)
        #expect(s.autoJoinTimings == AutoJoinTimings(countdownLead: 15, lateGrace: 60))
        #expect(s.autoJoinTimings == AutoJoinConfig.defaults)
    }

    @Test func everyOfferedChoiceCanBeSetAndSurvivesANewInstance() {
        let d = suite()
        let s = AppSettings(defaults: d)
        for lead in AutoJoinConfig.countdownOptions { #expect(s.setCountdownLead(lead) && s.countdownLeadSeconds == lead) }
        for grace in AutoJoinConfig.graceOptions { #expect(s.setLateWakeGrace(grace) && s.lateWakeGraceSeconds == grace) }
        s.setCountdownLead(30); s.setLateWakeGrace(120); s.setPreflightDefault(.alwaysOn); s.setWelcomeCompleted(true)
        let again = AppSettings(defaults: d)                                  // "relaunch"
        #expect(again.countdownLeadSeconds == 30 && again.lateWakeGraceSeconds == 120)
        #expect(again.preflightDefault == .alwaysOn && again.welcomeCompleted)
    }

    @Test func aValueThatIsNotOneOfTheChoicesIsRejectedAndNothingChanges() {
        let d = suite()
        let s = AppSettings(defaults: d)
        #expect(!s.setCountdownLead(20) && s.countdownLeadSeconds == 15)
        #expect(!s.setCountdownLead(0) && !s.setCountdownLead(-10))
        #expect(!s.setLateWakeGrace(45) && s.lateWakeGraceSeconds == 60)
        #expect(d.object(forKey: AppSettings.Key.countdownLead) == nil)     // nothing was written
    }

    @Test func invalidStoredValuesFallBackToTheDefaults() {
        let d = suite()
        d.set(20, forKey: AppSettings.Key.countdownLead)                       // not an offered choice
        d.set(-5, forKey: AppSettings.Key.lateGrace)
        d.set("bogus", forKey: AppSettings.Key.preflightDefault)
        let s = AppSettings(defaults: d)
        #expect(s.countdownLeadSeconds == 15 && s.lateWakeGraceSeconds == 60 && s.preflightDefault == .followAutoJoin)
        d.set("ten", forKey: AppSettings.Key.countdownLead)                    // wrong type
        #expect(AppSettings(defaults: d).countdownLeadSeconds == 15)
    }

    @Test func differentSuitesAreIsolatedFromEachOtherAndFromTheStandardDefaults() {
        let a = suite(), b = suite()
        AppSettings(defaults: a).setCountdownLead(30)
        #expect(AppSettings(defaults: b).countdownLeadSeconds == 15)
        #expect(UserDefaults.standard.object(forKey: AppSettings.Key.countdownLead) == nil)
    }

    @Test func importChoicesStartEmptyAndSurviveANewInstance() {
        let d = suite(), s = AppSettings(defaults: d)
        #expect(s.importedCalendarIDs.isEmpty && !s.remindWithoutLink)
        var announced = 0
        s.onImportSettingsChanged = { announced += 1 }
        s.setImported(true, calendarID: "a"); s.setImported(true, calendarID: "b"); s.setImported(false, calendarID: "a")
        s.setRemindWithoutLink(true)
        #expect(announced == 4)
        let again = AppSettings(defaults: d)
        #expect(again.importedCalendarIDs == ["b"] && again.remindWithoutLink)
    }

    @Test func welcomeFlagCanBeResetForSettingsAndDebug() {
        let d = suite()
        let s = AppSettings(defaults: d)
        s.setWelcomeCompleted(true)
        s.resetWelcome()
        #expect(!s.welcomeCompleted && !AppSettings(defaults: d).welcomeCompleted)
    }

    @Test func eachPreflightDefaultHasALabelAndAOneLineHelp() {
        for choice in PreflightDefault.allCases {
            #expect(!choice.label.isEmpty && !choice.help.isEmpty && !choice.help.contains("\n"))
        }
        #expect(PreflightDefault.allCases.map(\.label) == ["Follow Auto-join", "Always on", "Always off"])
    }

    // MARK: Pre-flight default for NEW meetings

    @Test func theChosenDefaultDecidesWhatANewMeetingStartsWith() {
        let now = Date()
        var follow = MeetingDraft(newMeetingAt: now, preflightDefault: .followAutoJoin)
        #expect(!follow.preflight)
        follow.autoJoin = true
        #expect(follow.preflight)                                              // follows Auto-join until touched
        follow.setPreflight(false); follow.autoJoin = false; follow.autoJoin = true
        #expect(!follow.preflight)                                             // and the user's choice then wins

        var on = MeetingDraft(newMeetingAt: now, preflightDefault: .alwaysOn)
        #expect(on.preflight)
        on.autoJoin = true; on.autoJoin = false
        #expect(on.preflight)                                                  // independent of Auto-join

        var off = MeetingDraft(newMeetingAt: now, preflightDefault: .alwaysOff)
        #expect(!off.preflight)
        off.autoJoin = true
        #expect(!off.preflight)
        off.setPreflight(true)
        #expect(off.preflight)                                                 // can still be turned on per meeting
    }

    @Test func theDefaultNeverRewritesExistingMeetings() {
        let m = Meeting(title: "a", start: .now, link: URL(string: "https://zoom.us/j/1"), autoJoin: true, preflight: false)
        #expect(MeetingDraft(m).preflight == false)                            // an existing meeting keeps its own value
    }
}

@MainActor
struct TestHostIsolationTests {
    @Test func theAppUnderUnitTestsNeverUsesTheRealPreferencesAndNeverShowsTheWelcome() {
        let defaults = AppDefaults.make()
        let probe = "joiner.tests.probe." + UUID().uuidString
        defaults.set(1, forKey: probe)
        #expect(UserDefaults.standard.object(forKey: probe) == nil)            // not the standard (real) preferences
        defaults.removeObject(forKey: probe)
        #expect(AppDefaults.make().object(forKey: AppSettings.Key.welcomeCompleted) == nil)   // starts empty every time
        // The controller of the test host did not open a welcome window.
        #expect(AppDelegate.controller?.welcomeIsOpenForTesting != true)
    }
}
