import Almucantar
import XCTest

@testable import SternstundeApp

final class AlignTests: XCTestCase {
    private func h(_ az: Double, _ alt: Double) -> Horizontal { Horizontal(azimuthDeg: az, altitudeDeg: alt) }
    private lazy var moon = Align.Candidate(target: .moon, direction: h(120, 30), mag: -12)
    private lazy var vega = Align.Candidate(target: .star(1), direction: h(150, 31), mag: 0)
    private lazy var faint = Align.Candidate(target: .star(2), direction: h(100, 30), mag: 2.4)
    private lazy var tooFaint = Align.Candidate(target: .star(3), direction: h(101, 30), mag: 3)
    private lazy var high = Align.Candidate(target: .star(4), direction: h(101, 60), mag: -1)

    func testTheMoonWinsAlthoughAStarIsDrawnAtTheTap() {
        // The heading is 20° wrong: the tap on the moon has the azimuth 100°, where a star is drawn.
        let pick = Align.pick(tap: h(100, 30.2), headingSigmaDeg: 20, candidates: [moon, faint, tooFaint], selected: nil)
        XCTAssertEqual(pick, .found(.moon, moon.direction))
    }

    func testTheAltitudeDecidesAndAFaintStarIsNotACandidate() {
        let pick = Align.pick(tap: h(101, 60.5), headingSigmaDeg: 20, candidates: [moon, high, tooFaint], selected: nil)
        XCTAssertEqual(pick, .found(.star(4), high.direction))
        XCTAssertEqual(Align.pick(tap: h(101, 45), headingSigmaDeg: 20, candidates: [moon, high, tooFaint], selected: nil), .notFound)
    }

    func testTheNearestAzimuthWinsBetweenTwoObjectsAtTheSameAltitude() {
        let pick = Align.pick(tap: h(147, 31), headingSigmaDeg: 20, candidates: [moon, vega], selected: nil)
        XCTAssertEqual(pick, .found(.star(1), vega.direction))
    }

    func testAGoodHeadingLimitsTheSearch() {
        // ±2° allows 15° (three times the smallest error of 5°): the moon at 30° is too far.
        XCTAssertEqual(Align.pick(tap: h(90, 30), headingSigmaDeg: 2, candidates: [moon], selected: nil), .notFound)
    }

    func testTheSelectedObjectComesFirstAndElseTheSearchRuns() {
        XCTAssertEqual(
            Align.pick(tap: h(150, 30.5), headingSigmaDeg: 20, candidates: [moon, vega], selected: moon), .found(.moon, moon.direction))
        let sun = Align.Candidate(target: .sun, direction: h(200, -10), mag: 0)
        XCTAssertEqual(Align.pick(tap: h(118, 30), headingSigmaDeg: 20, candidates: [moon], selected: sun), .found(.moon, moon.direction))
        XCTAssertEqual(
            Align.pick(tap: h(118, 50), headingSigmaDeg: 20, candidates: [moon], selected: sun), .selectedElsewhere(.sun, altitudeDeg: -10))
    }

    func testTheAzimuthDifferenceGoesAcrossNorth() {
        XCTAssertEqual(Align.azimuthDifference(350, 10), -20, accuracy: 1e-12)
        XCTAssertEqual(Align.azimuthDifference(10, 350), 20, accuracy: 1e-12)
        XCTAssertEqual(Align.azimuthDifference(-10, 10), -20, accuracy: 1e-12)
    }
}
