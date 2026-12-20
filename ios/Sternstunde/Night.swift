import Almucantar
import Foundation

/// Keeps the last value of a calculation, because the body runs for each frame of the motion sensor. The value is
/// there at once, so no text and no hill goes away for a moment while the user drags a strip.
@MainActor
final class Latest<Key: Equatable, Value> {
    private var last: (key: Key, value: Value)?

    func value(_ key: Key, make: () -> Value) -> Value {
        if let last, last.key == key { return last.value }
        let value = make()
        last = (key, value)
        return value
    }
}

/// The part of time that the strip shows: the night from dusk to dawn. For a time in the day, it is the night
/// after it.
struct Night: Equatable, Sendable {
    let start: Double
    let end: Double
    /// The sunset and the sunrise. Nil in the polar day and the polar night.
    let dusk: Double?
    let dawn: Double?
    let midnight: Double
    /// The first time that belongs to this night: the sunrise before it, or the start.
    let from: Double

    private static let dayS = 86400.0

    static func around(_ unixUtc: Double, observer: Observer, timeZone: TimeZone) -> Night {
        let calendar = PlaceTime.calendar(timeZone)
        let crossings =
            (try? sunEvents(observer: observer, startUtc: unixUtc - 30 * 3600, endUtc: unixUtc + 30 * 3600))?.crossings
            .sorted { $0.unixUtc < $1.unixUtc } ?? []
        func midnight(_ start: Double) -> Double {
            calendar.nextDate(
                after: Date(timeIntervalSince1970: start), matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime)?
                .timeIntervalSince1970 ?? start
        }
        if let last = crossings.last(where: { $0.unixUtc <= unixUtc }),
            let dawn = crossings.first(where: { $0.unixUtc > unixUtc && $0.rising }),
            let dusk = last.rising ? crossings.first(where: { $0.unixUtc > unixUtc && !$0.rising }) : last,
            dawn.unixUtc > dusk.unixUtc
        {
            return Night(
                start: dusk.unixUtc, end: dawn.unixUtc, dusk: dusk.unixUtc, dawn: dawn.unixUtc, midnight: midnight(dusk.unixUtc),
                from: last.unixUtc)
        }
        // The sun does not cross the horizon: from noon to noon.
        let date = Date(timeIntervalSince1970: unixUtc)
        var noon = calendar.startOfDay(for: date).timeIntervalSince1970 + dayS / 2
        if noon > unixUtc { noon -= dayS }
        return Night(start: noon, end: noon + dayS, dusk: nil, dawn: nil, midnight: midnight(noon), from: noon)
    }

    func contains(_ unixUtc: Double) -> Bool { (from...end).contains(unixUtc) }
}

/// Keeps the night while the time is in it, so the strip does not change under the finger.
@MainActor
final class NightCache {
    private var key: (Observer, TimeZone)?
    private var night: Night?

    func night(_ unixUtc: Double, observer: Observer, timeZone: TimeZone) -> Night {
        if let key, let night, key.0 == observer, key.1 == timeZone, night.contains(unixUtc) { return night }
        let night = Night.around(unixUtc, observer: observer, timeZone: timeZone)
        (key, self.night) = ((observer, timeZone), night)
        return night
    }
}

/// The height of an object over the night, above the terrain.
struct NightCurve: Sendable {
    let target: Target
    let night: Night
    /// The heights at equal steps from the start to the end of the night, in degrees over the visible horizon.
    let heights: [Double]
    /// The time when the object is the highest, and its altitude then. Nil if it does not come up.
    let best: (unixUtc: Double, altitudeDeg: Double)?

    /// A hill of this height fills the strip.
    static let topDeg = 90.0
    static let steps = 96

    var parts: [Double] { heights.map { $0 / Self.topDeg } }

    static func compute(_ target: Target, night: Night, data: StarData, observer: Observer, profile: HorizonProfile?, steps: Int = steps)
        throws -> NightCurve
    {
        var heights: [Double] = []
        var best: (unixUtc: Double, altitudeDeg: Double)?
        for i in 0...steps {
            let t = night.start + (night.end - night.start) * Double(i) / Double(steps)
            let d = try target.direction(data, unixUtc: t, observer: observer)
            let height = d.altitudeDeg - horizonAt(profile, azimuthDeg: d.azimuthDeg)
            heights.append(height)
            if height > 0, d.altitudeDeg > best?.altitudeDeg ?? -90 { best = (t, d.altitudeDeg) }
        }
        return NightCurve(target: target, night: night, heights: heights, best: best)
    }
}

/// The height of an object over the year, at the same time of the day: the season of the object.
struct YearCurve: Sendable {
    static let halfDays = 183
    private static let stepDays = 6

    let start: Double
    let end: Double
    let marks: [TimeStrip.Mark]
    /// From 0 (the horizon) to 1, or empty without an object.
    let parts: [Double]

    static func compute(_ target: Target?, now: Double, minuteOfDay: Double, data: StarData, observer: Observer, timeZone: TimeZone)
        -> YearCurve
    {
        let calendar = PlaceTime.calendar(timeZone)
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: now))
        let day = { (offset: Int) in calendar.date(byAdding: .day, value: offset, to: today)! }
        let parts = target.map { target in
            stride(from: -halfDays, through: halfDays, by: stepDays).map { offset -> Double in
                let t = day(offset).timeIntervalSince1970 + minuteOfDay * 60
                return ((try? target.direction(data, unixUtc: t, observer: observer))?.altitudeDeg ?? 0) / NightCurve.topDeg
            }
        }
        return YearCurve(
            start: day(-halfDays).timeIntervalSince1970, end: day(halfDays).timeIntervalSince1970,
            marks: TimeStrip.monthMarks(from: day(-halfDays), to: day(halfDays), calendar: calendar), parts: parts ?? [])
    }
}

