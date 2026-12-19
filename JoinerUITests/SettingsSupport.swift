import XCTest

/// Helpers for the Settings and welcome tests.
extension JoinerUITestCase {
    var settingsWindow: XCUIElement { app.windows["settings.window"] }
    var welcomeWindow: XCUIElement { app.windows["welcome.window"] }

    /// Opens Settings with the visible gear button of the Dashboard toolbar.
    @discardableResult
    func openSettings(file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        app.buttons["toolbar.settings"].click()
        XCTAssertTrue(settingsWindow.waitForExistence(timeout: 10), "Settings did not open", file: file, line: line)
        return settingsWindow
    }

    func closeSettings() {
        settingsWindow.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(waitForDisappearance(settingsWindow), "Settings did not close")
    }

    func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Lines of a file the app's test doubles write into the scratch directory (empty when it does not exist).
    func recorded(_ name: String) -> [String] {
        let text = (try? String(contentsOf: dataDir.appendingPathComponent(name), encoding: .utf8)) ?? ""
        return text.split(separator: "\n").map(String.init)
    }

    func recordedText(_ name: String) -> String? { try? String(contentsOf: dataDir.appendingPathComponent(name), encoding: .utf8) }

    /// A screenshot of one window (the first window is not necessarily the one being looked at).
    func shot(_ name: String, of window: XCUIElement) {
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func value(_ id: String) -> String {
        let v = el(id).value
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    /// The text of a plain `Text`: macOS reports it as the element's value (the label can be empty).
    func label(_ id: String) -> String {
        let e = el(id)
        if let s = e.value as? String, !s.isEmpty { return s }
        return e.label
    }

    /// A switch or checkbox: macOS reports it as "1" / "0" (a custom accessibility value is ignored).
    func isOn(_ id: String) -> Bool {
        switch el(id).value {
        case let s as String: return s == "1" || s == "on"
        case let n as NSNumber: return n.intValue == 1
        default: return false
        }
    }

    /// Chooses an entry of a pop-up menu picker.
    func choose(_ item: String, in pickerID: String, file: StaticString = #filePath, line: UInt = #line) {
        let picker = el(pickerID)
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "\(pickerID) not found", file: file, line: line)
        picker.click()
        let entry = app.menuItems[item]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "menu item '\(item)' not found in \(pickerID)", file: file, line: line)
        entry.click()
    }

    func waitUntil(_ timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end { if condition() { return true }; RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        return condition()
    }
}
