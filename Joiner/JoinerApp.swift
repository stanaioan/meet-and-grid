import SwiftUI

enum DashboardWindow { static let id = "dashboard" }


struct JoinerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var controller: AppController

    init() {
        let controller = AppController()
        _controller = State(initialValue: controller)
        AppDelegate.controller = controller
    }

    private var viewModel: MeetingsViewModel { controller.viewModel }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(controller: controller)
        } label: {
            MenuBarIcon(holdingMute: controller.preflight.isHoldingMute)
        }
        .menuBarExtraStyle(.window)

        Window(AppInfo.displayName, id: DashboardWindow.id) {
            DashboardView(viewModel: viewModel, settings: controller.settings, appearance: controller.appearance,
                          calendarImport: controller.calendarImport, preflight: controller.preflight,
                          onJoin: { controller.join($0, $1) }, openSettings: { controller.openSettings() })
        }
        .defaultSize(width: DesignTokens.Size.dashboardDefaultWidth, height: DesignTokens.Size.dashboardDefaultHeight)
        .windowResizability(.contentMinSize)            // never smaller than the Dashboard's minimum size
        .commands {
            // Cmd+, in the app's own windows (an accessory app has no visible menu bar, but its key equivalents work while it is active).
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { controller.openSettings() }.keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
