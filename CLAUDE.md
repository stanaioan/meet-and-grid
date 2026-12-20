# Meet & Grid (internal name in the code: Joiner)
macOS 14+, Swift 6 / SwiftUI menu bar app (LSUIElement) plus a Dashboard window with a personal meeting calendar.

Users see "Meet & Grid" everywhere, including the .app file and its executable. Internal identifiers keep the name "Joiner": project,
scheme, targets, Swift module, bundle ids, defaults keys, log subsystem and data folder. Do not rename those as a side effect of other
work (see "Display name and the on-disk data folder"). Private notes belong in `CLAUDE.local.md` (git-ignored).

## Commands
- Build: xcodebuild -scheme Joiner -destination 'platform=macOS' -derivedDataPath .build/agent build
- Test: xcodebuild -scheme Joiner -destination 'platform=macOS' -derivedDataPath .build/agent test
- Release check: ./scripts/check-release.sh (fails if a Debug-only hook is in a Release build). A new debug-only hook goes
  inside `#if DEBUG` and gets a marker in that script.
- ALWAYS pass `-derivedDataPath .build/agent` (git-ignored) to every agent `xcodebuild` run, so agent builds never share DerivedData with
  an open Xcode. Products are in `.build/agent/Build/Products/{Debug,Release,UITest}/`.

## Rules
- Small files, one responsibility each. Business logic separate from views.
- No third-party dependencies. No network. No private APIs.
- Anything time-based goes behind an injectable clock protocol.
- Persistence goes behind a MeetingStore protocol (JSON now, swappable later).
- Run the build after every step and fix errors before moving on.
- Unit tests for recurrence expansion (incl. DST), the auto-join scheduler, and URL service detection.
- Commit after each working step with a clear message.
- Do not build anything listed under "Out of scope" unless the maintainer asks.
- Never use `pkill`/`killall` by name: they can hit a developer's own Xcode-launched run. Only terminate processes you started
  yourself, by the PID you recorded.
- Any live check that schedules or delivers notifications must run under the separate ".uitest" bundle identity
  (`com.stana.Joiner.uitest`, the `UITest` build configuration), never the real bundle id: the notification center is shared by
  bundle id, so a live check under the real id replaces or wipes the user's real pending reminders.

## Signing
- Debug and Release get their signing from `Config/Signing.xcconfig`: ad hoc by default, no team, so anyone can build. An optional,
  git-ignored `Local.xcconfig` (template: `Local.xcconfig.example`) overrides the team and identity. `UITest` is always ad-hoc signed
  (fakes need no permission).
- Never put a team ID or a signing identity in the project file, and never commit certificates, keys, profiles or `Local.xcconfig`.
- macOS ties privacy permissions to the signature; an ad-hoc signature changes with every build, so permissions can be asked again.
- Never add a capability or entitlement that needs a provisioning profile: it would break the build without an Apple ID.
- If codesign waits for a keychain prompt, stop and tell the user; do not retry in a loop.

## Unit-test host
- The unit tests run inside the app, under its real bundle id. `TestHost` (Debug only) detects that and gives the host fakes and
  a temporary data folder (`JOINER_DATA_DIR` is ignored there), so plain `xcodebuild test` and Cmd+U never touch real data.
- Safety net: the real adapters call `TestHost.forbid`, which stops the process in the test host. A new real-system adapter
  needs a guard and a fake in `TestHost.makeEnvironment()`. Use the notification center and `NSWorkspace.open` only through
  `SystemNotificationCenter` and `SystemURL` (a source scan checks this). Tests must not construct real adapters, so the real
  CoreAudio/CoreMediaIO read paths have no automated coverage.
- Preferences: the host runs under the real bundle id, so `UserDefaults.standard` IS the user's preferences. `AppDefaults.make()`
  gives the host its own suite; every store that takes a defaults object (`AppSettings`, `AppearanceSettings`,
  `UserDefaultsJoinLedger`, `ShortcutSetting.load(from:)`/`save(to:)`) calls `TestHost.forbidRealPreferences`, which stops the
  process if it is handed `.standard`. `ShortcutSetting.load()` returns the default shortcut in the host without reading anything.
  Tests use `UserDefaults.temporary()`.

