import Foundation

/// `"Meet & Grid" --restore-mic`: restore the microphone from preflight-state.json and exit.
/// Creates no UI and touches no meeting data; independent of the app's main thread and run loop.
enum RestoreMicCommand {
    private struct PrintingLogger: PreflightLogging {
        let inner = OSPreflightLogger()
        func log(_ message: String) {
            inner.log(message)
            print("  \(message)")
        }
    }

    /// 0 = nothing left to restore; 1 = something could not be restored (device absent / write failed).
    static func run(
        store: any PreflightStateStoring, audio: any AudioInputControlling = CoreAudioInputController()
    ) -> Int32 {
        let logger = PrintingLogger()
        print("\(AppInfo.displayName) --restore-mic")
        let pending = store.load()
        guard !pending.isEmpty else {
            print("Nothing to restore: no recorded mute.")
            return 0
        }
        let report = PreflightRecovery.run(store: store, audio: audio, logger: logger, reason: "--restore-mic")
        print(report.userMessage)
        return report.isClean ? 0 : 1
    }

    static func runWithDefaultStore() -> Int32 {
        guard let url = try? JSONPreflightStateStore.defaultFileURL() else {
            print("Cannot locate the state file.")
            return 2
        }
        return run(store: JSONPreflightStateStore(fileURL: url))
    }
}
