import Almucantar
import Foundation

// The frame of the photo of a shot at a time, with a lens and a pan, and the formats of the numbers.
// The Android app builds the same frame (Frames.kt).

/// The pan of the photo: the change of the direction of the view, and a zoom of the view.
struct Pan: Equatable, Sendable {
    var azimuthDeg = 0.0
    var altitudeDeg = 0.0
    var zoom = 1.0
}

/// The stars and the Milky Way of the photos, loaded once.
struct Sky: Sendable {
    let stars: StarData
    let milkyWay: MilkyWay

    static func load() async -> Sky? {
        guard let url = Bundle.main.url(forResource: "stars", withExtension: "json"), let data = try? Data(contentsOf: url),
            let stars = try? StarData.decode(data)
        else { return nil }
        return Sky(stars: stars, milkyWay: .create())
    }
}

extension Shot {
    static let lenses = [24, 50, 135, 300, 600]

    /// The lens that shows the shot best.
    var defaultLensMm: Int { eclipse != nil ? 600 : target != nil ? 300 : 24 }

    /// The path of the subject, every 5 minutes, with a mark at each full hour of the place.
    func track(_ timeZone: TimeZone) -> PhotoFrame.Track {
        let body = Subject.of(subject).body
        func at(_ t: Double) -> Horizontal? { try? bodyPosition(body, unixUtc: t, observer: spot) }
        return PhotoFrame.Track(
            points: stride(from: pathStartUtc, through: pathEndUtc, by: 300).compactMap(at),
            ticks: fullHours(from: pathStartUtc, to: pathEndUtc, timeZone).compactMap { t in
                at(t).map { ($0, PlaceTime.time(t, timeZone)) }
            })
    }

    /// The span of the view of the photo: a little wider than the lens, so its frame shows.
    static func spanDeg(focalMm: Int, thumb: Bool, pan: Pan) -> Double {
        lensSpanDeg(focalMm) * (thumb ? 1 : 1.3) / pan.zoom
    }

    /// The view of the photo: on the landmark, or on the subject alone at the time of the shot.
    func view(focalMm: Int, thumb: Bool = false, pan: Pan = Pan()) -> PhotoView {
        let center = target?.direction ?? body
        let span = Self.spanDeg(focalMm: focalMm, thumb: thumb, pan: pan)
        // A subject alone: the horizon stays in the lower part of the photo, if the subject is low
        // enough for that. An eclipse aims at the sun or the moon.
        let altitude =
            eclipse != nil
            ? center.altitudeDeg
            : target != nil
                ? max(center.altitudeDeg, -1) + span * 0.12
                // 0.15 of the width keeps a high subject inside a photo of 3:2.
                : max(span * 0.22, center.altitudeDeg - span * 0.15)
        return PhotoView(
            azimuthDeg: center.azimuthDeg + pan.azimuthDeg, altitudeDeg: min(89, max(-30, altitude + pan.altitudeDeg)),
            spanDeg: span)
    }

    /// The photo at the time `t`. A small photo (`thumb`) has no stars and no marks.
    func frame(_ horizon: Horizon, at t: Double, focalMm: Int, thumb: Bool = false, timeZone: TimeZone, sky: Sky?) throws
        -> PhotoFrame
    {
        let s = Subject.of(subject)
        let sun = try sunPosition(t, observer: spot)
        let moon = try moonPosition(t, observer: spot)
        let now = try bodyPosition(s.body, unixUtc: t, observer: spot)
        let sunDeg = Light(t, at: spot).sunDeg
        let limit = StarLook.limitingMagnitude(sunDeg)
        let fraction = try moonIlluminatedFraction(t)
        var f = PhotoFrame(
            view: view(focalMm: focalMm, thumb: thumb), sun: sun, moon: moon, moonFraction: fraction, terrain: horizon.bands,
            track: track(timeZone))
        if s.id != .moon && s.id != .milkyWay {
            f.body = PhotoFrame.Body(sun: s.id == .sun, direction: now, label: s.name)
        }
        if let sky, sunDeg < -8 {
            if !thumb {
                f.stars = PhotoFrame.Stars(
                    data: sky.stars, directions: try starPositions(sky.stars.catalog, unixUtc: t, observer: spot), limitMag: limit)
            }
            if s.id == .milkyWay {
                f.dust = PhotoFrame.Dust(
                    milkyWay: sky.milkyWay, directions: try starPositions(sky.milkyWay.catalog, unixUtc: t, observer: spot),
                    strength: min(1, max(0, (limit - 3.5) / 2.5)))
            }
        }
        if let here = eclipse {
            if let lunar = here.event.lunar {
                f.lunarUmbra = Search.lunarUmbra(lunar, t)
            } else {
                f.solarEclipse = PhotoFrame.SolarDiscs(
                    sunRadiusDeg: here.local.sunRadiusDeg, moonRadiusDeg: here.local.moonRadiusDeg, coverage: covered(at: t))
            }
        }
        if thumb { return f }
        if let target {
            let height = target.elevationM.map { String(format: "%.0f M · ", $0) } ?? ""
            f.pin = PhotoFrame.Pin(
                direction: target.direction, title: target.name.uppercased(), detail: height + km(target.distanceM).uppercased())
        }
        f.finderMm = focalMm
        f.hud = PhotoFrame.Hud(
            topLeft: "AZ \(deg(now.azimuthDeg)) · ALT \(deg(now.altitudeDeg))",
            topRight: s.id == .moon ? "MOON \(percent(fraction))" : s.name.uppercased(),
            bottom: PlaceFormat.dateTime(t, timeZone).uppercased())
        return f
    }

