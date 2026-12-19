#if DEBUG
import AppKit
import Foundation
import SwiftUI

/// `-UITestMode` (Debug builds only; Release ignores it): used by the XCUITest target.
///
/// Guarantees, all enforced here or in `AppEnvironment`:
/// - the data directory is the scratch directory given in `JOINER_DATA_DIR`; without it the app refuses to start,
///   and it refuses the real `~/Library/Application Support/Joiner`;
/// - CoreAudio and CoreMediaIO are replaced by in-memory fakes (the real microphone is never read or written);
/// - opening a URL is a stub that records the link in a file inside the scratch directory (no browser);
/// - the calendars are scripted (`FakeCalendarReader`);
/// - no notification permission request, no notification delegate, no global shortcut, no signal handlers;
/// - the clock is fixed (`JOINER_UITEST_NOW`, ISO 8601), so "today" and the visible hours are deterministic.
enum UITestMode {
    static var isActive: Bool { ProcessInfo.processInfo.arguments.contains("-UITestMode") }

    /// Called first thing at startup. Exits (does not just warn) if the safety preconditions are not met.
    static func requireSafeScratchDirectory() {
        guard isActive else { return }
        guard JoinerPaths.isSandboxOverrideActive,
              let dir = try? JoinerPaths.supportDirectory() else {
            fatalError("-UITestMode requires JOINER_DATA_DIR (a scratch directory). Refusing to run.")
        }
        let real = JoinerPaths.realSupportDirectory
        guard dir.standardizedFileURL.path != real.standardizedFileURL.path,
              !dir.standardizedFileURL.path.hasPrefix(real.standardizedFileURL.path + "/") else {
            fatalError("-UITestMode refuses to use the real application-support data directory.")
        }
    }

    @MainActor
    static func makeEnvironment() -> AppEnvironment {
        requireSafeScratchDirectory()
        let dir = (try? JoinerPaths.supportDirectory()) ?? FileManager.default.temporaryDirectory
        return AppEnvironment(
            audio: UITestAudioInput(), cameras: UITestCamera(),
            opener: StubLinkOpener(logFile: dir.appendingPathComponent("opened-links.txt")),
            notifications: NoopNotificationScheduler(), loginItem: FakeLoginItem.fromEnvironment(recordingIn: dir),
            notificationPermission: FakeNotificationPermission.fromEnvironment(recordingIn: dir),
            pasteboard: FilePasteboard(file: dir.appendingPathComponent("pasteboard.txt")),
            calendar: FakeCalendarReader.fromEnvironment(recordingIn: dir, now: fixedNow()), clock: FixedClock(now: fixedNow()),
            usesRealSystemServices: false)
    }

    private static func fixedNow() -> Date {
        if let text = ProcessInfo.processInfo.environment["JOINER_UITEST_NOW"],
           let date = ISO8601DateFormatter().date(from: text) { return date }
        return Date(timeIntervalSince1970: 1_773_136_800)   // 2026-03-10 10:00 UTC
    }
}

// MARK: Dashboard window for tests

