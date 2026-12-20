import Almucantar
import SwiftUI

/// A fixed scene of the alignment for a debug build on the simulator, which has no sensors and no camera:
/// the launch argument `-LineUpDemo <scene>` (`aim`, `hold`, `sun`, `cloud`, `star`, `tap`, `landmark`, `ridge`, or
/// `live`). `live` is `sun` with 60 orientations per second, as on a phone, and the UI test needs its lock. The
/// heading is 11° off, and a drawn sky replaces the camera image. `tap` (a star) and `landmark` wait for the tap "It's
/// in the ring". A release build always gives nil.
struct LineUpDemo {
    let name: String
    /// 20 September 2026, 15:00, or 18 December 2026, 21:30, in Vienna.
    let unixUtc: Double
    /// The error of the heading that the hold corrects.
    static let offsetDeg = 11.0

    static let current: LineUpDemo? = {
        #if DEBUG
            switch UserDefaults.standard.string(forKey: "LineUpDemo") {
            case let name? where ["star", "tap"].contains(name): return LineUpDemo(name: name, unixUtc: 1_797_625_800)
            case let name? where ["aim", "hold", "sun", "cloud", "landmark", "ridge", "live"].contains(name):
                return LineUpDemo(name: name, unixUtc: 1_789_909_200)
            default: return nil
            }
        #else
            return nil
        #endif
    }()

    func target(_ list: [LineUpTarget]) -> LineUpTarget? {
        switch name {
        case "ridge": .ridge
        case "landmark": .landmark
        case "star", "tap": list.first { if case .bright = $0 { true } else { false } }
        default: list.first
        }
    }

    private var night: Bool { name == "star" || name == "tap" }
    /// The user has tapped "It's in the ring".
    var tapped: Bool { name == "star" }
    /// The landmark that the user chose: a tower, some kilometres to the southwest.
    func landmark(from o: Observer) -> Observer? {
        name == "landmark" ? Observer(latitudeDeg: o.latitudeDeg - 0.06, longitudeDeg: o.longitudeDeg - 0.06) : nil
    }

    /// The phone points at the target (or a little beside it), with the heading error.
    @MainActor
    func start(_ motion: MotionTracker, observer: Observer, bright: [BrightObject]) {
        let scene = LineUpTargets.Scene(
            sun: try? sunPosition(unixUtc, observer: observer), moon: try? moonPosition(unixUtc, observer: observer), bright: bright)
        let at =
            landmark(from: observer).map { Horizontal(azimuthDeg: Geo.bearingDeg(from: observer, to: $0), altitudeDeg: 11) }
            ?? (night ? LineUpTargets.star(scene)?.direction : scene.sun)
        guard let at else { return }
        let beside = name == "aim" ? 9.0 : 0
        motion.startDemo(
            deviceToFrame: SkyOrientation.upright(
                azimuthDeg: at.azimuthDeg - Self.offsetDeg + beside, pitchDeg: name == "ridge" ? 8 : at.altitudeDeg),
            headingSigmaDeg: 12, live: name == "live")
    }

    /// Where the camera finds the sun, or nil.
    func detection(truth: Horizontal, progress: Double) -> Horizontal? {
        if night || name == "landmark" || name == "cloud" && progress > 0.4 { return nil }
        return Horizontal(azimuthDeg: truth.azimuthDeg - Self.offsetDeg + .random(in: -0.2...0.2), altitudeDeg: truth.altitudeDeg)
    }

    /// The scenes of a hold that stops stay as they are, for a screenshot.
    func frozen(_ hold: AimHold) -> Bool {
        name == "cloud" && hold.state == .lost || ["hold", "star"].contains(name) && hold.progress > 0.55
    }

    func draw(_ context: inout GraphicsContext, view: Almucantar.View, size: CGSize) {
        let full = Path(CGRect(origin: .zero, size: size))
        let colors: [Color] =
            night
            ? [Color(red: 0.03, green: 0.04, blue: 0.09), Color(red: 0.12, green: 0.14, blue: 0.2)]
            : [Color(red: 0.25, green: 0.5, blue: 0.78), Color(red: 0.8, green: 0.86, blue: 0.9)]
        context.fill(full, with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.75)))
        // The real target: where the phone points, or beside it.
        if name != "ridge", name != "landmark", let c = try? unproject(view, ScreenPoint(x: view.camera.cx, y: view.camera.cy)) {
            let d = Horizontal(azimuthDeg: c.azimuthDeg - (name == "aim" ? 9 : 0), altitudeDeg: c.altitudeDeg)
            if let at = SkyDrawing.point(view, d) {
                let r = night ? 22.0 : 110
                context.fill(
                    Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)),
                    with: .radialGradient(
                        Gradient(colors: [.white, .white.opacity(0.25), .clear]), center: at, startRadius: night ? 1 : 12, endRadius: r))
                if name == "cloud" {
                    for (x, y, w) in [(-70.0, 8.0, 120.0), (-10, -22, 130), (40, 10, 120), (-30, 18, 140)] {
                        context.fill(
                            Path(ellipseIn: CGRect(x: at.x + x - w / 2, y: at.y + y - w / 4, width: w, height: w / 2)),
                            with: .color(Color(white: 0.92)))
                    }
                }
            }
        }
        for line in Self.ridge(offsetDeg: -Self.offsetDeg) {
            SkyDrawing.fillTerrain(&context, view, lines: [line], color: Color(red: 0.27, green: 0.34, blue: 0.42))
        }
        if name == "landmark" {
            // The tower, with its top in the ring.
            let c = CGPoint(x: view.camera.cx, y: view.camera.cy)
            var tower = Path()
            tower.addLines([CGPoint(x: c.x, y: c.y - 14), CGPoint(x: c.x + 7, y: c.y + 6), CGPoint(x: c.x - 7, y: c.y + 6)])
            tower.addRect(CGRect(x: c.x - 5, y: c.y + 6, width: 10, height: 60))
            context.fill(tower, with: .color(Color(red: 0.2, green: 0.25, blue: 0.32)))
        }
    }

    /// A made-up ridge, turned by `offsetDeg`.
    static func ridge(offsetDeg: Double) -> [[Horizontal]] {
        let points = (0..<360).map { i -> Horizontal in
            Horizontal(azimuthDeg: (Double(i) + offsetDeg + 360).truncatingRemainder(dividingBy: 360), altitudeDeg: altitude(Double(i)))
        }
        .sorted { $0.azimuthDeg < $1.azimuthDeg }
        return [points]
    }

    static var profile: HorizonProfile {
        HorizonProfile(
            azimuthStepDeg: 1, altitudeDeg: (0..<360).map { altitude(Double($0)) }, distanceM: Array(repeating: 10_000, count: 360))
    }

    private static func altitude(_ azimuthDeg: Double) -> Double {
        let a = azimuthDeg * .pi / 180
        return 7 + 2.6 * sin(5 * a + 1) + 1.6 * sin(13 * a) + 0.7 * sin(31 * a + 2)
    }
}
