import Foundation
import Testing
@testable import Joiner

@MainActor
private struct Harness {
    let audio: FakeAudioInput
    let camera = FakeCamera(.off)
    let store: InMemoryStateStore
    let clock: FakeClock
    let logger = RecordingLogger()
    let session: PreflightSession
    let restorer: PreflightBackgroundRestorer
    let records: PreflightRecords
    let delay: ManualDelay

    nonisolated static let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    var meetingEnd: Date { Harness.t0.addingTimeInterval(30 * 60) }
    var endsAt: Date { meetingEnd.addingTimeInterval(PreflightConfig.restoreGrace) }

    init(devices: [FakeAudioInput.Device] = [FakeAudioInput.device("mic")],
         defaultUID: String? = nil, stored: [PreflightState] = []) {
        audio = FakeAudioInput(devices, defaultUID: defaultUID)
        store = InMemoryStateStore(stored)
        clock = FakeClock(Harness.t0)
        let rig = SessionRig(audio: audio, camera: camera, store: store, clock: clock, logger: logger)
        session = rig.session
        restorer = rig.restorer
        records = rig.records
        delay = rig.delay
    }

    func begin(_ title: String = "Standup") { session.begin(title: title, meetingEnd: meetingEnd) }
    func muted(_ uid: String = "mic") -> Bool? { audio.mutedValue(uid) }
}

private func state(_ uid: String, original: Bool = false, held: Bool = true) -> PreflightState {
    PreflightState(deviceUID: uid, deviceName: uid, originalMuted: original, heldMuted: held,
                   since: Harness.t0, endsAt: Harness.t0.addingTimeInterval(2100), meetingTitle: "Old")
}

@MainActor
struct PreflightSessionTests {
    // MARK: Starting

    @Test func beginPersistsRecordBeforeMuting() {
        let h = Harness()
        let writesAtSave = Counter()
        let audio = h.audio
        let seen = Box<[Int]>([])
        h.store.setOnSave { seen.value.append(audio.writeCount); writesAtSave.bump() }
        h.begin()
        #expect(seen.value.first == 0)               // record saved while no audio write had happened yet
        #expect(seen.value.count == 2)               // and saved again once the mute was confirmed
        #expect(h.muted() == true)
        #expect(h.store.stored.count == 1)
        let r = h.store.stored[0]
        #expect(r.deviceUID == "mic" && r.heldMuted && !r.originalMuted && r.endsAt == h.endsAt)
        #expect(r.mutedAt != nil && !r.retained)
        #expect(h.session.info?.mic == .mutedByJoiner)
        #expect(h.session.isHoldingMute)
    }