## Display name and the on-disk data folder
- The user-visible name comes from ONE place: the project-level `APP_DISPLAY_NAME` build setting (Debug/Release "Meet & Grid", UITest
  "Meet & Grid UITest"). It feeds `CFBundleDisplayName` -> `AppInfo.displayName` (plus its fallback value) and `PRODUCT_NAME`, so also
  `CFBundleName`, the .app file and the executable; `TEST_HOST` follows it, and `PRODUCT_MODULE_NAME` is pinned to `Joiner`. Never
  hard-code the new or the old name in a string literal; `DisplayNameSingleSourceTests` scans the sources and fails on any (allowlist:
  the fallback, bundle ids, the data folder name). Paths to the app contain spaces and "&": quote them in scripts.
- The on-disk data folder keeps the name "Joiner" (`~/Library/Application Support/Joiner`, see `JoinerPaths`) and does NOT follow the
  display name. Renaming the folder needs a data migration (move it, update `JoinerPaths`, keep reading the old location once).
  UserDefaults keys and bundle ids are likewise unchanged; a new bundle id would lose the permissions and the preferences.

## Settings, welcome, login item, diagnostics
- Settings and the welcome are AppKit-owned fixed-size windows (`HostedWindowController`, owned by `AppController`), not SwiftUI scenes:
  one entry point (`openSettings()`/`showWelcome()`) for the popover, the Dashboard toolbar, Cmd+, (menu command) and test mode.
- User settings live in `AppSettings` (UserDefaults, injectable suite; sandbox and UI-test runs use their own suites). The auto-join
  timings are read per tick, but frozen per occurrence when its countdown starts (a change applies to the NEXT meeting).
- "Launch at login" is OFF by default and never enabled by the app on its own: only the user's switch calls `register()`. The truth
  is the system status (`LoginItemControlling`), never a stored flag.
- The notification permission prompt is shown ONLY by a user action (welcome button or Settings button) after an explanation;
  `requestAuthorization(` may appear only in `NotificationPermission.swift` (a test scans for it). The welcome is shown once on every
  install; `-ResetWelcome` (Debug builds only) makes it appear again at the next launch.
- Logs never contain meeting titles or links: use `LogTag.meeting(title)`. Device names/UIDs are kept on purpose. The rolling local
  log (`<data folder>/diagnostics/diagnostics.log` + `.1.log`, 512 KB each) is written by the same loggers and never uploaded; Settings
  shows a preview of exactly what "Copy diagnostics" copies and has "Delete diagnostic logs".
- Login-item live check: only from a COPY of the UITest build (`com.stana.Joiner.uitest`) with `--probe-login-item-status` before and
  after and `--probe-login-item` in between (Debug only; refuses any other bundle id). macOS shows a "Login Item Added" banner.

## Known gaps
- Not verified: a 12-hour clock, a region whose week starts on Sunday, real larger text, Reduce Motion with the system setting on, a
  second display, sleep/wake during a pre-flight session.
