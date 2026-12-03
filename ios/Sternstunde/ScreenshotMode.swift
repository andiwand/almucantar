import Almucantar
import Foundation

/// One screen of the store screenshots: the time, the view, the selected object, and the red light.
/// See screenshots/README.md for the table that the Android app uses too.
struct ScreenshotScene {
    /// The local time in Europe/Vienna.
    let year, month, day, hour, minute: Int
    /// The view: the back camera to the azimuth, pitched up.
    let azimuthDeg, pitchDeg: Double
    var selected: Selection?
    var red = false

    enum Selection {
        case star(String)
        case milkyWay
    }

    static let timeZone = TimeZone(identifier: "Europe/Vienna")!

    /// The instant of the scene.
    var date: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.timeZone
        return calendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// The selected object in the star data.
    func target(_ stars: StarData) -> Target? {
        switch selected {
        case .star(let name): stars.names.first { $0.value == name }.map { .star($0.key) }
        case .milkyWay: .galacticCenter
        case nil: nil
        }
    }

    static let scenes: [String: ScreenshotScene] = [
        "01-night": ScreenshotScene(
            year: 2026, month: 12, day: 18, hour: 21, minute: 30, azimuthDeg: 140, pitchDeg: 28),
        "02-tap": ScreenshotScene(
            year: 2026, month: 12, day: 18, hour: 21, minute: 30, azimuthDeg: 140, pitchDeg: 28,
            selected: .star("Betelgeuse")),
        "03-milkyway": ScreenshotScene(
            year: 2026, month: 8, day: 12, hour: 22, minute: 30, azimuthDeg: 190, pitchDeg: 18,
            selected: .milkyWay),
        "04-red": ScreenshotScene(
            year: 2026, month: 10, day: 10, hour: 21, minute: 0, azimuthDeg: 0, pitchDeg: 35, red: true),
    ]
}

/// The demo mode for the store screenshots. It exists only in debug builds: the UI test starts
/// the app with the launch argument `-SternstundeScreenshot <screen>`, and `UserDefaults` reads it.
/// A release build always gives nil, so the app works as usual.
enum ScreenshotMode {
    /// The accessibility identifier that the UI test waits for.
    static let readyIdentifier = "sternstunde-screenshot-ready"

    static let scene: ScreenshotScene? = {
        #if DEBUG
            guard let name = UserDefaults.standard.string(forKey: "SternstundeScreenshot") else { return nil }
            return ScreenshotScene.scenes[name]
        #else
            return nil
        #endif
    }()
}