extension UITestMode {
    /// Test-only diagnostics: lines appended to `<scratch>/uitest.log`. The (sandboxed) UI-test runner reads the
    /// tail of this file when the Dashboard window cannot be found, so a failed run explains itself.
    static func log(_ message: String) {
        guard let dir = try? JoinerPaths.supportDirectory() else { return }
        let url = dir.appendingPathComponent("uitest.log")
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// Hosts the real `DashboardView` in a plain window and makes sure it can be seen and clicked:
    /// - on the PRIMARY display (the one with the menu bar), not wherever focus happens to be (an external monitor, ...);
    /// - on the ACTIVE Space, including a full-screen Space (a full-screen Terminal that launched the run):
    ///   `.moveToActiveSpace` follows the user's Space, `.fullScreenAuxiliary` lets it appear over a full-screen app;
    /// - frontmost: floating level, ordered front regardless of activation, app activated.
    /// `-UITestNoWindow` skips all of it; the suite uses that to test its own "window not found" diagnostics.
    @MainActor
    static func presentDashboard(_ controller: AppController) -> NSWindow? {
        log("launch: args=\(ProcessInfo.processInfo.arguments.dropFirst()) policy=\(NSApp.activationPolicy().rawValue)")
        log("screens: " + NSScreen.screens.enumerated().map { "#\($0.offset) frame=\($0.element.frame) visible=\($0.element.visibleFrame)" }.joined(separator: " | ")
            + " main=\(String(describing: NSScreen.main?.frame))")
        if ProcessInfo.processInfo.arguments.contains("-UITestNoWindow") {
            log("window creation skipped (-UITestNoWindow)")
            return nil
        }
        let host = NSHostingController(rootView: DashboardView(
            viewModel: controller.viewModel, settings: controller.settings, appearance: controller.appearance,
            calendarImport: controller.calendarImport, preflight: controller.preflight,
            onJoin: { [weak controller] in controller?.join($0, $1) },
            openSettings: { [weak controller] in controller?.openSettings() }))
        let window = NSWindow(contentViewController: host)
        window.title = AppInfo.displayName
        window.setAccessibilityIdentifier("dashboard.window")      // tests find the window by this, not by its (renameable) title

        let screen = NSScreen.screens.first ?? NSScreen.main          // screens[0] is the display with the menu bar
        if let area = screen?.visibleFrame {
            // `JOINER_UITEST_WINDOW_SIZE` ("800x560", content size) lets a test lay the Dashboard out at a given size.
            let requested = requestedContentSize().map { window.frameRect(forContentRect: NSRect(origin: .zero, size: $0)).size }
            let size = requested ?? NSSize(width: min(980, area.width - 40), height: min(700, area.height - 40))
            window.setFrame(NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                                   width: size.width, height: size.height), display: true)
        }
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        log("window shown: frame=\(window.frame) screen=\(String(describing: window.screen?.frame)) visible=\(window.isVisible) onActiveSpace=\(window.isOnActiveSpace) appActive=\(NSApp.isActive) resizable=\(window.styleMask.contains(.resizable)) contentMinSize=\(window.contentMinSize)")

        // If the Space or display changed under us during launch, front it again and record what happened.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak window] in
            guard let window else { return }
            if !window.isVisible || !window.isOnActiveSpace || !NSApp.isActive {
                window.orderFrontRegardless()
                NSApp.activate(ignoringOtherApps: true)
            }
            log("window after 0.5 s: visible=\(window.isVisible) onActiveSpace=\(window.isOnActiveSpace) appActive=\(NSApp.isActive) frame=\(window.frame)")
        }
        return window
    }
}

extension UITestMode {
    static func requestedContentSize() -> NSSize? {
        guard let text = ProcessInfo.processInfo.environment["JOINER_UITEST_WINDOW_SIZE"] else { return nil }
        let parts = text.split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? NSSize(width: parts[0], height: parts[1]) : nil
    }

    /// Windows other than the Dashboard (Settings, Welcome): same placement rules, so they are visible on the primary
    /// display and the active Space whatever the run started from.
    @MainActor
    static func place(_ window: NSWindow, size: NSSize) {
        if let area = (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame {
            let fitted = NSSize(width: min(size.width, area.width - 40), height: min(size.height, area.height - 40))
            window.setFrame(NSRect(x: area.midX - fitted.width / 2, y: area.midY - fitted.height / 2,
                                   width: fitted.width, height: fitted.height), display: true)
        }
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.level = .floating
        window.orderFrontRegardless()
    }
}

// MARK: Doubles

final class UITestAudioInput: AudioInputControlling, @unchecked Sendable {
    private let device = AudioInputDevice(uid: "uitest-mic", name: "UI Test Microphone")
    private let lock = NSLock()
    private var muted = false

    func allInputDevices() -> [AudioInputDevice] { [device] }
    func defaultInputDevice() -> AudioInputDevice? { device }
    func device(withUID uid: String) -> AudioInputDevice? { uid == device.uid ? device : nil }
    func canMute(_ device: AudioInputDevice) -> Bool { true }
    func isMuted(_ device: AudioInputDevice) -> Bool? { lock.withLock { muted } }
    func setMuted(_ muted: Bool, on device: AudioInputDevice) -> Bool { lock.withLock { self.muted = muted }; return true }
    func observeInputChanges(on queue: DispatchQueue, _ handler: @escaping @Sendable () -> Void) -> ObservationToken {
        InertToken()
    }
    private final class InertToken: ObservationToken, @unchecked Sendable { func cancel() {} }
}

struct UITestCamera: CameraStatusProviding {
    func status() -> CameraStatus { .off }
}

/// "Copy" in UI tests writes to a file in the scratch directory, never to the user's real clipboard.
struct FilePasteboard: PasteboardWriting {
    let file: URL
    func write(_ text: String) { try? text.write(to: file, atomically: true, encoding: .utf8) }
}

/// Records the link instead of opening it.
@MainActor
final class StubLinkOpener: LinkOpening {
    private let logFile: URL
    init(logFile: URL) { self.logFile = logFile }
    func open(_ url: URL) {
        let line = url.absoluteString + "\n"
        if let handle = try? FileHandle(forWritingTo: logFile) {
            handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close()
        } else {
            try? line.write(to: logFile, atomically: true, encoding: .utf8)
        }
    }
}

/// A scripted stand-in for the login item: records every call and behaves as told. UI tests choose the behaviour with
/// `JOINER_UITEST_LOGIN_ITEM`: "ok" (default), "requiresApproval" (register succeeds but needs approval), "fail" (register
/// throws), "notFound" (the system cannot find the app).
final class FakeLoginItem: LoginItemControlling {
    enum Behavior: String { case ok, requiresApproval, fail, notFound }
    struct Failure: LocalizedError { var errorDescription: String? { "Operation not permitted (fake)" } }

