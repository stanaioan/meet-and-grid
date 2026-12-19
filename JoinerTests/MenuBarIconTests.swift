import AppKit
import Testing
@testable import Joiner

@MainActor
struct MenuBarIconTests {
    private struct Stats { var glyphLuminance: Double; var orangePixels: Int; var glyphPixels: Int }

    /// Renders the icon under a given appearance and measures it.
    private func render(holding: Bool, appearance: NSAppearance.Name) -> Stats {
        let image = MenuBarIconImage.make(holdingMute: holding)
        let w = 96, h = 72
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            image.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
        }
        NSGraphicsContext.restoreGraphicsState()

        var lum = 0.0, glyph = 0, orange = 0
        for y in 0..<h { for x in 0..<w {
            guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), c.alphaComponent > 0.5 else { continue }
            let (r, g, b) = (c.redComponent, c.greenComponent, c.blueComponent)
            if r > 0.85 && g > 0.4 && g < 0.75 && b < 0.3 { orange += 1; continue }
            lum += 0.299 * r + 0.587 * g + 0.114 * b
            glyph += 1
        } }
        return Stats(glyphLuminance: glyph > 0 ? lum / Double(glyph) : -1, orangePixels: orange, glyphPixels: glyph)
    }

    @Test func idleIconIsATemplate() {
        #expect(MenuBarIconImage.make(holdingMute: false).isTemplate)
    }

    @Test func holdingIconShowsTheOrangeDotAndAGlyphThatContrastsInBothAppearances() {
        let light = render(holding: true, appearance: .aqua)
        let dark = render(holding: true, appearance: .darkAqua)
        #expect(!MenuBarIconImage.make(holdingMute: true).isTemplate)
        #expect(light.orangePixels > 20 && dark.orangePixels > 20)       // dot visible on both
        #expect(light.glyphPixels > 50 && dark.glyphPixels > 50)
        #expect(light.glyphLuminance < 0.4, "glyph must be dark on a light menu bar")
        #expect(dark.glyphLuminance > 0.6, "glyph must be light on a dark menu bar")
    }
}
