import Almucantar
import Foundation

// The searches of alidade, without the screens: the subjects, the dates for a spot and a landmark
// ("I know my spot"), the moments for the line of spots ("Find me a spot"), the shots from a place
// ("I am here"), and the eclipses. The core finds the alignments and the eclipses; this file chooses
// and sorts. The Android app (Search.kt) and the PWA (search.ts) have the same rules.

enum SubjectId: String, CaseIterable, Codable, Sendable {
    case moon, sun, milkyWay, venus, jupiter, saturn, mars
}

struct Subject: Sendable {
    let id: SubjectId
    let name: String
    let body: Almucantar.Body
    /// A match puts the center of the subject this near to the landmark.
    let maxSeparationDeg: Double
    /// The sky must be at least this dark (the airless altitude of the sun), or nil for any sky.
    let maxSunDeg: Double?

    static let all: [Subject] = [
        Subject(id: .moon, name: "Moon", body: .moon, maxSeparationDeg: 0.3, maxSunDeg: nil),
        Subject(id: .sun, name: "Sun", body: .sun, maxSeparationDeg: 0.3, maxSunDeg: nil),
        Subject(id: .milkyWay, name: "Milky Way", body: .galacticCenter, maxSeparationDeg: 2, maxSunDeg: -15),
        Subject(id: .venus, name: "Venus", body: .venus, maxSeparationDeg: 0.4, maxSunDeg: -4),
        Subject(id: .jupiter, name: "Jupiter", body: .jupiter, maxSeparationDeg: 0.4, maxSunDeg: -6),
        Subject(id: .saturn, name: "Saturn", body: .saturn, maxSeparationDeg: 0.4, maxSunDeg: -8),
        Subject(id: .mars, name: "Mars", body: .mars, maxSeparationDeg: 0.4, maxSunDeg: -6),
    ]

    static func of(_ id: SubjectId) -> Subject { all.first { $0.id == id }! }
}

/// The subject in a sentence: "the moon", "the Milky Way", but "Venus".
func theSubject(_ id: SubjectId) -> String {
    let name = Subject.of(id).name
    return switch id {
    case .moon, .sun: "the " + name.lowercased()
    case .milkyWay: "the " + name
    default: name
    }
}

/// The name of a landmark in a sentence: "the peak to the ENE". A name of the user stays as it is.
func inSentence(_ name: String) -> String {
    if name.hasPrefix("Landmark") || name == "Your landmark" { return "the landmark" }
    return name.hasPrefix("Peak to ") ? "the p" + name.dropFirst() : name
}

/// The light of the moon: "full moon", "thin crescent", or "78% lit".
func moonWord(_ fraction: Double) -> String {
    fraction >= 0.97 ? "full moon" : fraction < 0.1 ? "thin crescent" : "\(Int((fraction * 100).rounded()))% lit"
}

/// The landmark of a shot: its direction from the spot, its name, and its distance.
struct Target: Equatable, Sendable {
    var direction: Horizontal
    var name: String
    var distanceM: Double
    var elevationM: Double?
    var place: Observer
}

/// An eclipse, for the whole Earth.
struct Eclipse: Sendable {
    let solar: Bool
    let kind: EclipseKind
    let peakUtc: Double
    /// A total or annular solar eclipse: the center of the shadow at the peak.
    let peakPlace: Observer?
    let lunar: LunarEclipse?

    /// The name, for example "Total solar eclipse". The kind at a place can be another one.
    func name(_ kind: EclipseKind? = nil) -> String { "\((kind ?? self.kind).name) \(solar ? "solar" : "lunar") eclipse" }
}

extension Eclipse: Hashable {
    static func == (a: Eclipse, b: Eclipse) -> Bool { a.solar == b.solar && a.peakUtc == b.peakUtc }
    func hash(into hasher: inout Hasher) {
        hasher.combine(solar)
        hasher.combine(peakUtc)
    }
}

extension EclipseKind {
    var name: String {
        switch self {
        case .penumbral: "Penumbral"
        case .partial: "Partial"
        case .annular: "Annular"
        case .total: "Total"
        }
    }
}