    /// The part of the sun that the moon covers at a time, or of the moon in the umbra.
    func covered(at t: Double) -> Double {
        guard let here = eclipse else { return 0 }
        if let lunar = here.event.lunar { return Search.lunarUmbra(lunar, t) }
        guard let sun = try? sunPosition(t, observer: spot), let moon = try? moonPosition(t, observer: spot) else { return 0 }
        return Search.discCoverage(
            separationDeg: Geo.angleBetweenDeg(sun, moon), sunRadiusDeg: here.local.sunRadiusDeg,
            moonRadiusDeg: here.local.moonRadiusDeg)
    }

    /// The rows of data at the time `t`: on the screen of the shot and on its card.
    func rows(at t: Double, focalMm: Int, timeZone: TimeZone, groundM: Double?) -> [DataRow] {
        let s = Subject.of(subject)
        let now = (try? bodyPosition(s.body, unixUtc: t, observer: spot)) ?? body
        let totality = eclipse?.event.solar == true && eclipse?.local.kind == .total && covered(at: t) >= 0.999
        let lit = subject == .moon ? " · \(moonWord((try? moonIlluminatedFraction(t)) ?? 0))" : ""
        var rows = [
            DataRow("When", PlaceFormat.dateTime(t, timeZone)),
            DataRow("Light", totality ? "Totality: the sky is dark" : Light(t, at: spot).label),
            DataRow(s.name, "\(deg(now.azimuthDeg)) · \(deg(now.altitudeDeg)) up\(lit)"),
            DataRow("From", place(spot, digits: 5) + (groundM.map { String(format: " · %.0f m", $0) } ?? "")),
        ]
        if let target {
            rows.append(
                DataRow(
                    "Landmark",
                    "\(km(target.distanceM)) · \(deg(target.direction.azimuthDeg)) · \(deg(target.direction.altitudeDeg, 2)) up"))
        }
        if let here = eclipse {
            rows.append(DataRow(here.event.solar ? "Covered now" : "In the umbra now", percent(covered(at: t))))
            rows += here.local.phases.map {
                DataRow($0.label, "\(PlaceTime.time($0.unixUtc, timeZone)) · \(deg($0.altitudeDeg)) up")
            }
        }
        if let riseUtc { rows.append(DataRow("Rises", "\(PlaceTime.time(riseUtc, timeZone)) over the terrain")) }
        if let setUtc { rows.append(DataRow("Sets", "\(PlaceTime.time(setUtc, timeZone)) behind the terrain")) }
        rows.append(DataRow("Lens", "\(focalMm) mm · \(deg(lensSpanDeg(focalMm))) wide"))
        return rows
    }
}

/// A row of data under a photo, like the EXIF data of a camera.
struct DataRow: Identifiable, Equatable {
    let label, value: String
    var id: String { label }
    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }
}

/// The full hours of the wall clock of a time zone, in Unix seconds. A zone can have an offset of 30 or
/// 45 minutes, so a full hour in UTC is not always a full hour there.
func fullHours(from startUtc: Double, to endUtc: Double, _ timeZone: TimeZone) -> [Double] {
    // The offsets of all time zones are whole quarter hours.
    stride(from: (startUtc / 900).rounded(.up) * 900, through: endUtc, by: 900).filter {
        (Int($0) + timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: $0))) % 3600 == 0
    }
}

// MARK: - The formats

enum PlaceFormat {
    private static func style(_ timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(timeZone: timeZone).weekday(.abbreviated).day().month(.abbreviated).year()
    }

    /// For example "Tue 24 Nov 2026", in the format of the locale.
    static func date(_ unix: Double, _ timeZone: TimeZone) -> String {
        Date(timeIntervalSince1970: unix).formatted(style(timeZone))
    }

    /// For example "24 Nov", for a sentence.
    static func shortDate(_ unix: Double, _ timeZone: TimeZone) -> String {
        Date(timeIntervalSince1970: unix).formatted(Date.FormatStyle(timeZone: timeZone).day().month(.abbreviated))
    }

    static func dateTime(_ unix: Double, _ timeZone: TimeZone) -> String {
        Date(timeIntervalSince1970: unix).formatted(style(timeZone).hour().minute())
    }
}

func km(_ m: Double) -> String { String(format: m < 10_000 ? "%.2f km" : "%.1f km", m / 1000) }

func deg(_ d: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f°", d) }

func percent(_ f: Double) -> String { "\(Int((min(1, max(0, f)) * 100).rounded())) %" }

func place(_ at: Observer, digits: Int = 4) -> String {
    String(format: "%.\(digits)f°, %.\(digits)f°", at.latitudeDeg, at.longitudeDeg)
}
