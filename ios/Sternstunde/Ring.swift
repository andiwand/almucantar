import CoreGraphics
import Foundation

/// An object on the screen, for the ring and for a tap. A brighter object wins between two.
struct Hit {
    let target: Target
    let at: CGPoint
    let mag: Double
    /// Below the horizon or behind the terrain: a tap can take it, but the ring does not.
    var hidden = false
    /// The angle from the middle of the view, in degrees.
    var offDeg = Double.infinity
}

/// The objects of the last frame. The canvas writes them when it draws, and the ring and a tap read them.
final class HitList {
    var hits: [Hit] = []
    /// The radius of the ring in the view of these objects, in degrees.
    var ringDeg = RingPicker.maxRadiusDeg

    /// The object nearest to `at` within `radius` points; a brighter object wins a near tie.
    func nearest(_ at: CGPoint, radius: Double, accept: (Hit) -> Bool = { _ in true }) -> Hit? {
        func distance(_ h: Hit) -> Double { hypot(h.at.x - at.x, h.at.y - at.y) }
        func score(_ h: Hit) -> Double { distance(h) + 3 * h.mag }
        return hits.filter { accept($0) && distance($0) <= radius }.min { score($0) < score($1) }
    }
}

/// The object in the ring in the middle of the screen. It has a hysteresis, so the name in the dock does not
/// flicker between two stars: an object stays until it is clearly outside of the ring, or until another one is
/// clearly better. All distances are angles, so the same view names the same star on each platform
/// (`design/2026-12-20-implementation.md`, section 7).
struct RingPicker {
    static let maxRadiusDeg = 5.0
    /// An object comes into the ring at its radius, and leaves it at this many radii.
    static let leave = 1.4
    /// How much better the score of another object must be.
    static let margin = 0.25

    /// The faintest star that the ring takes.
    static let maxStarMag = 4.5

    private(set) var target: Target?

    /// The ring takes a bright star with a name and the bodies. A tap can also take a constellation and any star.
    static func takes(_ target: Target, _ stars: StarData) -> Bool {
        switch target {
        case .star(let i): stars.names[i] != nil && stars.mag[i] <= maxStarMag
        case .constellation: false
        case .planet, .moon, .sun, .galacticCenter: true
        }
    }

    /// The radius of the ring for the shorter field of view.
    static func radiusDeg(fovDeg: Double) -> Double { min(maxRadiusDeg, 0.08 * fovDeg) }

    /// The distance in radii, with a bonus for a bright object. The smallest score wins.
    static func score(_ h: Hit, radiusDeg: Double) -> Double { h.offDeg / radiusDeg + 0.18 * min(6, max(-3, h.mag)) }

    mutating func update(_ hits: [Hit], radiusDeg: Double) {
        func score(_ h: Hit) -> Double { Self.score(h, radiusDeg: radiusDeg) }
        let free = hits.filter { !$0.hidden }
        let best = free.filter { $0.offDeg <= radiusDeg }.min { score($0) < score($1) }
        if let current = free.first(where: { $0.target == target }), current.offDeg <= Self.leave * radiusDeg {
            guard let best, score(best) < score(current) - Self.margin else { return }
            target = best.target
        } else {
            target = best?.target
        }
    }
}
