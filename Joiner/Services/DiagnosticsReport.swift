import Foundation

/// What "Copy diagnostics" copies. Settings shows `text` as a preview first and copies exactly that string.
struct DiagnosticsReport: Equatable {
    static let linesPerCategory = 200
    static let categories = ["preflight", "reminders", "calendar"]

    var appName: String
    var version: String
    var build: String
    var osVersion: String
    var architecture: String
    var generatedAt: Date
    var linesByCategory: [String: [String]]

    /// Builds the report from the rolling log (nil log = nothing recorded yet).
    static func current(log: DiagnosticLog?, now: Date = Date()) -> DiagnosticsReport {
        var lines: [String] = []
        var byCategory: [String: [String]] = [:]
        for category in categories {
            lines = log?.lines(category: category, limit: linesPerCategory) ?? []
            byCategory[category] = lines
        }
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return DiagnosticsReport(
            appName: AppInfo.displayName, version: AppInfo.version, build: AppInfo.build,
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString, architecture: arch,
            generatedAt: now, linesByCategory: byCategory)
    }

    var text: String {
        var out: [String] = [
            "\(appName) diagnostics",
            "App: \(appName) \(version) (\(build))",
            "macOS: \(osVersion) (\(architecture))",
            "Generated: \(ISO8601DateFormatter().string(from: generatedAt))",
            "Contains no meeting titles or links. Device names and IDs are included.",
        ]
        for category in Self.categories {
            let lines = (linesByCategory[category] ?? []).suffix(Self.linesPerCategory).map(Self.scrub)
            out.append("")
            out.append("== \(category) (last \(lines.count) lines) ==")
            out.append(contentsOf: lines.isEmpty ? ["(nothing recorded)"] : lines)
        }
        return out.joined(separator: "\n")
    }

    /// Defence in depth: nothing that looks like a link leaves the app, even if a future log line forgot the rule.
    static func scrub(_ line: String) -> String {
        line.replacingOccurrences(of: #"https?://\S+"#, with: "[link removed]", options: .regularExpression)
    }
}
