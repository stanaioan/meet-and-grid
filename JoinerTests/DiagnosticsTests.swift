import Foundation
import Testing
@testable import Joiner

struct DiagnosticLogTests {
    private func makeDir() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("joiner-diag-" + UUID().uuidString, isDirectory: true)
        return url
    }

    private func size(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }

    @Test func linesAreWrittenWithTimestampAndCategoryAndReadBackOldestFirst() {
        let dir = makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let log = DiagnosticLog(directory: dir, now: { Date(timeIntervalSince1970: 1_800_000_000) })
        log.append(category: "preflight", "one")
        log.append(category: "reminders", "two")
        log.append(category: "preflight", "three")
        #expect(log.lines(limit: 10).count == 3)
        #expect(log.lines(category: "preflight", limit: 10).map { $0.components(separatedBy: "] ").last } == ["one", "three"])
        #expect(log.lines(category: "reminders", limit: 10).count == 1)
        #expect(log.lines(limit: 2).last?.hasSuffix("three") == true)             // the most recent lines win
        #expect(log.lines(limit: 0).isEmpty)
    }

    @Test func aMessageIsOneLineAndLongOnesAreCut() {
        let dir = makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let log = DiagnosticLog(directory: dir)
        log.append(category: "preflight", "a\nb\r\nc")
        log.append(category: "preflight", String(repeating: "x", count: 5000))
        let lines = log.lines(limit: 10)
        #expect(lines.count == 2)
        #expect(lines[0].hasSuffix("a b  c"))
        #expect(lines[1].count < DiagnosticLog.maxLineLength + 80)
    }

    @Test func theLogRotatesAndNeverExceedsTwoFilesOfTheCap() {
        let dir = makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let cap = 2_000
        let log = DiagnosticLog(directory: dir, maxFileBytes: cap)
        for i in 0..<300 { log.append(category: "preflight", "line number \(i) " + String(repeating: "z", count: 40)) }
        #expect(size(log.currentFile) <= cap && size(log.previousFile) <= cap)
        #expect(log.totalBytes <= 2 * cap)
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()) ?? []
        #expect(files == ["diagnostics.1.log", "diagnostics.log"])                // exactly two files, no growth in file count
        let lines = log.lines(limit: 1000)
        #expect(lines.last?.contains("line number 299") == true)                  // newest kept
        #expect(!lines.contains { $0.contains("line number 0 ") })                // oldest dropped
        let numbers = lines.compactMap { Int($0.components(separatedBy: "line number ").last?.components(separatedBy: " ").first ?? "") }
        #expect(numbers == numbers.sorted())                                      // order survives rotation
    }

    @Test func deleteAllRemovesBothFilesAndLoggingContinuesAfterwards() {
        let dir = makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let log = DiagnosticLog(directory: dir, maxFileBytes: 500)
        for i in 0..<50 { log.append(category: "reminders", "entry \(i) " + String(repeating: "q", count: 30)) }
        #expect(FileManager.default.fileExists(atPath: log.previousFile.path))
        log.deleteAll()
        #expect(!FileManager.default.fileExists(atPath: log.currentFile.path))
        #expect(!FileManager.default.fileExists(atPath: log.previousFile.path))
        #expect(log.lines(limit: 10).isEmpty && log.totalBytes == 0)
        log.append(category: "reminders", "after delete")
        #expect(log.lines(limit: 10).count == 1)
    }

    @Test func aMissingFolderIsCreatedAndAnUnwritableOneNeverCrashes() {
        let dir = makeDir().appendingPathComponent("a/b/c"); defer { try? FileManager.default.removeItem(at: dir.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()) }
        let log = DiagnosticLog(directory: dir)
        log.append(category: "preflight", "created")
        #expect(log.lines(limit: 5).count == 1)
        let bad = DiagnosticLog(directory: URL(fileURLWithPath: "/dev/null/nope"))
        bad.append(category: "preflight", "goes nowhere")                         // must not crash or throw
        #expect(bad.lines(limit: 5).isEmpty)
    }

    @Test func theLoggersWriteToTheFileOnlyWhenASinkIsConfigured() {
        let dir = makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let previous = DiagnosticLog.current
        defer { DiagnosticLog.current = previous }
        DiagnosticLog.current = nil
        OSPreflightLogger().log("not recorded")
        let log = DiagnosticLog(directory: dir)
        DiagnosticLog.current = log
        OSPreflightLogger().log("preflight line")
        OSReminderLogger().log("reminder line")
        #expect(log.lines(category: "preflight", limit: 5).count == 1)
        #expect(log.lines(category: "reminders", limit: 5).count == 1)
        #expect(!log.lines(limit: 10).contains { $0.contains("not recorded") })
    }

    @Test func theTestHostIsRecognisedSoItNeverOpensTheRealDiagnosticsLog() {
        #expect(TestHost.isActive)       // AppController skips configuring DiagnosticLog.current when this is true
    }
}

