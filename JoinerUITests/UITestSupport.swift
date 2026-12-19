import XCTest

/// Base class: every test launches the app in `-UITestMode` with its OWN scratch data directory, so nothing
/// the tests do can touch the real meetings, microphone, camera, browser, notifications or Xcode session.
class JoinerUITestCase: XCTestCase {
    var app: XCUIApplication!
    /// Scratch directory handed to the app as JOINER_DATA_DIR.
    var dataDir: URL!
    /// Extra environment for the app (scripts the fakes, e.g. JOINER_UITEST_NOTIFICATIONS); kept for `relaunch`.
    var launchEnvironment: [String: String] = [:]

    private var realFileBefore: (exists: Bool, size: Int, modified: Date?)!
    private var realMeetingsFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Joiner/meetings.json")
    }

    /// The UI-test configuration builds the app as `com.stana.Joiner.uitest`, a different identity from the real
    /// app. XCUITest terminates any running instance of the app's bundle id before launching, so a leftover
    /// instance of THIS id is refused here instead of being terminated (and nothing ever targets the real app).
    static let testAppBundleID = "com.stana.Joiner.uitest"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let leftovers = NSRunningApplication.runningApplications(withBundleIdentifier: Self.testAppBundleID)
        XCTAssertTrue(leftovers.isEmpty, "A \(Self.testAppBundleID) instance is already running (pid \(leftovers.map(\.processIdentifier))). Quit it first; this suite never kills processes by name.")
        dataDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("joiner-uitest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        realFileBefore = Self.fingerprint(realMeetingsFile)
    }

    override func tearDownWithError() throws {
        // Terminates only the process XCUITest started (by its recorded PID); never by name.
        app?.terminate()
        try? FileManager.default.removeItem(at: dataDir)
        // The user's real meetings file must be byte-for-byte as it was.
        let after = Self.fingerprint(realMeetingsFile)
        XCTAssertEqual(after.exists, realFileBefore.exists, "the real meetings file appeared/disappeared during a UI test")
        XCTAssertEqual(after.size, realFileBefore.size, "the real meetings file changed size during a UI test")
        XCTAssertEqual(after.modified, realFileBefore.modified, "the real meetings file was modified during a UI test")
    }

    private static func fingerprint(_ url: URL) -> (exists: Bool, size: Int, modified: Date?) {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs != nil, (attrs?[.size] as? Int) ?? 0, attrs?[.modificationDate] as? Date)
    }

    // MARK: Launching

    /// How long the Dashboard window gets to appear after the app has launched. `app.launch()` already waits for the
    /// app to be running and idle, and the window is created at launch, so anything longer means a real problem
    /// (wrong display or Space, a full-screen app in the way): fail fast and explain, do not wait 20 s.
    static let windowTimeout: TimeInterval = 6

    /// `now` is the app's fixed clock in the Mac's local time ("today" in the grid, and where it scrolls to: one hour
    /// before `now`). `meetings` seed the scratch directory before launch.
    func launch(now: String = "2026-03-10T14:30:00", meetings: [SeedMeeting] = [], extraArguments: [String] = [],
                environment: [String: String] = [:]) {
        launchEnvironment = environment
        if !meetings.isEmpty {
            let json = "[" + meetings.map(\.json).joined(separator: ",") + "]"
            try? json.write(to: dataDir.appendingPathComponent("meetings.json"), atomically: true, encoding: .utf8)
        }
        start(now: now, extraArguments: extraArguments, context: "launch")
    }

    /// Same scratch directory, same settings and the same scripted environment as the launch before it.
    func relaunch(now: String = "2026-03-10T14:30:00", extraArguments: [String] = []) {
        app.terminate()
        start(now: now, extraArguments: extraArguments, context: "relaunch")
    }

    private func start(now: String, extraArguments: [String], context: String) {
        app = XCUIApplication()
        // A fresh launch starts from clean settings (their own defaults suite, never the real preferences); a relaunch keeps
        // what the test saved. The welcome is marked as seen unless the test passes -UITestShowWelcome.
        app.launchArguments = ["-UITestMode"] + (context == "launch" ? ["-UITestResetSettings"] : []) + extraArguments
        app.launchEnvironment["JOINER_DATA_DIR"] = dataDir.path
        for (key, value) in launchEnvironment { app.launchEnvironment[key] = value }
        app.launchEnvironment["JOINER_UITEST_NOW"] = Self.iso(local: now)
        app.launch()
        app.activate()                                    // bring it to the front, on the active Space
        guard app.windows["dashboard.window"].waitForExistence(timeout: Self.windowTimeout) else {
            failFastDashboardMissing(context: context)
            return
        }
    }

    // MARK: Diagnostics when the Dashboard window is not found

    /// Fails right away with everything needed to understand why: window and screen information, a screenshot of
    /// EVERY display (not only the app's window), the app's own placement log and the other windows on screen
    /// (a full-screen app covering the display is the usual suspect).
    func failFastDashboardMissing(context: String) {
        let report = diagnosticsReport()
        attachText("dashboard-missing-diagnostics", report)
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let a = XCTAttachment(screenshot: screen.screenshot())
            a.name = "dashboard-missing-screen-\(index)"
            a.lifetime = .keepAlways
            add(a)
        }
        let summary = report.split(separator: "\n").prefix(14).joined(separator: "\n")
        XCTFail("""
            The Dashboard window did not appear within \(Int(Self.windowTimeout)) s after \(context).
            Run from a NON-full-screen Terminal on the main display (see UITests/README.md). Full diagnostics and a
            screenshot of every display are attached to this test.
            \(summary)
            """)
    }

    func attachText(_ name: String, _ text: String) {
        let a = XCTAttachment(string: text)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func diagnosticsReport() -> String {
        var lines: [String] = []
        let windows = app.windows.allElementsBoundByIndex
        lines.append("app.state=\(app.state.rawValue) (4 = running foreground, 3 = running background)  app.windows.count=\(windows.count)")
        for w in windows { lines.append("  window title='\(w.title)' frame=\(w.frame) hittable=\(w.isHittable)") }
        lines.append("XCUIScreen.screens=\(XCUIScreen.screens.count)  NSScreen.screens=" + NSScreen.screens.enumerated()
            .map { "#\($0.offset) \($0.element.frame)" }.joined(separator: " | ") + "  main=\(String(describing: NSScreen.main?.frame))")

        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.testAppBundleID)
        lines.append("test app instances=\(running.count) " + running.map { "pid \($0.processIdentifier) active=\($0.isActive) hidden=\($0.isHidden)" }.joined(separator: "; "))
        let front = NSWorkspace.shared.frontmostApplication
        lines.append("frontmost app: \(front?.localizedName ?? "?") (\(front?.bundleIdentifier ?? "?"))")

        // Spaces: there is no public API to ask which Space a window is on, but a window that exists and is NOT on
        // screen lives on another Space (or is hidden). Other apps' large windows reveal a full-screen app.
        let info = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        let pids = Set(running.map { Int($0.processIdentifier) })
        let screenSizes = NSScreen.screens.map { $0.frame.size }
        for w in info {
            let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.intValue ?? -1
            let bounds = (w[kCGWindowBounds as String] as? [String: Any]) ?? [:]
            let size = CGSize(width: (bounds["Width"] as? NSNumber)?.doubleValue ?? 0, height: (bounds["Height"] as? NSNumber)?.doubleValue ?? 0)
            let onscreen = (w[kCGWindowIsOnscreen as String] as? Bool) ?? false
            if pids.contains(pid) {
                if size.height < 60 { continue }                       // menu-bar strips, not real windows
                lines.append("  [test app window] onscreen=\(onscreen) layer=\(w[kCGWindowLayer as String] ?? "?") bounds=\(bounds) (onscreen=false means another Space or hidden)")
            } else if onscreen, (w[kCGWindowLayer as String] as? NSNumber)?.intValue == 0, screenSizes.contains(where: { abs($0.width - size.width) < 2 && abs($0.height - size.height) < 40 }) {
                lines.append("  [screen-sized window of another app, possibly full-screen] owner=\(w[kCGWindowOwnerName as String] ?? "?") bounds=\(bounds)")
            }
        }

        if !lines.contains(where: { $0.contains("[test app window]") }) { lines.append("  (the test app has no real window at all, on any Space)") }
        let logURL = dataDir.appendingPathComponent("uitest.log")
        let tail = ((try? String(contentsOf: logURL, encoding: .utf8)) ?? "(no uitest.log: the app may not have started)")
            .split(separator: "\n").suffix(25)
        lines.append("--- last lines of the app's placement log (uitest.log) ---")
        lines.append(contentsOf: tail.map(String.init))
        lines.append("--- accessibility tree (truncated) ---")
        lines.append(String(app.debugDescription.prefix(4000)))
        return lines.joined(separator: "\n")
    }

    /// "2026-03-10T14:30:00" in the Mac's local time zone -> ISO 8601 with offset.
    static func iso(local: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        f.timeZone = .current
        return ISO8601DateFormatter().string(from: f.date(from: local)!)
    }

    struct SeedMeeting {
        let title: String
        let start: String          // local "2026-03-10T10:07:00"
        let minutes: Int
        var importance = "medium"
        var link: String? = nil
        var autoJoin = false

        var json: String {
            let linkField = link.map { #""link":"\#($0)","# } ?? ""
            return """
            {"id":"\(UUID().uuidString)","title":"\(title)","start":"\(JoinerUITestCase.iso(local: start))",
             "durationMinutes":\(minutes),"importance":"\(importance)","autoJoin":\(autoJoin),\(linkField)
             "recurrence":{"none":{}},"skippedDates":[]}
            """
        }
    }

    // MARK: Elements

    func el(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    var editorTitle: XCUIElement { app.textFields["editor.title"] }
    var durationField: XCUIElement { app.textFields["editor.duration.field"] }
    var saveButton: XCUIElement { app.buttons["editor.save"] }
    var durationError: XCUIElement { el("editor.duration.error") }

    func chip(_ minutes: Int) -> XCUIElement { app.buttons["editor.duration.chip.\(minutes)"] }
    func isSelected(_ chip: XCUIElement) -> Bool { (chip.value as? String) == "selected" }

    func column(_ day: String) -> XCUIElement { el("grid.column.\(day)") }
    func blocks(titled title: String, in day: String) -> XCUIElement {
        column(day).descendants(matching: .any).matching(identifier: "occurrence.block")
            .matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    /// The week/day grid sits behind the week tile on the Dashboard: click the tile, then wait until the expansion has settled
    /// (the expanded calendar fills the window and stops moving), so positions read afterwards are final.
    func openCalendar(file: StaticString = #filePath, line: UInt = #line) {
        let tile = el("calendar.tile")
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "no calendar tile on the Dashboard", file: file, line: line)
        tile.click()
        let expanded = el("calendar.expanded")
        XCTAssertTrue(expanded.waitForExistence(timeout: 5), "the calendar did not expand", file: file, line: line)
        XCTAssertTrue(waitForStableFrame(expanded), "the calendar kept moving: \(expanded.frame)", file: file, line: line)
    }

    /// True once the element's frame is the same on two reads 0.2 s apart (an animation has finished).
    func waitForStableFrame(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        var last = element.frame
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            Thread.sleep(forTimeInterval: 0.2)
            let now = element.frame
            if now == last && !now.isEmpty { return true }
            last = now
        }
        return false
    }

    func openNewMeetingEditor() {
        app.buttons["toolbar.new"].click()
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 10), "editor did not open")
    }

    func setText(_ field: XCUIElement, _ text: String) {
        field.click()
        field.typeKey("a", modifierFlags: .command)
        if text.isEmpty { field.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: []) } else { field.typeText(text) }
    }

    func text(_ element: XCUIElement) -> String { (element.value as? String) ?? "" }

    // MARK: Date / time pickers (NSDatePicker)
    //
    // XCUITest cannot read a date picker's value or see its segments, so the editor exposes a readable accessibility
    // value ("2026-03-10 15:03" for Starts, "15:30" for Ends at). Setting a time = click the HOUR segment, type the
    // hour, Tab, type the minute. The hour segment is located from the picker's right edge (a fixed 20 pt stepper
    // plus the two segments): never click the date segments, they open a calendar popup that blocks later clicks.

    func pickerValue(_ id: String) -> String { (el(id).value as? String) ?? "" }

    /// "15:03" from either picker's value.
    func timeText(of id: String) -> String { String(pickerValue(id).suffix(5)) }

    /// Waits until `id`'s value equals `expected`.
    @discardableResult
    func waitForPicker(_ id: String, _ expected: String, timeout: TimeInterval = 4) -> Bool {
        let predicate = NSPredicate(format: "value == %@", expected)
        let waiter = XCTNSPredicateExpectation(predicate: predicate, object: el(id))
        return XCTWaiter().wait(for: [waiter], timeout: timeout) == .completed
    }

    /// Sets the time of day of a picker. With `expectEcho` the picker is expected to show exactly that time afterwards;
    /// pass false for values the app rejects (the end picker then keeps the last valid time and the duration field
    /// shows the error).
    func setTime(of id: String, hour: Int, minute: Int, expectEcho: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        let picker = el(id)
        let width = picker.frame.width
        picker.coordinate(withNormalizedOffset: CGVector(dx: (width - 51) / width, dy: 0.5)).click()
        picker.typeText(String(format: "%02d", hour))
        picker.typeKey(XCUIKeyboardKey.tab.rawValue, modifierFlags: [])
        picker.typeText(String(format: "%02d", minute))
        guard expectEcho else { return }
        let time = String(format: "%02d:%02d", hour, minute)
        let before = pickerValue(id)
        let expected = before.count > 5 ? String(before.dropLast(5)) + time : time    // keep the date part of "Starts"
        XCTAssertTrue(waitForPicker(id, expected), "\(id) shows '\(pickerValue(id))', expected '\(expected)'", file: file, line: line)
    }

    // MARK: Screenshots

    /// Attaches a screenshot of the window to the test result (kept for every run). The UI-test runner is sandboxed and
    /// cannot write into the repository, so `UITests/run-ui-tests.sh` exports these attachments to UITests/Screenshots.
    func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Asserts a block sits `minutes` after midnight inside its day column (the grid is 52 pt per hour).
    func assertBlock(_ block: XCUIElement, in column: XCUIElement, atMinutes minutes: Double, file: StaticString = #filePath, line: UInt = #line) {
        let expected = minutes / 60 * 52
        // Frames may be reported with the origin at the top or at the bottom of the screen: accept either reading.
        let fromTop = block.frame.minY - column.frame.minY
        let fromBottom = column.frame.maxY - block.frame.maxY
        XCTAssertTrue(abs(fromTop - expected) < 3 || abs(fromBottom - expected) < 3,
                      "block at \(fromTop) / \(fromBottom) pt from the top of its column, expected \(expected)", file: file, line: line)
    }

    /// A block whose natural height is shorter than the minimum, at the very end of a day, is drawn minimum-height and
    /// shifted up so it ends exactly at the bottom of the column instead of hanging over the edge (see DayGeometry).
    /// (XCUITest frames on macOS have their origin at the top left, as the exact-position checks above showed.)
    func assertBlockEndsAtBottom(_ block: XCUIElement, of column: XCUIElement, minHeight: CGFloat = 22, file: StaticString = #filePath, line: UInt = #line) {
        let gap = column.frame.maxY - block.frame.maxY
        XCTAssertLessThan(abs(gap), 3, "block ends \(gap) pt from the bottom of its column", file: file, line: line)
        XCTAssertGreaterThanOrEqual(block.frame.height, minHeight - 0.5, "block is shorter than the minimum height", file: file, line: line)
    }
}
