import Foundation

/// A small local rolling log: two files of at most `maxFileBytes` each (`diagnostics.log` and the previous
/// `diagnostics.1.log`), in the data folder. Written by the same loggers that write to the system log, so a report can include
/// earlier runs (the system log API only sees the current process). It stays on this Mac and is never uploaded.
///
/// Privacy is enforced at the source: log lines carry no meeting titles or links (see `LogTag`).
final class DiagnosticLog: @unchecked Sendable {
    static let defaultMaxFileBytes = 512 * 1024
    static let maxLineLength = 1000

    // The sink the app's loggers write to. Set once at launch; nil means "no file logging" (CLI runs, tests).
    private static let sinkLock = NSLock()
    nonisolated(unsafe) private static var sink: DiagnosticLog?
    static var current: DiagnosticLog? {
        get { sinkLock.withLock { sink } }
        set { sinkLock.withLock { sink = newValue } }
    }

    let directory: URL
    private let maxFileBytes: Int
    private let now: @Sendable () -> Date
    private let lock = NSLock()

    init(directory: URL, maxFileBytes: Int = DiagnosticLog.defaultMaxFileBytes, now: @escaping @Sendable () -> Date = { Date() }) {
        #if DEBUG
        TestHost.forbidRealData(directory)
        #endif
        self.directory = directory
        self.maxFileBytes = maxFileBytes
        self.now = now
    }

    var currentFile: URL { directory.appendingPathComponent("diagnostics.log") }
    var previousFile: URL { directory.appendingPathComponent("diagnostics.1.log") }

    // MARK: Writing

    func append(category: String, _ message: String) {
        var text = message.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
        if text.count > Self.maxLineLength { text = String(text.prefix(Self.maxLineLength)) + "…" }
        let line = "\(ISO8601DateFormatter().string(from: now())) [\(category)] \(text)\n"
        let data = Data(line.utf8)
        lock.withLock {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let size = (try? FileManager.default.attributesOfItem(atPath: currentFile.path)[.size] as? Int) ?? 0
            if size + data.count > maxFileBytes, size > 0 { rotate() }
            if let handle = try? FileHandle(forWritingTo: currentFile) {
                handle.seekToEndOfFile(); handle.write(data); try? handle.close()
            } else {
                try? data.write(to: currentFile, options: .atomic)
            }
        }
    }

    private func rotate() {
        try? FileManager.default.removeItem(at: previousFile)
        try? FileManager.default.moveItem(at: currentFile, to: previousFile)
    }

    // MARK: Reading and deleting

    /// The most recent `limit` lines (oldest first), optionally only one category ("preflight", "reminders").
    func lines(category: String? = nil, limit: Int) -> [String] {
        let all: [String] = lock.withLock {
            [previousFile, currentFile].flatMap { file -> [String] in
                guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
                return text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
            }
        }
        let filtered = category.map { tag in all.filter { $0.contains(" [\(tag)] ") } } ?? all
        return Array(filtered.suffix(max(limit, 0)))
    }

    var totalBytes: Int {
        lock.withLock {
            [previousFile, currentFile].reduce(0) { $0 + ((try? FileManager.default.attributesOfItem(atPath: $1.path)[.size] as? Int) ?? 0) }
        }
    }

    /// "Delete diagnostic logs".
    func deleteAll() {
        lock.withLock {
            try? FileManager.default.removeItem(at: currentFile)
            try? FileManager.default.removeItem(at: previousFile)
        }
    }
}
