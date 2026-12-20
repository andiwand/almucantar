import XCTest

/// The dock stays where it is when the phone turns, the time changes, or another thing is in the ring.
final class SteadyDockTests: XCTestCase {
    @MainActor
    func testTheDockStays() {
        defer { XCUIDevice.shared.orientation = .portrait }
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            XCUIDevice.shared.orientation = orientation
            let app = XCUIApplication()
            SteadyDock.start(app)
            let dock = SteadyDock(app: app, parts: ["dock", "Time of the night", "settings"])
            XCTAssertTrue(app.descendants(matching: .any)["dock"].firstMatch.waitForExistence(timeout: 30))
            let time: [(String, () -> Void)] = [
                ("the evening", { dock.drag("Time of the night", 0.1, 0.3) }),
                ("looking around", { dock.look(60, 40) }),
                ("the morning", { dock.drag("Time of the night", 0.3, 0.9) }),
                ("the empty sky", { dock.look(-90, 90) }),
            ]
            dock.check("\(name), closed", time + [("now", { app.buttons["Now"].tap() })])
            dock.attach("\(name)-closed", to: self)
            app.descendants(matching: .any)["More about it, and the date"].firstMatch.tap()
            dock.check("\(name), open without a thing", time)
            for thing in ["Betelgeuse", "Large Magellanic", "M31", "Orion", "Moon"] {
                dock.check(
                    "\(name), open, \(thing)",
                    [
                        (thing, { self.find(thing, app) }),
                        ("the night", { dock.drag("Time of the night", 0.2, 0.8) }),
                        ("the facts", { if app.buttons["about"].firstMatch.isHittable { app.buttons["about"].firstMatch.tap() } }),
                    ])
                dock.attach("\(name)-\(thing)", to: self)
            }
            // The year is at the end of the part that scrolls.
            for _ in 0..<4 { app.scrollViews["details"].firstMatch.swipeUp(velocity: .slow) }
            dock.check("\(name), the year", [("a day", { dock.drag("Day of the year", 0.3, 0.8) }), ("another day", { dock.drag("Day of the year", 0.8, 0.2) })])
            dock.attach("\(name)-year", to: self)
            app.buttons["Let it go"].firstMatch.tap()
            dock.check("\(name), after the cross", time)
        }
    }

    @MainActor
    private func find(_ thing: String, _ app: XCUIApplication) {
        app.buttons["Find"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(thing)
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", thing == "M31" ? "Andromeda Galaxy" : thing)).firstMatch.tap()
        XCTAssertTrue(app.buttons["Let it go"].firstMatch.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.7)
    }
}
