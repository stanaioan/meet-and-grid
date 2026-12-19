import Foundation
import Testing
@testable import Joiner

/// Proves the main thread never waits for CoreAudio: a fake whose every call blocks for a long time,
/// real worker queues like the app's, and a hard bound on how long each UI-facing call may take.
@MainActor
struct PreflightMainThreadTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private struct Rig {
        let audio: FakeAudioInput
        let store = InMemoryStateStore()
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        let logger = RecordingLogger()
        let rig: SessionRig
        var session: PreflightSession { rig.session }
        var meetingEnd: Date { clock.now.addingTimeInterval(30 * 60) }

        @MainActor init(_ devices: [FakeAudioInput.Device] = [FakeAudioInput.device("mic", name: "Mic")]) {
            audio = FakeAudioInput(devices)
            rig = SessionRig(audio: audio, camera: FakeCamera(.off), store: store, clock: clock,
                             logger: logger, asyncWorkers: true)
        }
    }

    /// Seconds the main thread spent inside `body`.
    private func elapsed(_ body: () -> Void) -> TimeInterval {
        let start = Date()
        body()
        return Date().timeIntervalSince(start)
    }

    /// Polls for the final state; the limit is generous because the test host's main thread has been seen stalling for
    /// several seconds (see CLAUDE.md, Known gaps). A passing test returns as soon as the state is reached.
    private func wait(_ seconds: TimeInterval = 20, until condition: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return condition()
    }

    private static let budget: TimeInterval = 0.1

    @Test func beginReturnsImmediatelyEvenIfEveryAudioCallBlocks() async {
        let r = Rig()
        r.audio.setReadDelay(0.8)
        r.audio.setWriteDelay(0.8)
        let t = elapsed { r.session.begin(title: "A", meetingEnd: r.meetingEnd) }
        #expect(t < Self.budget, "begin blocked the main thread for \(t) s")
        #expect(r.session.info?.mic == .busy("checking…"))
        #expect(await wait { r.session.info?.mic == .mutedByJoiner })
        #expect(r.audio.mutedValue("mic") == true)
    }

    @Test func unmuteMuteRestoreAndQuitNeverBlockTheMainThread() async {
        let r = Rig()
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        #expect(await wait { r.session.info?.mic == .mutedByJoiner })

        r.audio.setReadDelay(0.8)
        r.audio.setWriteDelay(0.8)

        var t = elapsed { r.session.unmute() }
        #expect(t < Self.budget, "unmute blocked for \(t) s")
        #expect(r.session.info?.mic == .busy("unmuting…"))                    // brief busy state, not a freeze
        #expect(await wait { r.session.info?.mic == .unmuted })
        #expect(r.audio.mutedValue("mic") == false)

        t = elapsed { r.session.toggleMute() }                                // mute again
        #expect(t < Self.budget, "mute blocked for \(t) s")
        #expect(r.session.info?.mic == .busy("muting…"))
        #expect(await wait { r.session.info?.mic == .mutedByJoiner })

        var restored: RecoveryReport?
        t = elapsed { r.session.restoreNow { restored = $0 } }
        #expect(t < Self.budget, "restoreNow blocked for \(t) s")
        #expect(await wait { restored != nil })
        #expect(r.audio.mutedValue("mic") == false && r.store.stored.isEmpty)

        r.session.begin(title: "B", meetingEnd: r.meetingEnd)
        #expect(await wait { r.session.info?.mic == .mutedByJoiner })
        var quitDone = false
        t = elapsed { r.session.prepareForQuit { quitDone = true } }
        #expect(t < Self.budget, "prepareForQuit blocked for \(t) s")
        #expect(await wait { quitDone })
        #expect(r.audio.mutedValue("mic") == false && r.store.stored.isEmpty)    // restored before the app may exit
    }

    @Test func aSessionEndedWhileTheMuteIsInFlightNeverLeavesTheMicMuted() async {
        let r = Rig()
        r.audio.setWriteDelay(0.6)                                             // the mute write is slow
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        #expect(await wait { r.audio.writeCount >= 0 && r.store.stored.count == 1 })   // record saved before the write
        r.session.release(.countdownCancelled)                                 // user cancels mid-write
        #expect(await wait(20) { r.audio.mutedValue("mic") == false && r.store.stored.isEmpty })
        #expect(!r.session.isActive)
    }

    @Test func overlappingUserActionsAreIgnoredWhileOneIsInFlight() async {
        let r = Rig()
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        #expect(await wait { r.session.info?.mic == .mutedByJoiner })
        r.audio.setWriteDelay(0.4)
        r.session.unmute()
        let writesBefore = r.audio.writeCount
        r.session.unmute()                                                     // ignored
        r.session.toggleMute()                                                 // ignored
        #expect(await wait { r.session.info?.mic == .unmuted })
        #expect(r.audio.writeCount == writesBefore + 1)
    }

    @Test func aWedgedDeviceTimesOutInsteadOfHangingTheSession() async {
        let r = Rig()
        r.audio.setReadDelay(3)                                                // longer than the 2 s audio timeout
        r.session.begin(title: "A", meetingEnd: r.meetingEnd)
        #expect(await wait(15) { r.session.info?.mic == .noInputDevice || r.session.info?.mic == .cannotMute })
        #expect(r.audio.writeCount == 0)
    }
}
