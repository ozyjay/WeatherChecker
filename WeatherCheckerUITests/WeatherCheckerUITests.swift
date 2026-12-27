import XCTest

@MainActor
final class WeatherCheckerUITests: XCTestCase {
    private let app = XCUIApplication()
    private let remote = XCUIRemote.shared

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchEnvironment["WEATHER_TEST_SUITE"] = "WeatherChecker.Tests." + UUID().uuidString
    }

    private func expectFocus(_ element: XCUIElement, timeout: TimeInterval = 6) {
        let focused = NSPredicate(format: "hasFocus == true")
        let expectation = XCTNSPredicateExpectation(predicate: focused, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testRemoteAndWarnings() {
        app.launchArguments = ["-townID", "qld-brisbane"]
        app.launch()
        expectFocus(app.buttons["location"])
        XCTAssertTrue(app.staticTexts["warnings"].label.contains("Severe thunderstorm"))
        capture("Glance")
        remote.press(.right)
        expectFocus(app.buttons["ambient"])
        remote.press(.select)
        expectFocus(app.buttons["resume"])
        XCTAssertTrue(app.staticTexts["warnings"].label.contains("Severe thunderstorm"))
        capture("Ambient")
        remote.press(.left)
        expectFocus(app.buttons["location"])
        remote.press(.select)
        XCTAssertTrue(app.buttons["sa-adelaide"].waitForExistence(timeout: 5))
        capture("Picker")
        remote.press(.menu)
        expectFocus(app.buttons["location"])
    }

    func testSelectionSurvivesRelaunch() {
        app.launch()
        expectFocus(app.buttons["location"])
        remote.press(.select)
        XCTAssertTrue(app.buttons["sa-adelaide"].waitForExistence(timeout: 5))
        if !app.buttons["sa-adelaide"].hasFocus { remote.press(.down) }
        expectFocus(app.buttons["sa-adelaide"])
        remote.press(.select)
        expectFocus(app.buttons["location"])
        XCTAssertEqual(app.staticTexts["town"].label, "Adelaide, SA")
        app.terminate()
        app.launch()
        expectFocus(app.buttons["location"])
        XCTAssertEqual(app.staticTexts["town"].label, "Adelaide, SA")
    }

    func testOutageAndRecovery() {
        app.launchArguments = ["-fast", "-outage", "-townID", "qld-brisbane"]
        app.launch()
        let banner = app.staticTexts["warnings"]
        XCTAssertTrue(banner.waitForExistence(timeout: 6))
        let stale = NSPredicate(format: "label CONTAINS 'Last known'")
        let recovered = NSPredicate(format: "label == 'Severe thunderstorm warning'")
        for condition in [stale, recovered] {
            let wait = XCTNSPredicateExpectation(predicate: condition, object: banner)
            XCTAssertEqual(XCTWaiter.wait(for: [wait], timeout: 14), .completed)
            XCTAssertTrue(banner.label.contains("Severe thunderstorm"))
        }
    }

    func testIdleAndSelect() {
        app.launchArguments = ["-fast"]
        app.launch()
        expectFocus(app.buttons["resume"], timeout: 12)
        remote.press(.select)
        expectFocus(app.buttons["location"])
    }

    func testJurisdictions() {
        let cases = [
            ("qld-brisbane", "Brisbane, QLD", "Severe thunderstorm warning"),
            ("nsw-sydney", "Sydney, NSW", "No active warnings"),
            ("act-canberra", "Canberra, ACT", "No active warnings"),
            ("vic-melbourne", "Melbourne, VIC", "Warnings unavailable"),
            ("nt-darwin", "Darwin, NT", "Flood watch"),
            ("sa-adelaide", "Adelaide, SA", "No active warnings"),
            ("tas-hobart", "Hobart, TAS", "No active warnings"),
            ("wa-perth", "Perth, WA", "No active warnings")
        ]
        for (id, label, warnings) in cases {
            app.launchArguments = ["-townID", id]
            app.launch()
            expectFocus(app.buttons["location"])
            XCTAssertEqual(app.staticTexts["town"].label, label)
            XCTAssertEqual(app.staticTexts["warnings"].label, warnings)
            capture(id)
        }
    }

    func testColdStartOffline() {
        app.launchArguments = ["-offline", "-townID", "wa-perth"]
        app.launch()
        expectFocus(app.buttons["location"])
        XCTAssertTrue(app.staticTexts["Observation unavailable"].exists)
        XCTAssertTrue(app.staticTexts["Forecast unavailable"].exists)
        XCTAssertEqual(app.staticTexts["warnings"].label, "Warnings unavailable")
        capture("Offline")
    }

    func testCairnsReconnectsAfterReturningToForeground() {
        app.launchArguments = ["-townID", "qld-cairns", "-simulateReconnect"]
        app.launch()
        expectFocus(app.buttons["location"])
        remote.press(.right)
        expectFocus(app.buttons["ambient"])
        remote.press(.right)
        expectFocus(app.buttons["fetch-bom"])
        remote.press(.select)
        let waiting = app.staticTexts["Sample data · Waiting for network"]
        XCTAssertTrue(waiting.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Observation unavailable"].exists)
        remote.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(waiting.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["Cairns Aero station"].waitForExistence(timeout: 9))
        XCTAssertTrue(app.staticTexts["Possible shower."].exists)
        XCTAssertEqual(app.staticTexts["warnings"].label, "Warnings unavailable")
        XCTAssertEqual(app.buttons["fetch-bom"].label, "Pause BOM updates")
        if app.buttons["location"].hasFocus { remote.press(.right) }
        if app.buttons["ambient"].hasFocus { remote.press(.right) }
        expectFocus(app.buttons["fetch-bom"])
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["Sample data · Paused"].waitForExistence(timeout: 4))
        remote.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(app.staticTexts["Sample data · Paused"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.buttons["fetch-bom"].label, "Start BOM updates")
    }

    func testCairnsRetriesFailedObservationAutomatically() {
        app.launchArguments = ["-townID", "qld-cairns", "-simulateReconnect", "-simulateRetry"]
        app.launch()
        expectFocus(app.buttons["location"])
        remote.press(.right)
        expectFocus(app.buttons["ambient"])
        remote.press(.right)
        expectFocus(app.buttons["fetch-bom"])
        remote.press(.select)
        let ready = app.staticTexts["Sample data"]
        let retry = app.staticTexts["Sample data · Will retry automatically"]
        let stale = app.staticTexts["Stale"]
        XCTAssertTrue(ready.waitForExistence(timeout: 9))
        XCTAssertTrue(retry.waitForExistence(timeout: 9))
        XCTAssertTrue(stale.exists)
        XCTAssertTrue(app.staticTexts["Cairns Aero station"].exists)
        XCTAssertTrue(app.staticTexts["Possible shower."].exists)
        XCTAssertTrue(ready.waitForExistence(timeout: 9))
        XCTAssertFalse(stale.exists)
        XCTAssertEqual(app.staticTexts["warnings"].label, "Warnings unavailable")
    }

    func testCairnsLiveBOMSmokeCheck() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WEATHERCHECKER_LIVE_BOM"] == "1",
                          "Live BOM checks require an explicit opt-in.")
        app.launchArguments = ["-townID", "qld-cairns"]
        app.launch()
        defer { app.terminate() }
        expectFocus(app.buttons["location"])
        remote.press(.right)
        expectFocus(app.buttons["ambient"])
        remote.press(.right)
        expectFocus(app.buttons["fetch-bom"])
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["Cairns Aero station"].waitForExistence(timeout: 22))
        XCTAssertTrue(app.staticTexts["Bureau of Meteorology"].exists)
        XCTAssertFalse(app.staticTexts["Forecast unavailable"].exists)
        XCTAssertEqual(app.staticTexts["warnings"].label, "Warnings unavailable")
    }

    func testQueenslandDiscoveryAndAutomaticStartup() {
        app.launchArguments = ["-simulateReconnect"]
        app.launch()
        expectFocus(app.buttons["location"])
        XCTAssertEqual(app.staticTexts["town"].label, "Brisbane, QLD")
        remote.press(.right)
        expectFocus(app.buttons["ambient"])
        remote.press(.right)
        expectFocus(app.buttons["fetch-bom"])
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["Sample data · Waiting for network"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["City Gardens station"].waitForExistence(timeout: 9))
        remote.press(.left)
        expectFocus(app.buttons["ambient"])
        remote.press(.left)
        expectFocus(app.buttons["location"])
        remote.press(.select)
        let discovered = app.buttons["QLD_PT999"]
        XCTAssertTrue(discovered.waitForExistence(timeout: 5))
        if !discovered.hasFocus { remote.press(.down) }
        expectFocus(discovered)
        remote.press(.select)
        expectFocus(app.buttons["location"])
        XCTAssertEqual(app.staticTexts["town"].label, "Abbot Bay, QLD")
        XCTAssertTrue(app.staticTexts["Abbot Bay Airport station"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Abbot Bay Airport station"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["town"].label, "Abbot Bay, QLD")
        XCTAssertEqual(app.buttons["fetch-bom"].label, "Pause BOM updates")
        remote.press(.right)
        expectFocus(app.buttons["ambient"])
        remote.press(.right)
        expectFocus(app.buttons["fetch-bom"])
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["Sample data · Paused"].waitForExistence(timeout: 4))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Sample data · Paused"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["town"].label, "Abbot Bay, QLD")
        XCTAssertEqual(app.buttons["fetch-bom"].label, "Start BOM updates")
    }

    func testCairnsPilot() {
        app.launchArguments = ["-townID", "qld-cairns"]
        app.launch()
        expectFocus(app.buttons["location"])
        XCTAssertEqual(app.staticTexts["town"].label, "Cairns, QLD")
        XCTAssertTrue(app.staticTexts["Cairns Aero station"].exists)
        XCTAssertTrue(app.staticTexts["Possible shower."].exists)
        XCTAssertEqual(app.staticTexts["warnings"].label, "Warnings unavailable")
        remote.press(.right)
        expectFocus(app.buttons["ambient"])
        remote.press(.select)
        expectFocus(app.buttons["resume"])
        XCTAssertTrue(app.staticTexts["Cairns Aero station"].exists)
        XCTAssertEqual(app.staticTexts["warnings"].label, "Warnings unavailable")
    }
}
