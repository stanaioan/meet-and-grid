#if DEBUG
import Foundation

/// The unit tests run inside the app itself (the "test host"), under the app's real bundle id. This keeps that host away from
/// everything real however the tests are started (xcodebuild or Cmd+U): `AppEnvironment.make()` gets fakes and `JoinerPaths` a
/// temporary folder. The `forbid` calls in the real adapters are the safety net: reaching one from the test host stops the
/// process, so it cannot go unnoticed. Compiled out of Release (`scripts/check-release.sh` checks that).
enum TestHost {
    static var isActive: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    /// A new folder for each test process. `JOINER_DATA_DIR` is ignored here on purpose: nothing outside can redirect the host.
    static let dataDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("joiner-unit-host-\(UUID().uuidString)", isDirectory: true)

    @MainActor
    static func makeEnvironment() -> AppEnvironment {
        NSLog("unit-test host: fake system services, data folder %@", dataDirectory.path)
        return AppEnvironment(
            audio: UITestAudioInput(), cameras: UITestCamera(),
            opener: StubLinkOpener(logFile: dataDirectory.appendingPathComponent("opened-links.txt")),
            notifications: NoopNotificationScheduler(),
            loginItem: FakeLoginItem(recordFile: dataDirectory.appendingPathComponent("login-item-calls.txt")),
            notificationPermission: FakeNotificationPermission(start: .notDetermined, answer: .allowed, directory: dataDirectory),
            pasteboard: FilePasteboard(file: dataDirectory.appendingPathComponent("pasteboard.txt")),
            calendar: FakeCalendarReader(recordingIn: dataDirectory),
            clock: SystemClock(), usesRealSystemServices: false)
    }

    static func forbid(_ what: String) {
        guard isActive else { return }
        fatalError("TEST HOST SAFETY NET: the unit-test host reached \(what). Use the fakes from TestHost.makeEnvironment().")
    }

    /// The test host runs under the app's real bundle id, so `UserDefaults.standard` IS the user's real preferences.
    static func forbidRealPreferences(_ defaults: UserDefaults) {
        if isRealPreferences(defaults) { forbid("the real preferences (UserDefaults.standard)") }
    }

    static func isRealPreferences(_ defaults: UserDefaults) -> Bool { defaults === UserDefaults.standard }

    static func forbidRealData(_ url: URL) {
        if isRealData(url) { forbid("the real data folder (\(url.path))") }
    }

    /// Compares paths only; case-insensitively, as the default macOS file system does.
    static func isRealData(_ url: URL) -> Bool {
        let real = JoinerPaths.realSupportDirectory.standardizedFileURL.path.lowercased()
        let path = url.standardizedFileURL.path.lowercased()
        return path == real || path.hasPrefix(real + "/")
    }
}
#endif
