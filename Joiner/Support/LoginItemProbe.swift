#if DEBUG
import Foundation

/// Live check for the REAL login item and notification status, run from a copy of the UITest build:
///   "Meet & Grid UITest.app/Contents/MacOS/Meet & Grid UITest" --probe-login-item
/// It refuses to run under any bundle identity except `com.stana.Joiner.uitest`, so it can never touch the real app's login item.
/// It registers, reads the status, and ALWAYS unregisters again in the same run. The notification permission is only READ here:
/// the system prompt is never shown. Exit code 0 means the login item ended up not registered.
@MainActor
enum LoginItemProbe {
    static let requiredBundleID = "com.stana.Joiner.uitest"

    /// Reads the login-item status and changes nothing (for recording the state before and after a probe run).
    static func readStatusOnly() -> Int32 {
        let id = Bundle.main.bundleIdentifier ?? "(none)"
        guard id == requiredBundleID else {
            print("REFUSED: bundle identifier is \(id); this probe only runs as \(requiredBundleID).")
            return 2
        }
        print("status-only: \(id) at \(Bundle.main.bundlePath) -> \(SystemLoginItem().status())")
        return 0
    }

    static func run() -> Int32 {
        let id = Bundle.main.bundleIdentifier ?? "(none)"
        guard id == requiredBundleID else {
            print("REFUSED: bundle identifier is \(id); this probe only runs as \(requiredBundleID).")
            return 2
        }
        print("probe: bundle id \(id)")
        print("probe: bundle path \(Bundle.main.bundlePath)")
        let model = LoginItemModel(service: SystemLoginItem())
        print("probe: status before          = \(model.status)")

        model.setOn(true)
        print("probe: after register         = \(model.status)  isOn=\(model.isOn)  needsApproval=\(model.needsApproval)")
        print("probe: explanation            = \(model.explanation)")
        if let error = model.errorMessage { print("probe: register error         = \(error)") }

        model.setOn(false)                                   // always undo, whatever happened above
        print("probe: after unregister       = \(model.status)  isOn=\(model.isOn)")
        if let error = model.errorMessage { print("probe: unregister error       = \(error)") }
        model.refresh()
        print("probe: status re-read         = \(model.status)")

        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var permission: NotificationPermission?
        Task.detached { permission = await SystemNotificationPermission().currentStatus(); semaphore.signal() }
        semaphore.wait()
        print("probe: notification permission = \(permission.map(String.init(describing:)) ?? "?") (read only, never requested)")

        let clean = model.status == .notRegistered || model.status == .notFound
        print(clean ? "probe: RESULT login item is not registered" : "probe: RESULT LOGIN ITEM STILL REGISTERED: \(model.status)")
        return clean ? 0 : 1
    }
}
#endif
