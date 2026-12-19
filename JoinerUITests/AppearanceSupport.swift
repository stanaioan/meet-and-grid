import AppKit
import XCTest

/// Reading what is actually drawn: the color of one pixel of a window's screenshot, in sRGB.
extension JoinerUITestCase {
    struct RGB: CustomStringConvertible {
        let r: Double, g: Double, b: Double
        var description: String { String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255)) }
        var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

        init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
        init(hex: String) {
            let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
            self.init(r: Double((v >> 16) & 0xFF) / 255, g: Double((v >> 8) & 0xFF) / 255, b: Double(v & 0xFF) / 255)
        }

        /// Screenshots go through the display's color profile, which shifts saturated colors by up to ~0.1 per channel (seen:
        /// #E3D08C read as #E6D8A4). The colors these tests tell apart differ by far more (gold vs blue, light vs dark).
        func isClose(to other: RGB, tolerance: Double = 0.12) -> Bool {
            abs(r - other.r) <= tolerance && abs(g - other.g) <= tolerance && abs(b - other.b) <= tolerance
        }
    }

    /// The color at `point` (screen coordinates, as XCUITest reports frames) inside `window`.
    func color(at point: CGPoint, in window: XCUIElement) -> RGB? {
        let frame = window.frame
        guard frame.contains(point),
              let cg = window.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cg)
        let scale = CGFloat(rep.pixelsWide) / frame.width
        let x = Int((point.x - frame.minX) * scale), y = Int((point.y - frame.minY) * scale)
        guard x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh,
              let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return nil }
        return RGB(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
    }

    /// Waits until the pixel at `point` is close to `hex`.
    func waitForColor(_ hex: String, at point: CGPoint, in window: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        waitUntil(timeout) { self.color(at: point, in: window)?.isClose(to: RGB(hex: hex)) == true }
    }

    /// A segment of a segmented picker, found by its title inside the picker.
    func segment(_ title: String, in pickerID: String) -> XCUIElement {
        el(pickerID).descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR title == %@", title, title)).firstMatch
    }
}
