import SwiftUI

/// Shows exactly what "Copy" will put on the pasteboard.
struct DiagnosticsPreviewSheet: View {
    let model: DiagnosticsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This is exactly what will be copied").font(.headline)
            Text("It contains no meeting titles or links. Device names and IDs are included. Nothing is sent anywhere.")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                Text(model.preview ?? "")
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .accessibilityIdentifier("settings.diagnostics.preview")
            }
            .background(Color(nsColor: .textBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
            HStack {
                Spacer()
                Button("Cancel") { model.cancelPreview() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("settings.diagnostics.cancel")
                Button("Copy") { model.copyPreview() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("settings.diagnostics.copy")
            }
        }
        .padding(16)
        .frame(width: 480, height: 420)
    }
}