/// A phase of an eclipse at a place: the time and the altitude of the sun or the moon.
struct Phase: Sendable {
    let label: String
    let unixUtc: Double
    let altitudeDeg: Double
}

/// An eclipse seen from one place.
struct LocalEclipse: Sendable {
    /// The kind at this place: a total eclipse can be partial here.
    let kind: EclipseKind
    /// The part of the sun (or of the moon in the umbra) that is covered at the peak.
    let coverage: Double
    let phases: [Phase]
    let peak: Phase
    /// The radii of the sun and the moon in degrees, from the contacts, for the photo.
    let sunRadiusDeg: Double
    let moonRadiusDeg: Double
    /// True if the sun or the moon is over the horizon of 0° in a phase.
    var visible: Bool { phases.contains { $0.altitudeDeg > 0 } }
}

/// An eclipse and what the spot of a shot sees of it.
struct EclipseHere: Sendable {
    let event: Eclipse
    let local: LocalEclipse
}

/// A possible photo: a subject from a spot at a time, behind a landmark or alone over the horizon.
/// The photo shows the path of the subject from pathStartUtc to pathEndUtc.
struct Shot: Sendable {
    var subject: SubjectId
    var unixUtc: Double
    var spot: Observer
    var target: Target?
    var separationDeg = 0.0
    var body: Horizontal
    var pathStartUtc: Double
    var pathEndUtc: Double
    var riseUtc: Double?
    var setUtc: Double?
    var eclipse: EclipseHere?

    /// The same shot gives the same key, also after a round trip through the disk.
    var key: String {
        String(
            format: "%@|%.0f|%.5f|%.5f|%@", subject.rawValue, unixUtc, spot.latitudeDeg, spot.longitudeDeg, target?.name ?? "")
    }

    /// The title: what is where.
    var title: String {
        let name = Subject.of(subject).name
        if let eclipse { return eclipse.event.name(eclipse.local.kind) }
        if let target { return "\(name) behind \(inSentence(target.name))" }
        return "\(name) over the horizon"
    }
}

extension Shot: Hashable, Identifiable {
    static func == (a: Shot, b: Shot) -> Bool { a.key == b.key }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }
    var id: String { key }
}

/// The light of the sky from the airless altitude of the sun.
struct Light {
    let sunDeg: Double
    /// The exact name of the twilight, for the details.
    let label: String
    private let unixUtc: Double
    private let place: Observer

    /// One word for the light: "Daylight", "Dusk", "Night", or "Dawn".
    var word: String { Self.word(sunDeg: sunDeg, sinks: Self.sunDeg(unixUtc + 60, at: place) < sunDeg) }

    static func word(sunDeg: Double, sinks: Bool) -> String {
        sunDeg >= 0 ? "Daylight" : sunDeg < -18 ? "Night" : sinks ? "Dusk" : "Dawn"
    }

    private static func sunDeg(_ unixUtc: Double, at: Observer) -> Double {
        (try? sunPosition(unixUtc, observer: at, options: SunOptions(refraction: false)).altitudeDeg) ?? 0
    }

    init(_ unixUtc: Double, at: Observer) {
        (self.unixUtc, place) = (unixUtc, at)
        sunDeg = Self.sunDeg(unixUtc, at: at)
        label =
            switch sunDeg {
            case 0...: "Daylight"
            case -6..<0: "Blue hour"
            case -12 ..< -6: "Nautical twilight"
            case -18 ..< -12: "Astronomical twilight"
            default: "Night"
            }
    }
}

/// The compass point of an azimuth, for example "ENE".
func compass(_ azimuthDeg: Double) -> String {
    let names = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
    return names[Int((wrap360(azimuthDeg) / 22.5).rounded()) % 16]
}

func wrap360(_ deg: Double) -> Double {
    let r = deg.truncatingRemainder(dividingBy: 360)
    return r < 0 ? r + 360 : r
}

/// An angle in [-180, 180).
func wrap180(_ deg: Double) -> Double { wrap360(deg + 180) - 180 }

