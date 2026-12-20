import Almucantar
import Foundation

// The places and the shots that the user keeps, as they are stored on the device. A shot is stored with
// all its fields, except the eclipse: the app stores the time of its peak and finds the eclipse again.

/// A place that the user tapped, with the height of the ground once it is known.
struct Point: Codable, Hashable, Sendable {
    var latitudeDeg, longitudeDeg: Double
    var name: String
    var groundM: Double?
    /// The name that the user gave, for example "Großglockner".
    var label: String?

    init(_ at: Observer, name: String, groundM: Double? = nil) {
        latitudeDeg = at.latitudeDeg
        longitudeDeg = at.longitudeDeg
        self.name = name
        self.groundM = groundM
    }

    var observer: Observer { Observer(latitudeDeg: latitudeDeg, longitudeDeg: longitudeDeg) }

    func site(aboveM: Double) -> Site? {
        groundM.map { Site(latitudeDeg: latitudeDeg, longitudeDeg: longitudeDeg, elevationM: $0 + aboveM) }
    }

    /// The same place gives the same key: the latitude and the longitude to about 1 m.
    var key: String { String(format: "%.5f|%.5f", latitudeDeg, longitudeDeg) }
}

struct StoredShot: Codable {
    struct StoredTarget: Codable {
        var place: Point
        var azimuthDeg, altitudeDeg, distanceM: Double
    }
    struct StoredEclipse: Codable {
        var solar: Bool
        var peakUtc: Double
    }

    var subject: SubjectId
    var unixUtc: Double
    var spot: Point
    var target: StoredTarget?
    var separationDeg, azimuthDeg, altitudeDeg, pathStartUtc, pathEndUtc: Double
    var riseUtc, setUtc: Double?
    var eclipse: StoredEclipse?

    init(_ s: Shot) {
        subject = s.subject
        unixUtc = s.unixUtc
        spot = Point(s.spot, name: "")
        target = s.target.map {
            StoredTarget(
                place: Point($0.place, name: $0.name, groundM: $0.elevationM), azimuthDeg: $0.direction.azimuthDeg,
                altitudeDeg: $0.direction.altitudeDeg, distanceM: $0.distanceM)
        }
        separationDeg = s.separationDeg
        azimuthDeg = s.body.azimuthDeg
        altitudeDeg = s.body.altitudeDeg
        pathStartUtc = s.pathStartUtc
        pathEndUtc = s.pathEndUtc
        riseUtc = s.riseUtc
        setUtc = s.setUtc
        eclipse = s.eclipse.map { StoredEclipse(solar: $0.event.solar, peakUtc: $0.event.peakUtc) }
    }

    /// The shot, or nil if the core does not find its eclipse again. Call it in the background.
    func shot() -> Shot? {
        var here: EclipseHere?
        if let eclipse {
            guard
                let event = try? Search.upcomingEclipses(eclipse.peakUtc - Search.daysS).first(where: {
                    $0.solar == eclipse.solar && abs($0.peakUtc - eclipse.peakUtc) < 600
                }), let local = try? Search.localEclipse(event, at: spot.observer)
            else { return nil }
            here = EclipseHere(event: event, local: local)
        }
        return Shot(
            subject: subject, unixUtc: unixUtc, spot: spot.observer,
            target: target.map {
                Target(
                    direction: Horizontal(azimuthDeg: $0.azimuthDeg, altitudeDeg: $0.altitudeDeg), name: $0.place.name,
                    distanceM: $0.distanceM, elevationM: $0.place.groundM, place: $0.place.observer)
            }, separationDeg: separationDeg, body: Horizontal(azimuthDeg: azimuthDeg, altitudeDeg: altitudeDeg),
            pathStartUtc: pathStartUtc, pathEndUtc: pathEndUtc, riseUtc: riseUtc, setUtc: setUtc, eclipse: here)
    }
}

/// The favorites as stored: the places and the shots, the newest first.
struct Favorites: Codable {
    var places: [Point] = []
    var shots: [StoredShot] = []
}
