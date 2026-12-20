import Almucantar
import SwiftUI

// The first-person photo of alidade: the sky in the light of the sun, the stars and the Milky Way, the
// sun or a planet, the moon in its phase, the terrain in layers from far to near, the label of the
// landmark, the frame of a lens, and the marks of a viewfinder. It is a port of the photo of the PWA
// and the website (web/shared/src/photo.ts), with the same colors. The core calculates all directions;
// this file only draws.

/// The direction in the center of the photo, and the azimuth range across its width.
struct PhotoView: Equatable, Sendable {
    var azimuthDeg, altitudeDeg, spanDeg: Double
}

/// All that a photo shows.
struct PhotoFrame: Sendable {
    /// The path of a body over some hours, with a label at each full hour.
    struct Track: Sendable {
        var points: [Horizontal] = []
        var ticks: [(direction: Horizontal, label: String)] = []
    }
    /// A body in addition to the moon: the sun or a planet.
    struct Body: Sendable {
        let sun: Bool
        let direction: Horizontal
        let label: String
    }
    struct Stars: Sendable {
        let data: StarData
        let directions: [Horizontal]
        let limitMag: Double
    }
    struct Dust: Sendable {
        let milkyWay: MilkyWay
        let directions: [Horizontal]
        /// From 0 to 1.
        let strength: Double
    }
    struct Pin: Sendable {
        let direction: Horizontal
        let title, detail: String
    }
    struct Hud: Sendable {
        let topLeft, topRight, bottom: String
    }
    struct SolarDiscs: Sendable {
        let sunRadiusDeg, moonRadiusDeg, coverage: Double
    }

    var view: PhotoView
    var sun: Horizontal
    var moon: Horizontal
    var moonFraction: Double
    /// The terrain in layers: 0 is the nearest ground, the last one the farthest.
    var terrain: [HorizonProfile]
    var track = Track()
    var body: Body?
    var stars: Stars?
    var dust: Dust?
    var pin: Pin?
    /// The focal length of the frame of the lens, or nil for no frame.
    var finderMm: Int?
    var hud: Hud?
    var solarEclipse: SolarDiscs?
    /// A lunar eclipse: the part of the moon in the umbra of the Earth, 0 to 1.
    var lunarUmbra = 0.0
}

/// The angle of view across the long side of a full-frame camera (36 × 24 mm).
func lensSpanDeg(_ focalMm: Int) -> Double { 2 * atan(18 / Double(focalMm)) * 180 / .pi }

private func rgb(_ r: Double, _ g: Double, _ b: Double) -> RGB { RGB(r: r, g: g, b: b) }

private func mix(_ a: RGB, _ b: RGB, _ t: Double) -> RGB {
    RGB(r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t)
}

private func clamp(_ v: Double) -> Double { min(1, max(0, v)) }

private func bell(_ x: Double, _ center: Double, _ width: Double) -> Double {
    exp(-((x - center) * (x - center)) / (2 * width * width))
}

/// The colors of the light of the photo.
private enum PhotoLight {
    static let ink = rgb(42, 31, 61)
    static let rose = rgb(138, 74, 85)
    static let cream = rgb(255, 243, 214)
    private static let belt = rgb(236, 168, 172)
    private static let shadow = rgb(84, 82, 130)

    /// The sky at the top and at the horizon, for an altitude of the sun: warmer than a real sky.
    private static let sky: [(sun: Double, top: RGB, low: RGB)] = [
        (-18, rgb(12, 10, 26), rgb(26, 21, 44)), (-12, rgb(22, 20, 48), rgb(56, 44, 80)),
        (-8, rgb(36, 36, 78), rgb(104, 78, 118)), (-5, rgb(56, 58, 108), rgb(176, 124, 146)),
        (-2, rgb(82, 94, 140), rgb(226, 164, 148)), (2, rgb(112, 138, 182), rgb(242, 196, 156)),
        (10, rgb(128, 168, 214), rgb(244, 222, 196)), (30, rgb(112, 160, 214), rgb(214, 230, 240)),
    ]

