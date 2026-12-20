import XCTest

/// The bar and the dock stay where they are when the phone turns or the time changes.
final class SteadyDockTests: XCTestCase {
    @MainActor
    func testTheBarAndTheDockStay() {
        defer { XCUIDevice.shared.orientation = .portrait }
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            XCUIDevice.shared.orientation = orientation
            let app = XCUIApplication()
            SteadyDock.start(app)
            let dock = SteadyDock(app: app, parts: ["dock", "bar", "Time of day", "settings"])
            XCTAssertTrue(app.descendants(matching: .any)["dock"].firstMatch.waitForExistence(timeout: 30))
            let steps: [(String, () -> Void)] = [
                ("the morning", { dock.drag("Time of day", 0.3, 0.45) }),
                ("the night", { dock.drag("Time of day", 0.45, 0.95) }),
                ("another direction", { dock.look(150, 0) }),
                ("now", { app.buttons["Now"].tap() }),
                // Too high for a time.
                ("the top of the sky", { for _ in 0..<5 { dock.look(0, 160) } }),
            ]
            dock.check("\(name), closed", steps)
            dock.attach("\(name)-closed", to: self)
            app.descendants(matching: .any)["The year"].firstMatch.tap()
            dock.check(
                "\(name), open",
                steps + [
                    ("the summer", { dock.drag("Day of the year", 0.5, 0.9) }), ("the spring", { dock.drag("Day of the year", 0.9, 0.2) }),
                ])
            dock.attach("\(name)-open", to: self)
        }
    }
}
