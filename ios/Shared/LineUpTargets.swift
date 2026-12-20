import Almucantar
import Foundation

/// A bright star or planet that the app can offer for the alignment.
struct BrightObject: Equatable, Sendable {
    let name: String
    let direction: Horizontal
    let mag: Double

    /// The planets, for an app without the star data.
    static func planets(unixUtc: Double, observer: Observer) -> [BrightObject] {
        planetStyles.compactMap { style in
            guard let direction = try? planetPosition(style.planet, unixUtc: unixUtc, observer: observer),
                let mag = try? planetMagnitude(style.planet, unixUtc: unixUtc)
            else { return nil }
            return BrightObject(name: style.name, direction: direction, mag: mag)
        }
    }
}

/// The things that the user can line up the sky with.
enum LineUpTarget: Equatable {
    case sun, moon
    /// A bright star or planet, by its name.
    case bright(String)
    case ridge
    case landmark

    /// The name in a sentence, for example "the sun" or "Sirius".
    var name: String {
        switch self {
        case .sun: "the sun"
        case .moon: "the moon"
        case .bright(let name): name
        case .ridge: "the ridge"
        case .landmark: "the landmark"
        }
    }
}

/// Chooses the target of the alignment, so the user never chooses from a menu: the first one of this
/// list that is available now. The rules are in `design/2026-12-20-implementation.md`, section 2.
enum LineUpTargets {
    static let minSunAltitudeDeg = 2.0
    static let minMoonAltitudeDeg = 5.0
    static let minMoonFraction = 0.1
    static let starMaxSunAltitudeDeg = -6.0
    static let starAltitudesDeg = 15.0...65.0
    static let maxMag = 2.5
    static let minSeparationDeg = 5.0
    static let minReliefDeg = 2.0
    /// A landmark with a larger error of its direction is refused, and the ridge is not offered.
    static let maxPlaceErrorDeg = 5.0
    /// The error of the drag of the ridge, and the distance of a typical ridge in metres.
    static let ridgeDragErrorDeg = 1.0
    static let ridgeDistanceM = 10_000.0
    /// The assumed error of a place without an accuracy, in metres.
    static let placeErrorM = 500.0

    /// What the app knows about the sky and the place now.
    struct Scene {
        var sun: Horizontal?
        var moon: Horizontal?
        var moonFraction = 0.0
        var bright: [BrightObject] = []
        /// The altitudes of the terrain profile, or empty without one.
        var terrainDeg: [Double] = []
        var hasPlace = true
        /// The accuracy of the place in metres, or nil if it is not known.
        var accuracyM: Double?
        /// The app can use the camera.
        var camera = true
    }

    static func available(_ s: Scene) -> [LineUpTarget] {
        // Without the place, the app does not know where anything is.
        guard s.hasPlace else { return [] }
        var list: [LineUpTarget] = []
        if s.camera {
            let top = AimHold.maxTargetAltitudeDeg
            if let sun = s.sun, (minSunAltitudeDeg...top).contains(sun.altitudeDeg) { list.append(.sun) }
            if let moon = s.moon, s.moonFraction >= minMoonFraction, (minMoonAltitudeDeg...top).contains(moon.altitudeDeg) {
                list.append(.moon)
            }
            if let sun = s.sun, sun.altitudeDeg < starMaxSunAltitudeDeg, let star = star(s) { list.append(.bright(star.name)) }
        }
        let terrain = s.terrainDeg.filter(\.isFinite)
        if let low = terrain.min(), let high = terrain.max(), high - low >= minReliefDeg,
            ridgeErrorDeg(accuracyM: s.accuracyM) <= maxPlaceErrorDeg
        {
            list.append(.ridge)
        }
        list.append(.landmark)
        return list
    }

    /// The brightest object at a good height without another bright one near it, so the user cannot easily
    /// take the wrong one.
    static func star(_ s: Scene) -> BrightObject? {
        let bright = s.bright.filter { $0.mag <= maxMag }
        return bright.filter { starAltitudesDeg.contains($0.direction.altitudeDeg) }
            .sorted { $0.mag < $1.mag }
            .first { candidate in
                let moonIsNear = s.moon.map { Geo.angleBetweenDeg($0, candidate.direction) < minSeparationDeg } ?? false
                return !moonIsNear
                    && !bright.contains {
                        $0.name != candidate.name && Geo.angleBetweenDeg($0.direction, candidate.direction) < minSeparationDeg
                    }
            }
    }

    /// The target after `target`; after the last one, the first one.
    static func next(after target: LineUpTarget, in list: [LineUpTarget]) -> LineUpTarget? {
        guard let i = list.firstIndex(of: target) else { return list.first }
        return list[(i + 1) % list.count]
    }

    /// The error of the direction of a landmark in degrees: an error e of the place at a distance d is atan(e / d).
    static func landmarkErrorDeg(_ landmark: Observer, from observer: Observer, accuracyM: Double?) -> Double {
        let error = (accuracyM ?? placeErrorM) + 5
        return atan(error / max(50, Geo.distanceM(from: observer, to: landmark))) * 180 / .pi
    }

    /// The error of the ridge in degrees. Its line is the one of the place, so it has also the error of the place.
    static func ridgeErrorDeg(accuracyM: Double?) -> Double {
        hypot(ridgeDragErrorDeg, atan((accuracyM ?? placeErrorM) / ridgeDistanceM) * 180 / .pi)
    }

    /// Where a thing is, in words and fists at arm's length (one fist is about 10°), for example
    /// "Southeast, two fists up".
    static func place(_ d: Horizontal) -> String {
        capital(side(d)) + ", " + height(d)
    }

    /// The same with the height first, for the alignment: "Two fists up, southeast".
    static func heightAndSide(_ d: Horizontal) -> String { capital(height(d)) + ", " + side(d) }

    private static func side(_ d: Horizontal) -> String {
        let names = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]
        return names[(Int((d.azimuthDeg / 45).rounded()) % 8 + 8) % 8]
    }

    private static func height(_ d: Horizontal) -> String {
        let words = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
        let fists = min(words.count, Int((d.altitudeDeg / 10).rounded()))
        return fists < 1 ? "just above the horizon" : "\(words[fists - 1]) \(fists == 1 ? "fist" : "fists") up"
    }

    private static func capital(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}