    @Test func alreadyMutedIsANormalSessionThatHoldsNothing() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)])
        h.begin()
        #expect(h.session.info?.mic == .alreadyMuted)
        #expect(h.audio.writeCount == 0 && h.store.stored.isEmpty && !h.session.isHoldingMute)
        h.session.release(.dismissed)
        #expect(h.muted() == true && h.audio.writeCount == 0)
    }

    @Test func cannotMuteWarnsAndDoesNotTouchTheDevice() {
        let h = Harness(devices: [FakeAudioInput.device("mic", canMute: false)])
        h.begin()
        #expect(h.session.info?.mic == .cannotMute)
        #expect(h.audio.writeCount == 0 && h.store.stored.isEmpty)
        #expect(h.session.isActive && h.camera.reads > 0)   // camera chip still works
    }

    @Test func noInputDevice() {
        let h = Harness(devices: [], defaultUID: nil)
        h.begin()
        #expect(h.session.info?.mic == .noInputDevice && h.store.stored.isEmpty)
    }

    @Test func neverMutesWhenTheRecordCannotBeSaved() {
        let h = Harness()
        h.store.setFailSaves(true)
        h.begin()
        #expect(h.audio.writeCount == 0 && h.muted() == false)
        #expect(h.session.info?.mic == .muteFailed && !h.session.isHoldingMute)
    }

    @Test func rejectedWriteRollsTheRecordBack() {
        let h = Harness()
        h.audio.setRejectsWrites("mic", true)
        h.begin()
        #expect(h.session.info?.mic == .muteFailed)
        #expect(h.store.stored.isEmpty && h.muted() == false)
    }

    @Test func overlappingMeetingsExtendTheSession() {
        let h = Harness()
        h.begin("A")
        h.session.begin(title: "B", meetingEnd: h.meetingEnd.addingTimeInterval(30 * 60))
        #expect(h.audio.writeCount == 1)
        #expect(h.session.info?.endsAt == h.endsAt.addingTimeInterval(30 * 60))
        #expect(h.store.stored[0].endsAt == h.endsAt.addingTimeInterval(30 * 60))
        #expect(h.store.stored[0].originalMuted == false)
    }

    // MARK: Every exit path

    enum Exit: CaseIterable, Sendable {
        case unmuteClick, shortcut, cancel, quit, restoreNow, autoRestore, dismissed
    }

    @Test(arguments: Exit.allCases)
    func everyExitPathLeavesTheMicUnmutedAndTheStateFileEmpty(exit: Exit) {
        let h = Harness()
        h.begin()
        #expect(h.muted() == true)
        switch exit {
        case .unmuteClick: h.session.unmute()
        case .shortcut: h.session.toggleMute()
        case .cancel: h.session.release(.countdownCancelled)
        case .quit: h.session.prepareForQuit {}
        case .restoreNow: h.session.restoreNow()
        case .autoRestore:
            h.clock.set(h.endsAt)
            h.session.tick()
        case .dismissed: h.session.release(.dismissed)
        }
        #expect(h.muted() == false)
        #expect(h.store.stored.isEmpty)
        #expect(!h.session.isHoldingMute)
        if exit != .unmuteClick && exit != .shortcut { #expect(!h.session.isActive) }
    }

    @Test func autoRestoreHappensExactlyAtMeetingEndPlusFiveMinutes() {
        let h = Harness()
        h.begin()
        h.clock.set(h.endsAt.addingTimeInterval(-1))
        h.session.tick()
        #expect(h.muted() == true && h.session.isActive)
        h.clock.set(h.endsAt)
        h.session.tick()
        #expect(h.muted() == false && !h.session.isActive && h.store.stored.isEmpty)
    }

    @Test func shortcutTogglesWhileActive() {
        let h = Harness()
        h.begin()
        h.session.toggleMute()
        #expect(h.muted() == false && h.session.info?.mic == .unmuted && h.store.stored.isEmpty)
        h.session.toggleMute()
        #expect(h.muted() == true && h.session.info?.mic == .mutedByJoiner && h.store.stored.count == 1)
        h.session.release(.dismissed)
        #expect(h.muted() == false && h.store.stored.isEmpty)
    }

    @Test func explicitUnmuteIsNotOverriddenByRelease() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)])   // started muted
        h.begin()
        h.session.unmute()
        h.session.release(.autoRestore)
        #expect(h.muted() == false)          // the user's explicit choice wins over "original"
    }

    @Test func releaseRestoresAnOriginallyMutedMicAfterRemute() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)])
        h.begin()
        h.session.toggleMute()               // unmute
        h.session.toggleMute()               // mute again: Joiner now holds it
        #expect(h.store.stored.first?.originalMuted == true)
        h.session.release(.dismissed)
        #expect(h.muted() == true && h.store.stored.isEmpty)
    }

    @Test func externalUnmuteIsRespectedAndNotRemuted() {
        let h = Harness()
        h.begin()
        let writes = h.audio.writeCount
        h.clock.advance(10)
        h.audio.setExternally("mic", muted: false)
        h.restorer.checkExternalUnmutes()              // the background restorer notices
        #expect(h.session.info?.mic == .unmuted && !h.session.isHoldingMute)
        #expect(h.audio.writeCount == writes && h.store.stored.isEmpty)
    }

    @Test func failedRestoreKeepsTheRecordAndRetries() {
        let h = Harness()
        h.begin()
        h.audio.setRejectsWrites("mic", true)
        h.session.release(.dismissed)
        #expect(h.muted() == true && h.store.stored.count == 1)       // still muted, but recorded
        h.audio.setRejectsWrites("mic", false)
        h.audio.setDefault("mic")                                      // device-list change: the listener retries
        #expect(h.muted() == false && h.store.stored.isEmpty)
    }

    @Test func newSessionAdoptsAnUnfinishedMuteInsteadOfTreatingItAsAlreadyMuted() {
        let h = Harness()
        h.begin()
        h.audio.setRejectsWrites("mic", true)
        h.session.release(.dismissed)                                  // restore failed, still muted
        h.session.begin(title: "Next", meetingEnd: h.meetingEnd)
        #expect(h.session.info?.mic == .mutedByJoiner && h.session.info?.originalMuted == false)
        h.audio.setRejectsWrites("mic", false)
        h.session.release(.dismissed)
        #expect(h.muted() == false && h.store.stored.isEmpty)          // original (unmuted) is restored
    }

    // MARK: Launch recovery

    @Test func staleRecordIsRestoredOnLaunch() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)], stored: [state("mic")])
        let report = h.session.recoverOnLaunch()
        #expect(h.muted() == false && h.store.stored.isEmpty)
        #expect(report.restored == ["mic"] && report.isClean)
    }

    @Test func staleRecordRestoresAnOriginallyMutedMicToMuted() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)], stored: [state("mic", original: true)])
        h.session.recoverOnLaunch()
        #expect(h.muted() == true && h.store.stored.isEmpty)
    }

    @Test func staleRecordForAbsentDeviceIsKeptAndRestoredWhenItReturns() {
        var absent = FakeAudioInput.device("bt", muted: true)
        absent.present = false
        let h = Harness(devices: [absent, FakeAudioInput.device("mic")], defaultUID: "mic", stored: [state("bt")])
        let report = h.session.recoverOnLaunch()
        #expect(report.deferred == ["bt"] && h.store.stored.count == 1)
        h.audio.setPresent("bt", true)
        #expect(h.muted("bt") == false && h.store.stored.isEmpty)
    }

    @Test func recordWithoutAHeldMuteIsDiscardedWithoutWriting() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)], stored: [state("mic", held: false)])
        let report = h.session.recoverOnLaunch()
        #expect(h.audio.writeCount == 0 && h.muted() == true && h.store.stored.isEmpty)
        #expect(report.discarded == 1)
    }

    @Test func recoveryWithoutAFileDoesNothing() {
        let h = Harness()
        h.session.recoverOnLaunch()
        #expect(h.audio.writeCount == 0 && h.store.stored.isEmpty)
    }

    @Test func failedRecoveryWriteKeepsTheRecord() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)], stored: [state("mic")])
        h.audio.setRejectsWrites("mic", true)
        let report = h.session.recoverOnLaunch()
        #expect(report.deferred == ["mic"] && h.store.stored.count == 1 && h.muted() == true)
    }

    @Test func restoreNowWorksWithoutASessionAndClearsStaleRecords() {
        let h = Harness(devices: [FakeAudioInput.device("mic", muted: true)], stored: [state("mic")])
        #expect(!h.session.isActive)
        h.session.restoreNow()
        #expect(h.muted() == false && h.store.stored.isEmpty)
    }

    @Test func recoveryRunsOffTheMainThreadLikeASignalHandler() async {
        let audio = FakeAudioInput([FakeAudioInput.device("mic", muted: true)])
        let store = InMemoryStateStore([state("mic")])
        let logger = RecordingLogger()
        await Task.detached {
            _ = PreflightRecovery.run(store: store, audio: audio, logger: logger, reason: "test")
        }.value
        #expect(audio.mutedValue("mic") == false && store.stored.isEmpty)
    }

    // MARK: Invariants

    @Test func nothingIsEverMutedWithoutASession() {
        let h = Harness()
        h.session.toggleMute()
        h.session.unmute()
        h.session.tick()
        h.session.inputsChanged(defaultDevice: nil)
        #expect(h.audio.writeCount == 0 && h.muted() == false)
    }

    @Test func cameraIsPolledOnlyWhileASessionIsActive() {
        let h = Harness()
        h.session.tick()
        #expect(h.camera.reads == 0)
        h.begin()
        let afterBegin = h.camera.reads
        h.session.tick()
        #expect(h.camera.reads == afterBegin + 1)
        h.camera.set(.on)
        h.session.tick()
        #expect(h.session.camera == .on)
        h.session.release(.dismissed)
        let afterRelease = h.camera.reads
        h.session.tick()
        #expect(h.camera.reads == afterRelease)
    }

    @Test func everyTransitionIsLogged() {
        let h = Harness()
        h.begin()
        h.session.toggleMute()
        h.session.toggleMute()
        h.session.release(.dismissed)
        for fragment in ["session BEGIN", "MUTED 'mic'", "UNMUTED by user", "session END", "MUTE WRITE", "record SAVED", "record RETAINED", "record DROPPED"] {
            #expect(h.logger.contains(fragment), "missing log: \(fragment)")
        }
    }
}

