import Almucantar
import Foundation

/// A fixed state of the app for a store screenshot (see screenshots/README.md): the time, the choices,
/// and the screens, as if the user had made them. The example is the one of the website: the full moon
/// of 24 November 2026 behind the Großglockner, seen from a ridge above Kals
/// (web/alidade/site/src/shot.json). The terrain comes from the network, as in the normal app.
struct ScreenshotScene {
    let path: [Screen]
    var what = What.subject
    var sheet: Word?
    /// The shot and its spot are kept.
    var keeps = false
    /// "Now" of all scenes, 6 November 2026 at noon: some weeks before the full moon behind the summit.
    let nowUtc = 1_793_962_800.0

    static let timeZone = TimeZone(identifier: "Europe/Vienna")!
    static let glockner: Point = {
        var p = Point(Observer(latitudeDeg: 47.07457, longitudeDeg: 12.69434), name: "Großglockner", groundM: 3798)
        p.label = "Großglockner"
        return p
    }()
    static let ridge = Point(
        Observer(latitudeDeg: 47.045689, longitudeDeg: 12.607105), name: "Kals am Großglockner", groundM: 2482.1)
    /// The center of the full moon on the summit.
    private static let moonriseUtc = 1_795_536_480.1

    static func of(_ name: String) -> ScreenshotScene? {
        switch name {
        case "01-home": return ScreenshotScene(path: [])
        case "02-dates": return ScreenshotScene(path: [], what: .everything)
        case "03-shot": return moonShot().map { ScreenshotScene(path: [.shot($0)]) }
        case "04-eclipses": return ScreenshotScene(path: [], what: .eclipse)
        // Not for the store: the live view 24 minutes before the shot.
        case "05-live": return moonShot().map { ScreenshotScene(path: [.live($0, unixUtc: $0.unixUtc - 24 * 60)]) }
        // Not for the store, for a look at the other screens.
        case "06-kept": return ScreenshotScene(path: [.kept], keeps: true)
        case "07-what": return ScreenshotScene(path: [], sheet: .what)
        default: return nil
        }
    }

    static func moonShot() -> Shot? {
        guard let eye = ridge.site(aboveM: eyeHeightM), let top = glockner.site(aboveM: 0),
            let target = try? Search.target(from: eye, to: top, name: "Großglockner"),
            let moon = try? bodyPosition(.moon, unixUtc: moonriseUtc, observer: ridge.observer)
        else { return nil }
        return Shot(
            subject: .moon, unixUtc: moonriseUtc, spot: ridge.observer, target: target, body: moon,
            pathStartUtc: moonriseUtc - Search.aroundS, pathEndUtc: moonriseUtc + Search.aroundS)
    }
}

/// The demo mode for the store screenshots. It exists only in debug builds: the UI test starts the app
/// with the launch argument `-AlidadeScreenshot <screen>`, and `UserDefaults` reads it.
enum ScreenshotMode {
    /// The accessibility identifier that the UI test waits for.
    static let readyIdentifier = "alidade-screenshot-ready"

    static let scene: ScreenshotScene? = {
        #if DEBUG
            return UserDefaults.standard.string(forKey: "AlidadeScreenshot").flatMap(ScreenshotScene.of)
        #else
            return nil
        #endif
    }()
}
