import AppKit
import SwiftUI
import Testing
import UserNotifications
@testable import Joiner

private final class FakePermission: NotificationPermissionControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var status: NotificationPermission
    private let answer: NotificationPermission
    private(set) var requests = 0
    private(set) var opened = 0
    init(_ status: NotificationPermission, answer: NotificationPermission = .allowed) { self.status = status; self.answer = answer }
    func currentStatus() async -> NotificationPermission { lock.withLock { status } }
    func request() async -> NotificationPermission {
        lock.withLock { requests += 1; if status == .notDetermined { status = answer }; return status }
    }
    @MainActor func openSystemSettings() { opened += 1 }
    func set(_ s: NotificationPermission) { lock.withLock { status = s } }
}

@MainActor
struct NotificationPermissionModelTests {
    @Test func theSystemStatusIsMappedForEveryAuthorizationAndAlertStyle() {
        #expect(NotificationPermission.from(authorization: .notDetermined, alertStyle: .none) == .notDetermined)
        #expect(NotificationPermission.from(authorization: .denied, alertStyle: .banner) == .denied)
        for auth in [UNAuthorizationStatus.authorized, .provisional] {
            #expect(NotificationPermission.from(authorization: auth, alertStyle: .banner) == .allowed)
            #expect(NotificationPermission.from(authorization: auth, alertStyle: .alert) == .allowed)
            #expect(NotificationPermission.from(authorization: auth, alertStyle: .none) == .allowedButAlertsOff)
        }
    }

    @Test func beforeTheFirstReadItSaysCheckingAndShowsNoButtons() {
        let m = NotificationPermissionModel(service: FakePermission(.denied))
        #expect(m.status == nil && m.statusText == "Checking…" && m.statusKey == "checking")
        #expect(!m.showsAllow && !m.showsOpenSystemSettings)
    }

    @Test func eachStatusHasAClearTextAndTheRightButtons() async {
        let cases: [(NotificationPermission, key: String, allow: Bool, settings: Bool, text: String)] = [
            (.notDetermined, "not-determined", true, false, "Not asked yet"),
            (.allowed, "allowed", false, false, "Allowed. Reminders appear"),
            (.allowedButAlertsOff, "alerts-off", false, true, "alerts are set to None"),
            (.denied, "denied", false, true, "Not allowed"),
        ]
        for c in cases {
            let m = NotificationPermissionModel(service: FakePermission(c.0))
            await m.refresh()
            #expect(m.statusKey == c.key && m.showsAllow == c.allow && m.showsOpenSystemSettings == c.settings)
            #expect(m.statusText.contains(c.text))
        }
        let denied = NotificationPermissionModel(service: FakePermission(.denied))
        await denied.refresh()
        #expect(denied.statusText.contains("System Settings > Notifications"))
    }

    @Test func theSystemPromptIsShownOnlyWhenTheSystemHasNotBeenAsked() async {
        for (start, expectedRequests) in [(NotificationPermission.notDetermined, 1), (.allowed, 0), (.denied, 0), (.allowedButAlertsOff, 0)] {
            let fake = FakePermission(start)
            let m = NotificationPermissionModel(service: fake)
            await m.requestIfNeeded()
            #expect(fake.requests == expectedRequests, "start=\(start)")
            #expect(m.status == (start == .notDetermined ? .allowed : start))   // already decided: reported as is, never re-asked
        }
    }

    @Test func aRefusalAtThePromptEndsUpAsDeniedWithAWayToChangeIt() async {
        let m = NotificationPermissionModel(service: FakePermission(.notDetermined, answer: .denied))
        await m.requestIfNeeded()
        #expect(m.status == .denied && m.showsOpenSystemSettings && !m.showsAllow)
    }

    @Test func refreshPicksUpAChangeMadeInSystemSettings() async {
        let fake = FakePermission(.denied)
        let m = NotificationPermissionModel(service: fake)
        await m.refresh()
        #expect(m.statusKey == "denied")
        fake.set(.allowed)
        await m.refresh()
        #expect(m.statusKey == "allowed" && !m.showsOpenSystemSettings)
    }

