import SwiftUI

/// A one-sentence notice at the top of the popover. It wraps onto as many lines as it needs: the popover is narrow and would
/// otherwise cut the sentence off.
struct PopoverNotice: View {
    let text: String
    let systemImage: String
    let color: Color

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption).foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}
