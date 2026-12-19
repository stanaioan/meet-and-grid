import Foundation

/// Remembers occurrences already joined or cancelled, so one is never handled twice
/// (including across relaunches).
@MainActor
protocol JoinLedger: AnyObject {
    func contains(_ occurrenceID: String) -> Bool
    func insert(_ occurrenceID: String, at date: Date)
}

@MainActor
final class InMemoryJoinLedger: JoinLedger {
    private var ids: Set<String> = []
    func contains(_ occurrenceID: String) -> Bool { ids.contains(occurrenceID) }
    func insert(_ occurrenceID: String, at date: Date) { ids.insert(occurrenceID) }
}

@MainActor
final class UserDefaultsJoinLedger: JoinLedger {
    private let defaults: UserDefaults
    private let key = "joiner.handledOccurrences"

    init(defaults: UserDefaults = .standard) {
        #if DEBUG
        TestHost.forbidRealPreferences(defaults)
        #endif
        self.defaults = defaults
    }

    func contains(_ occurrenceID: String) -> Bool { stored[occurrenceID] != nil }

    func insert(_ occurrenceID: String, at date: Date) {
        var map = stored
        map[occurrenceID] = date.timeIntervalSince1970
        // Prune entries older than two days; they can no longer be re-triggered.
        let cutoff = date.timeIntervalSince1970 - 2 * 24 * 3600
        map = map.filter { $0.value > cutoff }
        defaults.set(map, forKey: key)
    }

    private var stored: [String: Double] {
        defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
    }
}
