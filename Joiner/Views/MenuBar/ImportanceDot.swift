import SwiftUI

/// Importance as a small dot, in the user's color for that importance (Settings > Appearance).
struct ImportanceDot: View {
    let importance: Importance
    @Environment(\.theme) private var theme

    var body: some View {
        Circle()
            .fill(theme.importance(importance))
            .frame(width: DesignTokens.Size.importanceDot, height: DesignTokens.Size.importanceDot)
            .accessibilityLabel("\(importance.rawValue) importance")
    }
}
