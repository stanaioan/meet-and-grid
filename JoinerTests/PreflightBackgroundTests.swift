import Foundation
import Testing
@testable import Joiner

@MainActor
private struct Rig {
    let audio: FakeAudioInput
    let store = InMemoryStateStore()
    let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
    let logger = RecordingLogger()
    let rig: SessionRig
    var session: PreflightSession { rig.session }
    var restorer: PreflightBackgroundRestorer { rig.restorer }
    var records: PreflightRecords { rig.records }
    var meetingEnd: Date { clock.now.addingTimeInterval(30 * 60) }
    var endsAt: Date { meetingEnd.addingTimeInterval(PreflightConfig.restoreGrace) }

    init(_ devices: [FakeAudioInput.Device] = [FakeAudioInput.device("mic", name: "Mic")], defaultUID: String? = nil) {
        audio = FakeAudioInput(devices, defaultUID: defaultUID)
        rig = SessionRig(audio: audio, camera: FakeCamera(.off), store: store, clock: clock, logger: logger)
    }
}

@MainActor
struct PreflightBackgroundTests {
    // MARK: Deadline restore without the main thread

    @Test func deadlineRestoreHappensInTheBackgroundEvenIfTheSessionNeverTicks() {
        let r = Rig()
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        #expect(r.audio.mutedValue("mic") == true)
        r.clock.set(r.endsAt)
        r.restorer.checkDeadlines()                    // no session.tick(): the main thread is "stuck"
        #expect(r.audio.mutedValue("mic") == false && r.store.stored.isEmpty)
        #expect(!r.session.isActive)                   // and the UI is told afterwards
    }

    @Test func liveHoldsAreLeftAloneBeforeTheirDeadline() {
        let r = Rig()
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        r.clock.set(r.endsAt.addingTimeInterval(-1))
        r.restorer.checkDeadlines()
        r.audio.setPresent("mic", true)                // a device-list change must not touch a live hold
        #expect(r.audio.mutedValue("mic") == true && r.session.isHoldingMute)
    }

    @Test func extendedSessionDeadlineIsTheLaterOne() {
        let r = Rig()
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        r.session.begin(title: "B", meetingEnd: r.meetingEnd.addingTimeInterval(3600))
        r.clock.set(r.endsAt.addingTimeInterval(10))
        r.restorer.checkDeadlines()
        #expect(r.audio.mutedValue("mic") == true)     // the extended deadline has not passed
    }

    @Test func externalUnmuteDetectionWaitsForTheMuteToHaveLanded() {
        let r = Rig()
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        r.audio.setExternally("mic", muted: false)
        r.restorer.checkExternalUnmutes()              // within the grace period after the mute: ignored
        #expect(r.session.isHoldingMute && r.store.stored.count == 1)
        r.clock.advance(5)
        r.restorer.checkExternalUnmutes()
        #expect(!r.session.isHoldingMute && r.store.stored.isEmpty)
    }

    // MARK: Retained records

    @Test func retainedRecordsAreRetriedOnDeviceListChangesOnly() {
        let r = Rig()
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        r.audio.setRejectsWrites("mic", true)
        r.session.release(.dismissed)                  // restore fails: record retained
        #expect(r.store.stored.first?.retained == true)
        r.audio.setRejectsWrites("mic", false)
        r.session.tick()                               // the tick never retries
        r.restorer.checkDeadlines()                    // neither does the deadline timer
        #expect(r.audio.mutedValue("mic") == true)
        r.audio.setDefault("mic")                      // device-list change: now it is retried
        #expect(r.audio.mutedValue("mic") == false && r.store.stored.isEmpty)
    }

    @Test func storedUIDIsResolvedAgainstTheCurrentDeviceList() {
        var gone = FakeAudioInput.device("bt", name: "Jabra", muted: true)
        gone.present = false
        let r = Rig([gone, FakeAudioInput.device("mic", name: "Mic")], defaultUID: "mic")
        r.records.upsert(PreflightState(
            deviceUID: "bt", deviceName: "Jabra", originalMuted: false, heldMuted: true, since: r.clock.now,
            endsAt: r.endsAt, meetingTitle: "Old", retained: true), reason: "test")
        r.restorer.retryRetained(reason: "test")
        #expect(r.audio.writeCount == 0)               // not in the device list: no write to a stale object
        #expect(r.logger.contains("not present"))
        r.audio.setPresent("bt", true)
        #expect(r.audio.mutedValue("bt") == false)
    }

