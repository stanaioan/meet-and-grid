import Foundation

enum MeetingStoreError: Error, LocalizedError {
    /// Refused to replace a file that has meetings with an empty list without an explicit delete.
    case wouldEraseExistingMeetings(count: Int)

    var errorDescription: String? {
        switch self {
        case .wouldEraseExistingMeetings(let n):
            "Refused to overwrite \(n) saved meeting(s) with an empty list."
        }
    }
}

protocol MeetingStore: Sendable {
    func load() throws -> [Meeting]
    /// `allowEmpty` must be true only for an explicit user delete; otherwise writing an empty list over
    /// a file that has meetings is refused.
    func save(_ meetings: [Meeting], allowEmpty: Bool) throws
}

extension MeetingStore {
    func save(_ meetings: [Meeting]) throws { try save(meetings, allowEmpty: false) }
}
