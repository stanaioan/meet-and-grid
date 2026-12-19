import Foundation
import ServiceManagement
import Testing
@testable import Joiner

@MainActor
struct LoginItemTests {
    @Test func theSystemStatusIsMappedForEveryCase() {
        #expect(LoginItemStatus(SMAppService.Status.enabled) == .enabled)
        #expect(LoginItemStatus(SMAppService.Status.requiresApproval) == .requiresApproval)
        #expect(LoginItemStatus(SMAppService.Status.notRegistered) == .notRegistered)
        #expect(LoginItemStatus(SMAppService.Status.notFound) == .notFound)
    }

    @Test func itIsOffByDefaultAndCreatingTheModelNeverRegistersAnything() {
        let fake = FakeLoginItem()
        let model = LoginItemModel(service: fake)
        model.refresh()
        #expect(!model.isOn && model.status == .notRegistered)
        #expect(fake.registerCalls == 0 && fake.unregisterCalls == 0)            // never enabled silently
        #expect(model.explanation.hasPrefix("Off."))
    }

    @Test func turningItOnRegistersOnceAndTurningItOffUnregisters() {
        let fake = FakeLoginItem()
        let model = LoginItemModel(service: fake)
        model.setOn(true)
        #expect(fake.registerCalls == 1 && model.isOn && model.status == .enabled)
        #expect(model.explanation.contains("starts automatically"))
        model.setOn(true)                                                        // already on: no second call
        #expect(fake.registerCalls == 1)
        model.setOn(false)
        #expect(fake.unregisterCalls == 1 && !model.isOn && model.status == .notRegistered)
        model.setOn(false)                                                       // already off: nothing to do
        #expect(fake.unregisterCalls == 1)
    }

    @Test func whenApprovalIsNeededItSaysWhereToApproveAndOffersTheSystemSettingsLink() {
        let fake = FakeLoginItem(behavior: .requiresApproval)
        let model = LoginItemModel(service: fake)
        model.setOn(true)
        #expect(model.isOn && model.needsApproval)                               // shown as requested, so it can be turned off
        #expect(model.explanation.contains("System Settings") && model.explanation.contains("Login Items"))
        model.openSystemSettings()
        #expect(fake.openSettingsCalls == 1)
        model.setOn(false)                                                       // and withdrawn again
        #expect(fake.unregisterCalls == 1 && !model.isOn)
    }

    @Test func aFailureIsReportedPlainlyAndTheToggleStaysOff() {
        let fake = FakeLoginItem(behavior: .fail)
        let model = LoginItemModel(service: fake)
        model.setOn(true)
        #expect(!model.isOn && model.status == .notRegistered)
        #expect(model.errorMessage?.contains("Couldn't turn on Launch at login") == true)
        #expect(model.explanation == model.errorMessage)                         // the explanation IS the error
        model.refresh()
        #expect(model.errorMessage == nil && model.explanation.hasPrefix("Off."))
    }

    @Test func aFailureToTurnItOffKeepsItOnAndSaysSo() {
        let fake = FakeLoginItem(status: .enabled, behavior: .fail)
        let model = LoginItemModel(service: fake)
        #expect(model.isOn)
        model.setOn(false)
        #expect(model.isOn && model.errorMessage?.contains("Couldn't turn off") == true)
    }

    @Test func aMissingAppIsExplainedWithAWayOut() {
        let fake = FakeLoginItem(status: .notFound, behavior: .notFound)
        let model = LoginItemModel(service: fake)
        #expect(!model.isOn)
        #expect(model.explanation.contains("Applications folder"))
        model.setOn(true)                                                        // the system refuses: reported, not hidden
        #expect(model.errorMessage != nil && !model.isOn)
    }

    @Test func refreshPicksUpAChangeMadeInSystemSettings() {
        let fake = FakeLoginItem(status: .requiresApproval)
        let model = LoginItemModel(service: fake)
        #expect(model.needsApproval)
        fake.current = .enabled                                                  // the user approved it in System Settings
        model.refresh()
        #expect(model.status == .enabled && !model.needsApproval && model.explanation.contains("starts automatically"))
        fake.current = .notRegistered                                            // ...or removed it there
        model.refresh()
        #expect(!model.isOn)
    }
}