    @Test func theButtonOpensSystemSettingsAndTheLinkPointsAtNotifications() {
        let fake = FakePermission(.denied)
        NotificationPermissionModel(service: fake).openSystemSettings()
        #expect(fake.opened == 1)
        #expect(SystemNotificationPermission.settingsURL.absoluteString.hasPrefix("x-apple.systempreferences:"))
        #expect(SystemNotificationPermission.settingsURL.absoluteString.contains("Notifications"))
    }
}

private final class RecordingPasteboard: PasteboardWriting {
    private(set) var writes: [String] = []
    func write(_ text: String) { writes.append(text) }
}

@MainActor
struct DiagnosticsModelTests {
    private func rig() -> (DiagnosticsModel, DiagnosticLog, RecordingPasteboard, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("joiner-dm-" + UUID().uuidString)
        let log = DiagnosticLog(directory: dir)
        let pb = RecordingPasteboard()
        return (DiagnosticsModel(log: { log }, pasteboard: pb, now: { Date(timeIntervalSince1970: 1_800_000_000) }), log, pb, dir)
    }

    @Test func nothingIsCopiedUntilThePreviewIsConfirmedAndTheCopyIsExactlyThePreview() {
        let (m, log, pb, dir) = rig(); defer { try? FileManager.default.removeItem(at: dir) }
        log.append(category: "preflight", "mute ok device='Mic' uid=abc")
        m.showPreview()
        #expect(pb.writes.isEmpty)                                  // showing the preview copies nothing
        let shown = try! #require(m.preview)
        #expect(shown.contains("mute ok"))
        log.append(category: "preflight", "a line that arrives after the preview was built")
        m.copyPreview()
        #expect(pb.writes == [shown])                               // byte-for-byte what was shown, not a fresh report
        #expect(!pb.writes[0].contains("arrives after"))
        #expect(m.preview == nil && m.message == "Diagnostics copied.")
    }

    @Test func cancellingTheCopyCopiesNothing() {
        let (m, _, pb, dir) = rig(); defer { try? FileManager.default.removeItem(at: dir) }
        m.showPreview()
        m.cancelPreview()
        m.copyPreview()                                             // nothing to copy any more
        #expect(pb.writes.isEmpty && m.preview == nil)
    }

    @Test func deletingRemovesTheLogsClosesAnyPreviewAndUpdatesTheSize() {
        let (m, log, _, dir) = rig(); defer { try? FileManager.default.removeItem(at: dir) }
        log.append(category: "reminders", "scheduled 2")
        m.refreshSize()
        #expect(m.logBytes > 0 && m.sizeText.contains("Stored on this Mac only"))
        m.showPreview()
        m.deleteLogs()
        #expect(log.totalBytes == 0 && m.logBytes == 0 && m.preview == nil)
        #expect(m.sizeText == "No diagnostic logs on this Mac." && m.message == "Diagnostic logs deleted.")
        m.showPreview()
        #expect(m.preview?.contains("(nothing recorded)") == true)  // the next report starts empty
    }

    @Test func withoutALogItStillWorks() {
        let pb = RecordingPasteboard()
        let m = DiagnosticsModel(log: { nil }, pasteboard: pb)
        m.showPreview(); m.copyPreview(); m.deleteLogs()
        #expect(pb.writes.count == 1 && m.logBytes == 0)
    }
}

@MainActor
struct PopoverFooterTests {
    private func idealSize() -> CGSize {
        let view = PopoverFooter(onOpenDashboard: {}, onOpenSettings: {}, onQuit: {}).fixedSize()
        let host = NSHostingView(rootView: view)
        return host.fittingSize
    }

    @Test func quitSettingsAndDashboardAllFitInThePopoverWidth() {
        // The popover is 320 pt wide with 12 pt padding on each side.
        let width = idealSize().width
        #expect(width > 150, "the measurement is meaningless: \(width) pt")   // guards against a vacuous pass
        #expect(width <= 296, "footer needs \(width) pt")
    }

    @Test func eachButtonCallsItsOwnAction() {
        var calls: [String] = []
        let footer = PopoverFooter(onOpenDashboard: { calls.append("dashboard") }, onOpenSettings: { calls.append("settings") },
                                   onQuit: { calls.append("quit") })
        footer.onOpenDashboard(); footer.onOpenSettings(); footer.onQuit()
        #expect(calls == ["dashboard", "settings", "quit"])
    }
}
