import Carbon.HIToolbox
import Foundation

/// A single system-wide hot key via Carbon's RegisterEventHotKey: public API, no Accessibility
/// permission, no third-party code. Registered only while enabled, so the combination is not
/// captured from other apps when no pre-flight session is running.
@MainActor
final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let onPress: () -> Void
    private let logger: any PreflightLogging

    private(set) var isRegistered = false

    init(logger: any PreflightLogging, onPress: @escaping () -> Void) {
        self.logger = logger
        self.onPress = onPress
    }

    func setEnabled(_ enabled: Bool, setting: ShortcutSetting) {
        if enabled, !isRegistered { register(setting) }
        if !enabled, isRegistered { unregister() }
    }

    private func register(_ setting: ShortcutSetting) {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                MainActor.assumeIsolated { hotKey.onPress() }   // Carbon delivers on the main thread
                return noErr
            },
            1, &spec, context, &handlerRef)
        guard installStatus == noErr else {
            logger.log("shortcut: InstallEventHandler failed (\(installStatus))")
            return
        }
        let id = EventHotKeyID(signature: OSType(0x4A4E5231), id: 1)   // 'JNR1'
        let status = RegisterEventHotKey(
            setting.keyCode, setting.modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        guard status == noErr else {
            // e.g. eventHotKeyExistsErr: another app owns this combination.
            logger.log("shortcut \(setting.displayString): registration FAILED (\(status)), probably in use by another app")
            if let handlerRef { RemoveEventHandler(handlerRef) }
            handlerRef = nil
            return
        }
        isRegistered = true
        logger.log("shortcut \(setting.displayString) registered")
    }

    private func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        hotKeyRef = nil
        handlerRef = nil
        isRegistered = false
        logger.log("shortcut unregistered")
    }
}