    var current: LoginItemStatus
    var behavior: Behavior
    private(set) var registerCalls = 0
    private(set) var unregisterCalls = 0
    private(set) var openSettingsCalls = 0
    /// Every call is also appended to this file (`register`, `unregister`, `openSystemSettings`), for UI tests.
    private let recordFile: URL?

    init(status: LoginItemStatus = .notRegistered, behavior: Behavior = .ok, recordFile: URL? = nil) {
        current = status
        self.behavior = behavior
        self.recordFile = recordFile
    }

    private func record(_ line: String) {
        guard let recordFile else { return }
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: recordFile) {
            handle.seekToEndOfFile(); handle.write(data); try? handle.close()
        } else {
            try? data.write(to: recordFile, options: .atomic)
        }
    }

    static func fromEnvironment(recordingIn directory: URL? = nil) -> FakeLoginItem {
        let raw = ProcessInfo.processInfo.environment["JOINER_UITEST_LOGIN_ITEM"] ?? "ok"
        return FakeLoginItem(status: raw == "notFound" ? .notFound : .notRegistered, behavior: Behavior(rawValue: raw) ?? .ok,
                             recordFile: directory?.appendingPathComponent("login-item-calls.txt"))
    }

    func status() -> LoginItemStatus { current }
    func register() throws {
        registerCalls += 1
        record("register")
        switch behavior {
        case .ok: current = .enabled
        case .requiresApproval: current = .requiresApproval
        case .fail, .notFound: throw Failure()
        }
    }
    func unregister() throws {
        unregisterCalls += 1
        record("unregister")
        if behavior == .fail { throw Failure() }
        current = .notRegistered
    }
    func openSystemSettings() { openSettingsCalls += 1; record("openSystemSettings") }
}

/// A scripted notification permission. `JOINER_UITEST_NOTIFICATIONS` is the starting status: "notDetermined" (default),
/// "allowed", "alertsOff" or "denied"; `JOINER_UITEST_NOTIFICATIONS_ON_REQUEST` is what the "system prompt" answers:
/// "allowed" (default) or "denied". Requests and opens of System Settings are recorded in the scratch directory
/// (`notification-requests.txt`, `system-settings-opened.txt`), so a test can assert on them. Nothing real is touched.
final class FakeNotificationPermission: NotificationPermissionControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var current: NotificationPermission
    private let answer: NotificationPermission
    private let directory: URL

    init(start: NotificationPermission, answer: NotificationPermission, directory: URL) {
        current = start; self.answer = answer; self.directory = directory
    }

    static func fromEnvironment(recordingIn directory: URL) -> FakeNotificationPermission {
        func parse(_ key: String, fallback: NotificationPermission) -> NotificationPermission {
            switch ProcessInfo.processInfo.environment[key] {
            case "allowed": .allowed
            case "alertsOff": .allowedButAlertsOff
            case "denied": .denied
            case "notDetermined": .notDetermined
            default: fallback
            }
        }
        return FakeNotificationPermission(
            start: parse("JOINER_UITEST_NOTIFICATIONS", fallback: .notDetermined),
            answer: parse("JOINER_UITEST_NOTIFICATIONS_ON_REQUEST", fallback: .allowed), directory: directory)
    }

    func currentStatus() async -> NotificationPermission { lock.withLock { current } }

    func request() async -> NotificationPermission {
        Self.append("request", to: directory.appendingPathComponent("notification-requests.txt"))
        return lock.withLock {
            if current == .notDetermined { current = answer }
            return current
        }
    }

    @MainActor func openSystemSettings() {
        Self.append("opened", to: directory.appendingPathComponent("system-settings-opened.txt"))
    }

    static func append(_ line: String, to url: URL) {
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(data); try? handle.close()
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}

struct NoopNotificationScheduler: NotificationScheduling {
    func replaceAll(with reminders: [PlannedReminder]) async {}
}

struct FixedClock: Clock {
    let now: Date
}
#endif
