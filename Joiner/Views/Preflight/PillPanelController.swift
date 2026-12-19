import AppKit
import SwiftUI

/// Shows the pill while a pre-flight session is active (and no countdown is on screen).
@MainActor
final class PillPanelController {
    private var panel: FloatingPanel?
    private let session: PreflightSession

    init(session: PreflightSession) { self.session = session }

    func update(visible: Bool) {
        if visible, panel == nil {
            let view = PreflightPillView(session: session) { [session] in session.release(.dismissed) }
            let panel = FloatingPanel.make(view, anchor: .topRight, width: 420)
            panel.orderFrontRegardless()   // no activation, no focus change
            self.panel = panel
        } else if !visible, let panel {
            panel.orderOut(nil)
            self.panel = nil
        }
    }
}
