import SwiftUI

/// The popover's bottom row. Quit is always here, whatever else the popover shows; so are Settings… and the Dashboard.
struct PopoverFooter: View {
    let onOpenDashboard: () -> Void
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    var body: some View {
        HStack {
            Button("Open Dashboard", action: onOpenDashboard)
                .accessibilityIdentifier("popover.openDashboard")
            Button("Settings…", action: onOpenSettings)
                .accessibilityIdentifier("popover.settings")
            Spacer(minLength: 0)
            Button("Quit", action: onQuit)
                .accessibilityIdentifier("popover.quit")
        }
    }
}