/// The point at `distanceM` from `from` in the direction `azimuthDeg`, on the sphere.
func destination(_ from: Observer, azimuthDeg: Double, distanceM: Double) -> Observer {
    let d = distanceM / 6_371_008.8
    let phi = from.latitudeDeg * .pi / 180
    let theta = azimuthDeg * .pi / 180
    let phi2 = asin(sin(phi) * cos(d) + cos(phi) * sin(d) * cos(theta))
    let dLon = atan2(sin(theta) * sin(d) * cos(phi), cos(d) - sin(phi) * sin(phi2))
    return Observer(latitudeDeg: phi2 * 180 / .pi, longitudeDeg: wrap180(from.longitudeDeg + dLon * 180 / .pi))
}

enum Search {
    /// A moon with less light than this shows only as a crescent in the twilight.
    static let minMoonFraction = 0.1
    /// The thinnest crescent that a photo shows. It is still near the sun.
    static let minCrescentFraction = 0.03
    /// The sun must be this low for a thin crescent: then the twilight and the earthshine show.
    static let crescentMaxSunDeg = -3.0
    /// The path of an alignment: an hour before and after it.
    static let aroundS = 3600.0
    static let daysS = 86_400.0

    /// True if the subject is visible at the shot: a dark enough sky, and a moon that is lit.
    static func darkEnough(_ s: Shot) throws -> Bool {
        let sunDeg = Light(s.unixUtc, at: s.spot).sunDeg
        if s.subject == .moon {
            let fraction = try moonIlluminatedFraction(s.unixUtc)
            if fraction < minCrescentFraction { return false }
            if fraction < minMoonFraction && sunDeg > crescentMaxSunDeg { return false }
        }
        guard let limit = Subject.of(s.subject).maxSunDeg else { return true }
        return sunDeg <= limit
    }

    /// The shots of `subject` behind `target` from `spot`, in a dark enough sky.
    private static func behind(
        _ s: Subject, _ target: Target, from spot: Observer, startUtc: Double, endUtc: Double
    ) throws -> [Shot] {
        try findAlignments(
            s.body, observer: spot, direction: target.direction, startUtc: startUtc, endUtc: endUtc,
            options: AlignmentOptions(maxSeparationDeg: s.maxSeparationDeg)
        ).map {
            Shot(
                subject: s.id, unixUtc: $0.unixUtc, spot: spot, target: target, separationDeg: $0.separationDeg, body: $0.body,
                pathStartUtc: $0.unixUtc - aroundS, pathEndUtc: $0.unixUtc + aroundS)
        }.filter(darkEnough)
    }

    /// The landmark as `eye` sees it.
    static func target(from eye: Site, to landmark: Site, name: String) throws -> Target {
        let view = try sight(from: eye, to: landmark)
        return Target(
            direction: view.direction, name: name, distanceM: view.distanceM, elevationM: landmark.elevationM,
            place: Observer(latitudeDeg: landmark.latitudeDeg, longitudeDeg: landmark.longitudeDeg))
    }

    /// "I know my spot": the dates of the next `days` days when the subject is behind the landmark.
    static func dates(
        _ subject: SubjectId, eye: Site, landmark: Site, name: String, startUtc: Double, days: Double = 365
    ) throws -> [Shot] {
        try behind(
            Subject.of(subject), target(from: eye, to: landmark, name: name),
            from: Observer(latitudeDeg: eye.latitudeDeg, longitudeDeg: eye.longitudeDeg), startUtc: startUtc,
            endUtc: startUtc + days * daysS)
    }

    /// A moment for the line of spots: the subject low over the horizon after its rise or before its set.
    struct Moment: Hashable, Sendable {
        let unixUtc: Double
        let rising: Bool
        let fraction: Double?
    }

