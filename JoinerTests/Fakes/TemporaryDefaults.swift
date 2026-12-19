import Foundation
@testable import Joiner

extension UserDefaults {
    /// Empty defaults stored in the test host's temporary folder. A suite NAME would leave a file in ~/Library/Preferences for
    /// every test; a path is stored where it points.
    static func temporary() -> UserDefaults {
        try? FileManager.default.createDirectory(at: TestHost.dataDirectory, withIntermediateDirectories: true)
        return UserDefaults(suiteName: TestHost.dataDirectory.appendingPathComponent("defaults-\(UUID().uuidString)").path)!
    }
}
