import Almucantar
import CoreLocation
import Observation
import SwiftUI

// The state of alidade and its screens. The start page is one sentence: what, behind what, from where. Each
// underlined word opens a sheet, and the dates follow the sentence at once. Every way ends in the shot: the
// first-person photo from the spot, with the terrain, the landmark, and the subject.

/// The screens on top of the start page.
enum Screen: Hashable {
    /// The line of the spots at a moment.
    case spots(moment: Double)
    case shot(Shot)
    case shotMap(Shot)
    /// The shot in first person through the camera.
    case live(Shot, unixUtc: Double)
    case eclipse(Eclipse)
    /// The kept shots and places.
    case kept
}

/// The first word of the sentence: one subject, everything in the sky of a place, or an eclipse.
enum What: String, Codable {
    case subject, eclipse
    /// The stored name is the one of an earlier version.
    case everything = "anything"
}

/// The words of the sentence that open a sheet.
enum Word: String, Identifiable, CaseIterable {
    case what, landmark, place, days
    var id: String { rawValue }
}

/// The choices of the user (kept on the device) and the loaded data.
@MainActor @Observable
final class Model {
    var path: [Screen] = []
    /// The open sheet of the sentence.
    var sheet: Word?
    var what = What.everything { didSet { save() } }
    /// The subject is over the horizon with all its peaks, not behind the landmark.
    var overHorizon = true { didSet { save() } }
    /// The sentence ends in "wherever it works": the app looks for the spot.
    var wherever = false { didSet { save() } }
    /// The spot is the location of the device, so the sentence says "where I am".
    var spotIsHere = false { didSet { save() } }
    /// The app can look where the phone is. If not, "where I am" is only an old place, so the sentence has its name.
    private(set) var followsPhone = false
    /// The days of a plan over the horizon: from a time (nil for now), and how many.
    var startUtc: Double?
    var days = 14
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
    private var loaded = false
    /// The bands of the horizons that are ready, by the key of the place.
    private var progress: [String: Int] = [:]
    @ObservationIgnored private let device = DeviceLocation()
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
        // Not in the choices of version 0.1.0.
        var what: What?
        var wherever, spotIsHere, overHorizon: Bool?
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
            what = scene.what
            overHorizon = scene.what != .subject
            sheet = scene.sheet
            if scene.keeps, let shot = ScreenshotScene.moonShot() {
                (favoriteShots, favoritePlaces) = ([shot], [ScreenshotScene.ridge])
            }
        } else if let data = defaults.data(forKey: Self.choicesKey),
            let choices = try? JSONDecoder().decode(Choices.self, from: data)
        {
            subject = choices.subject
            landmark = choices.landmark
            extraM = choices.extraM
            spot = choices.spot
            what = choices.what ?? (landmark != nil ? .subject : .everything)
            overHorizon = choices.overHorizon ?? (what != .subject)
            wherever = choices.wherever ?? false
            spotIsHere = choices.spotIsHere ?? false
            followsPhone = device.allowed
        }
    }

    /// Now, in seconds since 1970. All screens take the time from here.
    var now: Double { scene?.nowUtc ?? Date().timeIntervalSince1970 }

    private func save() {
        guard scene == nil else { return }
        let choices = Choices(
            subject: subject, landmark: landmark, extraM: extraM, spot: spot, what: what, wherever: wherever, spotIsHere: spotIsHere,
            overHorizon: overHorizon)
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
        loaded = true
        await followDevice()
    }

    /// "Where I am" follows the phone: after a start at another place, the spot is there. It never asks.
    func followDevice() async {
        guard scene == nil, loaded else { return }
        await followDevice(allowed: device.allowed) { await self.device.findIfAllowed() }
    }

    func followDevice(allowed: Bool, find: () async -> Here?) async {
        followsPhone = allowed
        guard allowed, spotIsHere, let last = spot?.observer else { return }
        let found = await find()
        // The user can choose another place during the search.
        guard spotIsHere, spot?.observer == last else { return }
        followsPhone = found != nil
        guard let phone = found, !phone.isAt(last) else { return }
        spot = Point(phone.observer, name: nameNear(phone.observer))
        Task { await loadGround(\.spot) }
    }

    // MARK: - The plan

    // Not each combination of the words has an answer. The last change of the user wins.

    /// Chooses the first word. A landmark needs one subject.
    func choose(_ what: What, _ subject: SubjectId? = nil) {
        if let subject { self.subject = subject }
        self.what = what
        if what != .subject { (overHorizon, wherever) = (true, false) }
    }

    func chooseHorizon() { (overHorizon, wherever) = (true, false) }

    func chooseLandmark() {
        overHorizon = false
        if what != .subject { what = .subject }
    }

    /// The line of the spots starts at the landmark.
    func chooseWherever() {
        chooseLandmark()
        wherever = true
    }

    // MARK: - The places

    /// The time zone of a place: all dates and times of a shot use the zone of its spot.
    func timeZone(at: Observer?) -> TimeZone {
        if scene != nil { return ScreenshotScene.timeZone }
        return at.flatMap { baseMap?.timeZone(at: $0) } ?? .current
    }

    func setSpot(_ at: Observer, name: String? = nil, here: Bool = false) {
        spot = Point(at, name: name ?? nameNear(at))
        spotIsHere = here
        if here { followsPhone = true }
        wherever = false
        Task { await loadGround(\.spot) }
    }

    /// Sets the landmark to the highest point within `radiusM` of a tap.
    func setLandmark(_ at: Observer, radiusM: Double) async {
        landmark = Point(at, name: nameNear(at))
        chooseLandmark()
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

    /// The landmark in a sentence.
    var landmarkName: String {
        guard let landmark else { return "a landmark" }
        return landmark.label ?? (landmark.name.isEmpty ? "my landmark" : "a peak near \(landmark.name)")
    }

    /// The name of the landmark for a shot.
    var landmarkTitle: String {
        guard let landmark else { return "Landmark" }
        return landmark.label ?? (landmark.name.isEmpty ? "Your landmark" : "Landmark near \(landmark.name)")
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

/// Where the phone is, with the accuracy of its location in metres.
struct Here: Equatable {
    /// The user is at the spot of a shot within this distance, or within the accuracy if that is larger.
    static let nearM = 300.0

    let observer: Observer
    let accuracyM: Double

    func distanceM(to spot: Observer) -> Double { Geo.distanceM(from: observer, to: spot) }
    func isAt(_ spot: Observer) -> Bool { distanceM(to: spot) <= max(Self.nearM, accuracyM) }
}

/// The location of the device, once and only when the user asks for it.
@MainActor
final class DeviceLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<Here?, Never>] = []
    private var timeout: Task<Void, Never>?

    /// Asks for the permission if it is necessary. Nil without a permission or a location.
    func find() async -> Here? {
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
            guard waiting.count == 1 else { return }
            manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            manager.delegate = self
            // Asks here: a delegate that comes after the manager does not always get the first authorization.
            request()
        }
    }

    /// The user allowed the location before.
    var allowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

    /// The location without a question: nil if the user did not allow it before.
    func findIfAllowed() async -> Here? { allowed ? await find() : nil }

    private func request() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
            // Indoors, the system can search for a long time. Then the user chooses a place instead.
            timeout?.cancel()
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(15))
                if !Task.isCancelled { self?.finish(nil) }
            }
        default: finish(nil)
        }
    }

    private func finish(_ at: Here?) {
        timeout?.cancel()
        waiting.forEach { $0.resume(returning: at) }
        waiting = []
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in if !self.waiting.isEmpty { self.request() } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let at = locations.last.map {
            Here(
                observer: Observer(latitudeDeg: $0.coordinate.latitude, longitudeDeg: $0.coordinate.longitude),
                accuracyM: max(0, $0.horizontalAccuracy))
        }
        Task { @MainActor in self.finish(at) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