struct DiagnosticsReportTests {
    private let when = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func theReportHasVersionOsAndBothCategories() {
        let report = DiagnosticsReport(
            appName: "Meet & Grid", version: "1.0", build: "7", osVersion: "Version 14.5 (Build 23F79)", architecture: "arm64",
            generatedAt: when, linesByCategory: ["preflight": ["p1", "p2"], "reminders": []])
        let text = report.text
        #expect(text.contains("App: Meet & Grid 1.0 (7)"))
        #expect(text.contains("macOS: Version 14.5 (Build 23F79) (arm64)"))
        #expect(text.contains("== preflight (last 2 lines) =="))
        #expect(text.contains("== reminders (last 0 lines) =="))
        #expect(text.contains("(nothing recorded)"))
        #expect(text.contains("Contains no meeting titles or links"))
        #expect(text.range(of: "p1")!.lowerBound < text.range(of: "p2")!.lowerBound)
    }

    @Test func onlyTheLastTwoHundredLinesPerCategoryAreIncluded() {
        let lines = (0..<500).map { "entry-\($0)" }
        let report = DiagnosticsReport(
            appName: "Meet & Grid", version: "1", build: "1", osVersion: "x", architecture: "arm64", generatedAt: when,
            linesByCategory: ["preflight": lines, "reminders": []])
        #expect(report.text.contains("entry-499") && report.text.contains("entry-300"))
        #expect(!report.text.contains("entry-299"))
        #expect(report.text.contains("== preflight (last 200 lines) =="))
    }

    @Test func linksAreRemovedEvenIfALogLineForgotTheRule() {
        let report = DiagnosticsReport(
            appName: "Meet & Grid", version: "1", build: "1", osVersion: "x", architecture: "arm64", generatedAt: when,
            linesByCategory: ["preflight": ["opened https://zoom.us/j/123456?pwd=secret for x", "plain http://a.b/c end"], "reminders": []])
        #expect(!report.text.contains("zoom.us") && !report.text.contains("secret") && !report.text.contains("a.b/c"))
        #expect(report.text.contains("[link removed]"))
    }

    @Test func currentBuildsTheReportFromTheRollingLogAndNilMeansNothingRecorded() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("joiner-rep-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let log = DiagnosticLog(directory: dir)
        log.append(category: "preflight", "mute ok")
        log.append(category: "reminders", "scheduled 3")
        log.append(category: "other", "ignored category")
        let text = DiagnosticsReport.current(log: log, now: when).text
        #expect(text.contains("mute ok") && text.contains("scheduled 3") && !text.contains("ignored category"))
        #expect(DiagnosticsReport.current(log: nil, now: when).text.contains("(nothing recorded)"))
        #expect(DiagnosticsReport.current(log: nil, now: when).text.contains("App: \(AppInfo.displayName)"))
    }
}

