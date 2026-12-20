import AppKit
import SwiftUI
import Testing
@testable import Joiner

/// The notices at the top of the popover wrap instead of being cut off, also when the popover offers them only one line of height.
@MainActor
struct PopoverNoticeRenderTests {
    private func height(_ text: String) -> CGFloat {
        let renderer = ImageRenderer(content: PopoverNotice(text: text, systemImage: "bell.slash", color: .orange))
        renderer.proposedSize = ProposedViewSize(width: 296, height: 10)          // the popover's 320 pt minus its padding
        return renderer.nsImage?.size.height ?? 0
    }

    @Test(arguments: [
        "Reminders are off: notifications aren't allowed. See Settings…",
        "\(AppInfo.displayName) restored your microphone after an unexpected stop",
    ])
    func aNoticeTooLongForOneLineWraps(_ text: String) {
        let oneLine = height("Short")
        #expect(oneLine > 5)
        #expect(height(text) > oneLine + 8, "cut off: \(height(text)) pt, one line is \(oneLine) pt")
    }
}
