import Foundation
import Observation

/// The user's changes to imported events, loaded once and saved on every change.
@MainActor
@Observable
final class ImportedEventChanges {
    private(set) var overrides = CalendarOverrides()
    private(set) var lastError: String?
    @ObservationIgnored private let store: any CalendarOverrideStore
    /// The file could not be read: nothing is written this session, so it cannot be replaced by an empty one.
    @ObservationIgnored private var saveBlocked = false

    init(store: any CalendarOverrideStore) {
        self.store = store
        do { overrides = try store.load() } catch {
            saveBlocked = true
            lastError = "Couldn't read your changes to calendar events, so new ones won't be saved this session. A copy was kept next to the file."
        }
    }

    func apply(_ change: EventChange, to key: CalendarEventKey, start: Date, scope: ChangeScope) {
        replace { $0.apply(change, to: key, start: start, scope: scope) }
    }

    func update(seen items: [CalendarEventSelection.Item], now: Date) {
        replace { $0.update(seen: items, now: now) }
    }

    private func replace(_ edit: (inout CalendarOverrides) -> Void) {
        var new = overrides
        edit(&new)
        guard new != overrides else { return }       // most refreshes change nothing: nothing to write
        overrides = new
        guard !saveBlocked else { return }
        do {
            try store.save(new)
            lastError = nil
        } catch {
            lastError = "Couldn't save your changes to calendar events: \(error.localizedDescription)"
        }
    }
}