    // MARK: Timeouts

    @Test func aWedgedDeviceCannotBlockRecoveryForever() {
        let r = Rig()
        r.records.upsert(PreflightState(
            deviceUID: "mic", deviceName: "Mic", originalMuted: false, heldMuted: true, since: r.clock.now,
            endsAt: r.endsAt, meetingTitle: "Old"), reason: "test")
        r.audio.setWriteDelay(1.5)
        let started = Date()
        let report = PreflightRecovery.run(records: r.records, audio: r.audio, logger: r.logger, reason: "test", timeout: 0.2)
        #expect(Date().timeIntervalSince(started) < 1.0)
        #expect(report.deferred == ["Mic"] && r.store.stored.first?.retained == true)   // kept for a retry
        #expect(r.logger.contains("TIMED OUT"))
    }

    @Test func blockingTimeoutReturnsValueOrNil() {
        #expect(BlockingTimeout.run(1) { 42 } == 42)
        #expect(BlockingTimeout.run(0.1) { Thread.sleep(forTimeInterval: 0.6); return 1 } == nil)
    }

    // MARK: Audit logging

    @Test func everyMuteWriteAndEveryRecordChangeIsLogged() {
        let r = Rig([FakeAudioInput.device("a", name: "Jabra Elite 3"), FakeAudioInput.device("b", name: "Built-in")], defaultUID: "a")
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)         // mute
        r.session.toggleMute()                                        // user unmute
        r.session.toggleMute()                                        // user mute again
        r.audio.setDefault("b")                                       // default moves: retain + restore
        r.session.release(.dismissed)
        let writeLines = r.logger.all.filter { $0.contains("MUTE WRITE") }
        #expect(writeLines.count == r.audio.writeCount && writeLines.count >= 4)
        #expect(writeLines.allSatisfy { $0.contains("device='") && $0.contains("uid=") && $0.contains("reason=") })
        #expect(r.logger.contains("record SAVED device='Jabra Elite 3' uid=a"))
        #expect(r.logger.contains("record RETAINED device='Jabra Elite 3' uid=a"))
        #expect(r.logger.contains("record DROPPED device='Jabra Elite 3' uid=a"))
    }

    @Test func theMuteAtSessionStartIsLoggedWithNameUIDAndReason() {
        let r = Rig([FakeAudioInput.device("28-6F:input", name: "Jabra Elite 3")])
        r.session.begin(title: "Standup", meetingEnd: r.meetingEnd)
        #expect(r.logger.contains("MUTE WRITE muted=true device='Jabra Elite 3' uid=28-6F:input reason=pre-flight session \(LogTag.meeting("Standup")) -> ok"))
        #expect(!r.logger.contains("Standup"))
    }

    // MARK: Records

    @Test func failedSaveLeavesThePreviousRecordInPlace() {
        let r = Rig()
        let s = PreflightState(deviceUID: "x", deviceName: "X", originalMuted: false, heldMuted: true,
                               since: r.clock.now, endsAt: r.endsAt, meetingTitle: "T")
        #expect(r.records.upsert(s, reason: "first"))
        r.store.setFailSaves(true)
        var changed = s; changed.heldMuted = false
        #expect(!r.records.upsert(changed, reason: "second"))
        #expect(r.records.record(for: "x")?.heldMuted == true)
        #expect(r.logger.contains("SAVE FAILED"))
    }

    @Test func recordsWrittenByEarlierVersionsStillLoad() throws {
        let json = """
        [{"deviceUID":"u","deviceName":"N","originalMuted":false,"heldMuted":true,
          "since":"2026-03-10T09:00:00Z","endsAt":"2026-03-10T09:35:00Z","meetingTitle":"Old"}]
        """
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let state = try d.decode([PreflightState].self, from: Data(json.utf8))[0]
        #expect(!state.retained && state.mutedAt == nil)
    }
}

// MARK: Watchdog

struct MainThreadWatchdogTests {
    private final class Sim: @unchecked Sendable {
        let lock = NSLock()
        var time = Date(timeIntervalSince1970: 1_800_000_000)
        var pending: [@Sendable () -> Void] = []
        var now: Date { lock.withLock { time } }
        func advance(_ s: TimeInterval) { lock.withLock { time = time.addingTimeInterval(s) } }
        func ping(_ f: @escaping @Sendable () -> Void) { lock.withLock { pending.append(f) } }
        func mainRuns() { let p = lock.withLock { let x = pending; pending = []; return x }; p.forEach { $0() } }
    }

