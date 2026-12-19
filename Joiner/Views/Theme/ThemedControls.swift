import SwiftUI

/// A filled button in the accent color; its text switches automatically to stay readable on whatever accent is chosen.
struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        AccentButtonBody(label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct AccentButtonBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .font(DesignTokens.Typography.row.weight(.semibold))
            .padding(.horizontal, DesignTokens.Spacing.l)
            .padding(.vertical, DesignTokens.Spacing.s)
            .foregroundStyle(theme.onAccent)
            .background(theme.accent.opacity(isPressed ? DesignTokens.Opacity.pressed : 1), in: Capsule())
            .opacity(isEnabled ? 1 : DesignTokens.Opacity.disabled)
            .contentShape(Capsule())
    }
}

/// A status chip (mic, camera) in the theme's colors, on an opaque surface so it reads the same on any card color.
struct ThemedStatusChip: View {
    let model: ChipModel
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Image(systemName: model.symbol)
            Text(model.text).fixedSize(horizontal: false, vertical: true)
        }
        .font(DesignTokens.Typography.chip)
        .foregroundStyle(theme.tone(model.tone))
        .padding(.horizontal, DesignTokens.Spacing.s)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(theme.surface, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.text)
        .accessibilityIdentifier("status.chip")
    }
}

/// A small caption-style label on a colored surface ("NEXT MEETING").
struct SectionCaption: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(DesignTokens.Typography.detail.weight(.semibold)).kerning(DesignTokens.Typography.captionKerning)
    }
}
