import Foundation
import SwiftUI
import Testing
@testable import Joiner

/// The default palettes: every fixed text and status color is readable on every background of its theme, and the theme in the
/// environment layers the user's colors over the tokens.
@MainActor
struct DesignTokensTests {
    private let palettes: [(String, Palette)] = [("light", DesignTokens.Palettes.light), ("dark", DesignTokens.Palettes.dark)]

    @Test func everyTokenLiteralParses() throws {
        // `hex(_:)` falls back to black on a typo; no token is meant to be pure black.
        for (name, p) in palettes {
            for color in [p.accent, p.greeting, p.importanceLow, p.importanceMedium, p.importanceHigh, p.background, p.surface,
                          p.surfaceMuted, p.separator, p.textPrimary, p.textSecondary, p.onColorText, p.toneGood, p.toneWarning,
                          p.toneAlert, p.nowLine] {
                #expect(color != .black, "\(name): a token did not parse")
            }
        }
    }

    @Test func textAndStatusColorsAreReadableOnEveryBackground() {
        for (name, p) in palettes {
            for background in [p.background, p.surface, p.surfaceMuted] {
                for (what, text) in [("text", p.textPrimary), ("secondary", p.textSecondary), ("good", p.toneGood),
                                     ("warning", p.toneWarning), ("alert", p.toneAlert)] {
                    let ratio = text.contrast(with: background)
                    #expect(ratio >= ReadableText.minimumContrast, "\(name) \(what) on \(background.hex): \(ratio)")
                }
            }
        }
    }

    @Test func theDefaultGreetingCardKeepsTheThemesTextColor() {
        for (name, p) in palettes {
            #expect(!ReadableText.isAdjusted(on: p.greeting, preferred: p.textPrimary), "\(name)")
        }
    }

    @Test func importanceFillsStayReadableWhenFaded() {
        for (name, p) in palettes {
            let theme = Theme(variant: name == "light" ? .light : .dark, palette: p)
            for importance in Importance.allCases {
                for opacity in [DesignTokens.Opacity.futureMeeting, DesignTokens.Opacity.pastMeeting] {
                    let drawn = p.importance(importance).blended(over: p.background, opacity: opacity)
                    let text = ReadableText.primary(on: drawn, preferred: p.onColorText)
                    #expect(text.contrast(with: drawn) >= ReadableText.minimumContrast, "\(name) \(importance) \(opacity)")
                    _ = theme.importanceFill(importance, opacity: opacity)
                }
            }
        }
    }

    /// The intended look: upcoming meetings keep the theme's own text color on the default importance colors (no switch).
    @Test func upcomingMeetingsKeepTheThemesTextOnTheDefaultColors() {
        for (name, p) in palettes {
            for importance in Importance.allCases {
                let drawn = p.importance(importance).blended(over: p.background, opacity: DesignTokens.Opacity.futureMeeting)
                #expect(!ReadableText.isAdjusted(on: drawn, preferred: p.onColorText), "\(name) \(importance)")
            }
        }
    }

    @Test func gridMetricsAreUnchanged() {
        #expect(GridMetrics.hourHeight == 52 && GridMetrics.timeColumnWidth == 52 && GridMetrics.totalHeight == 52 * 24)
    }
}