    @Test func logsWhenTheMainThreadIsBlockedAndWhenItRecovers() {
        let sim = Sim()
        let logger = RecordingLogger()
        let dog = MainThreadWatchdog(logger: logger, now: { sim.now }, pingMain: { sim.ping($0) })

        dog.check()                                   // ping sent, main never answers
        sim.advance(0.5); dog.check()
        #expect(!logger.contains("BLOCKED"))          // under the threshold
        sim.advance(0.8); dog.check()
        #expect(logger.contains("BLOCKED for 1.3"))
        sim.advance(1); dog.check()
        #expect(logger.all.filter { $0.contains("BLOCKED") }.count == 1)   // no spam
        sim.advance(5); dog.check()
        #expect(logger.all.filter { $0.contains("BLOCKED") }.count == 2)   // reminder
        sim.mainRuns()                                // main thread comes back
        #expect(logger.contains("responsive again"))
        dog.check()                                   // a fresh ping goes out
        sim.mainRuns()
        #expect(logger.all.filter { $0.contains("responsive again") }.count == 1)
    }

    @Test func staysQuietWhenMainAnswersPromptly() {
        let sim = Sim()
        let logger = RecordingLogger()
        let dog = MainThreadWatchdog(logger: logger, now: { sim.now }, pingMain: { sim.ping($0) })
        for _ in 0..<20 { dog.check(); sim.advance(0.25); sim.mainRuns() }
        #expect(logger.all.isEmpty)
    }
}

// MARK: CLI

@MainActor
struct RestoreMicCommandTests {
    @Test func nothingToRestoreExitsZero() {
        let audio = FakeAudioInput([FakeAudioInput.device("mic")])
        #expect(RestoreMicCommand.run(store: InMemoryStateStore(), audio: audio) == 0)
        #expect(audio.writeCount == 0)
    }

    @Test func restoresFromTheStateFileWithoutAnySessionOrUI() {
        let audio = FakeAudioInput([FakeAudioInput.device("mic", muted: true)])
        let store = InMemoryStateStore([PreflightState(
            deviceUID: "mic", deviceName: "mic", originalMuted: false, heldMuted: true,
            since: .now, endsAt: .now, meetingTitle: "Crashed")])
        #expect(RestoreMicCommand.run(store: store, audio: audio) == 0)
        #expect(audio.mutedValue("mic") == false && store.stored.isEmpty)
    }

    @Test func exitsOneWhenTheDeviceIsNotThere() {
        var gone = FakeAudioInput.device("bt", muted: true)
        gone.present = false
        let audio = FakeAudioInput([gone])
        let store = InMemoryStateStore([PreflightState(
            deviceUID: "bt", deviceName: "bt", originalMuted: false, heldMuted: true,
            since: .now, endsAt: .now, meetingTitle: "Crashed")])
        #expect(RestoreMicCommand.run(store: store, audio: audio) == 1)
        #expect(store.stored.count == 1)               // record kept for later
    }
}

// MARK: Menu: pending restores, launch notice

@MainActor
struct PreflightMenuStateTests {
    private func rig(_ devices: [FakeAudioInput.Device]) -> (SessionRig, FakeAudioInput, InMemoryStateStore, FakeClock) {
        let audio = FakeAudioInput(devices, defaultUID: devices.first?.info.uid)
        let store = InMemoryStateStore()
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        return (SessionRig(audio: audio, camera: FakeCamera(.off), store: store, clock: clock, logger: RecordingLogger()),
                audio, store, clock)
    }

    @Test func pendingLineTextsAndOnlyRetainedRecordsAreListed() {
        func record(_ outcome: String?) -> PreflightState {
            PreflightState(deviceUID: "u", deviceName: "Jabra Elite 3", originalMuted: false, heldMuted: true,
                           since: .now, endsAt: .now, meetingTitle: "T", retained: true, lastOutcome: outcome)
        }
        #expect(PendingRestoreLine.text(for: record("deviceAbsent")) == "Pending restore: Jabra Elite 3 (not connected)")
        #expect(PendingRestoreLine.text(for: record("failed")).contains("restore failed"))
        #expect(PendingRestoreLine.text(for: record("timedOut")).contains("not responding"))
        #expect(PendingRestoreLine.text(for: record(nil)).contains("restoring"))
    }