    /// "Find me a spot": the next moments when the subject is a few degrees over the horizon, so a
    /// landmark can stand in front of it. For the moon only near the full moon; for the Milky Way and
    /// the planets only in a dark sky.
    static func moments(_ subject: SubjectId, at: Observer, startUtc: Double, count: Int = 8) throws -> [Moment] {
        let s = Subject.of(subject)
        let step = 600.0
        func up(_ t: Double) throws -> Bool { try bodyPosition(s.body, unixUtc: t, observer: at).altitudeDeg > 0 }
        var moments: [Moment] = []
        var before = try up(startUtc)
        var t = startUtc + step
        while t < startUtc + 200 * daysS && moments.count < count {
            let now = try up(t)
            // About 3° over the horizon: 20 to 30 minutes after the rise or before the set. A set
            // just after the start gives a moment in the past.
            let time = now ? t + 1500 : t - 1500
            if now == before || time < startUtc {
                before = now
                t += step
                continue
            }
            let fraction = subject == .moon ? try moonIlluminatedFraction(time) : nil
            let dark = s.maxSunDeg.map { Light(time, at: at).sunDeg <= $0 } ?? true
            if (fraction ?? 1) > 0.8 && dark { moments.append(Moment(unixUtc: time, rising: now, fraction: fraction)) }
            // The next crossing is hours away; skip the rest of the night or the day.
            t += 4 * 3600
            before = try up(t)
            t += step
        }
        return moments
    }

    /// The landmarks of a place: the peaks of its skyline, with their place and height.
    static func peakTargets(_ horizon: Horizon, refractionCoefficient: Double = 0.13) -> [Target] {
        let eye = horizon.groundM + eyeHeightM
        return Horizon.peaks(horizon.skyline).map { p in
            let d = p.distanceM
            // The height from the altitude: the inverse of the model of sight().
            let drop = d * d * (1 - refractionCoefficient) / (2 * 6_371_008.8)
            return Target(
                direction: Horizontal(azimuthDeg: p.azimuthDeg, altitudeDeg: p.altitudeDeg),
                name: "Peak to the \(compass(p.azimuthDeg))", distanceM: d,
                elevationM: eye + d * tan(p.altitudeDeg * .pi / 180) + drop,
                place: destination(horizon.observer, azimuthDeg: p.azimuthDeg, distanceM: d))
        }
    }

    /// "I am here": all subjects behind all peaks between the times, in a dark enough sky.
    static func shotsFromPlace(_ horizon: Horizon, targets: [Target], startUtc: Double, endUtc: Double) throws -> [Shot] {
        var shots: [Shot] = []
        for target in targets {
            for s in Subject.all {
                shots += try behind(s, target, from: horizon.observer, startUtc: startUtc, endUtc: endUtc)
            }
        }
        return shots.sorted { $0.unixUtc < $1.unixUtc }
    }

    /// "I am here", without a landmark: each subject while it is over the terrain of the place and the
    /// sky is dark enough for it. A shot is one such interval, at least 15 minutes long.
    static func skyFromPlace(_ horizon: Horizon, startUtc: Double, endUtc: Double) throws -> [Shot] {
        let at = horizon.observer
        var shots: [Shot] = []
        for s in Subject.all {
            // The intervals over the terrain. The limb of the sun and the moon counts; a point does not.
            let limb = s.id == .sun || s.id == .moon ? 0.27 : 0
            let events = try terrainEvents(
                observer: at, profile: horizon.skyline, startUtc: startUtc, endUtc: endUtc,
                options: TerrainEventOptions(body: s.body, limbDeg: limb))
            var visible: [(from: Double, to: Double, rose: Bool, sets: Bool)] = []
            let upAtStart = events.crossings.first.map { !$0.rising } ?? (events.kind == .polarDay)
            var open = upAtStart ? startUtc : nil
            var rose = false
            for c in events.crossings {
                if c.rising {
                    open = c.unixUtc
                    rose = true
                } else if let from = open {
                    visible.append((from, c.unixUtc, rose, true))
                    open = nil
                    rose = false
                }
            }
            if let from = open { visible.append((from, endUtc, rose, false)) }
            let dark =
                try s.maxSunDeg.map {
                    try darkWindows(
                        observer: at, startUtc: startUtc, endUtc: endUtc,
                        options: DarkOptions(maxSunAltitudeDeg: $0, maxMoonFraction: 1)
                    ).map { (startUtc: $0.startUtc, endUtc: $0.endUtc) }
                } ?? [(startUtc: startUtc, endUtc: endUtc)]
            for v in visible {
                for window in dark {
                    let from = max(v.from, window.startUtc)
                    let to = min(v.to, window.endUtc)
                    if to - from < 900 { continue }
                    let rise = v.rose && from == v.from
                    let set = v.sets && to == v.to
                    let lead = min(1200, (to - from) / 2)
                    let best = rise ? from + lead : set ? to - lead : (from + to) / 2
                    if s.id == .moon, try moonIlluminatedFraction(best) < minMoonFraction { continue }
                    shots.append(
                        Shot(
                            subject: s.id, unixUtc: best, spot: at, body: try bodyPosition(s.body, unixUtc: best, observer: at),
                            pathStartUtc: from, pathEndUtc: to, riseUtc: rise ? v.from : nil, setUtc: set ? v.to : nil))
                }
            }
        }
        return shots.sorted { $0.unixUtc < $1.unixUtc }
    }

