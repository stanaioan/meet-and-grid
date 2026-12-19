import XCTest

/// The suite's own safety net: when the Dashboard window cannot be found, the run must fail FAST and explain itself.
final class DiagnosticsUITests: JoinerUITestCase {
    func testAMissingDashboardWindowFailsFastWithDiagnostics() {
        continueAfterFailure = true
        let started = Date()
        // The app is launched with -UITestNoWindow (it creates no window), which is the "window not found" situation.
        // The failure recorded by the launch helper is EXPECTED here; the test proves it is reported quickly and
        // that the diagnostics are collected.
        XCTExpectFailure("The Dashboard window is deliberately missing") {
            launch(extraArguments: ["-UITestNoWindow"])
        }
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertLessThan(elapsed, JoinerUITestCase.windowTimeout + 15, "fail-fast took \(elapsed) s")

        let report = diagnosticsReport()
        XCTAssertTrue(report.contains("app.windows.count=0"), report)
        XCTAssertTrue(report.contains("NSScreen.screens="), "no screen information")
        XCTAssertTrue(report.contains("window creation skipped (-UITestNoWindow)"), "the app's own log was not included:\n\(report)")
        XCTAssertGreaterThanOrEqual(XCUIScreen.screens.count, 1)
        attachText("diagnostics-sample", report)
    }

    func testTheAppReportsWhereItPlacedTheWindow() throws {
        launch()
        let log = (try? String(contentsOf: dataDir.appendingPathComponent("uitest.log"), encoding: .utf8)) ?? ""
        XCTAssertTrue(log.contains("window shown:"), log)
        XCTAssertTrue(log.contains("onActiveSpace=true"), "the window is not on the active Space:\n\(log)")
        XCTAssertTrue(log.contains("visible=true"), log)
        // On the primary display: the window's frame is inside screens[0].
        let primary = NSScreen.screens.first!.frame
        let window = app.windows["dashboard.window"].frame
        let cocoaFrame = CGRect(x: window.minX, y: window.minY, width: window.width, height: window.height)
        XCTAssertTrue(primary.insetBy(dx: -2, dy: -2).intersects(cocoaFrame), "window \(window) is not on the primary display \(primary)")
    }
}
