import Foundation

/// Which `UserDefaults` the app uses. Live checks (`JOINER_DATA_DIR`) and UI tests get their own suites, so they never read or
/// write the real preferences, exactly as their data directory never is the real one.
enum AppDefaults {
    static let sandboxSuite = "com.stana.Joiner.sandbox"
    static let uiTestSuite = "com.stana.Joiner.uitest.settings"
    static let unitTestSuite = "com.stana.Joiner.unittests.settings"

    static func make() -> UserDefaults {
        #if DEBUG
        // The unit tests run inside the app itself (the test host): they must never read or write the user's real preferences.
        if TestHost.isActive, let suite = UserDefaults(suiteName: unitTestSuite) {
            suite.removePersistentDomain(forName: unitTestSuite)
            return suite
        }
        if UITestMode.isActive, let suite = UserDefaults(suiteName: uiTestSuite) {
            // A fresh test starts clean; a relaunch inside the same test (no flag) keeps what was saved.
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-UITestResetSettings") {
                suite.removePersistentDomain(forName: uiTestSuite)
                // The welcome would cover the Dashboard in every test; only tests that ask for it see it.
                if !arguments.contains("-UITestShowWelcome") { suite.set(true, forKey: AppSettings.Key.welcomeCompleted) }
                // Screenshot tests start in a given theme with given colors (same JSON as Settings > Appearance stores).
                if let appearance = ProcessInfo.processInfo.environment["JOINER_UITEST_APPEARANCE"] {
                    suite.set(appearance, forKey: AppearanceSettings.key)
                }
            }
            return suite
        }
        #endif
        if JoinerPaths.isSandboxOverrideActive, let suite = UserDefaults(suiteName: sandboxSuite) { return suite }
        #if DEBUG
        TestHost.forbid("the real preferences (UserDefaults.standard)")      // unreachable while the branch above exists
        #endif
        return .standard
    }
}