    @Test func pendingRestoreAppearsWhileTheDeviceIsAbsentAndDisappearsOnceRestored() {
        let (r, audio, store, clock) = rig([FakeAudioInput.device("bt", name: "Jabra Elite 3")])
        r.session.begin(title: "A", meetingEnd: clock.now.addingTimeInterval(1800))
        #expect(r.session.pendingRestores.isEmpty)                          // a live hold is not "pending"
        audio.disconnect("bt", newDefault: nil)                             // headset dies while muted; no other input
        r.delay.fire()                                                      // the change settles: old device released
        r.session.refreshPending()
        #expect(r.session.pendingRestores.map(\.deviceName) == ["Jabra Elite 3"])
        #expect(PendingRestoreLine.text(for: r.session.pendingRestores[0]) == "Pending restore: Jabra Elite 3 (not connected)")
        r.session.release(.dismissed)                                       // meeting over, headset still away
        audio.connect("bt", asDefault: true)                                // back: the listener restores it
        r.session.refreshPending()
        #expect(r.session.pendingRestores.isEmpty && store.stored.isEmpty && audio.mutedValue("bt") == false)
    }

    @Test func forgetNeedsConfirmationAndTheSafeChoiceKeepsTheRecord() {
        let (r, audio, store, clock) = rig([FakeAudioInput.device("bt", name: "Jabra")])
        r.session.begin(title: "A", meetingEnd: clock.now.addingTimeInterval(1800))
        audio.disconnect("bt", newDefault: nil)
        r.delay.fire()
        r.session.release(.dismissed)
        r.session.refreshPending()
        let writes = audio.writeCount

        r.session.requestForget(uid: "bt")
        #expect(r.session.forgetRequest == "bt")
        #expect(store.stored.count == 1 && audio.writeCount == writes)      // asking changes nothing
        #expect(PendingRestoreLine.forgetPrompt(deviceName: "Jabra") == "Jabra may stay muted at system level. Unmute it when it reconnects?")

        r.session.keepPendingRecord()                                       // "Unmute when it reconnects" (default)
        #expect(r.session.forgetRequest == nil && store.stored.count == 1)
        audio.connect("bt", asDefault: true)
        #expect(audio.mutedValue("bt") == false && store.stored.isEmpty)    // restored on reconnect, as promised
    }

    @Test func forgetAnywayDropsTheRecordAndNeverTouchesTheDevice() {
        let (r, audio, store, clock) = rig([FakeAudioInput.device("bt", name: "Jabra")])
        r.session.begin(title: "A", meetingEnd: clock.now.addingTimeInterval(1800))
        audio.disconnect("bt", newDefault: nil)
        r.delay.fire()
        r.session.release(.dismissed)
        r.session.refreshPending()
        let writes = audio.writeCount
        r.session.requestForget(uid: "bt")
        r.session.confirmForget()                                           // "Forget anyway"
        #expect(r.session.pendingRestores.isEmpty && store.stored.isEmpty && r.session.forgetRequest == nil)
        #expect(audio.writeCount == writes)
        audio.connect("bt", asDefault: true)
        #expect(audio.mutedValue("bt") == true)                             // it stays muted: that was the warning
    }

    @Test func forgetRequestsAreIgnoredOrClearedWhenThereIsNothingToForget() {
        let (r, audio, _, clock) = rig([FakeAudioInput.device("bt", name: "Jabra")])
        r.session.requestForget(uid: "nope")
        #expect(r.session.forgetRequest == nil)                             // not a pending record
        r.session.confirmForget()                                           // no request: no effect
        r.session.begin(title: "A", meetingEnd: clock.now.addingTimeInterval(1800))
        audio.disconnect("bt", newDefault: nil)
        r.delay.fire()
        r.session.release(.dismissed)
        r.session.refreshPending()
        r.session.requestForget(uid: "bt")
        audio.connect("bt", asDefault: true)                                // restored while the question is open
        r.session.refreshPending()
        #expect(r.session.forgetRequest == nil)                             // the question goes away with the record
    }

