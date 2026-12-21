// Renders design/AppIcon.svg into the PNG files of the asset catalog's AppIcon set. Run it from anywhere, after changing the SVG:
//
//   swift design/render-icon.swift [output folder]
//
// The SVG is the only source of the geometry and the colors. This reads just what that file uses: one rounded rectangle and two
// paths, found by id, with absolute M, L, H, V, Q and Z commands. Anything else stops the script instead of being drawn wrong.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The grid lines are thinner than a third of a pixel at these sizes and only blur the background, so they are left out.
let sizesWithoutGrid: Set<Int> = [16, 32]
/// Pixel size -> files of the AppIcon set (the same pixels serve one size at 2x and the next at 1x).
let sizes = [16, 32, 64, 128, 256, 512, 1024]

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("render-icon: \(message)\n".utf8))
    exit(1)
}

let designFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let source = designFolder.appendingPathComponent("AppIcon.svg")
let output = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    : designFolder.deletingLastPathComponent().appendingPathComponent("Joiner/Assets.xcassets/AppIcon.appiconset", isDirectory: true)

guard let document = try? XMLDocument(contentsOf: source) else { fail("cannot read \(source.path)") }
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func element(_ id: String) -> XMLElement {
    guard let found = (try? document.nodes(forXPath: "//*[@id='\(id)']"))?.first as? XMLElement else { fail("no element \"\(id)\"") }
    return found
}
func text(_ element: XMLElement, _ name: String) -> String {
    guard let value = element.attribute(forName: name)?.stringValue else { fail("missing attribute \"\(name)\"") }
    return value
}
func number(_ element: XMLElement, _ name: String) -> CGFloat {
    guard let value = Double(text(element, name)) else { fail("\"\(name)\" is not a number") }
    return CGFloat(value)
}
func color(_ element: XMLElement, _ name: String) -> CGColor {
    let hex = text(element, name)
    guard hex.count == 7, hex.hasPrefix("#"), let rgb = Int(hex.dropFirst(), radix: 16) else { fail("\(hex) is not #RRGGBB") }
    let parts = [rgb >> 16, rgb >> 8, rgb].map { CGFloat($0 & 0xFF) / 255 }
    return CGColor(colorSpace: sRGB, components: parts + [1])!
}

func path(_ element: XMLElement) -> CGPath {
    let result = CGMutablePath()
    let scanner = Scanner(string: text(element, "d"))
    func next() -> CGFloat {
        guard let value = scanner.scanDouble() else { fail("number expected in the path data") }
        return CGFloat(value)
    }
    func point() -> CGPoint { let x = next(); return CGPoint(x: x, y: next()) }
    while !scanner.isAtEnd {
        switch scanner.scanCharacter() {
        case "M": result.move(to: point())
        case "L": result.addLine(to: point())
        case "H": result.addLine(to: CGPoint(x: next(), y: result.currentPoint.y))
        case "V": result.addLine(to: CGPoint(x: result.currentPoint.x, y: next()))
        case "Q": let control = point(); result.addQuadCurve(to: point(), control: control)
        case "Z": result.closeSubpath()
        case let other: fail("unsupported path command \(other.map(String.init) ?? "?")")
        }
    }
    return result
}

let background = element("background"), grid = element("grid"), ampersand = element("ampersand")
let canvas = number(document.rootElement()!, "width")
let radius = number(background, "rx")
let squircle = CGPath(roundedRect: CGRect(x: number(background, "x"), y: number(background, "y"),
                                          width: number(background, "width"), height: number(background, "height")),
                      cornerWidth: radius, cornerHeight: radius, transform: nil)

func render(_ size: Int) -> CGImage {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setShouldAntialias(true)
    context.interpolationQuality = .high
    context.translateBy(x: 0, y: CGFloat(size))              // SVG coordinates: y grows downwards
    context.scaleBy(x: CGFloat(size) / canvas, y: -CGFloat(size) / canvas)

    context.addPath(squircle)
    context.setFillColor(color(background, "fill"))
    context.fillPath()
    if !sizesWithoutGrid.contains(size) {
        context.saveGState()
        context.addPath(squircle)
        context.clip()
        context.addPath(path(grid))
        context.setStrokeColor(color(grid, "stroke"))
        context.setLineWidth(number(grid, "stroke-width"))
        context.strokePath()
        context.restoreGState()
    }
    context.addPath(path(ampersand))
    context.setFillColor(color(ampersand, "fill"))
    context.fillPath()
    return context.makeImage()!
}

for size in sizes {
    let file = output.appendingPathComponent("icon_\(size).png")
    guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("cannot write \(file.path)")
    }
    CGImageDestinationAddImage(destination, render(size), nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write \(file.path)") }
    print("icon_\(size).png\(sizesWithoutGrid.contains(size) ? " (no grid lines)" : "")")
}
