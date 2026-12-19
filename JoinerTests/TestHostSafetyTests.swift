import Foundation
import Testing
@testable import Joiner

/// The unit tests run inside the app itself. These check that this host gets nothing real (see `TestHost`). The safety net
/// stops the process when it fires, so it cannot be exercised from inside the suite.
@MainActor
struct TestHostSafetyTests {
    @Test func theHostGetsOnlyFakes() {
        #expect(TestHost.isActive)
        let environment = AppEnvironment.make()
        #expect(environment.audio is UITestAudioInput)
        #expect(environment.cameras is UITestCamera)
        #expect(environment.opener is StubLinkOpener)
        #expect(environment.notifications is NoopNotificationScheduler)
        #expect(environment.loginItem is FakeLoginItem)
        #expect(environment.notificationPermission is FakeNotificationPermission)
        #expect(environment.pasteboard is FilePasteboard)
        #expect(environment.calendar is FakeCalendarReader)
        #expect(!environment.usesRealSystemServices)
    }

    @Test func theDataFolderIsTemporaryAndNeverTheRealOne() throws {
        let directory = try JoinerPaths.supportDirectory()
        #expect(directory == TestHost.dataDirectory)
        #expect(!TestHost.isRealData(directory))
        #expect(try JSONMeetingStore.defaultFileURL().path.hasPrefix(directory.path))
        #expect(try JSONPreflightStateStore.defaultFileURL().path.hasPrefix(directory.path))
    }

    /// The host runs under the real bundle id: `UserDefaults.standard` would be the user's real preferences. Every store that takes
    /// a defaults object (settings, appearance, join ledger, shortcut) calls `TestHost.forbidRealPreferences`, which stops the process.
    @Test func theRealPreferencesAreRecognisedAndTheHostNeverGetsThem() {
        #expect(TestHost.isRealPreferences(.standard))
        #expect(!TestHost.isRealPreferences(.temporary()))
        #expect(ShortcutSetting.load() == .default, "the host must not read the user's shortcut")
    }

    @Test func theRealDataFolderIsRecognisedHoweverItIsSpelled() {
        let real = JoinerPaths.realSupportDirectory
        #expect(TestHost.isRealData(real))
        #expect(TestHost.isRealData(real.appendingPathComponent("meetings.json")))
        #expect(TestHost.isRealData(URL(fileURLWithPath: real.path.uppercased())))
        #expect(TestHost.isRealData(real.appendingPathComponent("diagnostics/../meetings.json")))
        #expect(!TestHost.isRealData(URL(fileURLWithPath: real.path + "-copy/meetings.json")))
        #expect(!TestHost.isRealData(TestHost.dataDirectory))
    }

    /// A new call site elsewhere would bypass the safety net.
    @Test func realSystemCallsExistOnlyBehindTheSafetyNet() throws {
        let rules = [
            (call: "UNUserNotificationCenter.current(", file: "SystemNotificationCenter.swift"),
            (call: "NSWorkspace.shared.open", file: "LinkOpening.swift"),
            (call: "NSPasteboard.general", file: "DiagnosticsModel.swift"),
            (call: "SMAppService.", file: "LoginItem.swift"),
            (call: "EKEventStore", file: "SystemCalendarReader.swift"),
            (call: "import EventKit", file: "SystemCalendarReader.swift"),
        ]
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Joiner", isDirectory: true)
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" }
        for rule in rules {
            var users: [String] = []
            for file in files {
                let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
                if lines.contains(where: { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") && $0.contains(rule.call) }) {
                    users.append(file.lastPathComponent)
                }
            }
            #expect(users == [rule.file], "\(rule.call) belongs only in \(rule.file), found in \(users)")
        }
    }
}
