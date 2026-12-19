import Foundation
import Testing
@testable import Joiner

/// Product decision: if the default input changes during a session, the NEW default is muted automatically.
@MainActor
private struct Switch {
    let audio: FakeAudioInput
    let store = InMemoryStateStore()
    let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
    let logger = RecordingLogger()
    let rig: SessionRig
    var session: PreflightSession { rig.session }
    var delay: ManualDelay { rig.delay }
    var meetingEnd: Date { clock.now.addingTimeInterval(30 * 60) }

    init(_ devices: [FakeAudioInput.Device], defaultUID: String, asyncWorkers: Bool = false) {
        audio = FakeAudioInput(devices, defaultUID: defaultUID)
        rig = SessionRig(audio: audio, camera: FakeCamera(.off), store: store, clock: clock, logger: logger,
                         asyncWorkers: asyncWorkers)
    }

    static func jabraAndMac(macCanMute: Bool = true, macMuted: Bool = false) -> [FakeAudioInput.Device] {
        [FakeAudioInput.device("jabra", name: "Jabra Elite 3"),
         FakeAudioInput.device("mac", name: "MacBook Air Microphone", muted: macMuted, canMute: macCanMute)]
    }

    func begin() { session.begin(title: "Standup", meetingEnd: meetingEnd) }
    func muted(_ uid: String) -> Bool? { audio.mutedValue(uid) }
    func records() -> [String] { store.stored.map(\.deviceUID).sorted() }
    func writes() -> [String] { audio.writes.map { "\($0.uid)=\($0.muted ? 1 : 0)" } }

    /// Generous limit: see PreflightMainThreadTests.wait.
    func wait(_ seconds: TimeInterval = 20, until condition: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return condition()
    }
}

@MainActor
struct PreflightDefaultSwitchTests {
    // MARK: 1. order of operations / 5. chip text and log reason

    @Test func disconnectMutesTheNewDefaultFirstWithItsOwnRecordThenReleasesTheOldOneAfterTheSettleDelay() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        #expect(t.muted("jabra") == true && t.records() == ["jabra"])

        t.audio.disconnect("jabra", newDefault: "mac")                      // the headset dies
        // The new default is muted immediately, and its own record exists...
        #expect(t.muted("mac") == true)
        #expect(t.records() == ["jabra", "mac"])
        // ...and the old device is NOT touched yet: no instant where nothing is muted.
        #expect(t.writes() == ["jabra=1", "mac=1"])
        #expect(t.session.info?.mic == .mutedAfterSwitch(device: "MacBook Air Microphone", previous: "Jabra Elite 3", previousDisconnected: true))
        #expect(PreflightChips.mic(t.session.info!.mic).text == "Mic muted on MacBook Air Microphone — Jabra Elite 3 disconnected")

        // The record for the new device was saved BEFORE its write.
        let log = t.logger.all
        let saved = log.firstIndex { $0.contains("record SAVED device='MacBook Air Microphone'") && $0.contains("about to mute") }
        let wrote = log.firstIndex { $0.contains("MUTE WRITE muted=true device='MacBook Air Microphone'") }
        #expect(saved != nil && wrote != nil && saved! < wrote!)

