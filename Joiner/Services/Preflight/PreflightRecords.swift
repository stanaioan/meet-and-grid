import Foundation

/// Thread-safe owner of the persisted records, shared by the session (main actor), the background
/// restorer and the emergency paths. The lock guards data and file writes only; no CoreAudio call is
/// ever made while holding it. Every save, retain and drop is logged with name, UID and reason.
final class PreflightRecords: @unchecked Sendable {
    private let lock = NSLock()
    private let store: any PreflightStateStoring
    private let logger: any PreflightLogging
    private var byUID: [String: PreflightState]
    private let handlerLock = NSLock()
    private var changeHandler: (@Sendable () -> Void)?

    init(store: any PreflightStateStoring, logger: any PreflightLogging) {
        self.store = store
        self.logger = logger
        byUID = Dictionary(store.load().map { ($0.deviceUID, $0) }, uniquingKeysWith: { $1 })
    }

    /// Called (off the lock) after every change, from whatever thread made it.
    func onChange(_ handler: @escaping @Sendable () -> Void) { handlerLock.withLock { changeHandler = handler } }
    private func notifyChanged() { let h = handlerLock.withLock { changeHandler }; h?() }

    func all() -> [PreflightState] { lock.withLock { Array(byUID.values).sorted { $0.deviceUID < $1.deviceUID } } }
    func record(for uid: String) -> PreflightState? { lock.withLock { byUID[uid] } }

    /// Saves (or replaces) the record and persists. False, with nothing changed, if the file can't be written.
    @discardableResult
    func upsert(_ state: PreflightState, reason: String) -> Bool {
        let saved: Bool = lock.withLock {
            let previous = byUID[state.deviceUID]
            byUID[state.deviceUID] = state
            do {
                try store.save(sorted())
                logger.log("record SAVED device='\(state.deviceName)' uid=\(state.deviceUID) heldMuted=\(state.heldMuted) original=\(state.originalMuted) retained=\(state.retained) reason=\(reason)")
                return true
            } catch {
                byUID[state.deviceUID] = previous
                logger.log("record SAVE FAILED device='\(state.deviceName)' uid=\(state.deviceUID) reason=\(reason): \(error.localizedDescription)")
                return false
            }
        }
        if saved { notifyChanged() }
        return saved
    }

    /// The mute is no longer part of a live session but is not undone yet: the restorer owns it now.
    func markRetained(uid: String, reason: String) {
        let changed: Bool = lock.withLock {
            guard var s = byUID[uid], !s.retained else { return false }
            s.retained = true
            byUID[uid] = s
            try? store.save(sorted())
            logger.log("record RETAINED device='\(s.deviceName)' uid=\(uid) reason=\(reason)")
            return true
        }
        if changed { notifyChanged() }
    }

    /// Remembers why a restore attempt did not finish (shown in the menu as "not connected", etc.).
    func setOutcome(uid: String, _ outcome: String?) {
        let changed: Bool = lock.withLock {
            guard var s = byUID[uid], s.lastOutcome != outcome else { return false }
            s.lastOutcome = outcome
            byUID[uid] = s
            try? store.save(sorted())
            return true
        }
        if changed { notifyChanged() }
    }

    func remove(uid: String, reason: String) {
        let removed: Bool = lock.withLock {
            guard let s = byUID.removeValue(forKey: uid) else { return false }
            if byUID.isEmpty { store.clear() } else { try? store.save(sorted()) }
            logger.log("record DROPPED device='\(s.deviceName)' uid=\(uid) reason=\(reason)")
            return true
        }
        if removed { notifyChanged() }
    }

    private func sorted() -> [PreflightState] { byUID.values.sorted { $0.deviceUID < $1.deviceUID } }
}
