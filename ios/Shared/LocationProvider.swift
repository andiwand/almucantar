import CoreLocation
import Foundation
import Almucantar

/// The last place, in UserDefaults, so the app starts at that place also offline and without a
/// location permission.
struct StoredPlace: Codable, Equatable {
    var latitudeDeg: Double
    var longitudeDeg: Double
    var name: String
    /// The IANA name of the time zone of the place.
    var timeZone: String
    /// The user dropped the place on the map. A device location does not replace it.
    var manual: Bool
    /// The accuracy of a device location in metres, or nil for a manual place.
    var accuracyM: Double?

    static let key = "place"

    static func load(from defaults: UserDefaults) -> StoredPlace? {
        guard let data = defaults.data(forKey: key), let place = try? JSONDecoder().decode(StoredPlace.self, from: data),
            place.latitudeDeg.isFinite, place.longitudeDeg.isFinite, TimeZone(identifier: place.timeZone) != nil
        else { return nil }
        return place
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// The place of the app: the device location (an accuracy of 100 m), a place
/// that the user dropped on the map (manual), or the last place. Without any of them, the place is
/// the most probable place (`ProbablePlace`: the main city of the time zone or of the country of the
/// device). A manual place stays until the user chooses the device location again. The times use
/// the time zone of the place.
@MainActor
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// Vienna, for the demo mode of the store screenshots. It is not a fallback.
    static let demoObserver = Observer(latitudeDeg: 48.2082, longitudeDeg: 16.3738)

    @Published private(set) var observer: Observer
    @Published private(set) var text: String
    @Published private(set) var timeZone = TimeZone.current
    /// The user dropped the place on the map.
    @Published private(set) var manual = false
    /// The place is not the most probable place: it is a device location, a manual place, or the
    /// last place. The terrain and the landmark alignment need it.
    @Published private(set) var hasPlace = false
    /// The horizontal accuracy of the device location in metres, or nil for a manual place and the
    /// most probable place.
    @Published private(set) var accuracyM: Double?
    /// A message for the user, for example when the device location fails.
    @Published var notice: String?
    /// True from the tap on "Use my location" to its answer, also if the answer is the same one again.
    @Published private(set) var asking = false

    /// The user said no to the location, so only the settings can change it.
    var denied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }

    private let manager = CLLocationManager()
    private let defaults: UserDefaults
    /// False in a demo mode, and in an app that keeps its own places.
    private var stores = true
    /// The place of a demo mode stays.
    private var fixed = false
    /// True after "Use my location": the next device location replaces also a manual place.
    private var wantsDevice = false
    /// The device gave a location in this run of the app, so a later failure is no problem for the user.
    private var located = false

    /// With `loadsStoredPlace` false (for example in a demo mode), the provider starts without the
    /// stored place.
    init(defaults: UserDefaults = .standard, loadsStoredPlace: Bool = true) {
        self.defaults = defaults
        stores = loadsStoredPlace
        let probable = ProbablePlace.find(lines: ProbablePlace.bundledLines())
        observer = probable.observer
        text = probable.city.map { "\($0) · no location" } ?? "No location"
        super.init()
        if loadsStoredPlace, let place = StoredPlace.load(from: defaults) { apply(place) }
    }

    /// A demo mode, for example of the store screenshots: Vienna in `timeZone`, without a request
    /// for the location and without the stored place.
    func startDemo(timeZone: TimeZone) {
        stores = false
        fixed = true
        observer = Self.demoObserver
        text = "Vienna"
        self.timeZone = timeZone
        manual = false
        hasPlace = false
        accuracyM = 50
    }

    /// The location of the phone that the caller knows, with its accuracy, for an app that keeps its own places. The
    /// provider does not store it.
    func use(_ observer: Observer, accuracyM: Double, name: String = "", timeZone: TimeZone) {
        stores = false
        apply(
            StoredPlace(
                latitudeDeg: observer.latitudeDeg, longitudeDeg: observer.longitudeDeg, name: name, timeZone: timeZone.identifier,
                manual: false, accuracyM: accuracyM))
    }

    /// Updates the device location if the user already allowed it. It never asks for the permission.
    func start() {
        // The alignment with a landmark needs a place that is good to some 100 m.
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        // The system calls `locationManagerDidChangeAuthorization` for a new delegate.
        if manager.delegate == nil { manager.delegate = self } else { requestIfAllowed() }
    }

    private func requestIfAllowed() {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        case .notDetermined: if wantsDevice { manager.requestWhenInUseAuthorization() }
        default: if wantsDevice { fail() }
        }
    }

    /// The place for a small button: the name, without the coordinates.
    var shortName: String {
        Self.townName(text)
    }

    /// The name of the nearest town, without "near" and the coordinates.
    nonisolated static func townName(_ text: String) -> String {
        let name = text.range(of: " · ").map { String(text[..<$0.lowerBound]) } ?? text
        return name.hasPrefix("near ") ? String(name.dropFirst(5)) : name
    }

    /// Sets a place that the user chose on the map or in the search.
    func drop(_ observer: Observer, name: String, timeZone: TimeZone) {
        let place = StoredPlace(
            latitudeDeg: observer.latitudeDeg, longitudeDeg: observer.longitudeDeg, name: name,
            timeZone: timeZone.identifier, manual: true)
        wantsDevice = false
        asking = false
        apply(place)
        save(place)
    }

    /// Asks for the device location. The next device location replaces also a manual place; until
    /// then, the place stays.
    func useDeviceLocation() {
        notice = nil
        wantsDevice = true
        asking = true
        start()
    }

    private func apply(_ place: StoredPlace) {
        observer = Observer(latitudeDeg: place.latitudeDeg, longitudeDeg: place.longitudeDeg)
        text = place.name
        timeZone = TimeZone(identifier: place.timeZone) ?? .current
        manual = place.manual
        accuracyM = place.accuracyM
        hasPlace = true
    }

    private func save(_ place: StoredPlace) {
        if stores { place.save(to: defaults) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            // A place that the user dropped stays, until the user chooses "Use my location".
            if (self.manual && !self.wantsDevice) || self.fixed { return }
            self.wantsDevice = false
            self.asking = false
            self.located = true
            self.notice = nil
            let c = location.coordinate
            let place = StoredPlace(
                latitudeDeg: c.latitude, longitudeDeg: c.longitude,
                name: String(format: "%.3f°, %.3f° · ±%.0f m", c.latitude, c.longitude, location.horizontalAccuracy),
                // The device location is where the device is, so the zone of the device applies.
                timeZone: TimeZone.current.identifier, manual: false, accuracyM: location.horizontalAccuracy)
            self.apply(place)
            self.save(place)
            // The name of the nearest place is easier to read than the coordinates.
            guard let near = try? await BaseMapStore.shared.load().nearestPlace(to: self.observer), self.text == place.name
            else { return }
            var named = place
            named.name = "\(near.name) · \(place.name)"
            self.apply(named)
            self.save(named)
        }
    }

    private func fail() {
        if !hasPlace {
            notice = "There is no location. Choose a place instead."
        } else if wantsDevice {
            notice = "No location: the place stays (\(shortName))."
        } else if !manual && !located {
            notice = "No location: the app uses the last place (\(shortName))."
        }
        wantsDevice = false
        asking = false
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.fail() }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.requestIfAllowed() }
    }
}
