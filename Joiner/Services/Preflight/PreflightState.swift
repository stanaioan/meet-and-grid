import Foundation

/// One persisted record: Joiner changed (or may change) the mute state of this device.
/// Written BEFORE the mute is applied, so a crash can always be recovered from.
struct PreflightState: Codable, Equatable, Sendable {
    var deviceUID: String
    var deviceName: String
    /// Mute value before Joiner touched the device.
    var originalMuted: Bool
    /// True while Joiner's mute is in effect. Recovery only acts on records where this is true.
    var heldMuted: Bool
    var since: Date
    var endsAt: Date
    var meetingTitle: String
    /// The session ended (or the device went away) but the original value is not back yet:
    /// the background restorer owns this record and retries it on device-list changes and at launch.
    var retained: Bool = false
    /// When the mute was last confirmed. Nil while "about to mute": nobody may treat the device as
    /// "unmuted outside Joiner" before the write has landed.
    var mutedAt: Date?
    /// Why the last restore attempt did not finish: "deviceAbsent", "failed" or "timedOut". Nil = not tried yet.
    var lastOutcome: String?

    private enum CodingKeys: String, CodingKey {
        case deviceUID, deviceName, originalMuted, heldMuted, since, endsAt, meetingTitle, retained, mutedAt, lastOutcome
    }

    init(deviceUID: String, deviceName: String, originalMuted: Bool, heldMuted: Bool, since: Date,
         endsAt: Date, meetingTitle: String, retained: Bool = false, mutedAt: Date? = nil,
         lastOutcome: String? = nil) {
        self.deviceUID = deviceUID; self.deviceName = deviceName; self.originalMuted = originalMuted
        self.heldMuted = heldMuted; self.since = since; self.endsAt = endsAt; self.meetingTitle = meetingTitle
        self.retained = retained; self.mutedAt = mutedAt; self.lastOutcome = lastOutcome
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            deviceUID: try c.decode(String.self, forKey: .deviceUID),
            deviceName: try c.decode(String.self, forKey: .deviceName),
            originalMuted: try c.decode(Bool.self, forKey: .originalMuted),
            heldMuted: try c.decode(Bool.self, forKey: .heldMuted),
            since: try c.decode(Date.self, forKey: .since),
            endsAt: try c.decode(Date.self, forKey: .endsAt),
            meetingTitle: try c.decode(String.self, forKey: .meetingTitle),
            retained: try c.decodeIfPresent(Bool.self, forKey: .retained) ?? false,   // files from earlier versions
            mutedAt: try c.decodeIfPresent(Date.self, forKey: .mutedAt),
            lastOutcome: try c.decodeIfPresent(String.self, forKey: .lastOutcome))
    }
}

protocol PreflightStateStoring: Sendable {
    func load() -> [PreflightState]
    func save(_ states: [PreflightState]) throws
    func clear()
}

struct JSONPreflightStateStore: PreflightStateStoring {
    let fileURL: URL

    init(fileURL: URL) {
        #if DEBUG
        TestHost.forbidRealData(fileURL)
        #endif
        self.fileURL = fileURL
    }

    static func defaultFileURL() throws -> URL {
        try JoinerPaths.supportDirectory().appendingPathComponent("preflight-state.json")
    }

    func load() -> [PreflightState] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        do {
            let d = JSONDecoder()
            d.dateDecodingStrategy = .iso8601
            return try d.decode([PreflightState].self, from: Data(contentsOf: fileURL))
        } catch {
            // Unreadable: keep a copy for diagnosis instead of silently losing it.
            let backup = fileURL.deletingLastPathComponent().appendingPathComponent("preflight-state.corrupt.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            return []
        }
    }

    func save(_ states: [PreflightState]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try e.encode(states).write(to: fileURL, options: .atomic)
    }

    func clear() { try? FileManager.default.removeItem(at: fileURL) }
}
