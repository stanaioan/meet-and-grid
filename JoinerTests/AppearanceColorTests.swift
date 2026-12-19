import Foundation
import Testing
@testable import Joiner

/// Hex, WCAG luminance/contrast and the automatic text color on user-chosen colors.
struct AppearanceColorTests {
    @Test func hexRoundTripsAndRejectsAnythingElse() {
        #expect(RGBColor(hex: "#335577")?.hex == "#335577")
        #expect(RGBColor(hex: " a1b2c3 ")?.hex == "#A1B2C3")
        for bad in ["", "#", "#FFF", "#FFFFFFFF", "12345G", "red", "#12 456"] { #expect(RGBColor(hex: bad) == nil, "\(bad)") }
        for value in stride(from: 0, through: 255, by: 17) {
            let hex = String(format: "#%02X%02X%02X", value, 255 - value, value / 2)
            #expect(RGBColor(hex: hex)?.hex == hex)
        }
    }

    @Test func luminanceAndContrastMatchWCAG() {
        #expect(RGBColor.white.relativeLuminance == 1)
        #expect(RGBColor.black.relativeLuminance == 0)
        #expect(abs(RGBColor.black.contrast(with: .white) - 21) < 0.0001)
        #expect(RGBColor.white.contrast(with: .white) == 1)
        // #777777 on white is the classic "just below AA" example: 4.48:1.
        let gray = RGBColor(hex: "#777777")!
        #expect(abs(gray.contrast(with: .white) - 4.48) < 0.01)
        #expect(gray.contrast(with: .white) == RGBColor.white.contrast(with: gray))
    }

    @Test func blendingMixesTowardTheBackground() {
        let red = RGBColor(red: 1, green: 0, blue: 0)
        #expect(red.blended(over: .white, opacity: 1) == red)
        #expect(red.blended(over: .white, opacity: 0) == .white)
        #expect(red.blended(over: .black, opacity: 0.5) == RGBColor(red: 0.5, green: 0, blue: 0))
    }

    @Test func thePreferredTextIsKeptWhenReadable() {
        let gold = DesignTokens.Palettes.light.greeting
        let text = DesignTokens.Palettes.light.textPrimary
        #expect(ReadableText.primary(on: gold, preferred: text) == text)
        #expect(!ReadableText.isAdjusted(on: gold, preferred: text))
    }

    @Test func unreadableTextSwitchesToBlackOrWhite() {
        // Dark text on a very dark card -> white; white on a pale yellow card -> black.
        let darkText = DesignTokens.Palettes.light.textPrimary
        #expect(ReadableText.primary(on: RGBColor(hex: "#202040")!, preferred: darkText) == .white)
        #expect(ReadableText.primary(on: RGBColor(hex: "#FFF6B0")!, preferred: .white) == .black)
        #expect(ReadableText.isAdjusted(on: RGBColor(hex: "#202040")!, preferred: darkText))
    }

    /// The guarantee: whatever color is chosen, text on it reaches 4.5:1 (primary and secondary), for either preferred color.
    @Test func everyBackgroundGetsReadableText() {
        let steps = stride(from: 0.0, through: 1.0, by: 1.0 / 15).map { $0 }
        var worst = 21.0
        for r in steps { for g in steps { for b in steps {
            let background = RGBColor(red: r, green: g, blue: b)
            for preferred in [DesignTokens.Palettes.light.textPrimary, DesignTokens.Palettes.dark.textPrimary, .white, .black] {
                worst = min(worst, ReadableText.primary(on: background, preferred: preferred).contrast(with: background),
                            ReadableText.secondary(on: background, preferred: preferred).contrast(with: background))
            }
        } } }
        #expect(worst >= ReadableText.minimumContrast, "worst contrast \(worst)")
    }
}
