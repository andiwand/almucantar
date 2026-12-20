import XCTest

/// Takes the store screenshots. Each screen is a new launch of the app in its demo mode
/// (`-SonnseiteScreenshot <screen>`, see Sonnseite/ScreenshotMode.swift and screenshots/README.md).
final class ScreenshotTests: XCTestCase {
    private static let screens = ["01-path", "02-date", "03-align", "04-moon"]

    override func setUpWithError() throws {
        continueAfterFailure = false
        // The default limit of 10 minutes is too short for four launches on a slow runner.
        executionTimeAllowance = 1800
    }

    @MainActor
    func testTakesTheStoreScreenshots() throws {
        // The scenes are for a device in portrait, also on an iPad that starts in landscape.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        Snapshots.prepare(app)
        // The scenes are in the time zone of Vienna, also on a runner in UTC.
        app.launchEnvironment["TZ"] = "Europe/Vienna"
        let arguments = app.launchArguments
        for screen in Self.screens {
            // The alignment is its own demo: the sun in the ring and a hold that stops halfway.
            let lineUp = screen == "03-align"
            app.launchArguments = arguments + (lineUp ? ["-LineUpDemo", "hold"] : ["-SonnseiteScreenshot", screen])
            app.launch()
            let ready = lineUp ? "lineup-message" : "sonnseite-screenshot-ready"
            XCTAssertTrue(
                app.descendants(matching: .any)[ready].waitForExistence(timeout: 120), "\(screen) did not get ready")
            if lineUp {
                let hold = app.descendants(matching: .any)["lineup-message"]
                let holding = expectation(for: NSPredicate(format: "label BEGINSWITH 'Hold still'"), evaluatedWith: hold)
                wait(for: [holding], timeout: 30)
                // The ring fills to its stop in less than a second.
                Thread.sleep(forTimeInterval: 1.5)
            }
            Snapshots.take(screen)
            app.terminate()
        }
    }
}