    private static func pair(_ sunDeg: Double) -> (top: RGB, low: RGB) {
        if sunDeg <= sky[0].sun { return (sky[0].top, sky[0].low) }
        for (a, b) in zip(sky, sky.dropFirst()) where sunDeg <= b.sun {
            let t = (sunDeg - a.sun) / (b.sun - a.sun)
            return (mix(a.top, b.top, t), mix(a.low, b.low, t))
        }
        return (sky.last!.top, sky.last!.low)
    }

    /// The color of the sky at an altitude. Opposite to the sun, in the twilight, the sky has the pink
    /// belt of Venus over the blue shadow of the Earth: the light of a moonrise at dusk.
    static func color(altitudeDeg: Double, sunDeg: Double, opposite: Double) -> RGB {
        let (top, low) = pair(sunDeg)
        var c = mix(low, top, pow(clamp(altitudeDeg / 42), 0.55))
        let strength = bell(sunDeg, -3.5, 2.6) * opposite
        if strength > 0.01 {
            let center = max(2, -sunDeg) + 4.5
            c = mix(c, belt, 0.5 * strength * bell(altitudeDeg, center, 3.6))
            c = mix(c, shadow, 0.45 * strength * clamp((center - 3 - altitudeDeg) / 4))
        }
        return c
    }

    /// The colors of a terrain layer: the far ones in the haze, the near ones dark.
    static func layer(depth: Double, sunDeg: Double, haze: RGB) -> (crest: RGB, foot: RGB) {
        let night = mix(rgb(58, 50, 84), rgb(16, 12, 26), depth)
        let dusk = mix(rgb(138, 114, 160), rgb(34, 24, 50), depth)
        let day = mix(rgb(168, 176, 198), rgb(58, 64, 74), depth)
        let base = sunDeg < -4 ? mix(night, dusk, clamp((sunDeg + 13) / 9)) : mix(dusk, day, clamp((sunDeg + 4) / 14))
        let hazed = mix(base, haze, 0.35 * (1 - depth))
        // Snow on the high and far terrain: the crest is lighter than the foot.
        let snow = mix(hazed, sunDeg > -8 ? rgb(236, 228, 240) : rgb(120, 116, 150), 0.3 * (1 - depth))
        return (snow, mix(hazed, rgb(10, 8, 18), 0.25 * depth))
    }
}

/// The sky of the live view from its top to its bottom, with the same colors as the photo.
func liveSky(center: Horizontal, heightDeg: Double, sun: Horizontal) -> Gradient {
    let opposite = (1 - cos(wrap180(center.azimuthDeg - sun.azimuthDeg) * .pi / 180)) / 2
    return Gradient(
        stops: (0...24).map { i in
            let part = Double(i) / 24
            let altitude = center.altitudeDeg + (0.5 - part) * heightDeg
            return .init(
                color: PhotoLight.color(altitudeDeg: altitude, sunDeg: sun.altitudeDeg, opposite: opposite).color, location: part)
        })
}

/// Draws a photo into a rectangle of a canvas. The caller clips to the rectangle.
struct PhotoPainter {
    let r: CGRect
    let f: PhotoFrame

    /// The points for each degree.
    private var k: Double { r.width / f.view.spanDeg }
    private func x(_ azimuthDeg: Double) -> Double { r.midX + wrap180(azimuthDeg - f.view.azimuthDeg) * k }
    private func y(_ altitudeDeg: Double) -> Double { r.midY - (altitudeDeg - f.view.altitudeDeg) * k }
    private func point(_ d: Horizontal) -> CGPoint { CGPoint(x: x(d.azimuthDeg), y: y(d.altitudeDeg)) }

