import AppKit
import Foundation
import Observation

/// Where "Copy diagnostics" puts the text.
protocol PasteboardWriting {
    func write(_ text: String)
}

struct SystemPasteboard: PasteboardWriting {
    init() {
        #if DEBUG
        TestHost.forbid("the real clipboard")
        #endif
    }

    func write(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// "Copy diagnostics" shows a preview of exactly what will be copied before anything is copied, and "Delete diagnostic logs"
/// removes the local log files. Nothing here ever leaves the Mac: there is no network code in the app.
@MainActor
@Observable
final class DiagnosticsModel {
    /// The text being previewed, nil while no preview is open. The copy writes THIS string, never a fresh one.
    private(set) var preview: String?
    private(set) var message: String?
    private(set) var logBytes: Int = 0

    @ObservationIgnored private let log: () -> DiagnosticLog?
    @ObservationIgnored private let pasteboard: any PasteboardWriting
    @ObservationIgnored private let now: () -> Date

    init(log: @escaping () -> DiagnosticLog? = { DiagnosticLog.current },
         pasteboard: any PasteboardWriting = SystemPasteboard(), now: @escaping () -> Date = { Date() }) {
        self.log = log
        self.pasteboard = pasteboard
        self.now = now
        refreshSize()
    }

    func showPreview() {
        preview = DiagnosticsReport.current(log: log(), now: now()).text
        message = nil
        refreshSize()
    }

    func cancelPreview() { preview = nil }

    func copyPreview() {
        guard let preview else { return }
        pasteboard.write(preview)
        self.preview = nil
        message = "Diagnostics copied."
    }

    func deleteLogs() {
        log()?.deleteAll()
        preview = nil
        refreshSize()
        message = "Diagnostic logs deleted."
    }

    func refreshSize() { logBytes = log()?.totalBytes ?? 0 }

    var sizeText: String {
        logBytes == 0 ? "No diagnostic logs on this Mac."
            : "Stored on this Mac only: \(ByteCountFormatter.string(fromByteCount: Int64(logBytes), countStyle: .file))."
    }
}
