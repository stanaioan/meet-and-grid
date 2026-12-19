import SwiftUI

struct AboutSection: View {
    let controller: AppController
    @State private var confirmingDelete = false
    private var diagnostics: DiagnosticsModel { controller.diagnostics }

    var body: some View {
        Section("About") {
            LabeledContent("Version") {
                Text("\(AppInfo.version) (\(AppInfo.build))").accessibilityIdentifier("settings.version")
            }
            HStack {
                Button("Copy diagnostics…") { diagnostics.showPreview() }
                    .accessibilityIdentifier("settings.copyDiagnostics")
                Button("Delete diagnostic logs") { confirmingDelete = true }
                    .accessibilityIdentifier("settings.deleteLogs")
            }
            Text(diagnostics.sizeText + " Never uploaded; the app has no network code.")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("settings.diagnostics.size")
            Button("Show welcome again") { controller.showWelcome() }
                .accessibilityIdentifier("settings.showWelcome")
            if let message = diagnostics.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("settings.diagnostics.message")
            }
        }
        .sheet(isPresented: Binding(get: { diagnostics.preview != nil }, set: { if !$0 { diagnostics.cancelPreview() } })) {
            DiagnosticsPreviewSheet(model: diagnostics)
        }
        .confirmationDialog("Delete diagnostic logs?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { diagnostics.deleteLogs() }
                .accessibilityIdentifier("settings.deleteLogs.confirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the local log files. It cannot be undone.")
        }
    }
}
