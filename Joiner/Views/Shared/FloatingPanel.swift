import AppKit
import SwiftUI

/// Non-activating floating panel shared by the countdown and the pill.
/// Never becomes key or main, so showing it can't steal keyboard focus.
///
/// Frame ownership (this fixes a main-thread layout loop):
/// - The hosting view is NOT the window's contentView. As a contentView, `NSHostingView` resizes the
///   window itself (`updateAnimatedWindowSize`) and fights any other code that sets the frame; it sits
///   inside a plain container view instead, where it can only size itself.
/// - The SwiftUI content has a fixed width and an intrinsic height; the hosting view reports changes
///   of its `intrinsicContentSize`.
/// - This class is the ONLY place that calls `setFrame`, and it does so
///   - only when the whole-point content size really changed,
///   - coalesced to the next run-loop turn,
///   - never re-entrantly,
///   - and it never reacts to resize/move notifications.
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    enum Anchor { case topCenter, topRight }

    private var anchor: Anchor = .topCenter
    /// The point that stays fixed: top-center or top-right of the panel, in screen coordinates.
    private var anchorPoint: NSPoint = .zero
    private var appliedSize: NSSize = .zero
    private var pendingSize: NSSize?
    private var applyScheduled = false
    private var isApplying = false
    /// Number of `setFrame` calls made by this panel (diagnostics and tests).
    private(set) var frameApplyCount = 0

    /// Above full-screen apps, on every Space, no focus theft.
    @MainActor
    static func make<Content: View>(_ content: Content, anchor: Anchor, width: CGFloat = 360) -> FloatingPanel {
        let panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 10),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: false)
        panel.anchor = anchor

        let host = MeasuringHostingView(rootView: FixedWidth(width: width) { content })
        host.sizingOptions = [.intrinsicContentSize]
        host.onIntrinsicSizeInvalidated = { [weak panel, weak host] in
            guard let panel, let host else { return }
            let size = host.intrinsicContentSize
                panel.contentSizeChanged(size.height > 0 && size.width > 0 ? size : host.fittingSize)
        }
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 10))
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container

        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        if let screen = placementScreen() {
            let f = screen.visibleFrame
            panel.anchorPoint = NSPoint(x: anchor == .topCenter ? f.midX : f.maxX - 12, y: f.maxY - 12)
        }
        // Correct size before the first display, so there is no flash at a provisional size.
        host.layoutSubtreeIfNeeded()
        panel.contentSizeChanged(host.fittingSize)
        panel.applyPendingSize()
        return panel
    }

    /// The display the user is looking at: the one under the mouse pointer. `NSScreen.main` is the screen
    /// of the key window, which for a background app can be a different monitor.
    @MainActor
    private static func placementScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens.first
    }

    // MARK: Sizing

    /// Called from SwiftUI whenever the measured content size changes.
    @MainActor
    func contentSizeChanged(_ measured: CGSize) {
        // Whole points: no fractional frames, which AppKit would pixel-snap and then disagree about.
        let size = NSSize(width: measured.width.rounded(.up), height: measured.height.rounded(.up))
        guard size.width > 0, size.height > 0 else { return }
        let reference = pendingSize ?? appliedSize
        guard abs(size.width - reference.width) >= 0.5 || abs(size.height - reference.height) >= 0.5 else { return }
        pendingSize = size
        guard !applyScheduled else { return }
        applyScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.applyPendingSize() }
        }
    }

    @MainActor
    private func applyPendingSize() {
        applyScheduled = false
        guard !isApplying, let size = pendingSize else { return }
        pendingSize = nil
        let x = anchor == .topCenter ? anchorPoint.x - size.width / 2 : anchorPoint.x - size.width
        let target = NSRect(x: x.rounded(), y: (anchorPoint.y - size.height).rounded(),
                            width: size.width, height: size.height)
        appliedSize = size
        guard !frameMatches(target) else { return }
        isApplying = true
        frameApplyCount += 1
        setFrame(target, display: true, animate: false)
        isApplying = false
    }

    private func frameMatches(_ r: NSRect) -> Bool {
        abs(frame.origin.x - r.origin.x) < 0.5 && abs(frame.origin.y - r.origin.y) < 0.5
            && abs(frame.width - r.width) < 0.5 && abs(frame.height - r.height) < 0.5
    }
}

// MARK: Measuring

/// Reports intrinsic-size invalidations (SwiftUI content changed size). Never touches the window.
private final class MeasuringHostingView<Content: View>: NSHostingView<Content> {
    var onIntrinsicSizeInvalidated: (() -> Void)?

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        onIntrinsicSizeInvalidated?()
    }

    /// SwiftUI content updates arrive through layout; report then too. The panel ignores unchanged sizes,
    /// so the layout pass caused by its own resize does not loop.
    override func layout() {
        super.layout()
        onIntrinsicSizeInvalidated?()
    }
}

/// Fixed width, intrinsic (possibly fractional) height.
private struct FixedWidth<Content: View>: View {
    let width: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
    }
}
