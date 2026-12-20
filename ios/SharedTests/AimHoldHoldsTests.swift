import Almucantar
import XCTest

@testable import AlmucantarShared

/// The same holds as in the tests of Android and the web. `scripts/aimhold.py` writes the file.
final class AimHoldHoldsTests: XCTestCase {
    func testTheHoldsAreTheSameOnEachPlatform() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "holds", withExtension: "json"))
        let file = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        for hold in try XCTUnwrap(file["holds"] as? [[String: Any]]) { try check(hold) }
    }

    private func check(_ hold: [String: Any]) throws {
        let name = try XCTUnwrap(hold["name"] as? String)
        let frames = try XCTUnwrap(hold["frames"] as? [[Any]])
        let progress = Dictionary(
            uniqueKeysWithValues: try XCTUnwrap(hold["progress"] as? [[Double]]).map { (Int($0[0]), $0[1]) })
        var aim = AimHold()
        var states: [String] = []
        for (i, f) in frames.enumerated() {
            let n = f.map { $0 as? Double }
            let center = Horizontal(azimuthDeg: n[3]!, altitudeDeg: n[4]!)
            let detected = n[5].map { Horizontal(azimuthDeg: $0, altitudeDeg: n[6]!) }
            let observation = AimHold.Observation(
                measured: detected ?? center, center: center, trueAzimuthDeg: n[1]!, trueAltitudeDeg: n[2], detected: detected != nil)
            aim.step(timeS: n[0]!, observation: f[7] as? Bool == true ? observation : nil)
            let state = "\(aim.state)"
            if states.last?.hasSuffix(" " + state) != true { states.append("\(i) \(state)") }
            if let wanted = progress[i] { XCTAssertEqual(aim.progress, wanted, accuracy: 1e-3, "\(name), progress at \(i)") }
        }
        XCTAssertEqual(states, try XCTUnwrap(hold["states"] as? [[Any]]).map { "\($0[0]) \($0[1])" }, name)
        guard let result = hold["result"] as? [String: Double] else { return XCTAssertNil(aim.result, name) }
        let found = try XCTUnwrap(aim.result, name)
        XCTAssertEqual(AimHold.wrap180(found.offsetDeg - result["offsetDeg"]!), 0, accuracy: 1e-3, name)
        XCTAssertEqual(found.errorDeg, result["errorDeg"]!, accuracy: 1e-3, name)
        XCTAssertEqual(found.varianceDeg2, result["varianceDeg2"]!, accuracy: 1e-3, name)
    }
}