- Not automated: the menu bar popover and status item (except the app's name, `AppNameUITests`), real notifications, the real
  microphone and camera, the global shortcut, the theme in the countdown panel and pill, the system color panel. The date-picker
  helper of the UI tests assumes a 24-hour clock.
- Calendar import is tested with simulated calendars only. How real accounts report moved or split series (the "/RID=" id suffix and
  `occurrenceDate`) is handled from documentation. Settings of a series don't carry over when the calendar app splits it.
- A block whose natural height is below the minimum (very short meetings), at the very end of a day, is drawn minimum-height and
  shifted up so it ends at the column edge; a meeting across midnight is drawn on both days with this effect on day one.
- SwiftUI's text styles ignore `dynamicTypeSize` on macOS. The views use semantic text styles and wrap instead of truncating; render
  tests check this at the narrowest widths with long titles.
- `PreflightMainThreadTests` and `PreflightDefaultSwitchTests` poll for a final state with real worker queues and can fail when the
  test host's main thread is blocked for seconds. Look for "WATCHDOG" and `startup phase` lines in the "preflight" log before changing them.

## Calendar import (EventKit, read only)
- NEVER write to a calendar. Only `SystemCalendarReader` may use EventKit, and `CalendarReadOnlyTests` fails on any call there that
  writes. `CalendarReading` is the seam; the unit-test host and `-UITestMode` use `FakeCalendarReader`, and the safety net stops the
  test host if it reaches the real one. Never run a live check against the user's real calendars.
- The system prompt follows only the button in Settings (`CalendarImporter.requestAccess`). No events are read before a calendar is
  chosen; an empty choice must never become "all calendars" (that is what nil means to EventKit).
- Imported events are held in memory (`MeetingsViewModel.imported`) and never saved (except a title in the
  pre-flight state record) or mixed into `meetings` / `meetings.json`. Use
  `allMeetings` for what is shown and joined, `meetingsForReminders` for reminders.
- Identity (`CalendarEventKey`): hash of the calendar's event id, plus the ORIGINALLY scheduled date for an occurrence of a series. The
  same event in two calendars is one event; declined or cancelled in one of them means not imported.
- The user's changes (`CalendarOverrides`, `calendar-overrides.json`): per event and per series, only the fields that were changed, hashed
  ids, no titles. A series change replaces the same field on single events and leaves their other fields alone. Entries expire
  by age (60 days, series 400), never because an event is missing from an import.
- Only https join links on known hosts AND join paths count (`MeetingLinkExtractor`): the link may be opened automatically.
- Log category "calendar": counts and states only, no titles, calendar names or links.

## Out of scope
- Writing to calendars, calendar services' web APIs or OAuth, sync, accounts. Everything stays local.

## Pre-flight (microphone mute) rules
- Only the CoreAudio master **Mute** property is ever written. No volume fallback (it does not silence the mic).
- The state record (`Application Support/Joiner/preflight-state.json`) is saved BEFORE muting; if saving fails, do not mute. It holds the
  meeting's title (also of an imported event) and is deleted once nothing is left to restore. It is the only place such a title is stored.
- Every exit path must restore: Unmute, shortcut, cancel, quit, SIGTERM/SIGHUP/SIGINT, end+5 min, device change, next-launch recovery.
- Global shortcut (default Ctrl+Option+M) is registered only while a session is active. Override via UserDefaults keys
  `joiner.shortcut.keyCode` / `joiner.shortcut.modifiers` (Carbon modifier mask).
- Diagnose with: `/usr/bin/log show --last 5m --predicate 'category == "preflight"' --info`

## Floating panels (countdown, pill)
- `FloatingPanel` is the ONLY code that sets the panel frame. Never make `NSHostingView` the window's `contentView`
  (it auto-resizes the window via `updateAnimatedWindowSize` and fights any other `setFrame` -> main-thread layout loop).
  Never call `setFrame`/`setFrameOrigin` from resize/move notifications.
- Fixed width + intrinsic height; sizes are rounded to whole points, compared with an epsilon, coalesced to the next run-loop turn.
- Tests that wait for UI updates must be `async` and `await Task.sleep`, not spin the run loop on the main actor.

## Restore architecture (pre-flight)
- Records live in `PreflightRecords` (thread-safe, shared). Ending a session marks the record `retained`; the
  `PreflightBackgroundRestorer` (own queue) restores it. It also owns the end+5min deadline restore, the device-list
  listener and launch recovery, and wraps every CoreAudio call in `BlockingTimeout`. The main thread never waits on a restore
  except at quit and for user-triggered mute/unmute (both bounded by timeouts).
- Every mute write goes through `setMuted(_:on:reason:logger:)`; every record save/retain/drop is logged with name, UID, reason.
- NO CoreAudio on the main thread. User actions (mute/unmute/toggle/restore-now/quit) run on `QueueAudioWorker` and show a
  `busy` state; stale completions (epoch mismatch) hand the record to the restorer. Quit uses `applicationShouldTerminate`
  -> `.terminateLater` (4 s limit) so the restore finishes before exit. Tests use `InlineAudioWorker` (deterministic) or
  `asyncWorkers: true` with a blocking fake to prove the main thread stays free.
- Last-resort CLI, no state file needed: `"Meet & Grid.app/Contents/MacOS/Meet & Grid" --unmute-all`.
- Emergency path with no UI: `"Meet & Grid.app/Contents/MacOS/Meet & Grid" --restore-mic` (exit 0 = clean, 1 = something deferred).
- Live checks MUST use `JOINER_DATA_DIR=/some/scratch/dir` so they never touch the real meetings/state files.
- Meetings file: writes are atomic, an empty list never replaces a non-empty file except via an explicit delete,
  an unreadable file is copied aside and blocks saving for that session. `meetings.json.bak` keeps the last non-empty version.
- Debug builds log main-thread stalls over 1 s (category "preflight", "WATCHDOG").

## Default input changes during a session (product decision)
- The NEW default is muted automatically and immediately (its own record saved first, with its own original value);
  old devices are released only after the changes settle (`PreflightConfig.settleDelay`, 500 ms) and the new device is resolved.
- The session holds a set of devices. Unmute, session end, quit, deadline and recovery release ALL of them, each to its own
  original; records of absent devices stay (retained) until they reconnect. Reason in the log:
  "default input changed -> auto-mute new device <name>".
- A device with no settable Mute is not muted: chip "Can't mute <device> — mute it inside the meeting app", session continues.
- "Forget" on a pending record asks first ("may stay muted at system level"); the default choice keeps the record.
- Never register CoreAudio listeners or make any CoreAudio call on the main thread (the restorer registers its listener on its queue).
  At launch the remaining main-thread cost is SwiftUI building the main menu (Writing Tools dlopen), which is system code.

## Meeting duration and times
- `durationMinutes` is any whole number 1...720 (`MeetingLimits`); nothing downstream assumes 15-minute steps
  (expansion, reminders, auto-join and the pre-flight end+5min all use real seconds). Old files load without validation
  or clamping; an out-of-range stored value is flagged in the editor, never rewritten silently.
- The editor shows an inline error for invalid input instead of clamping; "Ends at" and the duration stay in sync
  (an end earlier than the start means the next day, up to the 720 limit).
- Grid: blocks have a minimum height (`DayGeometry.minBlockHeight`) and lanes account for it; meetings crossing midnight are
  drawn on both days (bottom of day one, "until HH:MM" from the top of day two). Click-to-create snaps to 5 minutes.

## Dashboard layout and appearance
- Layout: overview (greeting card, Today, Weekly = next 7 days from tomorrow, rolling) and a week tile that expands in place
  (`matchedGeometryEffect`; no animation with Reduce Motion) into `ExpandedCalendar`, which hosts the unchanged `CalendarGridView`.
  Close or Escape collapses. The covered overview is `accessibilityHidden`, so `toolbar.new` / `toolbar.settings` exist exactly once
  in either state. Minimum size 800 x 560 (`.windowResizability(.contentMinSize)` in the real app). `WindowOnScreen` keeps the window
  fully on a screen when it first appears and whenever the calendar expands (pure rule: `WindowFitting`).
- `Joiner/Views/Theme/DesignTokens.swift` is the ONLY place for default colors, fonts (semantic styles only), spacing, radii and
  sizes of the Dashboard and the Appearance settings; those views use no numbers of their own. Grid metrics live there too
  (`GridMetrics` = `DesignTokens.Grid`, 52 pt per hour: the UI tests assert positions with it).
- Users can override ONLY the five `ColorRole`s (accent, greeting card, low/medium/high importance), per theme. Backgrounds, text
  and status colors are fixed by the theme. Text drawn on a user color goes through `ReadableText` (the theme's text if >= 4.5:1,
  else black or white, which always reaches >= 4.58:1); a unit test sweeps 4096 colors.
- The theme reaches views through `.themed(appearance)` (`ThemeRoot` -> `@Environment(\.theme)`) at the roots: Dashboard, Settings,
  popover. Keep it OUTERMOST on the Dashboard so sheets inherit it. Theme mode is applied app-wide with `NSApp.appearance`
  (`AppAppearance`), not `preferredColorScheme`. Floating panels (countdown, pill) are not themed roots and keep system colors.
- Storage: `AppearanceSettings`, key `joiner.appearance` (JSON: mode + only the overridden colors) in the injected defaults. Never
  in meetings.json, never logged (so never in Copy diagnostics; a unit test checks the report).

## UI tests (XCUITest) and `-UITestMode`
- Full requirements, troubleshooting and what the suite does about displays/Spaces: `UITests/README.md` (run from a NON-full-screen
  Terminal on the main display; the window is placed on the primary display and the active Space, and a missing window fails fast
  after 6 s with diagnostics). Run with `./UITests/run-ui-tests.sh [-only-testing:...]` (scheme `JoinerUITests`; the `Joiner` scheme runs only the unit tests).
  Needs macOS developer mode (`sudo DevToolsSecurity -enable`) and Accessibility for `JoinerUITests-Runner.app`.
  The runner is sandboxed and cannot write into the repo, so screenshots are attachments in the result bundle and the script
  exports them to `UITests/Screenshots` (git-ignored).
- The `UITest` build configuration builds the app as `com.stana.Joiner.uitest`. XCUITest terminates any running instance of the
  app's bundle id before launching, so this keeps a developer's Xcode-run instance (`com.stana.Joiner`) safe. The suite also
  refuses to start if a `.uitest` instance is already running. Never kill the app by name; terminate only recorded PIDs.
- `-UITestMode` exists in Debug/UITest builds only. It refuses to start without `JOINER_DATA_DIR` (scratch dir) or with the real
  Application Support/Joiner; replaces CoreAudio/CoreMediaIO with fakes, URL opening with a stub (`opened-links.txt`), notifications
  with a no-op, and the clock with `JOINER_UITEST_NOW`; registers no global shortcut, no signal handlers, no notification delegate.
  The Dashboard is hosted in a floating plain window so it is never hidden behind another app. `AppEnvironment` is the single seam.
- Assert on accessibility identifiers (`editor.*`, `toolbar.*`, `grid.column.<yyyy-MM-dd>`, `occurrence.block`, `greeting.*`,
  `today.row`, `weekly.row`, `weekly.day.<yyyy-MM-dd>`, `calendar.tile|expanded|close`, `settings.appearance.*`, `status.chip`) and
  values (chips "selected"/"not selected"; blocks "HH:mm–HH:mm"; rows "HH:mm–HH:mm, <importance> importance, ..."; date pickers
  "yyyy-MM-dd HH:mm" / "HH:mm").
- The grid sits behind the week tile: call `openCalendar()` after every `launch`/`relaunch` before touching the grid (it waits until
  the expansion has settled). Appearance tests read drawn pixels (`color(at:in:)`, tolerance 0.12 for the display's color profile)
  at points outside the centered Settings window. Debug-only launch environment: `JOINER_UITEST_APPEARANCE` (the stored JSON, seeded
  with `-UITestResetSettings`) and `JOINER_UITEST_WINDOW_SIZE` ("800x560"); both are covered by the `JOINER_UITEST_` release marker.
- NSDatePicker facts: XCUITest cannot read its value or see its segments, hence the accessibility values. Set a time by clicking the
  HOUR segment (right edge minus 51 pt), typing the hour, Tab, typing the minute. Never click the date segments (an open calendar
  popup blocks later clicks). `isHittable` does not mean "inside the scroll viewport": compare frames with the scroll view's frame.
