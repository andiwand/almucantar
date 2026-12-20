import Almucantar
import SwiftUI

/// The bright look of the day of Sonnseite, the same as the PWA (web/sonnseite/app): the sky view
/// in the colors of the height of the sun, with dark labels by day. The panels are the dark glass of all sky
/// views (`skyGlass()`).
enum SunLook {
    /// A color from its hex value, for example 0x1f2633.
    static func hex(_ value: UInt32, _ opacity: Double = 1) -> Color {
        Color(
            .sRGB, red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255,
            blue: Double(value & 0xff) / 255, opacity: opacity)
    }

    /// The labels on a bright sky.
    static let ink = hex(0x1f2633)
    /// The vertical line and the ring of the crosshair on a bright sky.
    static let helper = hex(0x1f4f8f)
    /// The light halo of a dark label on a bright sky.
    static let halo = Color.white.opacity(0.85)

    /// The sky view without the camera: a sky in the colors of the height of the sun, a glow
    /// around the sun, and the ground below the horizon, light by day. The PWA has the same
    /// drawing (`drawSkyView`).
    static func drawSkyView(_ context: inout GraphicsContext, view: Almucantar.View, sun: Horizontal?, size: CGSize) {
        let altitude = sun?.altitudeDeg ?? -90
        let (top, low) = DemoSkyDrawing.skyColors(altitude)
        let day = min(1, max(0, (altitude + 6) / 12))
        let full = Path(CGRect(origin: .zero, size: size))
        // The horizon below the middle of the screen gives the end of the gradient.
        let middle = try? unproject(view, ScreenPoint(x: size.width / 2, y: size.height / 2))
        let azimuth = middle.map { $0.azimuthDeg.isFinite ? $0.azimuthDeg : 180 } ?? 180
        let horizon = SkyDrawing.point(view, Horizontal(azimuthDeg: azimuth, altitudeDeg: 0))
        let zenith = SkyDrawing.point(view, Horizontal(azimuthDeg: azimuth, altitudeDeg: 60))
        let y1 = horizon?.y ?? size.height
        let y0 = min(zenith?.y ?? 0, y1 - 1)
        context.fill(
            full,
            with: .linearGradient(
                Gradient(colors: [DemoSkyDrawing.color(top), DemoSkyDrawing.color(low)]),
                startPoint: CGPoint(x: 0, y: y0), endPoint: CGPoint(x: 0, y: y1)))
        if let sun, sun.altitudeDeg > -10, let s = SkyDrawing.point(view, sun) {
            let strength = min(1, (sun.altitudeDeg + 10) / 14)
            context.fill(
                full,
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: DemoSkyDrawing.color((255, 220, 150), 0.45 * strength), location: 0),
                        .init(color: DemoSkyDrawing.color((255, 180, 90), 0.12 * strength), location: 0.35),
                        .init(color: DemoSkyDrawing.color((255, 180, 90), 0), location: 1),
                    ]), center: s, startRadius: 0, endRadius: max(size.width, size.height) * 0.6))
        }
        // The ground: each piece of the horizon line, moved far toward the nadir, closes the area
        // below it.
        var direction = CGPoint(x: 0, y: 1)
        if let horizon, let below = SkyDrawing.point(view, Horizontal(azimuthDeg: azimuth, altitudeDeg: -30)) {
            let length = hypot(below.x - horizon.x, below.y - horizon.y)
            if length > 1 { direction = CGPoint(x: (below.x - horizon.x) / length, y: (below.y - horizon.y) / length) }
        }
        let far = (size.width + size.height) * 2
        var ground = Path()
        for line in (try? horizonLine(view)) ?? [] where line.count >= 2 {
            ground.move(to: CGPoint(x: line[0].x, y: line[0].y))
            for p in line.dropFirst() { ground.addLine(to: CGPoint(x: p.x, y: p.y)) }
            for p in line.reversed() { ground.addLine(to: CGPoint(x: p.x + direction.x * far, y: p.y + direction.y * far)) }
            ground.closeSubpath()
        }
        context.fill(ground, with: .color(DemoSkyDrawing.color(DemoSkyDrawing.mix((10, 14, 22), (214, 204, 186), day))))
    }
}
