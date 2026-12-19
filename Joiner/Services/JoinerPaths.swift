import Foundation

enum JoinerPaths {
    private static let folderName = "Joiner"

    /// The user's real data folder, as a path only: nothing is created, opened or listed.
    static var realSupportDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    /// `~/Library/Application Support/Joiner`, or `$JOINER_DATA_DIR` when set. The override exists so
    /// live checks and scripts never touch the user's real meetings file.
    static func supportDirectory() throws -> URL {
        let fm = FileManager.default
        #if DEBUG
        // The unit-test host only ever gets its temporary folder, whatever the environment says.
        if TestHost.isActive {
            try fm.createDirectory(at: TestHost.dataDirectory, withIntermediateDirectories: true)
            return TestHost.dataDirectory
        }
        #endif
        if let override = ProcessInfo.processInfo.environment["JOINER_DATA_DIR"], !override.isEmpty {
            let url = URL(fileURLWithPath: override, isDirectory: true)
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        #if DEBUG
        TestHost.forbid("the real data folder")      // unreachable while the branch above exists
        #endif
        let base = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let url = base.appendingPathComponent(folderName, isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var isSandboxOverrideActive: Bool {
        !(ProcessInfo.processInfo.environment["JOINER_DATA_DIR"] ?? "").isEmpty
    }
}
