import Foundation
import Observation

/// What Settings and the welcome show and do about notification permission. The truth is always the system's current
/// status (re-read whenever the app becomes active, because it can change in System Settings behind the app's back).
@MainActor
@Observable
final class NotificationPermissionModel {
    /// nil until the first read has finished.
    private(set) var status: NotificationPermission?

    @ObservationIgnored private let service: any NotificationPermissionControlling
    /// Called when the status changes to one where reminders can be delivered (so they can be scheduled again at once).
    @ObservationIgnored var onBecameAllowed: (() -> Void)?

    init(service: any NotificationPermissionControlling) {
        self.service = service
    }

    func refresh() async { apply(await service.currentStatus()) }

    /// Only asks when the system has not been asked before; any other status is reported as it is, without a prompt.
    func requestIfNeeded() async {
        let current = await service.currentStatus()
        apply(current == .notDetermined ? await service.request() : current)
    }

    private func apply(_ new: NotificationPermission) {
        let couldDeliverBefore = status == .allowed || status == .allowedButAlertsOff
        status = new
        if !couldDeliverBefore, new == .allowed || new == .allowedButAlertsOff { onBecameAllowed?() }
    }

    func openSystemSettings() { service.openSystemSettings() }

    var statusText: String {
        switch status {
        case nil: "Checking…"
        case .notDetermined?: "Not asked yet. \(AppInfo.displayName) needs your permission to show meeting reminders."
        case .allowed?: "Allowed. Reminders appear as banners."
        case .allowedButAlertsOff?:
            "Allowed, but alerts are set to None in System Settings, so reminders arrive silently in Notification Center."
        case .denied?:
            "Not allowed. Reminders can't appear until you allow \(AppInfo.displayName) in System Settings > Notifications."
        }
    }

    /// A short word for the status, used as the accessibility value.
    var statusKey: String {
        switch status {
        case nil: "checking"
        case .notDetermined?: "not-determined"
        case .allowed?: "allowed"
        case .allowedButAlertsOff?: "alerts-off"
        case .denied?: "denied"
        }
    }

    /// The button that opens System Settings > Notifications: whenever the user has to change something there.
    var showsOpenSystemSettings: Bool { status == .denied || status == .allowedButAlertsOff }
    /// The button that shows the system prompt: only while the system has not been asked.
    var showsAllow: Bool { status == .notDetermined }
    /// True when reminders cannot appear because of the permission (shown as a hint in the popover).
    var remindersBlocked: Bool { status == .notDetermined || status == .denied }
}