    /// The declination of a direction, seen from a latitude.
    static func declinationDeg(_ d: Horizontal, latitudeDeg: Double) -> Double {
        let phi = latitudeDeg * .pi / 180
        let a = d.altitudeDeg * .pi / 180
        let z = d.azimuthDeg * .pi / 180
        return asin(min(1, max(-1, sin(phi) * sin(a) + cos(phi) * cos(a) * cos(z)))) * 180 / .pi
    }

    /// Why "I know my spot" found nothing, if the direction is out of the path of the subject.
    static func noMatchReason(_ subject: SubjectId, direction: Horizontal, at: Observer, startUtc: Double) throws -> String {
        let s = Subject.of(subject)
        let dec = declinationDeg(direction, latitudeDeg: at.latitudeDeg)
        var low = Double.infinity
        var high = -Double.infinity
        // Every 3 hours over a year: the moon changes its declination by at most 1.5° in that time.
        for t in stride(from: startUtc, through: startUtc + 365 * daysS, by: 3 * 3600) {
            let p = try bodyPosition(s.body, unixUtc: t, observer: at, options: BodyOptions(refraction: false))
            let d = declinationDeg(p, latitudeDeg: at.latitudeDeg)
            low = min(low, d)
            high = max(high, d)
        }
        let name = theSubject(subject)
        let range = String(format: "%.1f° to %.1f°", low, high)
        if dec < low - s.maxSeparationDeg || dec > high + s.maxSeparationDeg {
            return name.prefix(1).uppercased() + name.dropFirst() + " never comes to this direction in the next 12 months: the landmark is at the declination "
                + String(format: "%.1f°", dec)
                + ", and \(name) stays between \(range). Look from another side of the landmark, or from higher up."
        }
        if subject == .milkyWay {
            return "No dark night with the center of the Milky Way behind the landmark in the next 12 months."
        }
        return "No match in the next 12 months, although the landmark is in the path of \(name) (\(range)). "
            + "Another spot, a little to the side, can work."
    }

    // MARK: - The eclipses

    /// The next solar eclipses (10 years) and lunar eclipses (5 years), in time order.
    static func upcomingEclipses(_ startUtc: Double) throws -> [Eclipse] {
        let year = 365.25 * daysS
        let solar = try solarEclipses(startUtc: startUtc, endUtc: startUtc + 10 * year).map {
            Eclipse(
                solar: true, kind: $0.kind, peakUtc: $0.peakUtc, peakPlace: $0.peakPlace.latitudeDeg.isNaN ? nil : $0.peakPlace,
                lunar: nil)
        }
        let lunar = try lunarEclipses(startUtc: startUtc, endUtc: startUtc + 5 * year).map {
            Eclipse(solar: false, kind: $0.kind, peakUtc: $0.peakUtc, peakPlace: nil, lunar: $0)
        }
        return (solar + lunar).sorted { $0.peakUtc < $1.peakUtc }
    }

