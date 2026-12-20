import XCTest

/// On a phone, the sensors publish the orientation 60 times per second, and each time SwiftUI makes the view of the
/// alignment again. The hold must go on.
final class LineUpLockTests: XCTestCase {
    @MainActor
    func testAHoldLocksWhileTheOrientationChanges() {
        let app = XCUIApplication()
        app.launchArguments = ["-LineUpDemo", "live"]
        app.launchEnvironment["TZ"] = "Europe/Vienna"
        app.launch()
        let message = app.descendants(matching: .any)["lineup-message"]
        XCTAssertTrue(message.waitForExistence(timeout: 30))
        wait(for: [expectation(for: NSPredicate(format: "label BEGINSWITH 'Locked'"), evaluatedWith: message)], timeout: 15)
    }
}
