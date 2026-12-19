import CoreGraphics

/// Keeps a window fully on a screen: on the screen it overlaps most (or the fallback, the active screen, when it overlaps none),
/// moved inside its visible area and shrunk only if it is larger than that area (never below its minimum size). Pure geometry,
/// in screen coordinates.
enum WindowFitting {
    static func screen(for frame: CGRect, among visibleFrames: [CGRect], fallback: CGRect?) -> CGRect? {
        var best: CGRect?
        var bestArea: CGFloat = 0
        for visible in visibleFrames {
            let overlap = visible.intersection(frame)
            guard !overlap.isNull else { continue }
            let area: CGFloat = overlap.width * overlap.height
            if area > bestArea {
                best = visible
                bestArea = area
            }
        }
        return best ?? fallback
    }

    static func fitted(_ frame: CGRect, in visible: CGRect, minSize: CGSize) -> CGRect {
        let width = max(min(frame.width, visible.width), minSize.width)
        let height = max(min(frame.height, visible.height), minSize.height)
        func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { max(low, min(value, max(low, high))) }
        let x = clamp(frame.minX, visible.minX, visible.maxX - width)
        let y = clamp(frame.minY, visible.minY, visible.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
