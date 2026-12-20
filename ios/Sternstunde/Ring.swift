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

/// Chooses the object in the ring in the middle of the screen. It has a hysteresis: the object in the ring stays until
/// it is clearly outside, or until another one is clearly better. All distances are angles, so the same view names the
/// same star on each platform (`design/2026-12-20-implementation.md`, section 7).
enum RingPicker {
    static let maxRadiusDeg = 5.0
    /// An object comes into the ring at its radius, and leaves it at this many radii.
    static let leave = 1.4
    /// How much better the score of another object must be.
    static let margin = 0.25

    /// The faintest star that the ring takes.
    static let maxStarMag = 4.5

    /// The ring takes a bright star with a name, the bodies, and each galaxy, nebula, or star cluster that the sky
    /// shows. A tap can also take a constellation and any star.
    static func takes(_ target: Target, _ stars: StarData) -> Bool {
        switch target {
        case .star(let i): stars.names[i] != nil && stars.mag[i] <= maxStarMag
        case .constellation: false
        case .planet, .moon, .sun, .object, .galacticCenter: true
        }
    }

    /// The radius of the ring for the shorter field of view.
    static func radiusDeg(fovDeg: Double) -> Double { min(maxRadiusDeg, 0.08 * fovDeg) }

    /// The distance in radii, with a bonus for a bright object. The smallest score wins.
    static func score(_ h: Hit, radiusDeg: Double) -> Double { h.offDeg / radiusDeg + 0.18 * min(6, max(-3, h.mag)) }

    /// The object in the ring, or nil. `current` is the one that the ring has now.
    static func pick(_ hits: [Hit], current: Target?, radiusDeg: Double) -> Target? {
        func score(_ h: Hit) -> Double { Self.score(h, radiusDeg: radiusDeg) }
        let free = hits.filter { !$0.hidden }
        let best = free.filter { $0.offDeg <= radiusDeg }.min { score($0) < score($1) }
        guard let own = free.first(where: { $0.target == current }), own.offDeg <= leave * radiusDeg else { return best?.target }
        if let best, score(best) < score(own) - margin { return best.target }
        return current
    }
}

/// Keeps the thing in the ring calm, so the name in the dock does not flicker
/// (`design/2026-12-20-implementation.md`, section 8). It is pure code: the caller gives the time.
///
/// While the dock is open, or while the app shows another time than now, it follows the thing that was in the ring at
/// the start of that. So a phone that turns and a sky that moves do not change the thing that the user looks at.
struct RingHold: Equatable {
    /// Another thing must be the better one for this time.
    static let betterS = 0.25
    /// The ring must be empty for this time before the name goes away.
    static let emptyS = 0.6
    /// The ring takes no new thing for this time after a drag on a strip.
    static let calmS = 0.8

    /// The thing that the ring has now.
    private(set) var target: Target?
    /// The thing that the dock stays with.
    private(set) var followed: Target?

    private var next: Target?
    private var nextSince = 0.0
    private var emptySince: Double?
    private var calmUntil = -Double.infinity
    private var wasOpen = false
    private var wasOtherTime = false
    private var wasDragging = false

    /// The thing for the dock.
    var shown: Target? { followed ?? target }

    /// `picked` is the result of `RingPicker.pick` with `target`, `open` is the dock, `otherTime` says that the app
    /// does not show the time now, and `dragging` says that the user changes the time.
    mutating func update(timeS: Double, picked: Target?, open: Bool, otherTime: Bool, dragging: Bool) {
        let starts = open && !wasOpen || otherTime && !wasOtherTime || dragging && !wasDragging
        (wasOpen, wasOtherTime, wasDragging) = (open, otherTime, dragging)
        if dragging { calmUntil = timeS + Self.calmS }
        if open || otherTime || dragging {
            if starts, followed == nil { followed = target }
        } else if let followed {
            (target, self.followed) = (followed, nil)
        }
        if followed != nil {
            (next, emptySince) = (nil, nil)
            return
        }
        guard let picked else {
            next = nil
            guard target != nil else { return }
            let since = emptySince ?? timeS
            emptySince = since
            if timeS - since >= Self.emptyS { (target, emptySince) = (nil, nil) }
            return
        }
        emptySince = nil
        if picked == target || dragging || timeS < calmUntil {
            next = nil
        } else if target == nil {
            (target, next) = (picked, nil)
        } else {
            if next != picked { (next, nextSince) = (picked, timeS) }
            if timeS - nextSince >= Self.betterS { (target, next) = (picked, nil) }
        }
    }

    /// The cross, or a tap on the empty sky: the ring is free until the next change of the time. `picked` is what it
    /// has now.
    mutating func letGo(picked: Target?) {
        (target, followed, next, emptySince) = (picked, nil, nil, nil)
    }
}
