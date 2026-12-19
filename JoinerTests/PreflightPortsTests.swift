import Foundation
import Testing
@testable import Joiner

/// Sanity checks for the fakes (the session tests rely on them). The real ports are not constructed in tests (`TestHost`).
struct PreflightPortsTests {
    @Test func fakeMuteRoundTripAndWriteLog() {
        let audio = FakeAudioInput([FakeAudioInput.device("a")])
        let d = audio.defaultInputDevice()!
        #expect(audio.isMuted(d) == false)
        #expect(audio.setMuted(true, on: d))
        #expect(audio.isMuted(d) == true)
        #expect(audio.writeCount == 1)
    }

    @Test func fakeRefusesWhenUnmutableOrRejecting() {
        let audio = FakeAudioInput([FakeAudioInput.device("a", canMute: false), FakeAudioInput.device("b")])
        let a = audio.device(withUID: "a")!, b = audio.device(withUID: "b")!
        #expect(!audio.canMute(a) && !audio.setMuted(true, on: a))
        audio.setRejectsWrites("b", true)
        #expect(!audio.setMuted(true, on: b) && audio.isMuted(b) == false)
    }

    @Test func fakeObservationFiresAndCancels() {
        let audio = FakeAudioInput([FakeAudioInput.device("a")])
        let counter = Counter()
        let token = audio.observeInputChanges(on: .main) { counter.bump() }
        audio.setDefault("a")
        token.cancel()
        audio.setDefault("a")
        #expect(counter.value == 1 && audio.observerCount == 0)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func bump() { lock.withLock { n += 1 } }
    var value: Int { lock.withLock { n } }
}
