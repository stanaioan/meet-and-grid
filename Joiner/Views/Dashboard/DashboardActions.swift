import SwiftUI

/// New meeting and Settings: in the Dashboard's top bar, and in the expanded calendar's header while it covers that bar.
/// Only one of the two is ever visible (to the eye and to accessibility), so the identifiers stay unique.
struct DashboardActions: View {
    let onNew: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Button(action: onNew) { Image(systemName: "plus") }
                .help("New meeting")
                .accessibilityLabel("New meeting").accessibilityIdentifier("toolbar.new")
            Button(action: onSettings) { Image(systemName: "gearshape") }
                .help("Settings…")
                .accessibilityLabel("Settings").accessibilityIdentifier("toolbar.settings")
        }
    }
}
