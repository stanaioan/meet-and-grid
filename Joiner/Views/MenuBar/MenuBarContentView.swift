import SwiftUI

struct MenuBarContentView: View {
    let controller: AppController
    private var viewModel: MeetingsViewModel { controller.viewModel }
    @State private var restoreMessage: String?
    @State private var isRestoring = false
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        // Re-evaluate once a minute so "past" dimming and day rollover stay current.
        TimelineView(.everyMinute) { _ in
            let now = viewModel.clock.now
            VStack(alignment: .leading, spacing: 12) {
                if let notice = controller.preflight.launchRecoveryNotice {
                    Label(notice, systemImage: "checkmark.shield")
                        .font(.caption).foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)          // wraps: too long for one line with the app's name
                }
                if controller.notificationPermission.remindersBlocked {
                    Label("Reminders are off: notifications aren't allowed. See Settings…", systemImage: "bell.slash")
                        .font(.caption).foregroundStyle(.orange)
                        .accessibilityIdentifier("popover.remindersOff")
                }
                MeetingListsView(viewModel: viewModel, now: now) { controller.join($0, $1) }
                if let error = viewModel.lastError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
                Divider()
                PendingRestoreRowsView(session: controller.preflight)
                restoreRow
                footer
            }
            .padding(12)
            .frame(width: 320)
            .onDisappear { controller.preflight.acknowledgeLaunchNotice() }   // shown once
        }
        .themed(controller.appearance)                                     // importance dots in the user's colors
    }

    /// Always visible, session or not: clears stale records and un-mutes anything Joiner muted.
    private var restoreRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(isRestoring ? "Restoring…" : "Restore microphone now") {
                isRestoring = true
                restoreMessage = nil
                controller.restoreMicrophoneNow { message in
                    restoreMessage = message
                    isRestoring = false
                }
            }
            .disabled(isRestoring)
            if let restoreMessage {
                Text(restoreMessage).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var footer: some View {
        PopoverFooter(
            onOpenDashboard: {
                openWindow(id: DashboardWindow.id)
                NSApp.activate(ignoringOtherApps: true)
            },
            onOpenSettings: { controller.openSettings() },
            onQuit: { NSApplication.shared.terminate(nil) })
    }
}
