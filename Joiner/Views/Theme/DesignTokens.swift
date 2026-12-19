import SwiftUI

/// The ONE place for default colors, fonts, spacing, corner radii and sizes of the Dashboard and the Appearance settings.
/// Views use these names instead of numbers; the user's colors (Settings > Appearance) are layered on top of `Palettes`.
/// Contrast of the fixed colors is checked by `DesignTokensTests` (text and status colors >= 4.5:1 on every background).
enum DesignTokens {
    // MARK: Colors

    enum Palettes {
        static let light = Palette(
            accent: hex("#556419"),            // olive green
            greeting: hex("#E3D08C"),          // soft gold
            importanceLow: hex("#5B6068"),
            importanceMedium: hex("#93560A"),
            importanceHigh: hex("#AE3426"),
            background: hex("#F7F6F2"),
            surface: hex("#FFFFFF"),
            surfaceMuted: hex("#EFEDE6"),
            separator: hex("#DEDBD2"),
            textPrimary: hex("#1F1E1B"),
            textSecondary: hex("#5E5B53"),
            onColorText: hex("#FFFFFF"),
            toneGood: hex("#2C6E31"),
            toneWarning: hex("#8F5200"),
            toneAlert: hex("#B3261E"),
            nowLine: hex("#C62828"))

        static let dark = Palette(
            accent: hex("#B9C46E"),            // light olive
            greeting: hex("#4C4522"),          // deep olive gold
            importanceLow: hex("#9BA0A8"),
            importanceMedium: hex("#E0A045"),
            importanceHigh: hex("#EE7A66"),
            background: hex("#1B1B19"),
            surface: hex("#252522"),
            surfaceMuted: hex("#2F2E2A"),
            separator: hex("#3B3A35"),
            textPrimary: hex("#EDEBE4"),
            textSecondary: hex("#ABA799"),
            onColorText: hex("#141412"),
            toneGood: hex("#86C98A"),
            toneWarning: hex("#F2B155"),
            toneAlert: hex("#F4877A"),
            nowLine: hex("#FF6B5E"))

        static func palette(for variant: ThemeVariant) -> Palette { variant == .light ? light : dark }

        /// Only for the literals above; `DesignTokensTests` makes sure every one of them parses.
        private static func hex(_ text: String) -> RGBColor { RGBColor(hex: text) ?? .black }
    }

    /// Opacities used on top of palette colors.
    enum Opacity {
        static let pastMeeting = 0.5
        static let futureMeeting = 0.92
        static let todayColumn = 0.06
        static let disabled = 0.55
        static let pressed = 0.85
    }

    // MARK: Type (semantic styles only, so text follows the system text size)

    enum Typography {
        static let greeting = Font.largeTitle.weight(.semibold)
        static let nextMeetingTitle = Font.title3.weight(.semibold)
        static let countdown = Font.title2.weight(.medium).monospacedDigit()
        static let toolbarTitle = Font.title3.bold()
        static let sectionTitle = Font.headline
        static let dayTitle = Font.subheadline.weight(.semibold)
        static let row = Font.body
        static let rowTime = Font.callout.monospacedDigit()
        static let compactRow = Font.callout
        static let compactTime = Font.caption.monospacedDigit()
        static let detail = Font.caption
        static let chip = Font.caption.weight(.medium)
        static let tileMonth = Font.subheadline.weight(.semibold)
        static let tileWeekday = Font.caption2
        static let tileDate = Font.callout.weight(.semibold)
        static let gridWeekday = Font.caption
        static let gridDate = Font.title3.bold()
        static let gridHour = Font.caption2
        static let blockTitle = Font.caption.bold()
        static let blockTime = Font.caption2
        static let captionKerning: CGFloat = 0.5
        /// Titles wrap to at most this many lines (one in compact rows and short blocks).
        static let titleLines = 2
    }

    // MARK: Spacing and radii

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let block: CGFloat = 4
        static let row: CGFloat = 8
        static let tile: CGFloat = 12
        static let card: CGFloat = 16
    }

    // MARK: Sizes

    enum Size {
        static let importanceDot: CGFloat = 8
        static let tileBar: CGFloat = 4
        static let tileBarsPerDay = 3
        static let tileWidth: CGFloat = 300
        static let todayMarker: CGFloat = 30
        static let tileTodayMarker: CGFloat = 26
        static let swatch: CGFloat = 44
        static let swatchHeight: CGFloat = 26
        static let hexFieldWidth: CGFloat = 84
        static let nowLine: CGFloat = 1.5
        static let separator: CGFloat = 1
        static let shortBlockHeight: CGFloat = 36
        static let gridHeaderMarkerHeight: CGFloat = 1
        /// The Dashboard never gets smaller than this: two columns (card + lists, tile) or the 7-day grid still fit.
        static let dashboardMinWidth: CGFloat = 800
        static let dashboardMinHeight: CGFloat = 560
        static let dashboardDefaultWidth: CGFloat = 1000
        static let dashboardDefaultHeight: CGFloat = 720
        static let contentMinWidth: CGFloat = 420
        /// Minimum widths of the time column in Today / Weekly rows (wider text grows past them, it is never cut).
        static let agendaTimeWidth: CGFloat = 96
        static let compactTimeWidth: CGFloat = 44
    }

    /// The week/day grid. 52 pt per hour: the UI tests assert positions with this value.
    enum Grid {
        static let hourHeight: CGFloat = 52
        static let timeColumnWidth: CGFloat = 52
        static let hourLabelInset: CGFloat = 6
        static let blockGap: CGFloat = 2
        static var totalHeight: CGFloat { hourHeight * 24 }
    }

    // MARK: Motion

    enum Motion {
        static let expand = Animation.spring(response: 0.42, dampingFraction: 0.86)
        /// The grid scrolls to "now" after its first layout pass (scrolling in onAppear races the layout and is ignored).
        static let initialScrollDelay: UInt64 = 150_000_000
    }
}

/// The grid's metrics under their historical name (used by the grid views and their tests).
typealias GridMetrics = DesignTokens.Grid
