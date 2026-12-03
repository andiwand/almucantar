import Almucantar
import CoreLocation
import Observation
import SwiftUI

// The state of alidade and its screens. Every way through the app ends in the shot: the first-person
// photo from the spot, with the terrain, the landmark, and the subject.
//
// - "From where I am": the place and the days, then the sky of the place (each subject over the real
//   horizon) and the shots behind the peaks of its horizon.
// - "I have a landmark": the subject, the landmark on the map, then "I know my spot" (the dates) or
//   "Find me a spot" (a moment, then the line of the spots on the map).
// - "An eclipse": the next eclipses, the path of the shadow on the map of the Earth, and the shot.

/// The screens on top of the start page.
enum Screen: Hashable {
    enum Purpose { case dates, place, eclipse }

    case subject, landmark, from, dates, moments, when, eclipses
    case spot(Purpose)
    case spots(moment: Double)
    /// The shots of the place from a time (nil for now) for some days.
    case place(startUtc: Double?, days: Int)
    case shot(Shot)
    case shotMap(Shot)
    /// The shot in first person through the camera.
    case live(Shot, unixUtc: Double)
    case eclipse(Eclipse)
}

/// The choices of the user (kept on the device) and the loaded data.
@MainActor @Observable
final class Model {
    var path: [Screen] = []
    var subject = SubjectId.moon { didSet { save() } }
    var landmark: Point? { didSet { save() } }
    /// The height of a building on the landmark.
    var extraM = 0 { didSet { save() } }
    var spot: Point? { didSet { save() } }

    private(set) var baseMap: BaseMap?
    private(set) var sky: Sky?
    private(set) var favoritePlaces: [Point] = []
    private(set) var favoriteShots: [Shot] = []
    /// False until `load` has read the favorites, so a change cannot overwrite them.
    private var favoritesLoaded = false
    /// The bands of the horizons that are ready, by the key of the place.
    private var progress: [String: Int] = [:]
    @ObservationIgnored private var horizons: [String: Task<Horizon, Never>] = [:]

    /// The demo mode of the store screenshots has a fixed time, and does not read or write the choices.
    private let scene: ScreenshotScene?
    private let defaults: UserDefaults
    /// The most probable place, for a map without a choice of the user.
    let probablePlace = ProbablePlace.find(lines: ProbablePlace.bundledLines()).observer

    private struct Choices: Codable {
        var subject: SubjectId
        var landmark: Point?
        var extraM: Int
        var spot: Point?
    }
    private static let choicesKey = "state-v1"
    private static let favoritesKey = "favorites-v1"

    init(scene: ScreenshotScene? = nil, defaults: UserDefaults = .standard) {
        self.scene = scene
        self.defaults = defaults
        // The observers of the properties (save) do not run in an init for the first value of a stored
        // property; a save here would write the same choices again.
        if let scene {
            landmark = ScreenshotScene.glockner
            spot = ScreenshotScene.ridge
            path = scene.path
        } else if let data = defaults.data(forKey: Self.choicesKey),
            let choices = try? JSONDecoder().decode(Choices.self, from: data)
        {
            subject = choices.subject
            landmark = choices.landmark
            extraM = choices.extraM
            spot = choices.spot
        }
    }

    /// Now, in seconds since 1970. All screens take the time from here.
    var now: Double { scene?.nowUtc ?? Date().timeIntervalSince1970 }

    private func save() {
        guard scene == nil else { return }
        let choices = Choices(subject: subject, landmark: landmark, extraM: extraM, spot: spot)
        if let data = try? JSONEncoder().encode(choices) { defaults.set(data, forKey: Self.choicesKey) }
    }

    /// Loads the stars, the base map, and the favorites.
    func load() async {
        guard !favoritesLoaded else { return }
        async let sky = Sky.load()
        async let map = try? BaseMapStore.shared.load()
        if scene == nil, let data = defaults.data(forKey: Self.favoritesKey),
            let stored = try? JSONDecoder().decode(Favorites.self, from: data)
        {
            favoritePlaces = stored.places
            // An eclipse in a favorite needs a search of the core.
            favoriteShots = await inBackground { stored.shots.compactMap { $0.shot() } } ?? []
        }
        favoritesLoaded = true
        self.sky = await sky
        baseMap = await map
        // The heights that were not available the last time (offline).
        await loadGround(\.landmark)
        await loadGround(\.spot)
    }

