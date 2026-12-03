import XCTest

/// Takes the store screenshots. Each screen is a new launch of the app in its demo mode
/// (`-AlidadeScreenshot <screen>`, see Alidade/ScreenshotMode.swift and screenshots/README.md).
final class ScreenshotTests: XCTestCase {
    private static let screens = ["01-home", "02-dates", "03-shot", "04-eclipses"]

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
        let arguments = app.launchArguments
        for screen in Self.screens {
            app.launchArguments = arguments + ["-AlidadeScreenshot", screen]
            app.launch()
            XCTAssertTrue(
                app.descendants(matching: .any)["alidade-screenshot-ready"].waitForExistence(timeout: 120),
                "\(screen) did not get ready")
            Snapshots.take(screen)
            app.terminate()
        }
    }
}
