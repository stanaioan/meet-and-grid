import SwiftUI

/// A titled list on the theme's surface, rows separated by hairlines.
struct AgendaSection<Content: View>: View {
    let title: String
    var subtitle: String?
    let identifier: String
    @ViewBuilder let content: Content
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Spacing.s) {
                Text(title).font(DesignTokens.Typography.sectionTitle).foregroundStyle(theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).font(DesignTokens.Typography.detail).foregroundStyle(theme.textSecondary)
                }
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .background(theme.surface, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.tile))
                .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.tile).stroke(theme.separator, lineWidth: DesignTokens.Size.separator))
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.tile))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

/// The line between two rows.
struct AgendaSeparator: View {
    @Environment(\.theme) private var theme
    var body: some View {
        Rectangle().fill(theme.separator).frame(height: DesignTokens.Size.separator)
            .padding(.leading, DesignTokens.Spacing.m)
    }
}

/// "No meetings today" and the like.
struct AgendaEmptyText: View {
    let text: String
    let identifier: String
    @Environment(\.theme) private var theme
    var body: some View {
        Text(text)
            .font(DesignTokens.Typography.compactRow)
            .foregroundStyle(theme.textSecondary)
            .padding(DesignTokens.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(identifier)
    }
}