        t.delay.fire()                                                      // 500 ms pass without further changes
        #expect(t.records() == ["jabra", "mac"])                            // the absent device's record stays, retained
        #expect(t.store.stored.first { $0.deviceUID == "jabra" }?.retained == true)
        #expect(t.muted("mac") == true)
    }

    @Test func theAutoMuteHasADistinctLogReason() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.disconnect("jabra", newDefault: "mac")
        #expect(t.logger.contains("default input changed -> auto-mute new device MacBook Air Microphone"))
        #expect(t.logger.contains("MUTE WRITE muted=true device='MacBook Air Microphone'")
                && t.logger.all.contains { $0.contains("reason=default input changed -> auto-mute new device MacBook Air Microphone") })
    }

    @Test func aDeadHeadsetThatFirstLeavesNoDefaultStillNamesTheRightDeviceInTheChip() {
        // Real systems report "no default input" before the new default: the chip must still name the headset.
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.disconnect("jabra", newDefault: nil)                        // interim: no default input at all
        #expect(t.session.info?.mic == .noInputDevice && t.muted("jabra") == true)
        t.audio.setDefault("mac")                                           // then the system picks the built-in mic
        #expect(t.muted("mac") == true)
        #expect(t.session.info?.mic == .mutedAfterSwitch(device: "MacBook Air Microphone", previous: "Jabra Elite 3", previousDisconnected: true))
    }

    @Test func aStaleEarlierSwitchDoesNotLeakIntoALaterChip() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.setDefault("mac")                                           // jabra -> mac (jabra still connected)
        t.audio.setDefault("jabra")                                         // mac -> jabra
        t.audio.disconnect("jabra", newDefault: nil)
        t.audio.setDefault("mac")                                           // later: jabra dies, mac takes over
        #expect(t.session.info?.mic == .mutedAfterSwitch(device: "MacBook Air Microphone", previous: "Jabra Elite 3", previousDisconnected: true))
    }

    @Test func ifTheOldDeviceIsStillPresentTheChipSaysTheDefaultChanged() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.setDefault("mac")                                           // the user switched input in System Settings
        #expect(t.session.info?.mic == .mutedAfterSwitch(device: "MacBook Air Microphone", previous: "Jabra Elite 3", previousDisconnected: false))
        #expect(PreflightChips.mic(t.session.info!.mic).text == "Mic muted on MacBook Air Microphone — default input changed from Jabra Elite 3")
    }

    // MARK: 4. releasing ALL devices, each to its own original

    @Test func unmuteReleasesBothDevicesAndReconnectRestoresTheRetainedOne() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.disconnect("jabra", newDefault: "mac")
        t.delay.fire()                                                      // jabra is now retained (absent)

        t.session.unmute()                                                  // button / shortcut
        #expect(t.muted("mac") == false)                                    // the active mic is unmuted
        #expect(t.session.info?.mic == .unmuted && !t.session.isHoldingMute)
        #expect(t.records() == ["jabra"])                                   // only the absent device's record remains

        t.audio.connect("jabra", asDefault: false)                          // headset comes back (still muted in hardware)
        #expect(t.muted("jabra") == false)                                  // restored to ITS original
        #expect(t.records().isEmpty)
    }

    @Test func unmuteBeforeTheSettleDelayStillReleasesTheOldDeviceThatIsStillConnected() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.setDefault("mac")                                           // both devices muted by the session now
        #expect(t.muted("jabra") == true && t.muted("mac") == true)
        t.session.unmute()                                                  // no waiting for the debounce
        #expect(t.muted("jabra") == false && t.muted("mac") == false)       // BOTH released
        #expect(t.records().isEmpty && !t.session.isHoldingMute)
    }

    @Test func sessionEndReleasesEveryDeviceItMuted() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.setDefault("mac")
        t.session.release(.dismissed)
        #expect(t.muted("jabra") == false && t.muted("mac") == false && t.records().isEmpty)
    }

    @Test func quitReleasesEveryDeviceItMuted() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.setDefault("mac")
        var done = false
        t.session.prepareForQuit { done = true }
        #expect(done && t.muted("jabra") == false && t.muted("mac") == false && t.records().isEmpty)
    }

    @Test func autoRestoreAtTheDeadlineReleasesEveryDevice() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.setDefault("mac")
        t.clock.set(t.meetingEnd.addingTimeInterval(PreflightConfig.restoreGrace))
        t.session.tick()
        #expect(t.muted("jabra") == false && t.muted("mac") == false && t.records().isEmpty)
    }

    @Test func restoreMicCommandRestoresEveryRecordedDeviceToItsOwnOriginal() {
        let audio = FakeAudioInput([FakeAudioInput.device("a", muted: true), FakeAudioInput.device("b", muted: true)])
        func record(_ uid: String, original: Bool) -> PreflightState {
            PreflightState(deviceUID: uid, deviceName: uid, originalMuted: original, heldMuted: true,
                           since: .now, endsAt: .now, meetingTitle: "Crashed")
        }
        let store = InMemoryStateStore([record("a", original: false), record("b", original: true)])
        #expect(RestoreMicCommand.run(store: store, audio: audio) == 0)
        #expect(audio.mutedValue("a") == false && audio.mutedValue("b") == true)   // each to its own original
        #expect(store.stored.isEmpty)
    }

    @Test func aRetainedRecordForAnAbsentDeviceSurvivesEveryExitUntilItReconnects() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.disconnect("jabra", newDefault: "mac")
        t.delay.fire()
        t.session.release(.dismissed)
        t.session.restoreNow()
        var quit = false
        t.session.prepareForQuit { quit = true }
        #expect(quit && t.records() == ["jabra"])                           // still waiting for the headset
        t.audio.connect("jabra", asDefault: false)
        #expect(t.records().isEmpty && t.muted("jabra") == false)
    }

    @Test func theHeadsetComingBackAsDefaultIsMutedAgainWhileTheSessionLasts() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.disconnect("jabra", newDefault: "mac")
        t.delay.fire()
        t.audio.connect("jabra", asDefault: true)                           // restored first, then it is the default again
        #expect(t.muted("jabra") == true)                                   // ...and muted again, with a fresh record
        #expect(t.writes() == ["jabra=1", "mac=1", "jabra=0", "jabra=1"])
        t.delay.fire()
        #expect(t.muted("mac") == false)                                    // the interim mic is released after settling
        t.session.release(.dismissed)
        #expect(t.muted("jabra") == false && t.records().isEmpty)
    }

    // MARK: 2. new device without Mute / 3. new device already muted

    @Test func aNewDeviceWithoutMuteGetsAWarningAndTheSessionContinues() {
        let t = Switch(Switch.jabraAndMac(macCanMute: false), defaultUID: "jabra")
        t.begin()
        t.audio.disconnect("jabra", newDefault: "mac")
        #expect(t.session.info?.mic == .cannotMuteSwitched("MacBook Air Microphone"))
        #expect(PreflightChips.mic(t.session.info!.mic).text == "Can't mute MacBook Air Microphone — mute it inside the meeting app")
        #expect(t.writes() == ["jabra=1"])                                  // nothing written to the new device
        #expect(t.session.isActive)
        t.delay.fire()
        #expect(t.store.stored.map(\.deviceUID) == ["jabra"] && t.store.stored[0].retained)   // old one released/retained
        t.audio.connect("jabra", asDefault: true)
        #expect(t.muted("jabra") == true && t.session.isActive)             // and a muteable device is muted again
    }

    @Test func aNewDeviceThatWasAlreadyMutedIsLeftMutedWhenTheSessionEnds() {
        let t = Switch(Switch.jabraAndMac(macMuted: true), defaultUID: "jabra")
        t.begin()
        t.audio.disconnect("jabra", newDefault: "mac")
        #expect(t.session.info?.mic == .alreadyMuted && t.session.info?.originalMuted == true)
        #expect(t.writes() == ["jabra=1"])                                  // no write, no record for the muted new device
        #expect(t.records() == ["jabra"])
        t.session.release(.dismissed)
        #expect(t.muted("mac") == true)                                     // exactly as for a first device that was muted
        #expect(t.writes().filter { $0.hasPrefix("mac") }.isEmpty)
    }

    // MARK: 6. flapping

    @Test func flappingMutesEveryNewDefaultImmediatelyButReleasesOldOnesOnlyAfterTheLastChangeSettles() {
        let devices = [FakeAudioInput.device("a", name: "A"), FakeAudioInput.device("b", name: "B"),
                       FakeAudioInput.device("c", name: "C")]
        let t = Switch(devices, defaultUID: "a")
        t.begin()
        t.audio.setDefault("b")
        t.audio.setDefault("a")                                             // flaps back: already muted, no write
        t.audio.setDefault("b")                                             // and again
        t.audio.setDefault("c")
        #expect(t.muted("a") == true && t.muted("b") == true && t.muted("c") == true)
        #expect(t.writes() == ["a=1", "b=1", "c=1"])                        // each muted once, immediately; NOTHING released yet
        #expect(t.session.info?.device?.uid == "c")

        t.delay.fire()                                                      // only now, after the last change settled
        #expect(t.muted("a") == false && t.muted("b") == false && t.muted("c") == true)
        #expect(t.writes() == ["a=1", "b=1", "c=1", "a=0", "b=0"])
        #expect(t.records() == ["c"])
    }

    @Test func eachChangeRestartsTheSettleTimer() {
        let t = Switch(Switch.jabraAndMac(), defaultUID: "jabra")
        t.begin()
        t.audio.setDefault("mac")
        t.audio.setDefault("jabra")
        t.delay.fire()                                                      // every scheduled timer fires; only the last counts
        #expect(t.muted("mac") == false && t.muted("jabra") == true)
        #expect(t.delay.scheduled.allSatisfy { $0 == PreflightConfig.settleDelay && $0 == 0.5 })
    }

    @Test func changesWhileAWriteIsInFlightAreQueuedAndTheLatestDefaultEndsUpMuted() async {
        let devices = [FakeAudioInput.device("a", name: "A"), FakeAudioInput.device("b", name: "B"),
                       FakeAudioInput.device("c", name: "C")]
        let t = Switch(devices, defaultUID: "a", asyncWorkers: true)
        t.begin()
        #expect(await t.wait { t.session.info?.mic == .mutedByJoiner })
        t.audio.setWriteDelay(0.3)
        t.audio.setDefault("b")                                             // b's mute starts (slow)...
        t.audio.setDefault("c")                                             // ...and the default moves again meanwhile
        // Wait for the SESSION to have finished with c (not busy), not just for the fake to report it muted: the fake's flag
        // flips on the worker thread a moment before the session handles the completion on the main actor and schedules its
        // settle timer. Firing the timer before that would find nothing scheduled.
        #expect(await t.wait {
            guard let info = t.session.info, info.device?.uid == "c" else { return false }
            if case .busy = info.mic { return false }
            return t.muted("c") == true
        })
        // The change events are read asynchronously, so b may or may not have been seen; either way the OLD device
        // (a) is not released while changes are still settling, and the latest default (c) is muted.
        #expect(t.muted("a") == true)
        t.audio.setWriteDelay(0)
        t.delay.fire()
        #expect(await t.wait { t.muted("a") == false && t.muted("b") == false })
        #expect(t.muted("c") == true && t.records() == ["c"])
    }
}
