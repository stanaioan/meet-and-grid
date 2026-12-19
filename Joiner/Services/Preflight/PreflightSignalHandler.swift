import Foundation

/// SIGTERM / SIGHUP / SIGINT: restore the microphone from the state file, then exit.
/// Runs on a background queue (the main thread may be busy), touching no MainActor state:
/// the state file is written before every mute, so it is always enough to recover.
/// SIGKILL and crashes can't be caught; those are covered by recovery on the next launch.
enum PreflightSignalHandler {
    nonisolated(unsafe) private static var sources: [DispatchSourceSignal] = []

    static func install(
        store: any PreflightStateStoring, audio: any AudioInputControlling, logger: any PreflightLogging
    ) {
        guard sources.isEmpty else { return }
        for sig in [SIGTERM, SIGHUP, SIGINT] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .global(qos: .userInitiated))
            source.setEventHandler {
                logger.log("signal \(sig) received: restoring microphone before exit")
                let report = PreflightRecovery.run(store: store, audio: audio, logger: logger, reason: "signal \(sig)")
                logger.log("signal \(sig): recovery done (\(report.userMessage)), exiting")
                exit(0)
            }
            source.resume()
            sources.append(source)
        }
    }
}
