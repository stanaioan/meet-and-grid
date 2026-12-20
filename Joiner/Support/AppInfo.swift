import Foundation

/// The single source of the app's user-visible name and version. The name is the build setting `APP_DISPLAY_NAME`
/// (project level), which feeds `CFBundleDisplayName`, `CFBundleName`, the .app file and the executable; to rename the app,
/// change that setting and `fallbackDisplayName`. The target, Swift module, bundle ids and defaults keys stay "Joiner".
/// Do not write the name as a literal in user-facing strings: use `AppInfo.displayName` (a unit test enforces it).
///
/// The on-disk data folder is deliberately NOT derived from the display name: it stays "Joiner" (see `JoinerPaths`),
/// so a rename needs a data migration first.
enum AppInfo {
    /// Used only when the Info.plist has no display name (for example a bare command-line run of the test host).
    static let fallbackDisplayName = "Meet & Grid"

    static var displayName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? fallbackDisplayName
    }

    /// "1.0"
    static var version: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "?" }
    /// "1"
    static var build: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "?" }
}
