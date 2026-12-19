import AppKit
import SwiftUI

/// Non-activating floating panel: above full-screen apps, on every Space, with a Cancel button.
@MainActor
final class CountdownPanelController {
    private var panel: FloatingPanel?
    private var shownID: String?
    private let clock: any Clock
    private let session: PreflightSession
    private let onCancel: (String) -> Void

    init(clock: any Clock, session: PreflightSession, onCancel: @escaping (String) -> Void) {
        self.clock = clock
        self.session = session
        self.onCancel = onCancel
    }

    func update(_ countdown: JoinCountdown?) {
        guard let countdown else { return hide() }
        if shownID != countdown.occurrenceID { show(countdown) }
    }

    private func show(_ countdown: JoinCountdown) {
        hide()
        let view = CountdownView(countdown: countdown, clock: clock, session: session) { [onCancel] in
            onCancel(countdown.occurrenceID)
        }
        let panel = FloatingPanel.make(view, anchor: .topCenter)
        panel.orderFrontRegardless()   // shows without activating the app
        self.panel = panel
        shownID = countdown.occurrenceID
    }

    private func hide() {
        panel?.orderOut(nil)
        panel = nil
        shownID = nil
    }
}
