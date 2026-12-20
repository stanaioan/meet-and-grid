import Foundation
import Testing
@testable import Joiner

/// The app's display name lives in ONE place (`APP_DISPLAY_NAME` build setting -> `AppInfo.displayName`), so the app can be
/// renamed. This test scans the app's Swift sources for string literals that contain the name, or the old name "Joiner" that
/// internal identifiers keep, and fails on any that are not on the short allowlist below.
struct DisplayNameSingleSourceTests {
    private static let name = "Meet & Grid"
    private static let internalName = "Joiner"

    /// (file name, literal) pairs that legitimately contain the name.
    private static let allowed: [(file: String, literal: String)] = [
        ("AppInfo.swift", "Meet & Grid"),                                   // the fallback value itself
        ("JoinerPaths.swift", "Joiner"),                                    // data folder name: a rename needs a data migration
    ]

    @Test func displayNameComesFromTheBundleAndHasAFallback() {
        #expect(!AppInfo.displayName.isEmpty)
        #expect(AppInfo.fallbackDisplayName == Self.name)
        #expect(AppInfo.version != "?" && AppInfo.build != "?")
    }

    /// Everything macOS shows comes from the bundle: menus, permission prompts, notifications, Login Items, the file name.
    @Test func theBundleShowsTheNameEverywhereMacOSReadsIt() {
        #expect(AppInfo.displayName == Self.name)
        let bundle = Bundle.main
        for key in ["CFBundleDisplayName", "CFBundleName", "CFBundleExecutable"] {
            #expect(bundle.object(forInfoDictionaryKey: key) as? String == Self.name, "\(key)")
        }
        #expect(bundle.bundleURL.lastPathComponent == "\(Self.name).app")
        for (key, value) in bundle.infoDictionary ?? [:] where key.hasSuffix("UsageDescription") {
            let text = value as? String ?? ""
            #expect(text.hasPrefix(Self.name) && !text.contains(Self.internalName), "\(key)")
        }
    }

    /// Permissions, preferences and data hang on these: changing one needs a migration, not a rename.
    @Test func theIdentifiersThatMustNotFollowTheNameAreUnchanged() {
        #expect(Bundle.main.bundleIdentifier == "com.stana.Joiner")
        #expect(JoinerPaths.realSupportDirectory.path.hasSuffix("/Library/Application Support/Joiner"))
        #expect(AppearanceSettings.key == "joiner.appearance" && AppSettings.Key.welcomeCompleted == "joiner.settings.welcomeCompleted")
    }

    @Test func noUserFacingStringHardCodesTheName() throws {
        let sources = try Self.appSwiftFiles()
        #expect(sources.count > 40, "found only \(sources.count) source files: the scan is not looking in the right place")
        var violations: [String] = []
        for file in sources {
            let text = try String(contentsOf: file, encoding: .utf8)
            for literal in Self.stringLiterals(in: text) where literal.contains(Self.name) || literal.contains(Self.internalName) {
                if literal.contains("com.stana.Joiner") { continue }       // bundle identifiers and defaults suites
                if Self.allowed.contains(where: { $0.file == file.lastPathComponent && $0.literal == literal }) { continue }
                violations.append("\(file.lastPathComponent): \"\(literal)\"")
            }
        }
        let message = "Use AppInfo.displayName instead of the literal name:\n" + violations.joined(separator: "\n")
        #expect(violations.isEmpty, Comment(rawValue: message))
    }

    @Test func theScannerUnderstandsCommentsInterpolationAndNestedStrings() {
        let source = #"""
        // "Joiner" in a comment
        /* "Joiner" in a block comment */
        let a = "plain Joiner"
        let b = "value \(x ?? "nested Joiner") end"
        let c = "no name"
        """#
        let literals = Self.stringLiterals(in: source)
        #expect(literals.contains("plain Joiner"))
        #expect(literals.contains("nested Joiner"))
        #expect(!literals.contains { $0.contains("comment") })
        #expect(literals.contains("no name"))
    }

    // MARK: Scanner

    private static func appSwiftFiles() throws -> [URL] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Joiner", isDirectory: true)
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        return (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
    }

    /// The contents of every string literal outside comments. Interpolations are skipped, and literals nested inside an
    /// interpolation are returned as literals of their own.
    static func stringLiterals(in source: String) -> [String] {
        let c = Array(source)
        var out: [String] = []
        var i = 0
        // A code context tracks its parenthesis depth; an interpolation context ends when its opening "\(" is closed.
        enum Ctx { case code(depth: Int, interpolation: Bool), string(String, multiline: Bool) }
        var stack: [Ctx] = [.code(depth: 0, interpolation: false)]
        func starts(_ s: String, at index: Int) -> Bool {
            let chars = Array(s)
            return index + chars.count <= c.count && Array(c[index..<index + chars.count]) == chars
        }
        while i < c.count, let top = stack.last {
            switch top {
            case .code(let depth, let interpolation):
                stack.removeLast()
                let same = Ctx.code(depth: depth, interpolation: interpolation)
                if starts("//", at: i) { while i < c.count, c[i] != "\n" { i += 1 }; stack.append(same); continue }
                if starts("/*", at: i) {
                    i += 2
                    while i < c.count, !starts("*/", at: i) { i += 1 }
                    i += 2; stack.append(same); continue
                }
                if starts("\"\"\"", at: i) { stack.append(same); stack.append(.string("", multiline: true)); i += 3; continue }
                if c[i] == "\"" { stack.append(same); stack.append(.string("", multiline: false)); i += 1; continue }
                if c[i] == "(" { stack.append(.code(depth: depth + 1, interpolation: interpolation)); i += 1; continue }
                if c[i] == ")" {
                    if interpolation, depth == 1 { i += 1; continue }                   // the interpolation ends: back to its string
                    stack.append(.code(depth: max(depth - 1, 0), interpolation: interpolation)); i += 1; continue
                }
                stack.append(same); i += 1
            case .string(var buffer, let multiline):
                stack.removeLast()
                if c[i] == "\\" {
                    if i + 1 < c.count, c[i + 1] == "(" {
                        buffer += "\u{0}"
                        stack.append(.string(buffer, multiline: multiline))
                        stack.append(.code(depth: 1, interpolation: true)); i += 2; continue
                    }
                    if i + 1 < c.count { buffer.append(c[i + 1]) }
                    stack.append(.string(buffer, multiline: multiline)); i += 2; continue
                }
                if multiline, starts("\"\"\"", at: i) { out.append(buffer); i += 3; continue }
                if !multiline, c[i] == "\"" { out.append(buffer); i += 1; continue }
                buffer.append(c[i])
                stack.append(.string(buffer, multiline: multiline)); i += 1
            }
        }
        return out
    }
}
