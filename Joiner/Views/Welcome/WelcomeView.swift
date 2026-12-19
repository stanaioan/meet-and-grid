import SwiftUI

struct WelcomeView: View {
    static let size = NSSize(width: 520, height: 470)
    let model: WelcomeModel
    let controller: AppController

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(model.step.title).font(.title2.bold())
                    .accessibilityIdentifier("welcome.title")
                Spacer()
                Text("Step \(model.stepNumber) of \(model.stepCount)").font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("welcome.progress")
            }
            Group {
                switch model.step {
                case .about: WelcomeAboutStep()
                case .notifications: WelcomeNotificationsStep(model: controller.notificationPermission)
                case .launchAtLogin: WelcomeLaunchAtLoginStep(model: controller.loginItem)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            HStack {
                Button("Back") { model.back() }
                    .disabled(model.isFirst)
                    .accessibilityIdentifier("welcome.back")
                Spacer()
                if model.isLast {
                    Button("Open Settings…") { controller.openSettings() }
                        .accessibilityIdentifier("welcome.openSettings")
                    Button("Done") { model.finish() }
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("welcome.done")
                } else {
                    Button("Continue") { model.next() }
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("welcome.continue")
                }
            }
        }
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height)
        .task { await controller.notificationPermission.refresh() }
    }
}