    private func disc(_ c: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func radial(_ c: CGPoint, _ from: Double, _ to: Double, _ stops: [(Double, RGB, Double)]) -> GraphicsContext.Shading {
        .radialGradient(
            Gradient(stops: stops.map { .init(color: $0.1.color.opacity(clamp($0.2)), location: $0.0) }), center: c,
            startRadius: from, endRadius: to)
    }

    private func text(_ s: String, _ size: Double = 11, bold: Bool = false, _ color: RGB = PhotoLight.cream, _ alpha: Double = 0.9)
        -> Text
    {
        Text(s).font(.system(size: size, weight: bold ? .bold : .regular, design: .monospaced))
            .foregroundColor(color.color.opacity(alpha))
    }

    func draw(_ context: inout GraphicsContext) {
        let sunDeg = f.sun.altitudeDeg
        let opposite = (1 - cos(wrap180(f.view.azimuthDeg - f.sun.azimuthDeg) * .pi / 180)) / 2
        let all = Path(r)

        // The sky.
        let sky = (0...12).map { i -> Gradient.Stop in
            let part = Double(i) / 12
            let altitude = f.view.altitudeDeg + (0.5 - part) * r.height / k
            return .init(
                color: PhotoLight.color(altitudeDeg: altitude, sunDeg: sunDeg, opposite: opposite).color, location: part)
        }
        context.fill(
            all,
            with: .linearGradient(
                Gradient(stops: sky), startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
        // In a solar eclipse, the sky gets dark only when the moon covers most of the sun.
        let coverage = f.solarEclipse?.coverage ?? 0
        let dim = coverage > 0.8 ? pow((coverage - 0.8) / 0.2, 2) * 0.82 : 0
        if dim > 0 { context.fill(all, with: .color(rgb(14, 12, 30).color.opacity(dim))) }

        // The glow of the sun, also when it is just below the horizon.
        if sunDeg > -8, abs(wrap180(f.sun.azimuthDeg - f.view.azimuthDeg)) < f.view.spanDeg {
            let a = 0.55 * clamp((sunDeg + 8) / 8)
            context.fill(
                all,
                with: radial(
                    point(f.sun), 0, max(r.width, r.height) * 0.6,
                    [(0, rgb(255, 226, 180), a), (0.3, rgb(250, 190, 140), a * 0.35), (1, rgb(250, 190, 140), 0)]))
        }
        drawMilkyWay(&context)
        drawStars(&context)
        drawTrack(&context)
        if let eclipse = f.solarEclipse {
            drawSolarEclipse(&context, eclipse, dim: dim)
        } else {
            if let body = f.body { drawBody(&context, body) }
            if f.moonFraction > 0.01 && f.moon.altitudeDeg > -2 { drawMoon(&context) }
        }
        drawTerrain(&context, sunDeg: sunDeg, haze: PhotoLight.color(altitudeDeg: 1, sunDeg: sunDeg, opposite: opposite))

        // The vignette of a long lens: the corners a little darker.
        context.fill(
            all,
            with: radial(
                CGPoint(x: r.midX, y: r.midY), min(r.width, r.height) * 0.35, hypot(r.width, r.height) * 0.62,
                [(0, rgb(20, 12, 30), 0), (1, rgb(20, 12, 30), 0.38)]))
        if let pin = f.pin { drawPin(&context, pin) }
        if let focal = f.finderMm { drawFinder(&context, focal) }
        if let hud = f.hud { drawHud(&context, hud) }
    }

    /// A soft white cloud, for the Milky Way.
    private static let cloud: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { c in
        let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
        let center = CGPoint(x: 32, y: 32)
        c.cgContext.drawRadialGradient(
            CGGradient(colorsSpace: nil, colors: colors, locations: nil)!, startCenter: center, startRadius: 0, endCenter: center,
            endRadius: 32, options: [])
    }

    private func drawMilkyWay(_ context: inout GraphicsContext) {
        guard let dust = f.dust, dust.strength > 0.01 else { return }
        // The Milky Way adds its light to the sky.
        var c = context
        c.blendMode = .plusLighter
        let cloud = c.resolve(Image(uiImage: Self.cloud))
        let size = 2.6 * k
        // The grains of about the same brightness go into one path.
        var grains = [Path](repeating: Path(), count: 11)
        for (i, d) in dust.directions.enumerated() where d.altitudeDeg >= 0 {
            let p = point(d)
            guard r.insetBy(dx: -size, dy: -size).contains(p) else { continue }
            let a = dust.strength * dust.milkyWay.weight[i] * clamp(d.altitudeDeg / 12)
            if dust.milkyWay.cloud[i] {
                let s = size * (0.6 + 0.8 * Double((i * 7919) % 100) / 100)
                c.opacity = 0.065 * a
                c.draw(cloud, in: CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s))
            } else {
                grains[Int(clamp(a) * 10)].addRect(CGRect(x: p.x, y: p.y, width: 1, height: 1))
            }
        }
        c.opacity = 1
        for (i, path) in grains.enumerated() {
            c.fill(path, with: .color(rgb(236, 226, 246).color.opacity(0.05 * (Double(i) + 0.5))))
        }
    }

    private func drawStars(_ context: inout GraphicsContext) {
        guard let s = f.stars, s.limitMag >= 0.5 else { return }
        for (i, d) in s.directions.enumerated() {
            let mag = s.data.mag[i]
            // The stars are sorted by magnitude, the brightest first.
            if mag > s.limitMag { break }
            let p = point(d)
            guard d.altitudeDeg >= 0, r.contains(p) else { continue }
            let fade = clamp(0.3 + (s.limitMag - mag) / 1.5) * clamp(0.3 + d.altitudeDeg / 8)
            context.fill(disc(p, StarLook.radius(mag) * 0.8), with: .color(StarLook.color(s.data.bv[i]).color.opacity(fade)))
        }
    }

    /// The path of a body, dotted, with the hours.
    private func drawTrack(_ context: inout GraphicsContext) {
        var path = Path()
        var last: CGPoint?
        for d in f.track.points {
            let p = point(d)
            if let last, abs(p.x - last.x) < r.width { path.addLine(to: p) } else { path.move(to: p) }
            last = p
        }
        context.stroke(
            path, with: .color(PhotoLight.cream.color.opacity(0.85)),
            style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [1.5, 5]))
        for tick in f.track.ticks {
            let p = point(tick.direction)
            guard r.contains(p) else { continue }
            context.fill(disc(p, 2.6), with: .color(PhotoLight.cream.color.opacity(0.9)))
            context.draw(text(tick.label), at: CGPoint(x: p.x, y: p.y - 13))
        }
    }

    private func drawBody(_ context: inout GraphicsContext, _ b: PhotoFrame.Body) {
        let p = point(b.direction)
        if b.sun {
            context.fill(
                disc(p, 90),
                with: radial(
                    p, 0, 90, [(0, rgb(255, 246, 220), 0.95), (0.12, rgb(255, 220, 160), 0.6), (1, rgb(255, 200, 140), 0)]))
            context.fill(disc(p, max(7, 0.2666 * k)), with: .color(rgb(255, 250, 240).color))
        } else {
            context.fill(disc(p, 12), with: radial(p, 0, 12, [(0, rgb(255, 248, 230), 0.9), (1, rgb(255, 248, 230), 0)]))
            context.fill(disc(p, 2.6), with: .color(rgb(255, 253, 246).color))
        }
        context.draw(text(b.label.uppercased()), at: CGPoint(x: p.x + 12, y: p.y - 14), anchor: .leading)
    }

    private func drawMoon(_ context: inout GraphicsContext) {
        let m = point(f.moon)
        // The apparent radius of the moon is about 0.26°. In a wide view it stays visible.
        let radius = max(3.5, 0.259 * k)
        let warm = clamp((9 - f.moon.altitudeDeg) / 9)
        // The umbra of the Earth makes the moon dark and copper red: the light of all the sunsets.
        let umbra = clamp(f.lunarUmbra)
        let color = mix(mix(PhotoLight.cream, rgb(255, 200, 150), warm * 0.8), rgb(150, 52, 34), 0.88 * umbra)
        let light = f.moonFraction * (1 - 0.8 * umbra)
        context.fill(
            disc(m, radius * 7),
            with: radial(m, radius * 0.8, radius * 7, [(0, color, 0.38 * light), (0.35, color, 0.1 * light), (1, color, 0)]))
        // The dark part: a little earthshine.
        context.fill(disc(m, radius), with: .color(rgb(80, 70, 100).color.opacity(0.35)))

        // The lit part points to the sun.
        let toward = point(MoonPhase.towardSun(f.moon, f.sun))
        let angle = atan2(toward.y - m.y, toward.x - m.x)
        var lit = Path()
        lit.addLines(MoonPhase.litOutline(f.moonFraction, steps: 40))
        lit.closeSubpath()
        let place = CGAffineTransform(translationX: m.x, y: m.y).rotated(by: angle).scaledBy(x: radius, y: radius)
        lit = lit.applying(place)
        context.fill(lit, with: radial(m, 0, radius, [(0, mix(color, rgb(255, 255, 250), 0.4), 1), (1, color, 1)]))
        // A few soft seas, so the full moon looks like the moon and not like a disc.
        if radius > 14 {
            var c = context
            c.clip(to: lit)
            for (sx, sy, sr) in [(-0.25, -0.3, 0.28), (0.15, -0.35, 0.2), (0.25, 0.05, 0.22), (-0.1, 0.25, 0.16), (-0.45, 0.05, 0.14)] {
                c.fill(
                    disc(CGPoint(x: m.x + sx * radius, y: m.y + sy * radius), sr * radius),
                    with: .color(mix(color, rgb(170, 150, 150), 0.5).color.opacity(0.13)))
            }
        }
    }

    /// A solar eclipse: the sun at its true size, its corona at totality, and the dark moon on it.
    private func drawSolarEclipse(_ context: inout GraphicsContext, _ e: PhotoFrame.SolarDiscs, dim: Double) {
        let s = point(f.sun)
        // High in the sky, a degree of azimuth is short. The overlap of the discs needs the true distance.
        let across = wrap180(f.moon.azimuthDeg - f.sun.azimuthDeg) * cos(f.sun.altitudeDeg * .pi / 180)
        let m = CGPoint(x: s.x + across * k, y: y(f.moon.altitudeDeg))
        // In a wide view the discs stay visible: both grow by the same factor, and the moon moves away
        // from the sun by that factor, so the overlap looks as it is.
        let scale = max(1, 6 / (e.sunRadiusDeg * k))
        let rs = e.sunRadiusDeg * k * scale
        // The glow of the sun fades as the moon covers it; the corona appears at totality.
        context.fill(
            disc(s, rs * 9),
            with: radial(
                s, rs, rs * 9, [(0, rgb(255, 236, 200), 0.55 * max(1 - e.coverage, 0.05)), (1, rgb(255, 220, 170), 0)]))
        if dim > 0.4 {
            context.fill(
                disc(s, rs * 3.2),
                with: radial(
                    s, rs * 0.95, rs * 3.2,
                    [(0, rgb(240, 244, 255), 0.85 * dim), (0.35, rgb(220, 228, 255), 0.3 * dim), (1, rgb(220, 228, 255), 0)]))
        }
        context.fill(disc(s, rs), with: .color(rgb(255, 250, 240).color))
        context.fill(
            disc(CGPoint(x: s.x + (m.x - s.x) * scale, y: s.y + (m.y - s.y) * scale), e.moonRadiusDeg * k * scale),
            with: .color(rgb(18, 13, 28).color))
    }

    private func drawTerrain(_ context: inout GraphicsContext, sunDeg: Double, haze: RGB) {
        let layers = f.terrain.count
        for layer in stride(from: layers - 1, through: 0, by: -1) {
            let depth = layers > 1 ? 1 - Double(layer) / Double(layers - 1) : 1
            let (crest, foot) = PhotoLight.layer(depth: depth, sunDeg: sunDeg, haze: haze)
            var top = r.maxY - 1
            var ridge: [CGPoint] = []
            for px in stride(from: r.minX - 2, through: r.maxX + 2, by: 2) {
                let altitude = Horizon.altitude(f.terrain[layer], f.view.azimuthDeg + (px - r.midX) / k)
                // A part without terrain in this layer lies below the photo.
                let py = altitude.isFinite ? min(y(altitude), r.maxY + 2) : r.maxY + 2
                top = min(top, py)
                ridge.append(CGPoint(x: px, y: py))
            }
            var path = Path()
            path.addLines(ridge)
            // A thin light on the crest: the glow of the sky behind the ridge.
            let line = path
            path.addLine(to: CGPoint(x: r.maxX + 2, y: r.maxY + 2))
            path.addLine(to: CGPoint(x: r.minX - 2, y: r.maxY + 2))
            path.closeSubpath()
            context.fill(
                path,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: crest.color, location: 0),
                        .init(color: foot.color, location: min(1, 0.25 + 0.4 * (1 - depth))),
                        .init(color: mix(foot, rgb(8, 6, 14), 0.3).color, location: 1),
                    ]), startPoint: CGPoint(x: 0, y: max(r.minY, top)), endPoint: CGPoint(x: 0, y: r.maxY)))
            context.stroke(line, with: .color(mix(crest, PhotoLight.cream, 0.5).color.opacity(0.35 * (1 - depth * 0.6))))
        }
    }

    /// The label of the landmark: a ring on the summit and a tag above it.
    private func drawPin(_ context: inout GraphicsContext, _ pin: PhotoFrame.Pin) {
        let p = point(pin.direction)
        var marks = disc(p, 9)
        for (dx, dy) in [(0.0, 1.0), (-1.0, 0.0), (1.0, 0.0)] {
            marks.move(to: CGPoint(x: p.x + dx * 12, y: p.y + dy * 12))
            marks.addLine(to: CGPoint(x: p.x + dx * 18, y: p.y + dy * 18))
        }
        marks.move(to: CGPoint(x: p.x, y: p.y - 12))
        marks.addLine(to: CGPoint(x: p.x, y: p.y - 32))
        context.stroke(marks, with: .color(PhotoLight.cream.color.opacity(0.95)), lineWidth: 1.4)
        let title = context.resolve(text(pin.title, 12, bold: true, PhotoLight.ink, 1))
        let detail = context.resolve(text(pin.detail, 11, PhotoLight.rose, 1))
        let room = CGSize(width: 1000, height: 100)
        let width = max(title.measure(in: room).width, detail.measure(in: room).width) + 20
        context.fill(
            Path(CGRect(x: p.x - width / 2, y: p.y - 70, width: width, height: 38)),
            with: .color(rgb(255, 249, 238).color.opacity(0.94)))
        context.draw(title, at: CGPoint(x: p.x, y: p.y - 59))
        context.draw(detail, at: CGPoint(x: p.x, y: p.y - 43))
    }

    /// The frame of a lens on a full-frame camera (36 × 24 mm), with the parts outside darker.
    private func drawFinder(_ context: inout GraphicsContext, _ focalMm: Int) {
        let hw = atan(18 / Double(focalMm)) * 180 / .pi * k
        let hh = atan(12 / Double(focalMm)) * 180 / .pi * k
        let frame = CGRect(x: r.midX - hw, y: r.midY - hh, width: 2 * hw, height: 2 * hh)
        var outside = Path(r)
        outside.addRect(frame)
        context.fill(outside, with: .color(rgb(14, 10, 22).color.opacity(0.45)), style: FillStyle(eoFill: true))
        context.stroke(Path(frame), with: .color(PhotoLight.cream.color.opacity(0.8)), lineWidth: 1.2)
        var thirds = Path()
        for t in [1.0 / 3, 2.0 / 3] {
            thirds.move(to: CGPoint(x: frame.minX + frame.width * t, y: frame.minY))
            thirds.addLine(to: CGPoint(x: frame.minX + frame.width * t, y: frame.maxY))
            thirds.move(to: CGPoint(x: frame.minX, y: frame.minY + frame.height * t))
            thirds.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + frame.height * t))
        }
        context.stroke(thirds, with: .color(PhotoLight.cream.color.opacity(0.2)))
        context.draw(text("\(focalMm) MM · 36 × 24"), at: CGPoint(x: frame.minX, y: frame.maxY + 12), anchor: .leading)
    }

    /// The marks and the texts of a viewfinder.
    private func drawHud(_ context: inout GraphicsContext, _ hud: PhotoFrame.Hud) {
        let inset = 14.0
        context.stroke(
            FinderCorners(arm: 18, inset: inset).path(in: r), with: .color(PhotoLight.cream.color.opacity(0.75)), lineWidth: 1.5)
        context.draw(text(hud.topLeft), at: CGPoint(x: r.minX + inset + 10, y: r.minY + inset + 10), anchor: .leading)
        if r.width >= 350 {
            context.draw(text(hud.topRight), at: CGPoint(x: r.maxX - inset - 10, y: r.minY + inset + 10), anchor: .trailing)
        }
        // The data strip at the bottom, like the display of a camera.
        context.fill(
            Path(CGRect(x: r.minX, y: r.maxY - 30, width: r.width, height: 30)),
            with: .color(rgb(14, 10, 22).color.opacity(0.42)))
        context.draw(text(hud.bottom), at: CGPoint(x: r.midX, y: r.maxY - 15))
    }
}
