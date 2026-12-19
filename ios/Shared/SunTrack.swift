import Almucantar
import Foundation

/// A saturated region of one camera frame that can be the sun: its direction and angular radius.
struct SunCandidate {
    var direction: Horizontal
    var radiusDeg: Double
}

/// The sun in the camera image over time. One frame alone is not stable: the glare around the sun
/// changes its size, it breaks into pieces, and a reflection can be nearer to the calculated sun for
/// one frame. So the track stays on one region, smooths it, and keeps it for a moment when a frame
/// does not show it.
///
/// All directions are in the orientation frame (a heading offset of 0), so a change of the heading
/// does not move the track. The same rules are in
/// `android/shared/src/main/kotlin/at/stefl/almucantar/shared/SunTrack.kt`.
struct SunTrack {
    /// A new region with a larger radius than this is an overexposed sky, not the sun (0.27°).
    static let maxRadiusDeg = 3.0
    /// The glare of a known sun can grow to this radius.
    static let maxTrackedRadiusDeg = 5.0
    /// The region of the next frame is at most this far from the track.
    static let maxStepDeg = 3.0
    static let showAfterS = 0.3
    static let lostAfterS = 0.7
    static let timeConstantS = 0.15
    /// The sun counts as aligned within the first angle, and until it leaves the second one.
    static let alignedDeg = 1.0
    static let notAlignedDeg = 1.5

    var direction: Horizontal
    var radiusDeg: Double
    /// The sun is at its calculated place.
    var aligned: Bool
    /// False until the region is there for `showAfterS`, so a short reflection does not show.
    var shown = false
    var firstSeenS: Double
    var lastSeenS: Double

    /// The track after a frame at `timeS` with the regions `candidates`. `sun` is the calculated
    /// sun, and a region farther than `maxSeparationDeg` from it is not the sun.
    static func next(
        _ track: SunTrack?, candidates: [SunCandidate], sun: Horizontal, maxSeparationDeg: Double, timeS: Double
    ) -> SunTrack? {
        let old = track.flatMap {
            timeS - $0.lastSeenS <= lostAfterS && Geo.angleBetweenDeg($0.direction, sun) <= maxSeparationDeg ? $0 : nil
        }
        let maxRadius = old == nil ? maxRadiusDeg : maxTrackedRadiusDeg
        let possible = candidates.filter {
            $0.radiusDeg <= maxRadius && Geo.angleBetweenDeg($0.direction, sun) <= maxSeparationDeg
        }
        // A track stays with the region nearest to it; a new track takes the one nearest to the sun.
        let reference = old?.direction ?? sun
        let found = possible.min {
            Geo.angleBetweenDeg($0.direction, reference) < Geo.angleBetweenDeg($1.direction, reference)
        }
        guard var next = old else {
            return found.map {
                SunTrack(
                    direction: $0.direction, radiusDeg: $0.radiusDeg,
                    aligned: Geo.angleBetweenDeg($0.direction, sun) <= alignedDeg, firstSeenS: timeS, lastSeenS: timeS)
            }
        }
        guard let found, Geo.angleBetweenDeg(found.direction, next.direction) <= maxStepDeg else { return next }
        let part = 1 - exp(-max(0, timeS - next.lastSeenS) / timeConstantS)
        next.direction = between(next.direction, found.direction, part)
        next.radiusDeg += (found.radiusDeg - next.radiusDeg) * part
        next.aligned = Geo.angleBetweenDeg(next.direction, sun) <= (next.aligned ? notAlignedDeg : alignedDeg)
        next.shown = next.shown || timeS - next.firstSeenS >= showAfterS
        next.lastSeenS = timeS
        return next
    }

    /// The direction at the part `part` of the way from `a` to the near direction `b`.
    private static func between(_ a: Horizontal, _ b: Horizontal, _ part: Double) -> Horizontal {
        let turn = (b.azimuthDeg - a.azimuthDeg + 540).truncatingRemainder(dividingBy: 360) - 180
        return Horizontal(
            azimuthDeg: (a.azimuthDeg + turn * part + 360).truncatingRemainder(dividingBy: 360),
            altitudeDeg: a.altitudeDeg + (b.altitudeDeg - a.altitudeDeg) * part)
    }
}
