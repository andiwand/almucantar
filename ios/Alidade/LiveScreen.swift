import Almucantar
import SwiftUI

/// The live view of a shot: the terrain of the spot, the path of the subject with the full hours, the
/// subject at the time of the slider, and the landmark, in the direction that the phone points to. An
/// arrow at the border leads to the subject. With the camera, the same overlay lies on the camera image.
/// The view is true at the spot. Without motion sensors (the simulator), drag to look around.
struct LiveScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    let shot: Shot
    @StateObject private var motion = MotionTracker()
    @State private var minute: Double
    @State private var horizon: Horizon?
    @State private var terrain: [[Horizontal]] = []
    @State private var cameraOn = false
    @State private var camera: Almucantar.Camera?
    @State private var device = DeviceLocation()
    @State private var here: Observer?
    @State private var look: Horizontal
    @State private var lookStart: Horizontal?

    /// The horizontal field of view without the camera, in portrait and landscape.
    private static let fovPortraitDeg = 60.0
    private static let fovLandscapeDeg = 90.0
    /// The radius of the disc of the sun and the moon.
    private static let discRadiusDeg = 0.265

    init(shot: Shot, unixUtc: Double) {
        self.shot = shot
        _minute = State(initialValue: ((unixUtc - shot.pathStartUtc) / 60).rounded())
        _look = State(initialValue: shot.body)
    }

    var body: some SwiftUI.View {
        let t = shot.pathStartUtc + minute.rounded() * 60
        let body = (try? bodyPosition(Subject.of(shot.subject).body, unixUtc: t, observer: shot.spot)) ?? shot.body
        GeometryReader { geometry in
            // The canvas and the camera ignore the safe area, so the view uses the full screen.
            let insets = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom)
            let view = makeView(size)
            let track = shot.track(model.timeZone(at: shot.spot))
            ZStack(alignment: .bottom) {
                Color(red: 0.043, green: 0.059, blue: 0.118).ignoresSafeArea()
                if cameraOn { CameraView { camera = $0 }.ignoresSafeArea() }
                Canvas { context, _ in draw(&context, view, body: body, track: track) }
                    .ignoresSafeArea()
                    .gesture(drag(size))
                panel(t, body).printed(padding: 14).frame(maxWidth: 560).padding(12)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onAppear {
            motion.observer = shot.spot
            motion.start()
            // The user holds the phone up and watches the sky, so the screen stays on.
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            motion.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .task {
            let h = await model.horizon(at: shot.spot)
            horizon = h
            terrain = TerrainHorizon.lines(h.skyline)
        }
        .task { here = await device.find() }
    }

    private func makeView(_ size: CGSize) -> Almucantar.View {
        let fov = size.width < size.height ? Self.fovPortraitDeg : Self.fovLandscapeDeg
        let drawn =
            (try? cameraFromFov(width: size.width, height: size.height, horizontalFovDeg: fov)) ?? Almucantar.Camera()
        if motion.available, let q = motion.deviceToFrame {
            return Almucantar.View(
                deviceToEnu: q, screenRotation: SkyOrientation.screenRotation(), headingOffsetDeg: motion.shownOffsetDeg,
                camera: cameraOn ? (camera ?? drawn) : drawn)
        }
        return Almucantar.View(
            deviceToEnu: SkyOrientation.upright(azimuthDeg: look.azimuthDeg, pitchDeg: look.altitudeDeg), camera: drawn)
    }

    private func drag(_ size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard !motion.available else { return }
                let start = lookStart ?? look
                lookStart = start
                let degrees = (size.width < size.height ? Self.fovPortraitDeg : Self.fovLandscapeDeg) / size.width
                look = Horizontal(
                    azimuthDeg: wrap360(start.azimuthDeg - value.translation.width * degrees),
                    altitudeDeg: min(85, max(-85, start.altitudeDeg + value.translation.height * degrees)))
            }
            .onEnded { _ in lookStart = nil }
    }

    private func panel(_ t: Double, _ body: Horizontal) -> some SwiftUI.View {
        let zone = model.timeZone(at: shot.spot)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Title(shot.title, .title3)
                Spacer()
                Chip(text: "Camera", active: cameraOn) { cameraOn.toggle() }
            }
            HStack {
                Text(PlaceTime.time(t, zone)).font(.system(.body, design: .monospaced)).foregroundStyle(Shade.ink)
                Slider(value: $minute, in: 0...max(1, ((shot.pathEndUtc - shot.pathStartUtc) / 60).rounded())) {
                    Text("The time")
                }
            }
            Text(
                "\(Subject.of(shot.subject).name) \(deg(body.azimuthDeg, 0)) · \(deg(body.altitudeDeg)) up · "
                    + PlaceFormat.date(t, zone)
            )
            .font(.system(.caption, design: .monospaced)).foregroundStyle(Shade.inkSoft)
            Muted(status, .footnote)
        }
    }

    /// Where the phone is, and how good the heading is.
    private var status: String {
        let distance = here.map { Geo.distanceM(from: $0, to: shot.spot) }
        let place =
            switch distance {
            case nil: "The view is true at the spot."
            case let d? where d < 300: "You are at the spot."
            // Far away, a decimal of a kilometer tells nothing.
            case let d? where d >= 100_000: String(format: "You are %.0f km from the spot.", d / 1000)
            case let d?: "You are \(km(d)) from the spot."
            }
        if !motion.available { return "\(place) No motion sensors: drag to look around." }
        return place + String(format: " Heading ±%.0f°.", motion.estimate.varianceDeg2.squareRoot())
    }

    private func draw(_ context: inout GraphicsContext, _ view: Almucantar.View, body: Horizontal, track: PhotoFrame.Track) {
        func disc(_ at: CGPoint, _ r: Double, _ color: Color) {
            context.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
        }
        func text(_ s: String, _ size: Double, bold: Bool = true) -> Text {
            Text(s).font(.system(size: size, weight: bold ? .bold : .regular)).foregroundColor(.white)
        }
        // The horizon, the terrain of the spot, and the cardinal points.
        if let line = try? horizonLine(view) {
            context.stroke(SkyDrawing.path(line), with: .color(.white.opacity(terrain.isEmpty ? 0.7 : 0.3)))
        }
        if !cameraOn {
            SkyDrawing.fillTerrain(&context, view, lines: terrain, color: Color(red: 0.055, green: 0.086, blue: 0.078).opacity(0.72))
        }
        for line in terrain {
            guard let parts = try? projectLine(view, line) else { continue }
            context.stroke(
                SkyDrawing.path(parts), with: .color(Color(red: 0.667, green: 0.824, blue: 0.627).opacity(0.85)), lineWidth: 1.5)
        }
        for (azimuth, label) in [(0.0, "N"), (90, "E"), (180, "S"), (270, "W")] {
            SkyDrawing.label(&context, view, Horizontal(azimuthDeg: azimuth, altitudeDeg: 0), text(label, 14), gap: 12)
        }

        // The path of the subject, with a mark and the time at each full hour.
        if let parts = try? projectLine(view, track.points) {
            context.stroke(SkyDrawing.path(parts), with: .color(Shade.apricot), lineWidth: 2)
        }
        for tick in track.ticks {
            guard let at = SkyDrawing.point(view, tick.direction) else { continue }
            disc(at, 3, Shade.apricot)
            SkyDrawing.label(&context, view, tick.direction, text(tick.label, 11, bold: false), gap: 12)
        }

        // The landmark.
        if let target = shot.target, let at = SkyDrawing.point(view, target.direction) {
            disc(at, 3, .white)
            SkyDrawing.label(&context, view, target.direction, text("\(target.name)\n│", 12), gap: 24)
        }

        // The subject at the time of the slider: the disc at its true size, at least a dot.
        if let at = SkyDrawing.point(view, body) {
            let color: Color =
                shot.subject == .sun
                ? Color(red: 1, green: 0.878, blue: 0.541)
                : shot.subject == .moon ? Color(red: 0.878, green: 0.902, blue: 0.941) : .white
            let radius = max(6, view.camera.fx * Self.discRadiusDeg * .pi / 180)
            disc(at, radius * 2.2, color.opacity(0.25))
            disc(at, radius, color)
            SkyDrawing.label(&context, view, body, text(Subject.of(shot.subject).name, 13), gap: radius + 14)
        }
        let middle = ScreenPoint(x: view.camera.width / 2, y: view.camera.height / 2)
        if let center = try? unproject(view, middle),
            let (edge, direction) = SkyDrawing.edgeIndicator(view, from: center, to: body)
        {
            SkyDrawing.drawArrow(&context, at: edge, direction: direction, color: Shade.apricot)
        }
    }
}
