import AppKit
import SwiftUI

/// Menu bar icon: the normal template glyph, or the glyph plus an orange dot while Joiner holds the mic muted.
enum MenuBarIconImage {
    static func make(holdingMute: Bool) -> NSImage {
        let symbol = NSImage(systemSymbolName: "video", accessibilityDescription: AppInfo.displayName)!
            .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))!
        guard holdingMute else {
            symbol.isTemplate = true       // the system tints it for light/dark menu bars
            return symbol
        }
        let size = NSSize(width: 24, height: 18)
        // Not a template (it carries colour), so the glyph is tinted with the *current* label colour
        // inside the drawing handler. The handler runs with the menu bar's appearance, so the glyph
        // is dark on a light menu bar and light on a dark one; the orange dot is the same on both.
        let image = NSImage(size: size, flipped: false) { rect in
            let glyphRect = NSRect(
                x: 0, y: (rect.height - symbol.size.height) / 2,
                width: symbol.size.width, height: symbol.size.height)
            symbol.draw(in: glyphRect)
            NSColor.labelColor.set()
            glyphRect.fill(using: .sourceIn)
            let dot = NSRect(x: rect.maxX - 9, y: rect.maxY - 9, width: 8, height: 8)
            NSColor.systemOrange.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "\(AppInfo.displayName): microphone muted"
        return image
    }
}

struct MenuBarIcon: View {
    let holdingMute: Bool

    var body: some View {
        Image(nsImage: MenuBarIconImage.make(holdingMute: holdingMute))
    }
}
