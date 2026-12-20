import XCTest

@testable import SternstundeApp

/// The thing in the ring stays calm (`design/2026-12-20-implementation.md`, section 8).
final class RingHoldTests: XCTestCase {
    private var hold = RingHold()
    private var time = 100.0
    private let (a, b, c) = (Target.star(1), Target.star(2), Target.star(3))

    override func setUp() { (hold, time) = (RingHold(), 100) }

    /// Runs the frames of this time, 20 per second, the first one at once.
    @discardableResult
    private func run(
        _ seconds: Double, _ picked: Target?, open: Bool = false, otherTime: Bool = false, dragging: Bool = false
    ) -> Target? {
        for _ in 0..<max(1, Int((seconds * 20).rounded())) {
            hold.update(timeS: time, picked: picked, open: open, otherTime: otherTime, dragging: dragging)
            time += 0.05
        }
        return hold.shown
    }

    func testTheFirstNameComesAtOnce() {
        XCTAssertNil(run(1, nil))
        XCTAssertEqual(run(0, a), a)
    }

    func testAnotherThingNeedsAQuarterOfASecond() {
        run(1, a)
        XCTAssertEqual(run(0.2, b), a)
        XCTAssertEqual(run(0.1, a), a)
        XCTAssertEqual(run(0.2, b), a, "the time starts again")
        XCTAssertEqual(run(0.2, c), a, "each other thing has its own time")
        XCTAssertEqual(run(0.15, c), c)
    }

    func testTheNameGoesAwayWhenTheRingIsEmptyForSomeTime() {
        run(1, a)
        XCTAssertEqual(run(0.5, nil), a)
        XCTAssertEqual(run(0.1, a), a)
        XCTAssertEqual(run(0.55, nil), a)
        XCTAssertNil(run(0.15, nil))
    }

    func testTheOpenDockStaysWithItsThing() {
        run(1, a)
        XCTAssertEqual(run(2, b, open: true), a)
        XCTAssertEqual(hold.followed, a)
        XCTAssertEqual(run(2, nil, open: true), a)
        // Closed at the time now, the ring is free again.
        XCTAssertEqual(run(0.2, b), a)
        XCTAssertEqual(run(0.15, b), b)
        XCTAssertNil(hold.followed)
    }

    func testAnotherTimeStaysWithItsThing() {
        run(1, a)
        run(0.5, b, dragging: true)
        XCTAssertEqual(run(0.5, b, otherTime: true, dragging: true), a)
        XCTAssertEqual(run(5, b, otherTime: true), a)
        // "Now" ends it.
        XCTAssertEqual(run(0.35, b), b)
    }

    func testTheDockThatOpensWithoutAThingFollowsNone() {
        run(1, nil, open: true)
        XCTAssertEqual(run(0, a, open: true), a)
        XCTAssertNil(hold.followed)
        XCTAssertEqual(run(0.35, b, open: true), b)
        // The first change of the time takes the thing of that moment.
        run(0.1, c, open: true, dragging: true)
        XCTAssertEqual(run(3, c, open: true, otherTime: true), b)
    }

    func testTheCrossMakesTheRingFreeUntilTheNextChangeOfTheTime() {
        run(1, a)
        run(2, b, open: true, otherTime: true)
        XCTAssertEqual(hold.shown, a)
        hold.letGo(picked: b)
        XCTAssertEqual(hold.shown, b)
        XCTAssertEqual(run(1, c, open: true, otherTime: true), c)
        XCTAssertNil(hold.followed)
        run(0.1, c, open: true, otherTime: true, dragging: true)
        XCTAssertEqual(hold.followed, c)
        hold.letGo(picked: nil)
        XCTAssertNil(hold.shown)
    }

    func testTheRingTakesNoNewThingDuringADragAndShortlyAfterIt() {
        run(1, nil)
        XCTAssertNil(run(2, a, otherTime: true, dragging: true))
        XCTAssertNil(run(0.7, a, otherTime: true))
        XCTAssertEqual(run(0.2, a, otherTime: true), a)
        // Also for another thing in place of the one in the ring.
        hold.letGo(picked: a)
        run(0.1, a, dragging: true)
        XCTAssertEqual(run(0.7, b), a)
        XCTAssertEqual(run(0.5, b), b)
    }
}
