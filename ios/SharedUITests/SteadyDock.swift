import XCTest

/// Measures that the controls over the sky stay where they are (`design/2026-12-20-implementation.md`, section 8).
@MainActor
struct SteadyDock {
    let app: XCUIApplication
    /// The identifiers of the parts that must not move.
    let parts: [String]

    /// Starts the app at a stored place in Vienna, without the terrain, with the sky that a drag moves.
    static func start(_ app: XCUIApplication, arguments: [String] = []) {
        let place = #"{"latitudeDeg":48.2082,"longitudeDeg":16.3738,"name":"Vienna","timeZone":"Europe/Vienna","manual":true}"#
        let hex = place.utf8.map { String(format: "%02x", $0) }.joined()
        app.launchArguments = ["-place", "<\(hex)>", "-terrainHorizon", "NO", "-redLightOffered", "YES"] + arguments
        app.launch()
    }

    func frames() -> [String: CGRect] {
        // In full points, because the spring of the dock ends with a very small rest.
        Dictionary(
            uniqueKeysWithValues: parts.map {
                let f = app.descendants(matching: .any)[$0].firstMatch.frame
                return ($0, CGRect(x: f.minX.rounded(), y: f.minY.rounded(), width: f.width.rounded(), height: f.height.rounded()))
            })
    }

    /// Runs each step, and compares the frames after it with the ones from before.
    func check(_ name: String, _ steps: [(String, () -> Void)]) {
        // The dock opens with an animation.
        Thread.sleep(forTimeInterval: 1.5)
        let start = frames()
        print("STEADY \(name): \(start)")
        for part in parts { XCTAssertGreaterThan(start[part]!.height, 40, "\(name): \(part) is not there") }
        for (step, run) in steps {
            run()
            XCTAssertEqual(frames(), start, "\(name): after \(step)")
        }
    }

    /// Drags a strip from one part of its width to another one.
    func drag(_ strip: String, _ from: Double, _ to: Double) {
        let element = app.descendants(matching: .any)[strip].firstMatch
        element.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: element.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.4)))
    }

    /// Turns the view, as a drag on the sky does without motion sensors.
    func look(_ dx: Double, _ dy: Double) {
        // Below the buttons, because the open dock with a large text starts a little lower.
        let below = app.buttons["settings"].firstMatch.frame.maxY + 20
        // In landscape, the dock is at the left side.
        let x = app.frame.width * (app.frame.width > app.frame.height ? 0.65 : 0.3)
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: below))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: dx, dy: dy)))
    }

    func attach(_ name: String, to test: XCTestCase) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        test.add(picture)
    }
}
