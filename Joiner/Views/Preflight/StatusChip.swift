import SwiftUI

struct StatusChip: View {
    let model: ChipModel
    var onAction: (() -> Void)?

    private var color: Color {
        switch model.tone {
        case .good: .green
        case .neutral: .secondary
        case .warning: .orange
        case .alert: .red
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: model.symbol)
            Text(model.text).fixedSize(horizontal: false, vertical: true)
            if let title = model.actionTitle, let onAction {
                Button(title, action: onAction).controlSize(.mini)
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(color)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(color.opacity(0.15), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

/// Mic chip + camera chip, driven by the live session.
struct PreflightChipsView: View {
    let session: PreflightSession

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let info = session.info {
                StatusChip(model: PreflightChips.mic(info.mic))
            }
            StatusChip(model: PreflightChips.camera(session.camera))
        }
    }
}
