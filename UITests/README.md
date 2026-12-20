# Meet & Grid UI tests (XCUITest)

Automated tests for the meeting editor and the week/day grid. They drive a real app window with synthesized mouse and
keyboard events, so they have environmental requirements that unit tests do not.

```
./UITests/run-ui-tests.sh                                   # whole suite
./UITests/run-ui-tests.sh -only-testing:JoinerUITests/GridUITests    # a subset
```

The script runs the `JoinerUITests` scheme and then exports the screenshots to `UITests/Screenshots/` (git-ignored). The
UI-test runner is sandboxed and cannot write into the repository, so screenshots live as attachments in the result bundle
(`UITests/.last-result.xcresult`) until the script exports them. Running `xcodebuild` directly skips the export.
The fast unit tests are a different scheme: `xcodebuild -scheme Joiner -destination 'platform=macOS' test`.

## Requirements

1. **macOS developer mode** on: `sudo DevToolsSecurity -enable` (one time, admin password).
2. **Accessibility** for `JoinerUITests-Runner.app` (System Settings → Privacy & Security → Accessibility). macOS asks the
   first time; if it is not listed, add it from `.build/agent/Build/Products/UITest/` (where `run-ui-tests.sh` builds it; an Xcode-run build uses `~/Library/Developer/Xcode/DerivedData/Joiner-*/Build/Products/UITest/`).
3. **Run from a Terminal that is NOT in full-screen mode, on the main display.** The tests click at screen coordinates.
   A full-screen Terminal lives in its own Space, and with an external display connected macOS may put the app's window
   on another display or Space than the one you are looking at. This was seen to break the run.
4. Do not use the Mac (mouse/keyboard) while the suite runs, do not move the window, do not switch to another app (seen: the test
   window disappeared from what the tests can see) and do not connect or disconnect a display (seen: the window ended up outside
   every screen, "not hittable").
5. macOS may ask for your password or Touch ID to allow UI automation. Without an answer within about a minute the run ends with
   "Timed out while enabling automation mode".

### What the suite does to cope with displays and Spaces

- The app, in `-UITestMode`, places the Dashboard window on the **primary display** (the one with the menu bar), joins the
  **active Space** (`moveToActiveSpace`, also over a full-screen app via `fullScreenAuxiliary`), floats above other windows,
  and is activated and ordered front at launch. It re-checks half a second later.
- The runner also activates the app after launching it.
- If the window is still not found after **6 s**, the test fails immediately (no 20 s timeout) with diagnostics, attached to
  the failure and summarised in its message:
  - window count, app state, which app is frontmost, the app's instances;
  - every display's frame and a **full-screen screenshot of every display**;
  - the app's own placement log (`uitest.log` in the scratch directory: screens, chosen frame, on-active-Space, visible);
  - the test app's windows with their on-screen flag (`onscreen=false` means another Space or hidden) and any other app's
    screen-sized window (a full-screen app in the way);
  - the accessibility tree (truncated).
- `DiagnosticsUITests` tests that machinery itself (the app can be launched with `-UITestNoWindow` to simulate the failure).

If a run fails with "The Dashboard window did not appear", read the attached `dashboard-missing-diagnostics` first. Typical
causes: the Terminal is full-screen on the display the test app did not use, a Space switch is still animating, or another
instance of `com.stana.Joiner.uitest` is already running.

## Safety rules (built in)

- `-UITestMode` exists in Debug/UITest builds only. It refuses to start without `JOINER_DATA_DIR` (a scratch directory the
  test creates) and refuses the real `~/Library/Application Support/Joiner`.
- CoreAudio/CoreMediaIO are replaced by fakes, URL opening by a stub, notifications by a no-op, the calendars are scripted, the clock is fixed
  (`JOINER_UITEST_NOW`), and no global shortcut, signal handler or notification delegate is registered.
- The `UITest` build configuration builds the app as **`com.stana.Joiner.uitest`**, a different identity from the real app.
  XCUITest terminates any running instance of the app's bundle id before launching, so a developer's Xcode-run
  `com.stana.Joiner` instance is never touched. The suite refuses to start if a `.uitest` instance is already running.
- Every test checks that the real `meetings.json` is byte-for-byte unchanged afterwards.
- Never kill the app by name (`pkill "Meet & Grid"` also matches your Xcode-run instance); terminate only recorded PIDs.

## How the tests read and set things

- Identifiers: `editor.*`, `toolbar.*`, `grid.column.<yyyy-MM-dd>`, `grid.header.<yyyy-MM-dd>`, `occurrence.block`.
  Values: duration chips report `selected` / `not selected`; blocks report `HH:mm–HH:mm`; the date pickers report
  `yyyy-MM-dd HH:mm` ("Starts") and `HH:mm` ("Ends at").
- XCUITest cannot read an `NSDatePicker`'s value or see its segments. A time is set by clicking the **hour** segment
  (picker width minus 51 pt), typing the hour, Tab, typing the minute. Never click the date segments: they open a calendar
  popup that blocks later clicks.
- `isHittable` does not mean "inside the scroll viewport" (off-screen blocks keep their frames): compare frames with the
  scroll view's frame instead.

## Dashboard and appearance tests

- The week/day grid is behind the week tile: `openCalendar()` clicks `calendar.tile` and waits until the expanded calendar has
  stopped moving. Grid and calendar-import tests call it after every launch and relaunch.
- `AppearanceUITests` check what is drawn: `color(at:in:)` reads one pixel of the Dashboard's screenshot. The display's color
  profile shifts saturated colors a little, so comparisons allow 0.12 per channel. The sampled points are outside the centered
  Settings window; on a display narrower than about 1100 points the check says so instead of passing.
- `DashboardScreenshotUITests` start in a given theme with given colors through `JOINER_UITEST_APPEARANCE` (the same JSON
  Settings > Appearance stores), and `JOINER_UITEST_WINDOW_SIZE` ("800x560") opens the Dashboard at a given content size.

## Known limits

- The time-setting helper assumes a 24-hour clock and this layout of the picker; a 12-hour locale needs an AM/PM step.
- `AppNameUITests` opens the menu bar popover once to check the app's name; it is skipped if the menu bar hides the item. The rest of
  the popover is not automated, and neither are real notifications, the real microphone and camera, global shortcuts,
  resizing the window by dragging (synthetic drags do not resize it), the system color panel, Reduce Motion.
