import Almucantar
import Foundation

/// The alignment: finds the object that the user tapped in the camera image. The same rules as
/// `android/sternstunde/.../Align.kt` and `web/sternstunde/app/src/align.ts`.
enum Align {
    /// The alignment takes only objects to this magnitude, because the user must see them.
    static let maxMag = 2.5
    /// The error of the altitude of a tap, in degrees: the tap, the tilt of the phone, and the
    /// refraction. The motion sensors give the tilt well, so this error is small.
    static let altSigmaDeg = 1.5
    /// The smallest and the largest error of the heading for the search, in degrees.
    static let azSigmaMinDeg = 5.0
    static let azSigmaMaxDeg = 90.0
    /// A tapped object must be in this number of errors of the tap.
    static let gate = 3.0
    /// The weight of the magnitude in the score. It is small, so a brighter object wins only a near
    /// tie: from a star of magnitude 2.5 to the moon, it is about one error of the tap.
    static let magWeight = 0.3

    /// An object for the alignment, with its true direction and its magnitude.
    struct Candidate {
        let target: Target
        let direction: Horizontal
        let mag: Double
    }

    /// The result of the search: the object, or the reason that there is none.
    enum Pick: Equatable {
        case found(Target, Horizontal)
        /// The selected object is not at the altitude of the tap.
        case selectedElsewhere(Target, altitudeDeg: Double)
        case notFound
    }

    /// Finds the object that the user tapped in the camera image. The drawn objects are not in the
    /// right place, because the heading is wrong: that is the reason for the alignment. So the
    /// search does not use the distance on the screen. It uses the direction of the tap: its
    /// altitude is good, and its azimuth has the error of the heading (`headingSigmaDeg`).
    ///
    /// A selected object wins if it is at the altitude of the tap. Else the search takes the bright
    /// object with the smallest difference, in units of the errors; a brighter object wins a near
    /// tie. `tap` is the direction of the tap with the current heading.
    static func pick(tap: Horizontal, headingSigmaDeg: Double, candidates: [Candidate], selected: Candidate?) -> Pick {
        if let selected, abs(selected.direction.altitudeDeg - tap.altitudeDeg) <= gate * altSigmaDeg {
            return .found(selected.target, selected.direction)
        }
        let sigmaAz = min(azSigmaMaxDeg, max(azSigmaMinDeg, headingSigmaDeg))
        var best: (candidate: Candidate, score: Double)?
        for c in candidates where c.mag <= maxMag {
            let alt = (c.direction.altitudeDeg - tap.altitudeDeg) / altSigmaDeg
            let az = azimuthDifference(c.direction.azimuthDeg, tap.azimuthDeg) / sigmaAz
            guard abs(alt) <= gate, abs(az) <= gate else { continue }
            let score = alt * alt + az * az + magWeight * min(maxMag, max(-3, c.mag))
            if best == nil || score < best!.score { best = (c, score) }
        }
        if let best { return .found(best.candidate.target, best.candidate.direction) }
        if let selected { return .selectedElsewhere(selected.target, altitudeDeg: selected.direction.altitudeDeg) }
        return .notFound
    }

    /// The difference a − b of two azimuths, from −180° to 180°.
    static func azimuthDifference(_ a: Double, _ b: Double) -> Double {
        let d = (a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? d - 360 : d < -180 ? d + 360 : d
    }

    /// The bright objects of the sky: the stars to `maxMag`, the planets, the moon, the sun.
    static func candidates(_ sky: SkyAt, _ stars: StarData) -> [Candidate] {
        var list: [Candidate] = []
        for i in 0..<stars.count {
            if stars.mag[i] > maxMag { break }  // sorted by magnitude
            list.append(Candidate(target: .star(i), direction: sky.stars[i], mag: stars.mag[i]))
        }
        for p in sky.planets { list.append(Candidate(target: .planet(p.planet), direction: p.direction, mag: p.mag)) }
        list.append(Candidate(target: .moon, direction: sky.moon.direction, mag: -12))
        list.append(Candidate(target: .sun, direction: sky.sun, mag: -26))
        return list
    }

    /// The selected object as a candidate, if the user can tap it: not a constellation or a region.
    static func selected(_ target: Target?, _ sky: SkyAt) -> Candidate? {
        switch target {
        case nil, .constellation, .object, .galacticCenter: nil
        case let target?: Candidate(target: target, direction: target.direction(sky), mag: 0)
        }
    }
}