    /// What a place sees of an eclipse, or nil if it sees no part of a solar eclipse.
    static func localEclipse(_ e: Eclipse, at: Observer) throws -> LocalEclipse? {
        if let l = e.lunar {
            func phase(_ label: String, _ t: Double) throws -> Phase? {
                t.isNaN ? nil : Phase(label: label, unixUtc: t, altitudeDeg: try moonPosition(t, observer: at).altitudeDeg)
            }
            let peak = try phase("The peak", l.peakUtc)!
            let phases = try [
                phase("Into the penumbra", l.penumbralBeginUtc), phase("Into the umbra", l.partialBeginUtc),
                phase("The total phase begins", l.totalBeginUtc), peak, phase("The total phase ends", l.totalEndUtc),
                phase("Out of the umbra", l.partialEndUtc), phase("Out of the penumbra", l.penumbralEndUtc),
            ].compactMap { $0 }
            return LocalEclipse(
                kind: l.kind, coverage: l.obscuration, phases: phases, peak: peak, sunRadiusDeg: 0.2666, moonRadiusDeg: 0.26)
        }
        let found = try localSolarEclipses(observer: at, startUtc: e.peakUtc - daysS, endUtc: e.peakUtc + daysS)
        guard let local = found.first(where: { abs($0.peakUtc - e.peakUtc) < 6 * 3600 }) else { return nil }
        func phase(_ label: String, _ t: Double) throws -> Phase? {
            t.isNaN ? nil : Phase(label: label, unixUtc: t, altitudeDeg: try sunPosition(t, observer: at).altitudeDeg)
        }
        let name = local.kind == .annular ? "annular" : "total"
        let peak = try phase("The peak", local.peakUtc)!
        let phases = try [
            phase("First contact", local.partialBeginUtc), phase("The \(name) phase begins", local.totalBeginUtc), peak,
            phase("The \(name) phase ends", local.totalEndUtc), phase("Last contact", local.partialEndUtc),
        ].compactMap { $0 }
        // The radii from the contacts: at the first contact the discs touch outside (the sum of the
        // radii), at the second inside (the difference).
        func gap(_ t: Double) throws -> Double {
            Geo.angleBetweenDeg(
                try sunPosition(t, observer: at, options: SunOptions(refraction: false)),
                try moonPosition(t, observer: at, options: MoonOptions(refraction: false)))
        }
        let outside = try gap(local.partialBeginUtc)
        var sunRadius = 0.2666
        var moonRadius = outside - sunRadius
        if !local.totalBeginUtc.isNaN {
            let inside = try gap(local.totalBeginUtc)
            let total = local.kind == .total
            sunRadius = (total ? outside - inside : outside + inside) / 2
            moonRadius = (total ? outside + inside : outside - inside) / 2
        }
        return LocalEclipse(
            kind: local.kind, coverage: local.obscuration, phases: phases, peak: peak, sunRadiusDeg: sunRadius,
            moonRadiusDeg: moonRadius)
    }

    /// The part of the moon in the umbra at a time, for the photo: up from the entry into the umbra to
    /// the total phase (or to the peak of a partial eclipse), and down again. The penumbra dims a little.
    static func lunarUmbra(_ l: LunarEclipse, _ t: Double) -> Double {
        func ramp(_ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
        if l.partialBeginUtc.isNaN {
            return 0.12 * min(ramp(l.penumbralBeginUtc, l.peakUtc), 1 - ramp(l.peakUtc, l.penumbralEndUtc))
        }
        let total = !l.totalBeginUtc.isNaN
        let top = total ? 1 : l.obscuration
        let into = total ? l.totalBeginUtc : l.peakUtc
        let out = total ? l.totalEndUtc : l.peakUtc
        if t < into { return top * ramp(l.partialBeginUtc, into) }
        if t > out { return top * (1 - ramp(out, l.partialEndUtc)) }
        return top
    }

    /// The part of the area of the sun that the moon covers, from the angle between their centers and
    /// their radii: the area of the overlap of two discs, divided by the area of the sun.
    static func discCoverage(separationDeg d: Double, sunRadiusDeg r: Double, moonRadiusDeg m: Double) -> Double {
        if d >= r + m { return 0 }
        if d <= abs(m - r) { return m >= r ? 1 : m * m / (r * r) }
        // Near the touching distances, the rounding can put the arguments a little out of [-1, 1].
        func angle(_ x: Double) -> Double { acos(min(1, max(-1, x))) }
        let a = r * r * angle((d * d + r * r - m * m) / (2 * d * r))
        let b = m * m * angle((d * d + m * m - r * r) / (2 * d * m))
        let c = 0.5 * max(0, (-d + r + m) * (d + r - m) * (d - r + m) * (d + r + m)).squareRoot()
        return min(1, max(0, (a + b - c) / (.pi * r * r)))
    }
}
