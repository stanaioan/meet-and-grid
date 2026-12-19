import Foundation
import Observation

/// The first-run welcome: what the app is, notification permission (explained BEFORE the system prompt), and an optional,
/// initially unchecked "Launch at login". Nothing here asks the system for anything by itself: the permission prompt is
/// shown only by the button the user clicks, and the login item changes only when the user flips the switch.
@MainActor
@Observable
final class WelcomeModel {
    enum Step: Int, CaseIterable {
        case about, notifications, launchAtLogin
        var title: String {
            switch self {
            case .about: "Welcome to \(AppInfo.displayName)"
            case .notifications: "Meeting reminders"
            case .launchAtLogin: "Start when you log in?"
            }
        }
    }

    private(set) var step: Step = .about

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored var onFinished: (() -> Void)?

    init(settings: AppSettings) { self.settings = settings }

    var isFirst: Bool { step == .about }
    var isLast: Bool { step == .launchAtLogin }
    var stepNumber: Int { step.rawValue + 1 }
    var stepCount: Int { Step.allCases.count }

    func next() { if let n = Step(rawValue: step.rawValue + 1) { step = n } }
    func back() { if let p = Step(rawValue: step.rawValue - 1) { step = p } }

    /// Opened again from Settings (or at launch): always starts at the first step.
    func restart() { step = .about }

    /// "Done", or the window being closed at any point: the welcome counts as shown and does not come back by itself.
    func finish() {
        settings.setWelcomeCompleted(true)
        onFinished?()
    }
}