    // MARK: - The places

    /// The time zone of a place: all dates and times of a shot use the zone of its spot.
    func timeZone(at: Observer?) -> TimeZone {
        if scene != nil { return ScreenshotScene.timeZone }
        return at.flatMap { baseMap?.timeZone(at: $0) } ?? .current
    }

    func setSpot(_ at: Observer, name: String? = nil) {
        spot = Point(at, name: name ?? nameNear(at))
        Task { await loadGround(\.spot) }
    }

    /// Sets the landmark to the highest point within `radiusM` of a tap.
    func setLandmark(_ at: Observer, radiusM: Double) async {
        landmark = Point(at, name: nameNear(at))
        let top = await Grids.shared.summit(near: at, radiusM: radiusM) ?? at
        // Another tap can come first.
        guard landmark?.observer == at else { return }
        landmark = Point(top, name: nameNear(at))
        await loadGround(\.landmark)
    }

    private func nameNear(_ at: Observer) -> String { baseMap?.nearestPlace(to: at)?.name ?? "" }

    private func loadGround(_ point: ReferenceWritableKeyPath<Model, Point?>) async {
        guard let at = self[keyPath: point]?.observer, self[keyPath: point]?.groundM == nil else { return }
        let ground = await Grids.shared.ground(at)
        if self[keyPath: point]?.observer == at, let ground { self[keyPath: point]?.groundM = ground }
    }

    // MARK: - The horizons

    private func key(_ at: Observer) -> String { Point(at, name: "").key }

    /// The bands of the horizon of a place that are ready.
    func progress(at: Observer) -> Int { progress[key(at)] ?? 0 }

    /// The horizon of a place, calculated once.
    func horizon(at: Observer) async -> Horizon {
        let k = key(at)
        let task =
            horizons[k]
            ?? Task {
                await Horizon.compute(at) { done in Task { @MainActor in self.progress[k] = done } }
            }
        horizons[k] = task
        let horizon = await task.value
        // Without all tiles (offline), the next call tries again.
        if !horizon.complete { horizons[k] = nil }
        return horizon
    }

    // MARK: - The favorites

    func isFavorite(_ p: Point) -> Bool { favoritePlaces.contains { $0.key == p.key } }

    func isFavorite(_ s: Shot) -> Bool { favoriteShots.contains(s) }

    func toggleFavorite(_ p: Point) {
        guard favoritesLoaded else { return }
        if isFavorite(p) { favoritePlaces.removeAll { $0.key == p.key } } else { favoritePlaces.insert(p, at: 0) }
        saveFavorites()
    }

    func toggleFavorite(_ s: Shot) {
        guard favoritesLoaded else { return }
        if isFavorite(s) { favoriteShots.removeAll { $0 == s } } else { favoriteShots.insert(s, at: 0) }
        saveFavorites()
    }

    private func saveFavorites() {
        guard scene == nil else { return }
        let stored = Favorites(places: favoritePlaces, shots: favoriteShots.map(StoredShot.init))
        if let data = try? JSONEncoder().encode(stored) { defaults.set(data, forKey: Self.favoritesKey) }
    }
}

/// Runs a calculation of the core in the background. Nil if it fails.
func inBackground<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async -> T? {
    try? await Task.detached(priority: .userInitiated, operation: work).value
}

/// The location of the device, once and only when the user asks for it.
@MainActor
final class DeviceLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<Observer?, Never>] = []

    /// Asks for the permission if it is necessary. Nil without a permission or a location.
    func find() async -> Observer? {
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
            guard waiting.count == 1 else { return }
            manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            // The delegate gets the authorization at once, and again after the answer of the user.
            manager.delegate = self
            if manager.authorizationStatus != .notDetermined { request() }
        }
    }

    private func request() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: finish(nil)
        }
    }

    private func finish(_ at: Observer?) {
        waiting.forEach { $0.resume(returning: at) }
        waiting = []
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in if !self.waiting.isEmpty { self.request() } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let at = locations.last.map { Observer(latitudeDeg: $0.coordinate.latitude, longitudeDeg: $0.coordinate.longitude) }
        Task { @MainActor in self.finish(at) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
