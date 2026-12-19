import AppKit
import SwiftUI
import Testing
@testable import Joiner

/// Renders the menu's pending-restore rows offscreen (popover width 296 pt) and checks that long text wraps
/// instead of being truncated, in both the normal and the confirmation state.
@MainActor
struct PendingRestoreRowsRenderTests {
    private func session(deviceName: String) -> (PreflightSession, InMemoryStateStore) {
        let audio = FakeAudioInput([FakeAudioInput.device("bt", name: deviceName)], defaultUID: "bt")
        let store = InMemoryStateStore()
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        let rig = SessionRig(audio: audio, camera: FakeCamera(.off), store: store, clock: clock, logger: RecordingLogger())
        rig.session.begin(title: "A", meetingEnd: clock.now.addingTimeInterval(1800))
        audio.disconnect("bt", newDefault: nil)
        rig.delay.fire()
        rig.session.release(.dismissed)
        rig.session.refreshPending()
        return (rig.session, store)
    }

    private func height(of session: PreflightSession, save name: String) -> CGFloat {
        let view = PendingRestoreRowsView(session: session)
            .padding(12).frame(width: 320, alignment: .leading)
            .background(Color(nsColor: .windowBackgroundColor))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png"))
        }
        return renderer.nsImage?.size.height ?? 0
    }

    @Test func aLongDeviceNameWrapsOntoSeveralLinesInsteadOfBeingTruncated() {
        let (s, _) = session(deviceName: "Jabra Elite 3 Business Edition Headset (Bluetooth)")
        let tall = height(of: s, save: "joiner-pending-long")
        let (short, _) = session(deviceName: "Mic")
        #expect(tall > height(of: short, save: "joiner-pending-short") + 8, "long text did not wrap: \(tall)")
    }

    @Test func theConfirmationShowsTheWarningAndBothChoices() {
        let (s, _) = session(deviceName: "Jabra Elite 3")
        let before = height(of: s, save: "joiner-pending-normal")
        s.requestForget(uid: "bt")
        let after = height(of: s, save: "joiner-pending-confirm")
        #expect(after > before + 20, "confirmation not shown: \(before) -> \(after)")
    }
}
