import Foundation

struct JSONMeetingStore: MeetingStore {
    let fileURL: URL

    init(fileURL: URL) {
        #if DEBUG
        TestHost.forbidRealData(fileURL)
        #endif
        self.fileURL = fileURL
    }

    /// `~/Library/Application Support/Joiner/meetings.json` (or under `$JOINER_DATA_DIR`).
    static func defaultFileURL() throws -> URL {
        try JoinerPaths.supportDirectory().appendingPathComponent("meetings.json")
    }

    private var backupURL: URL { fileURL.appendingPathExtension("bak") }

    func load() throws -> [Meeting] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        do {
            return try Self.decoder.decode([Meeting].self, from: data)
        } catch {
            quarantineUnreadableFile()
            throw error
        }
    }

    func save(_ meetings: [Meeting], allowEmpty: Bool) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        if fm.fileExists(atPath: fileURL.path) {
            let existing = (try? Self.decoder.decode([Meeting].self, from: Data(contentsOf: fileURL))) ?? []
            if meetings.isEmpty, !allowEmpty, !existing.isEmpty {
                throw MeetingStoreError.wouldEraseExistingMeetings(count: existing.count)
            }
            // One rolling backup of the last non-empty version before it is replaced.
            if !existing.isEmpty {
                try? fm.removeItem(at: backupURL)
                try? fm.copyItem(at: fileURL, to: backupURL)
            }
        }
        // Atomic: written to a temporary file and renamed, so readers never see a partial file.
        try Self.encoder.encode(meetings).write(to: fileURL, options: .atomic)
    }

    /// An unreadable file is copied aside (never deleted) so nothing is lost while the app refuses to overwrite it.
    private func quarantineUnreadableFile() {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let copy = fileURL.deletingLastPathComponent().appendingPathComponent("meetings.corrupt-\(stamp).json")
        try? FileManager.default.copyItem(at: fileURL, to: copy)
    }

    private static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    private static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