/// The constellation of each star: the one with a line to the star, else the one with the nearest line.
struct ConstellationIndex: Sendable {
    private let members: [Int: Int]

    init(_ data: StarData) {
        var members: [Int: Int] = [:]
        for (i, c) in data.constellations.enumerated() {
            for star in c.lines.joined() where members[star] == nil { members[star] = i }
        }
        self.members = members
    }

    func constellation(of star: Int, _ data: StarData) -> Int? {
        if let own = members[star] { return own }
        let at = Horizontal(azimuthDeg: data.catalog.raDeg[star], altitudeDeg: data.catalog.decDeg[star])
        return members.min {
            Self.distance($0.key, at, data) < Self.distance($1.key, at, data)
        }?.value
    }

    private static func distance(_ star: Int, _ at: Horizontal, _ data: StarData) -> Double {
        Geo.angleBetweenDeg(Horizontal(azimuthDeg: data.catalog.raDeg[star], altitudeDeg: data.catalog.decDeg[star]), at)
    }
}

/// The words for an object, in place of numbers.
enum StarWords {
    static func color(_ bv: Double) -> String {
        bv < -0.02 ? "Blue" : bv < 0.3 ? "White" : bv < 1 ? "Yellow" : bv < 1.6 ? "Orange" : "Red"
    }

    /// The name in the dock. A star without a name has the one of its constellation.
    static func title(_ target: Target, _ data: StarData, _ index: ConstellationIndex) -> String {
        if case .star(let i) = target, data.names[i] == nil {
            return index.constellation(of: i, data).map { "A star in \(data.constellations[$0].name)" } ?? "A star"
        }
        return target.name(data)
    }

    /// What it is, for example "Red star in Orion".
    static func kind(_ target: Target, _ data: StarData, _ index: ConstellationIndex, _ sky: SkyAt) -> String {
        switch target {
        case .star(let i):
            let color = color(data.bv[i])
            guard data.names[i] != nil, let c = index.constellation(of: i, data) else { return "\(color) star" }
            return "\(color) star in \(data.constellations[c].name)"
        case .planet(let p):
            return needsBinoculars(p, sky) ? "Planet, for binoculars" : "Planet"
        case .moon: return moonLit(sky)
        case .sun: return "Our star"
        case .constellation: return "Constellation"
        case .object(let i):
            let object = data.objects[i]
            return object.kind + (data.constellations.first { $0.id == object.con }.map { " in \($0.name)" } ?? "")
        case .galacticCenter: return "In Sagittarius"
        }
    }

    /// When it goes away or comes, for example "Up until 06:36".
    static func until(_ times: RiseSet, up: Bool, _ timeZone: TimeZone) -> String {
        if times.always == true { return "Never sets" }
        if times.always == false { return "Does not rise today" }
        if up { return times.set.map { "Up until " + PlaceTime.time($0, timeZone) } ?? "Up" }
        return times.rise.map { "Rises " + PlaceTime.time($0, timeZone) } ?? "Does not rise today"
    }

    /// The same as an answer of the details, for example "06:36, then it sets".
    static func untilAnswer(_ times: RiseSet, up: Bool, _ timeZone: TimeZone) -> String {
        if times.always == true { return "It does not set today" }
        if up { return times.set.map { PlaceTime.time($0, timeZone) + ", then it sets" } ?? "It does not set today" }
        return times.rise.map { "Down until " + PlaceTime.time($0, timeZone) } ?? "It does not rise today"
    }

    /// The three lines of the dock without a thing in the ring.
    static func nothing(_ sky: SkyAt) -> [String] {
        let light = StarLook.darkness(sky.sun.altitudeDeg)
        return sky.sun.altitudeDeg >= 0
            ? [light, "Drag the strip to the night", moon(sky)] : [light, moon(sky), "Put a star in the ring to see its name"]
    }

    /// The moon of the shown time: "The moon is up, 66% lit".
    static func moon(_ sky: SkyAt) -> String {
        sky.moon.direction.altitudeDeg > 0 ? "The moon is up, \(moonLit(sky))" : "The moon is down"
    }

    /// The place of an object in the sky.
    static func place(_ d: Horizontal, up: Bool) -> String {
        up ? LineUpTargets.place(d) : d.altitudeDeg > 0 ? "Behind the mountains" : "Below the horizon"
    }

    /// The second line of a row in Find: "Southeast, four fists up", with ", for binoculars" or ", 67% lit".
    static func row(_ target: Target, _ data: StarData, _ sky: SkyAt, up: Bool) -> String {
        let place = place(target.direction(sky), up: up)
        return switch target {
        case .planet(let p) where needsBinoculars(p, sky): place + ", for binoculars"
        case .object(let i) where data.objects[i].mag >= binocularsMag: place + ", for binoculars"
        case .moon: place + ", \(moonLit(sky))"
        default: place
        }
    }

    private static func needsBinoculars(_ p: Planet, _ sky: SkyAt) -> Bool {
        (sky.planets.first { $0.planet == p }?.mag ?? 0) >= binocularsMag
    }

    /// From this magnitude, a thing is hard to see without binoculars.
    private static let binocularsMag = 5.3

    private static func moonLit(_ sky: SkyAt) -> String { "\(Int((sky.moon.fraction * 100).rounded()))% lit" }
}