/// Reference box for closures that need to record values.
final class Box<T>: @unchecked Sendable {
    var value: T
    init(_ v: T) { value = v }
}

struct JSONPreflightStateStoreTests {
    private func url() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("preflight-state.json")
    }

    @Test func roundTripsAndClears() throws {
        let store = JSONPreflightStateStore(fileURL: url())
        #expect(store.load().isEmpty)
        let s = state("mic")
        try store.save([s])
        #expect(store.load() == [s])
        store.clear()
        #expect(store.load().isEmpty)
    }

    @Test func corruptFileIsSetAsideNotCrashed() throws {
        let u = url()
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: u)
        let store = JSONPreflightStateStore(fileURL: u)
        #expect(store.load().isEmpty)
        #expect(FileManager.default.fileExists(atPath:
            u.deletingLastPathComponent().appendingPathComponent("preflight-state.corrupt.json").path))
    }
}

struct PreflightChipsTests {
    @Test func micChips() {
        #expect(PreflightChips.mic(.mutedByJoiner).text == "Mic: muted by \(AppInfo.displayName)")
        #expect(PreflightChips.mic(.alreadyMuted).tone == .good)
        let cannot = PreflightChips.mic(.cannotMute)
        #expect(cannot.text == "Can't mute this microphone — mute it inside the meeting app")
        #expect(cannot.tone == .warning)
        let after = PreflightChips.mic(.mutedAfterSwitch(device: "MacBook Air Microphone", previous: "Jabra Elite 3", previousDisconnected: true))
        #expect(after.text == "Mic muted on MacBook Air Microphone — Jabra Elite 3 disconnected" && after.tone == .good)
        let still = PreflightChips.mic(.mutedAfterSwitch(device: "Studio Mic", previous: "Built-in", previousDisconnected: false))
        #expect(still.text == "Mic muted on Studio Mic — default input changed from Built-in")
        let cannotNew = PreflightChips.mic(.cannotMuteSwitched("HDMI Audio"))
        #expect(cannotNew.text == "Can't mute HDMI Audio — mute it inside the meeting app" && cannotNew.tone == .warning)
    }

    @Test func cameraChips() {
        #expect(PreflightChips.camera(.off).text == "Camera: off")
        #expect(PreflightChips.camera(.on).text == "Camera: ON" && PreflightChips.camera(.on).tone == .alert)
    }
}

struct PillActionTests {
    @Test func buttonTitles() {
        #expect(PreflightChips.pillAction(for: .mutedByJoiner) == "Unmute")
        #expect(PreflightChips.pillAction(for: .alreadyMuted) == "Unmute")
        #expect(PreflightChips.pillAction(for: .unmuted) == "Mute")
        #expect(PreflightChips.pillAction(for: .cannotMute) == nil)
        #expect(PreflightChips.pillAction(for: .mutedAfterSwitch(device: "a", previous: "b", previousDisconnected: true)) == "Unmute")
        #expect(PreflightChips.pillAction(for: .cannotMuteSwitched("a")) == nil)
    }
}
