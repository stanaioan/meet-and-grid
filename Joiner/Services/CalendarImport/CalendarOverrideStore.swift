import Foundation

protocol CalendarOverrideStore: Sendable {
    func load() throws -> CalendarOverrides
    func save(_ overrides: CalendarOverrides) throws
}

/// `calendar-overrides.json` in the data folder, next to but never mixed with the user's own `meetings.json`.
struct JSONCalendarOverrideStore: CalendarOverrideStore {
    let fileURL: URL

    init(fileURL: URL) {
        #if DEBUG
        TestHost.forbidRealData(fileURL)
        #endif
        self.fileURL = fileURL
    }

    static func defaultFileURL() throws -> URL {
        try JoinerPaths.supportDirectory().appendingPathComponent("calendar-overrides.json")
    }

    func load() throws -> CalendarOverrides {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return CalendarOverrides() }
        let data = try Data(contentsOf: fileURL)
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(CalendarOverrides.self, from: data)
        } catch {
            // Unreadable: keep a copy before anything can overwrite it.
            let copy = fileURL.deletingLastPathComponent().appendingPathComponent("calendar-overrides.corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.copyItem(at: fileURL, to: copy)
            throw error
        }
    }

    func save(_ overrides: CalendarOverrides) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(overrides).write(to: fileURL, options: .atomic)
    }
}
