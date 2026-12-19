import Foundation
import Testing
@testable import Joiner

@MainActor
struct WelcomeModelTests {
    private func settings() -> AppSettings { AppSettings(defaults: .temporary()) }

    @Test func itHasThreeStepsInOrderAndStartsAtTheFirst() {
        let m = WelcomeModel(settings: settings())
        #expect(m.step == .about && m.isFirst && !m.isLast && m.stepNumber == 1 && m.stepCount == 3)
        m.next(); #expect(m.step == .notifications && m.stepNumber == 2)
        m.next(); #expect(m.step == .launchAtLogin && m.isLast)
        m.next(); #expect(m.step == .launchAtLogin)                              // no step beyond the last
        m.back(); m.back(); #expect(m.step == .about)
        m.back(); #expect(m.step == .about)                                       // none before the first
    }

    @Test func everyStepHasATitleAndTheFirstNamesTheApp() {
        for step in WelcomeModel.Step.allCases { #expect(!step.title.isEmpty) }
        #expect(WelcomeModel.Step.about.title.contains(AppInfo.displayName))
    }

    @Test func finishingMarksItSeenAndNotifiesTheOwner() {
        let s = settings()
        let m = WelcomeModel(settings: s)
        var finished = 0
        m.onFinished = { finished += 1 }
        #expect(!s.welcomeCompleted)
        m.finish()
        #expect(s.welcomeCompleted && finished == 1)
    }

    @Test func openingItAgainStartsAtTheFirstStepAndKeepsTheSeenFlag() {
        let s = settings()
        let m = WelcomeModel(settings: s)
        m.next(); m.next(); m.finish()
        m.restart()
        #expect(m.step == .about && s.welcomeCompleted)
    }

    @Test func theDebugResetMakesItShowAgainAtTheNextLaunch() {
        let s = settings()
        s.setWelcomeCompleted(true)
        s.resetWelcome()
        #expect(!s.welcomeCompleted)
    }

    @Test func stepsAndFinishNeverTouchTheLoginItemOrThePermission() async {
        let login = FakeLoginItem()
        let loginModel = LoginItemModel(service: login)
        let permission = CountingPermission()
        let permissionModel = NotificationPermissionModel(service: permission)
        let m = WelcomeModel(settings: settings())
        m.next(); m.next(); m.finish(); m.restart()
        await permissionModel.refresh()                                           // what the notifications step does on appearing
        #expect(login.registerCalls == 0 && login.unregisterCalls == 0 && !loginModel.isOn)
        #expect(permission.requests == 0)                                         // reading the status never shows the prompt
    }

    @Test func theSystemPromptIsOnlyEverRequestedFromThePermissionServiceNotAtLaunch() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Joiner", isDirectory: true)
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" }
        var callers: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.split(separator: "\n").contains(where: { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") && $0.contains("requestAuthorization(") }) {
                callers.append(file.lastPathComponent)
            }
        }
        #expect(callers == ["NotificationPermission.swift"], "only the user-triggered permission service may ask: \(callers)")
    }

    @Test func allowingLaterSchedulesRemindersAtOnceButOnlyOnTheTransition() async {
        let permission = CountingPermission(status: .notDetermined)
        let model = NotificationPermissionModel(service: permission)
        var scheduled = 0
        model.onBecameAllowed = { scheduled += 1 }
        await model.refresh()
        #expect(scheduled == 0)                                                   // not allowed yet
        await model.requestIfNeeded()
        #expect(scheduled == 1 && model.status == .allowed)
        await model.refresh(); await model.refresh()
        #expect(scheduled == 1)                                                   // unchanged status: no extra scheduling
        permission.set(.denied); await model.refresh()
        permission.set(.allowed); await model.refresh()
        #expect(scheduled == 2)                                                   // allowed again in System Settings
    }

    @Test func theRemindersOffHintShowsOnlyWhenPermissionBlocksThem() async {
        for (status, blocked) in [(NotificationPermission.notDetermined, true), (.denied, true), (.allowed, false), (.allowedButAlertsOff, false)] {
            let m = NotificationPermissionModel(service: CountingPermission(status: status))
            #expect(!m.remindersBlocked)                                           // unknown until the first read: no false alarm
            await m.refresh()
            #expect(m.remindersBlocked == blocked, "status \(status)")
        }
    }
}

private final class CountingPermission: NotificationPermissionControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var status: NotificationPermission
    private(set) var requests = 0
    init(status: NotificationPermission = .notDetermined) { self.status = status }
    func currentStatus() async -> NotificationPermission { lock.withLock { status } }
    func request() async -> NotificationPermission {
        lock.withLock { requests += 1; if status == .notDetermined { status = .allowed }; return status }
    }
    @MainActor func openSystemSettings() {}
    func set(_ s: NotificationPermission) { lock.withLock { status = s } }
}
