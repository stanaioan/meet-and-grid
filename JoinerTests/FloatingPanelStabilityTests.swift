import AppKit
import Observation
import SwiftUI
import Testing
@testable import Joiner

@MainActor
@Observable
final class StressModel {
    var lines = 1
    var wide = false
}

private struct StressContent: View {
    let model: StressModel
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(0..<model.lines, id: \.self) { i in
                Text("Microphone changed: Jabra Elite 3 is NOT muted — line \(i)").fixedSize(horizontal: false, vertical: true)
            }
            if model.wide { Text("A much wider row of text that makes the preferred width change as well").lineLimit(1) }
            // Fractional heights (text metrics, Dynamic Type, Retina) are what real content produces.
            Color.clear.frame(height: CGFloat(model.lines) * 3.37 + 0.41)
        }
        .padding(10)
        .frame(width: 360, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Counts every frame change of a panel, from the outside (works for any FloatingPanel implementation).
@MainActor
private final class FrameCounter {
    private(set) var resizes = 0
    private(set) var moves = 0
    nonisolated(unsafe) private var tokens: [NSObjectProtocol] = []
    init(_ panel: NSPanel) {
        tokens.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: panel, queue: nil
        ) { [weak self] _ in MainActor.assumeIsolated { self?.resizes += 1 } })
        tokens.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: nil
        ) { [weak self] _ in MainActor.assumeIsolated { self?.moves += 1 } })
    }
    var total: Int { resizes + moves }
    deinit { tokens.forEach { NotificationCenter.default.removeObserver($0) } }
}

@MainActor
struct FloatingPanelStabilityTests {
    /// Lets the main run loop run (layout, display cycles, notifications) for a while.
    private func spin(_ seconds: TimeInterval) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }

    private func makePanel(_ model: StressModel, anchor: FloatingPanel.Anchor) -> FloatingPanel {
        let panel = FloatingPanel.make(StressContent(model: model), anchor: anchor)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        return panel
    }

    @Test(arguments: [FloatingPanel.Anchor.topRight, .topCenter])
    func contentOfVaryingHeightSettlesWithABoundedNumberOfFrameChanges(anchor: FloatingPanel.Anchor) async {
        let model = StressModel()
        let panel = makePanel(model, anchor: anchor)
        defer { panel.orderOut(nil) }
        await spin(0.3)
        let counter = FrameCounter(panel)

        // Switch between 1, 3, 2, 5, 1 ... rows with a wider variant in between, like the pill
        // going normal -> warning (+ "Mute it") -> normal.
        for lines in [3, 2, 5, 1, 4, 1, 6, 2] {
            model.lines = lines
            model.wide.toggle()
            await spin(0.15)
        }
        await spin(0.5)

        // 8 content changes can need at most a few frame changes each; a layout loop needs hundreds.
        #expect(panel.frameApplyCount <= 8 + 1, "setFrame called \(panel.frameApplyCount) times for 8 content changes")
        #expect(counter.total <= 8 * 3, "frame changed \(counter.total) times (resizes \(counter.resizes), moves \(counter.moves))")

        // And it is quiet afterwards: no frame changes while nothing changes.
        let settled = counter.total
        await spin(0.7)
        #expect(counter.total == settled, "panel kept changing its frame with no content change")
    }

    @Test func panelStaysAnchoredAndFitsItsContentAfterChanges() async {
        let model = StressModel()
        let panel = makePanel(model, anchor: .topRight)
        defer { panel.orderOut(nil) }
        await spin(0.3)
        let topRight = NSPoint(x: panel.frame.maxX, y: panel.frame.maxY)
        model.lines = 5
        await spin(0.5)
        #expect(abs(panel.frame.maxX - topRight.x) < 1 && abs(panel.frame.maxY - topRight.y) < 1,
                "top-right corner moved: \(panel.frame) vs \(topRight)")
        #expect(panel.frame.height > 80, "panel did not grow with its content: \(panel.frame)")
    }
}

/// The real pill, switching to the "Microphone changed ... NOT muted + Mute it" warning (the reported trigger).
@MainActor
struct PillWarningStabilityTests {
    private func spin(_ seconds: TimeInterval) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }

    @Test func pillSwitchingBetweenNormalAndWarningStatesSettles() async {
        let audio = FakeAudioInput([FakeAudioInput.device("jabra", name: "Jabra Elite 3"),
                                    FakeAudioInput.device("mac", name: "MacBook Air Microphone")], defaultUID: "jabra")
        let session = SessionRig(
            audio: audio, camera: FakeCamera(.off), store: InMemoryStateStore(),
            clock: FakeClock(Date(timeIntervalSince1970: 1_800_000_000)), logger: RecordingLogger()).session
        session.begin(title: "Standup", meetingEnd: Date(timeIntervalSince1970: 1_800_001_800))

        let panel = FloatingPanel.make(PreflightPillView(session: session) {}, anchor: .topRight, width: 420)
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        await spin(0.4)
        let counter = FrameCounter(panel)

        for _ in 0..<4 {
            audio.disconnect("jabra", newDefault: "mac")   // headset died: chip text changes ("... disconnected")
            await spin(0.2)
            audio.connect("jabra", asDefault: true)          // back again: chip text changes again
            await spin(0.2)
        }
        await spin(0.5)
        #expect(counter.total <= 8 * 3, "frame changed \(counter.total) times (resizes \(counter.resizes), moves \(counter.moves))")
        let settled = counter.total
        await spin(0.7)
        #expect(counter.total == settled, "pill kept changing its frame with no content change")
    }
}

@MainActor
struct FloatingPanelPlacementTests {
    private func spin(_ seconds: TimeInterval) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }

    /// The panel must sit at its anchor on a real screen, not at the origin: top-right and top-center.
    @Test(arguments: [FloatingPanel.Anchor.topRight, .topCenter])
    func panelIsPlacedAtItsAnchorOnAScreen(anchor: FloatingPanel.Anchor) async {
        let model = StressModel()
        let panel = FloatingPanel.make(StressContent(model: model), anchor: anchor)
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        await spin(0.4)
        let screen = NSScreen.screens.first { $0.frame.intersects(panel.frame) }
        #expect(screen != nil, "panel \(panel.frame) is on no screen: \(NSScreen.screens.map(\.frame))")
        guard let screen else { return }
        let visible = screen.visibleFrame
        #expect(panel.frame.maxY <= visible.maxY && panel.frame.maxY >= visible.maxY - 40, "not at the top: \(panel.frame) in \(visible)")
        switch anchor {
        case .topRight: #expect(panel.frame.maxX <= visible.maxX && panel.frame.maxX >= visible.maxX - 40)
        case .topCenter: #expect(abs(panel.frame.midX - visible.midX) < 2)
        }
    }
}