    @Test func launchNoticeAppearsOnlyAfterAnActualRestoreAndOnlyOnce() {
        let (r, _, _, _) = rig([FakeAudioInput.device("mic")])
        r.session.noteLaunchRecovery(RecoveryReport())
        #expect(r.session.launchRecoveryNotice == nil)
        r.session.noteLaunchRecovery(RecoveryReport(deferred: ["Jabra"]))
        #expect(r.session.launchRecoveryNotice == nil)                      // nothing restored: the pending line covers it
        r.session.noteLaunchRecovery(RecoveryReport(restored: ["Mic"]))
        #expect(r.session.launchRecoveryNotice == "\(AppInfo.displayName) restored your microphone after an unexpected stop")
        r.session.acknowledgeLaunchNotice()                                 // the menu was shown
        #expect(r.session.launchRecoveryNotice == nil)
    }

    @Test func busyChipAndNoPillActionWhileWorking() {
        #expect(PreflightChips.mic(.busy("unmuting…")).text == "Mic: unmuting…")
        #expect(PreflightChips.pillAction(for: .busy("muting…")) == nil)
    }

    @Test func recordsChangeNotificationFiresForEveryChange() {
        let store = InMemoryStateStore()
        let records = PreflightRecords(store: store, logger: RecordingLogger())
        let counter = Counter()
        records.onChange { counter.bump() }
        let s = PreflightState(deviceUID: "u", deviceName: "N", originalMuted: false, heldMuted: true,
                               since: .now, endsAt: .now, meetingTitle: "T")
        records.upsert(s, reason: "t")
        records.markRetained(uid: "u", reason: "t")
        records.setOutcome(uid: "u", "deviceAbsent")
        records.remove(uid: "u", reason: "t")
        #expect(counter.value == 4)
    }
}

// MARK: --unmute-all

@MainActor
struct UnmuteAllCommandTests {
    @Test func unmutesEveryMuteableDeviceAndReportsNameUIDPreviousAndNew() {
        let audio = FakeAudioInput([
            FakeAudioInput.device("uid-a", name: "Jabra Elite 3", muted: true),
            FakeAudioInput.device("uid-b", name: "Built-in", muted: false),
            FakeAudioInput.device("uid-c", name: "HDMI Mic", muted: true, canMute: false),
        ])
        var lines: [String] = []
        let code = UnmuteAllCommand.run(audio: audio, timeout: 1, print: { lines.append($0) })
        #expect(code == 0)
        #expect(audio.mutedValue("uid-a") == false && audio.mutedValue("uid-b") == false)
        #expect(audio.mutedValue("uid-c") == true)                               // no settable Mute: untouched
        #expect(lines.contains { $0.contains("Jabra Elite 3") && $0.contains("uid-a") && $0.contains("previous muted=1") && $0.contains("now muted=0") })
        #expect(lines.contains { $0.contains("Built-in") && $0.contains("previous muted=0") && $0.contains("now muted=0") })
        #expect(lines.contains { $0.contains("HDMI Mic") && $0.contains("skipped") })
    }

    @Test func doesNotNeedAStateFileOrAnySession() {
        // The command takes only the audio port: there is nothing else it could read.
        let audio = FakeAudioInput([FakeAudioInput.device("mic", muted: true)])
        #expect(UnmuteAllCommand.run(audio: audio, timeout: 1, print: { _ in }) == 0)
        #expect(audio.mutedValue("mic") == false)
    }

    @Test func exitsOneWhenADeviceRefusesTheWrite() {
        let audio = FakeAudioInput([FakeAudioInput.device("mic", name: "Stubborn", muted: true)])
        audio.setRejectsWrites("mic", true)
        var lines: [String] = []
        #expect(UnmuteAllCommand.run(audio: audio, timeout: 1, print: { lines.append($0) }) == 1)
        #expect(lines.contains { $0.contains("Stubborn") && $0.contains("FAILED") })
    }

    @Test func aWedgedDeviceTimesOutInsteadOfHangingTheCommand() {
        let audio = FakeAudioInput([FakeAudioInput.device("mic", muted: true)])
        audio.setReadDelay(1.5)
        let started = Date()
        let code = UnmuteAllCommand.run(audio: audio, timeout: 0.2, print: { _ in })
        #expect(Date().timeIntervalSince(started) < 1.2)
        #expect(code == 0)   // it was skipped (unknown), not counted as a failed write
    }

    @Test func noDevicesIsNotAnError() {
        var lines: [String] = []
        #expect(UnmuteAllCommand.run(audio: FakeAudioInput([]), timeout: 1, print: { lines.append($0) }) == 0)
        #expect(lines.contains { $0.contains("No input devices") })
    }
}
