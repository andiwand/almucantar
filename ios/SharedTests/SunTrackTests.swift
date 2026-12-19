import Almucantar
import XCTest

@testable import AlmucantarShared

final class SunTrackTests: XCTestCase {
    private let sun = Horizontal(azimuthDeg: 180, altitudeDeg: 30)
    private var track: SunTrack?
    private var time = 100.0

    private func at(_ azimuth: Double, radius: Double = 1) -> SunCandidate {
        SunCandidate(direction: Horizontal(azimuthDeg: azimuth, altitudeDeg: 30), radiusDeg: radius)
    }

    /// One frame of a camera with 30 frames per second.
    @discardableResult
    private func frame(_ candidates: SunCandidate..., seconds: Double = 1 / 30.0) -> SunTrack? {
        time += seconds
        track = SunTrack.next(track, candidates: candidates, sun: sun, maxSeparationDeg: 10, timeS: time)
        return track
    }

    private func start(_ candidate: SunCandidate) {
        for _ in 0..<15 { frame(candidate) }
    }

    func testARegionShowsOnlyAfterAMoment() {
        XCTAssertEqual(frame(at(184))?.shown, false)
        start(at(184))
        XCTAssertEqual(track?.shown, true)
    }

    func testTheTrackStaysWhileTheRegionFlickers() {
        start(at(184))
        for i in 0..<60 {
            let shown = i % 3 == 0 ? frame(at(184)) : frame()
            XCTAssertEqual(shown?.shown, true)
        }
        XCTAssertNotNil(frame(seconds: 0.5))
        XCTAssertNil(frame(seconds: 0.5))
    }

    func testTheTrackDoesNotJumpToAReflectionNearerToTheCalculatedSun() throws {
        start(at(186))
        for _ in 0..<30 { frame(at(186), at(181)) }
        for _ in 0..<5 { frame(at(181)) }
        XCTAssertEqual(try XCTUnwrap(track).direction.azimuthDeg, 186, accuracy: 1e-6)
    }

    func testNoiseOfThePlaceAndTheSizeIsSmoothed() throws {
        start(at(184))
        var last = try XCTUnwrap(track)
        for i in 0..<60 {
            let sign = i % 2 == 0 ? 1.0 : -1.0
            let next = try XCTUnwrap(frame(at(184 + sign, radius: 2 + sign)))
            XCTAssertLessThan(Geo.angleBetweenDeg(last.direction, next.direction), 0.5)
            last = next
        }
        XCTAssertEqual(last.direction.azimuthDeg, 184, accuracy: 0.3)
    }

    func testAlignedDoesNotFlapAtTheLimit() {
        // 30° high, an azimuth difference d is an angle of about 0.87 d.
        start(at(180.5))
        XCTAssertEqual(track?.aligned, true)
        for _ in 0..<30 { frame(at(181.4)) }  // 1.2°
        XCTAssertEqual(track?.aligned, true)
        for _ in 0..<30 { frame(at(182)) }  // 1.7°
        XCTAssertEqual(track?.aligned, false)
        for _ in 0..<30 { frame(at(181.4)) }
        XCTAssertEqual(track?.aligned, false)
    }
}
