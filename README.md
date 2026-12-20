# Meet & Grid

> Internal identifiers still use the earlier name "Joiner": the Xcode project and scheme, the bundle ID, the preferences and the data folder.

Meet & Grid is a macOS menu bar app with a personal meeting calendar. It reminds you before meetings, can open the meeting link for
you after a short countdown, and can mute your microphone for the length of the meeting. Everything stays on your Mac.

**Status: work in progress, built in public.** Expect rough edges and changes. You can [download it](#install) or [build it yourself](#build).

_Screenshots: coming soon._

## Features

- **Menu bar and Dashboard.** The menu bar popover lists your meetings, each with a Join button. The Dashboard shows the next meeting
  with a countdown, today's meetings and the next 7 days, and opens into a full week and day grid.
- **Your own meetings.** Any length from 1 to 720 minutes, optional meeting link, daily or weekly repeats, low, medium or high
  importance. You can skip a single occurrence of a series.
- **Calendar import, read-only.** Shows events from the calendars you choose in macOS Calendar, from today to 14 days ahead. It finds
  Google Meet, Zoom, Microsoft Teams and Webex join links in the event. All-day, cancelled and declined events are left out.
- **Reminders by importance.** Low: none. Medium: 5 minutes before. High: 10 minutes before and at the start.
- **Auto-join.** Off unless you turn it on for a meeting. Shows a countdown (10, 15 or 30 seconds) that you can cancel, then opens
  the link.
- **Pre-flight (microphone mute).** Mutes the default microphone for the meeting, shows a small floating pill with the microphone and
  camera status, and restores the original state when you unmute, when you quit, or 5 minutes after the meeting ends. If the app
  crashed while the microphone was muted, it restores it at the next launch. While a session is active, Ctrl+Option+M toggles the mute.
- **Appearance.** System, light or dark theme, and five colors you can change per theme. Text on your colors stays readable.
- **Settings.** Launch at login (off by default), notifications, calendars, auto-join timing and diagnostics you can preview before copying.

## Install

You need macOS 14 or later, on Apple silicon or Intel.

1. Download the `.dmg` file of the newest version from the [Releases page](https://github.com/stanaioan/meet-and-grid/releases).
2. Open it and drag **Meet & Grid** onto **Applications**.
3. Open the app from Applications. macOS blocks it the first time, because it is **not notarized**: Apple has not checked it. Close the message.
4. Open **System Settings > Privacy & Security**, scroll down to the message about Meet & Grid and click **Open Anyway**. Confirm, with
   your password or Touch ID if macOS asks. The button is there for about an hour after you tried to open the app.

You do this once per version. The app has no Dock icon: look for it in the menu bar.

Only do this if you trust the source. Each release lists the SHA-256 checksum of its file; compare it with the output of
`shasum -a 256` followed by the file's path. You can also read the code and build the app yourself.

The app is signed without an Apple Developer certificate, so macOS may ask for permissions (Calendars, for example) again after an update.

## Build

You need a Mac with macOS 14 or later that can run Xcode 27. The project was built and tested with Xcode 27.2. Its project file uses the
newer `project.xcproj` format, which older Xcode versions may not open. There are no packages to install.

Builds you make yourself are **not notarized** either and are meant for the Mac you build them on.

### Without an Apple ID (ad-hoc signing, the default)

In the repository folder:

```sh
xcodebuild -scheme Joiner -configuration Debug -destination 'platform=macOS' -derivedDataPath .build/agent build
open ".build/agent/Build/Products/Debug/Meet & Grid.app"
```

Or open `Joiner.xcodeproj` in Xcode, select the `Joiner` scheme and press Run. The app has no Dock icon: look for it in the menu bar.

An ad-hoc signature changes with every build, so macOS may ask for permissions (Calendars, for example) again after a rebuild.

### Build with your own Apple ID (free)

This keeps the signature, and with it the permissions, the same between builds. The paid Apple Developer Program is not needed.

1. In Xcode, open Settings, go to the accounts page and add your Apple ID.
2. Select the account, choose Manage Certificates, click "+" and create an "Apple Development" certificate.
3. Find your team ID. It is the `OU` value printed by this command (not the code in parentheses after your name):

   ```sh
   security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject
   ```

4. Copy the example file and put your team ID in it:

   ```sh
   cp Local.xcconfig.example Local.xcconfig
   ```

5. Build as above, in Xcode or in Terminal. If macOS asks whether `codesign` may use your key, allow it.

`Local.xcconfig` is git-ignored. Set your team there and not in Xcode's "Signing & Capabilities" tab, which writes it into the project
file. Delete the file to go back to ad-hoc signing.

## Tests

- Unit tests: `xcodebuild -scheme Joiner -destination 'platform=macOS' -derivedDataPath .build/agent test`. They use fake audio,
  camera, calendars and notifications and a temporary data folder, so they do not touch your real ones.
- UI tests: `./UITests/run-ui-tests.sh`. They drive a real window and need some setup: see [UITests/README.md](UITests/README.md).
- Release check: `./scripts/check-release.sh` builds Release and fails if a debug-only hook is in it.

## Privacy

Checked against the source code of this version:

- **No network code.** The app makes no network requests of its own and has no accounts, analytics or third-party packages. It opens a
  meeting link only when you click Join or when auto-join, which you turned on for that meeting, runs. The link then opens in your
  browser or meeting app, where that service's own terms apply.
- **Calendars are only read.** macOS offers only "full access" for this, but the app has no code that changes a calendar, and a test
  fails if such a call is added. No events are read until you allow access and choose calendars.
- **The microphone is never recorded.** The app only reads and sets the mute switch of input devices. For the camera it only reads
  whether some app is using it.
- **What is stored**, unencrypted, in `~/Library/Application Support/Joiner/`:
  - the meetings you enter, with a backup;
  - your changes to imported events, under hashed event IDs;
  - while a microphone mute is active or still has to be undone, a record with the device and the title of the meeting;
  - a local diagnostic log of at most two 512 KB files.

  Imported events are otherwise kept in memory only. Settings, including the IDs of the calendars you chose, are in the app's macOS preferences.
- **Logs contain no meeting titles or links.** They contain microphone names and IDs, and a short hash in place of a title. The same lines
  go to the macOS system log. "Copy diagnostics" shows the text first and only puts it on your clipboard.
- **Reminders** are macOS notifications and show the meeting title.

The app is not sandboxed, so these points rest on the code, which you can read here, and not on a restriction by macOS.

## If the microphone stays muted

"Restore microphone now" in the menu bar popover or in Settings puts it back. Two commands also work without any window, even if the app is not running (change the path if the app is somewhere else):

```sh
"/Applications/Meet & Grid.app/Contents/MacOS/Meet & Grid" --restore-mic   # back to the recorded state
"/Applications/Meet & Grid.app/Contents/MacOS/Meet & Grid" --unmute-all    # unmute every input device that has a mute switch
```

## Changing the mute shortcut

There is no setting for it yet. Set a key code and a modifier mask (Command 256, Shift 512, Option 2048, Control 4096, added together),
then start the app again. This example is the default, Ctrl+Option+M:

```sh
defaults write com.stana.Joiner joiner.shortcut.keyCode -int 46
defaults write com.stana.Joiner joiner.shortcut.modifiers -int 6144
```

## Known limitations

- Microphones without a system mute switch cannot be muted. The app says so; mute yourself in the meeting app.
- A meeting you entered by hand and also have in your calendar appears twice.
- If you split a repeating event in your calendar app ("this and following events"), the second half starts with default settings.
- The automated tests use simulated calendars, so how import behaves with the different real calendar accounts is not confirmed.
- A 12-hour clock and weeks that start on Sunday are not tested yet.

Design rules and more detail for contributors are in [CLAUDE.md](CLAUDE.md).

## License

[MIT](LICENSE)

This project is not affiliated with, endorsed by or sponsored by Google, Zoom, Microsoft or Cisco. Their product names are used only to
say which meeting links the app recognizes.
