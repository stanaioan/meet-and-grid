import Foundation
import SwiftUI

// Emergency path, independent of any UI: `"Meet & Grid" --restore-mic` restores the microphone and exits
// before SwiftUI, windows, schedulers or the app controller exist.
if CommandLine.arguments.contains("--restore-mic") {
    exit(RestoreMicCommand.runWithDefaultStore())
}

// Last resort: `"Meet & Grid" --unmute-all` unmutes every input device that has a settable Mute property.
// Needs only CoreAudio: no state file, no session, no UI.
if CommandLine.arguments.contains("--unmute-all") {
    exit(UnmuteAllCommand.run(audio: CoreAudioInputController()))
}

#if DEBUG
// Live check of the real login item (refuses unless the bundle id is the .uitest one): see LoginItemProbe.
if CommandLine.arguments.contains("--probe-login-item-status") {
    exit(LoginItemProbe.readStatusOnly())
}
if CommandLine.arguments.contains("--probe-login-item") {
    exit(LoginItemProbe.run())
}
#endif

JoinerApp.main()
