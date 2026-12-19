import Foundation
import Observation
import ServiceManagement

/// The system's view of "launch at login" for this app.
enum LoginItemStatus: Equatable, Sendable {
    case enabled
    /// Registered, but the user has to allow it in System Settings > General > Login Items.
    case requiresApproval
    case notRegistered
    /// The system cannot find the app to register (for example it runs from a build folder).
    case notFound

    init(_ status: SMAppService.Status) {
        switch status {
        case .enabled: self = .enabled
        case .requiresApproval: self = .requiresApproval
        case .notRegistered: self = .notRegistered
        case .notFound: self = .notFound
        @unknown default: self = .notFound
        }
    }
}

/// The only seam to ServiceManagement. The real implementation is `SystemLoginItem`; tests and the UI-test mode use a fake,
/// so no test can ever change the user's real Login Items.
protocol LoginItemControlling {
    func status() -> LoginItemStatus
    func register() throws
    func unregister() throws
    /// Opens System Settings > General > Login Items.
    func openSystemSettings()
}

struct SystemLoginItem: LoginItemControlling {
    init() {
        #if DEBUG
        TestHost.forbid("the real login item")
        #endif
    }

    private var service: SMAppService { .mainApp }
    func status() -> LoginItemStatus { LoginItemStatus(service.status) }
    func register() throws { try service.register() }
    func unregister() throws { try service.unregister() }
    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// What Settings (and the welcome) show and do about "Launch at login".
/// It is OFF unless the user turns it on: nothing in this type registers on its own, and the truth is always the system's
/// status, never a stored flag.
@MainActor
@Observable
final class LoginItemModel {
    private(set) var status: LoginItemStatus
    /// A failure of the last change, in words a person can act on. Cleared by the next successful change or refresh.
    private(set) var errorMessage: String?

    @ObservationIgnored private let service: any LoginItemControlling

    init(service: any LoginItemControlling) {
        self.service = service
        status = service.status()
    }

    /// The toggle: on while it is registered, including while it waits for approval (so it can be turned off again).
    var isOn: Bool { status == .enabled || status == .requiresApproval }
    var needsApproval: Bool { status == .requiresApproval }

    /// Re-reads the system status (it can change in System Settings behind the app's back).
    func refresh() {
        status = service.status()
        if status != .requiresApproval { errorMessage = nil }
    }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        do {
            if on { try service.register() } else { try service.unregister() }
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't \(on ? "turn on" : "turn off") Launch at login: \(error.localizedDescription)"
        }
        status = service.status()
    }

    func openSystemSettings() { service.openSystemSettings() }

    /// One or two sentences under the toggle.
    var explanation: String {
        if let errorMessage { return errorMessage }
        let name = AppInfo.displayName
        switch status {
        case .enabled: return "\(name) starts automatically when you log in."
        case .notRegistered: return "Off. \(name) starts only when you open it."
        case .requiresApproval:
            return "Waiting for your approval: allow \(name) in System Settings > General > Login Items."
        case .notFound:
            return "The system can't find \(name) to register it. Move the app to the Applications folder, open it from there, and try again."
        }
    }
}
