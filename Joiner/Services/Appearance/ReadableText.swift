import Foundation

/// Contrast safety for text drawn ON a color the user may choose (greeting card, importance blocks, accent fills).
///
/// The approach is automatic: the theme's preferred text color is used when it is readable on that background; otherwise the
/// text switches to black or white, whichever contrasts more. For ANY opaque background one of the two reaches at least 4.58:1,
/// so text on a chosen color always meets WCAG AA for normal text (4.5:1).
enum ReadableText {
    static let minimumContrast = 4.5
    /// How much secondary text is faded on a colored surface, when that still stays readable.
    static let secondaryOpacity = 0.78

    static func primary(on background: RGBColor, preferred: RGBColor) -> RGBColor {
        if preferred.contrast(with: background) >= minimumContrast { return preferred }
        return RGBColor.black.contrast(with: background) >= RGBColor.white.contrast(with: background) ? .black : .white
    }

    /// Secondary text: the primary text slightly faded into the background, unless fading would make it hard to read.
    static func secondary(on background: RGBColor, preferred: RGBColor) -> RGBColor {
        let text = primary(on: background, preferred: preferred)
        let faded = text.blended(over: background, opacity: secondaryOpacity)
        return faded.contrast(with: background) >= minimumContrast ? faded : text
    }

    /// True when the preferred text color had to be replaced (shown as a hint in Settings' preview).
    static func isAdjusted(on background: RGBColor, preferred: RGBColor) -> Bool {
        primary(on: background, preferred: preferred) != preferred
    }
}