/// Logs must never contain a meeting title or link.
@MainActor
struct LogsContainNoTitlesOrLinksTests {
    private static let secretTitle = "Secret Board Review ZX9"

    @Test func aWholePreflightSessionNeverLogsTheTitle() {
        let audio = FakeAudioInput([FakeAudioInput.device("mic", name: "Studio Mic")], defaultUID: "mic")
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        let logger = RecordingLogger()
        let rig = SessionRig(audio: audio, camera: FakeCamera(.off), store: InMemoryStateStore(), clock: clock, logger: logger)
        rig.session.begin(title: Self.secretTitle, meetingEnd: clock.now.addingTimeInterval(1800))
        rig.session.begin(title: Self.secretTitle + " second", meetingEnd: clock.now.addingTimeInterval(3600))   // "extended"
        rig.session.unmute()
        rig.session.begin(title: Self.secretTitle, meetingEnd: clock.now.addingTimeInterval(1800))
        rig.session.release(.dismissed)
        rig.delay.fire()
        #expect(logger.all.count > 4)
        #expect(!logger.contains("Secret") && !logger.contains("ZX9") && !logger.contains(Self.secretTitle))
        #expect(logger.contains(LogTag.meeting(Self.secretTitle)))                 // but the lines can still be matched up
        #expect(logger.contains("Studio Mic"))                                     // device names are kept on purpose
    }

    @Test func theTagIsStableShortAndNotTheTitle() {
        let tag = LogTag.meeting(Self.secretTitle)
        #expect(tag == LogTag.meeting(Self.secretTitle))
        #expect(tag != LogTag.meeting(Self.secretTitle + "!"))
        #expect(tag.hasPrefix("meeting#") && tag.count == "meeting#".count + 6)
        #expect(!tag.contains("Secret"))
    }

    /// Source-level guard: no log call may interpolate a title or a link.
    @Test func noLogCallInTheSourcesInterpolatesATitleOrALink() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Joiner", isDirectory: true)
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" }
        #expect(files.count > 40)
        let logCall = try Regex(#"(log|logger\.log|logger\.notice|logger\.info|print)\("#)
        let risky = try Regex(#"\\\((?!LogTag)[^)]*(\.title|\.link|absoluteString|\burl\b|\blink\b|\btitle\b)"#)
        var violations: [String] = []
        for file in files where file.lastPathComponent != "DisplayNameSingleSourceTests.swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for (n, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let l = String(line)
                guard !l.trimmingCharacters(in: .whitespaces).hasPrefix("//"), l.contains(logCall), l.contains(risky) else { continue }
                violations.append("\(file.lastPathComponent):\(n + 1): \(l.trimmingCharacters(in: .whitespaces))")
            }
        }
        let message = "Log lines must use LogTag.meeting(title) and never print titles or links:\n" + violations.joined(separator: "\n")
        #expect(violations.isEmpty, Comment(rawValue: message))
    }
}

struct LaunchTimingTests {
    @Test func onlySlowPhasesAreReportedAndTheLineNamesThePhase() {
        #expect(LaunchTiming.report("quick", milliseconds: 20) == nil)
        #expect(LaunchTiming.report("edge", milliseconds: LaunchTiming.thresholdMilliseconds - 1) == nil)
        #expect(LaunchTiming.report("login item status", milliseconds: 1234.4) == "startup phase 'login item status' took 1234 ms on the main thread")
    }

    @Test func measureReturnsTheValueAndLogsASlowPhaseOnce() {
        let logger = RecordingLogger()
        let value = LaunchTiming.measure("slow", logger: logger) { Thread.sleep(forTimeInterval: 0.3); return 42 }
        #expect(value == 42 && logger.all.count == 1 && logger.contains("'slow'"))
        let quick = LaunchTiming.measure("fast", logger: logger) { 7 }
        #expect(quick == 7 && logger.all.count == 1)
    }
}
