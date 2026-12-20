import Almucantar
import SwiftUI

/// The live view of a shot: the terrain of the spot, the path of the subject with the full hours, the
/// subject at the time of the slider, and the landmark, in the direction that the phone points to. An
/// arrow at the border leads to the subject. With the camera, the same overlay lies on the camera image. The
/// compass starts the alignment, and the bubble counts the minutes to the shot. The time follows the clock until the
/// user moves the strip.
/// The view is true at the spot. Without motion sensors (the simulator), drag to look around.
struct LiveScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var heightClass
    let shot: Shot
    @StateObject private var motion = MotionTracker()
    /// The place and the terrain of the alignment: where the phone is, not the spot.
    @StateObject private var location = LocationProvider(loadsStoredPlace: false)
    @StateObject private var ridge = TerrainHorizon(cache: nil)
    @State private var liningUp = false
    /// The time of the clock. In the demo mode, it is the time of the scene.
    @State private var now: Double
    /// The time that the user chose, or nil to follow the clock.
    @State private var chosen: Double?
    @State private var horizon: Horizon?
    @State private var terrain: [[Horizontal]] = []
    @State private var cameraOn = false
    @State private var cameraDenied = false
    @State private var camera: Almucantar.Camera?
    @State private var device = DeviceLocation()
    @State private var here: Here?
    @State private var look: Horizontal
    @State private var lookStart: Horizontal?
    @State private var bubbleSize = CGSize(width: 250, height: 56)

    /// The horizontal field of view without the camera, in portrait and landscape.
    private static let fovPortraitDeg = 60.0
    private static let fovLandscapeDeg = 90.0
    /// The radius of the disc of the sun and the moon.
    private static let discRadiusDeg = 0.265
    /// The violet ground, and the light on its crest.
    private static let ground = Color(red: 0.2, green: 0.161, blue: 0.29)
    private static let crest = Color(red: 0.847, green: 0.765, blue: 0.753)
    /// The ring at the place of the shot, and the length of its line to the countdown.
    private static let ringRadius = 20.0
    private static let ringLine = 52.0

    init(shot: Shot, unixUtc: Double) {
        self.shot = shot
        let now = Self.demo ? unixUtc : Date().timeIntervalSince1970
        _now = State(initialValue: now)
        // On another day, the view opens at the time of the shot.
        _chosen = State(initialValue: Self.follows(now, shot) ? nil : unixUtc)
        _look = State(initialValue: shot.body)
    }

    /// True if the clock is in the path of the shot.
    static func follows(_ now: Double, _ shot: Shot) -> Bool { (shot.pathStartUtc...shot.pathEndUtc).contains(now) }

    @State private var timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some SwiftUI.View {
        let t = chosen ?? now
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
                Shade.night.ignoresSafeArea()
                if cameraOn && !liningUp { CameraView { camera = $0 }.ignoresSafeArea() }
                Canvas { context, _ in draw(&context, view, t, body: body, track: track) }
                    .ignoresSafeArea()
                    .gesture(drag(size))
                bubble(view).ignoresSafeArea()
                panels(t)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .overlay { ReadyMark(ready: !terrain.isEmpty) }
        .fullScreenCover(isPresented: $liningUp) {
            LineUpView(
                motion: motion, location: location, terrain: ridge,
                brightObjects: { BrightObject.planets(unixUtc: $0, observer: location.observer) }, drawSky: drawLineUpPath
            ) { liningUp = false }
        }
        .onAppear(perform: start)
        .onReceive(timer) { if !Self.demo { now = $0.timeIntervalSince1970 } }
        .onDisappear {
            motion.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .task {
            let h = await model.horizon(at: shot.spot)
            horizon = h
            terrain = TerrainHorizon.lines(h.skyline)
            placeLineUp()
        }
        // The user goes to the spot between two looks, so the app looks again when it comes back to the front.
        .task(id: scenePhase) {
            guard !Self.demo, scenePhase == .active, let found = await device.find() else { return }
            here = found
            placeLineUp()
        }
        // The alignment asked for the location.
        .onChange(of: location.asking) {
            guard !location.asking, location.hasPlace, let accuracy = location.accuracyM else { return }
            here = Here(observer: location.observer, accuracyM: accuracy)
            placeLineUp()
        }
    }

    private static let demo = ScreenshotMode.scene != nil || LineUpDemo.current != nil

    private func start() {
        if let demo = LineUpDemo.current {
            location.startDemo(timeZone: ScreenshotScene.timeZone)
            motion.observer = location.observer
            demo.start(
                motion, observer: location.observer, bright: BrightObject.planets(unixUtc: demo.unixUtc, observer: location.observer))
            if demo.name == "ridge" { ridge.show(LineUpDemo.profile) }
            liningUp = true
        } else if ScreenshotMode.scene != nil, let target = shot.target {
            motion.startDemo(
                deviceToFrame: SkyOrientation.upright(
                    azimuthDeg: target.direction.azimuthDeg, pitchDeg: target.direction.altitudeDeg + 4),
                headingSigmaDeg: 0.5)
        } else {
            motion.observer = here?.observer ?? model.probablePlace
            motion.start()
        }
        // The user holds the phone up and watches the sky, so the screen stays on.
        UIApplication.shared.isIdleTimerDisabled = true
    }

    /// The alignment is true where the phone is. Without a location, it asks for it: the phone can be far from the
    /// spot. The ridge is only the right one at the spot.
    private func placeLineUp() {
        guard LineUpDemo.current == nil, let here else { return }
        location.use(here.observer, accuracyM: here.accuracyM, timeZone: model.timeZone(at: here.observer))
        motion.observer = here.observer
        if here.isAt(shot.spot), let horizon {
            ridge.show(horizon.skyline)
        } else {
            ridge.update(observer: here.observer, enabled: false)
        }
    }

    /// The path of the subject over the camera image of the alignment.
    private func drawLineUpPath(_ context: inout GraphicsContext, _ view: Almucantar.View, _ unixUtc: Double) {
        let body = Subject.of(shot.subject).body
        let points = stride(from: unixUtc - 3 * 3600, through: unixUtc + 3 * 3600, by: 600).compactMap {
            try? bodyPosition(body, unixUtc: $0, observer: location.observer)
        }
        guard let lines = try? projectLine(view, points) else { return }
        context.stroke(SkyDrawing.path(lines), with: .color(Shade.apricot), lineWidth: 2)
    }

    private func makeView(_ size: CGSize) -> Almucantar.View {
        let fov = size.width < size.height ? Self.fovPortraitDeg : Self.fovLandscapeDeg
        let drawn =
            (try? cameraFromFov(width: size.width, height: size.height, horizontalFovDeg: fov)) ?? Almucantar.Camera()
        if motion.available, let q = motion.deviceToFrame {
            return Almucantar.View(
                deviceToEnu: q, screenRotation: Self.demo ? .rotation0 : SkyOrientation.screenRotation(), headingOffsetDeg: motion.shownOffsetDeg,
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

    private func panels(_ t: Double) -> some SwiftUI.View {
        VStack(spacing: 8) {
            HStack(alignment: .top) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).skyGlass()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                Spacer(minLength: 12)
                if motion.available, motion.deviceToFrame != nil {
                    CompassButton(rough: motion.rough, error: CompassTrust.text(sigmaDeg: motion.sigmaDeg, minutesPerDeg: nil)) {
                        liningUp = true
                    }
                }
            }
            CameraDenied(shown: $cameraDenied)
            Spacer(minLength: 0)
            dock(t)
                .frame(maxWidth: heightClass == .compact ? 360 : 520)
                .frame(maxWidth: .infinity, alignment: heightClass == .compact ? .trailing : .center)
        }
        .padding(12)
    }

    private func dock(_ t: Double) -> some SwiftUI.View {
        let zone = model.timeZone(at: shot.spot)
        return VStack(spacing: 4) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(PlaceTime.time(t, zone)).font(.title2.weight(.bold)).monospacedDigit()
                    Text("\(PlaceFormat.shortDate(t, zone)). \(status)").font(.subheadline).foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if chosen != nil {
                    Button("Now") { withAnimation { chosen = nil } }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Shade.night)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Shade.apricot))
                        .buttonStyle(.plain)
                }
                CameraButton(on: $cameraOn, denied: $cameraDenied, selectedColor: Shade.apricot)
            }
            ShotStrip(
                shot: shot, timeZone: zone,
                minute: Binding(get: { (t - shot.pathStartUtc) / 60 }, set: { chosen = shot.pathStartUtc + $0.rounded() * 60 }))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .skyGlass(cornerRadius: 30)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Where the phone is.
    private var status: String {
        let place =
            switch here?.distanceM(to: shot.spot) {
            case nil: "The view is true at the spot."
            case _ where here?.isAt(shot.spot) == true: "You are at the spot."
            // Far away, a decimal of a kilometer tells nothing.
            case let d? where d >= 100_000: String(format: "You are %.0f km from the spot.", d / 1000)
            case let d?: "You are \(km(d)) from the spot."
            }
        return motion.available ? place : "\(place) No motion sensors: drag to look around."
    }

    /// The time from the clock to the shot, for example "24 min", "12 days", "Now", or "5 min ago".
    static func countdown(_ seconds: Double) -> String {
        let minutes = Int((abs(seconds) / 60).rounded(.down))
        if minutes == 0 { return "Now" }
        let text =
            minutes < 60 ? "\(minutes) min" : minutes < 36 * 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\((minutes + 720) / 1440) days"
        return seconds < 0 ? text + " ago" : text
    }

    /// What the countdown counts to, for example "until the moon meets Großglockner".
    static func event(_ shot: Shot, left seconds: Double) -> String {
        let what =
            shot.eclipse != nil
            ? "the eclipse" : shot.target.map { "\(theSubject(shot.subject)) meets \(inSentence($0.name))" } ?? "the shot"
        return seconds >= 60 ? "until " + what : what
    }

    /// The place of the shot on the screen: the landmark, or the subject at the time of the shot.
    private func mark(_ view: Almucantar.View) -> CGPoint? {
        SkyDrawing.point(view, shot.target?.direction ?? shot.body).flatMap {
            CGRect(x: 0, y: 0, width: view.camera.width, height: view.camera.height).contains($0) ? $0 : nil
        }
    }

    /// The area of the countdown over the place of the shot, or nil if it has no room.
    private func bubbleRect(_ view: Almucantar.View) -> CGRect? {
        guard let at = mark(view), (190...(view.camera.height * 0.75)).contains(at.y) else { return nil }
        let half = bubbleSize.width / 2 + 12
        let x = min(max(at.x, half), max(half, view.camera.width - half))
        return CGRect(
            x: x - bubbleSize.width / 2, y: at.y - Self.ringLine - bubbleSize.height, width: bubbleSize.width, height: bubbleSize.height)
    }

    /// The countdown over the place of the shot.
    @ViewBuilder
    private func bubble(_ view: Almucantar.View) -> some SwiftUI.View {
        let left = shot.unixUtc - now
        if let rect = bubbleRect(view) {
            VStack(spacing: 0) {
                Text(Self.countdown(left)).font(.title3.weight(.bold)).monospacedDigit()
                Text(Self.event(shot, left: left)).font(.footnote).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .skyGlass(cornerRadius: 20, opacity: 0.95)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityElement(children: .combine)
            .onGeometryChange(for: CGSize.self, of: \.size) { bubbleSize = $0 }
            .position(x: rect.midX, y: rect.midY)
        }
    }

    /// The labels of one frame. A label that covers another thing is not drawn.
    struct LabelRoom {
        private(set) var taken: [CGRect] = []

        mutating func take(_ rect: CGRect) -> Bool {
            if taken.contains(where: { $0.intersects(rect) }) { return false }
            taken.append(rect)
            return true
        }
    }

    private func draw(
        _ context: inout GraphicsContext, _ view: Almucantar.View, _ t: Double, body: Horizontal, track: PhotoFrame.Track
    ) {
        func circle(_ at: CGPoint, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)) }
        let center = try? unproject(view, ScreenPoint(x: view.camera.width / 2, y: view.camera.height / 2))
        let mark = mark(view)
        let bubble = bubbleRect(view)

        // The countdown and the ring have no room for a label. The label of the subject comes first.
        var room = LabelRoom()
        if let bubble { _ = room.take(bubble) }
        if let mark { _ = room.take(circle(mark, Self.ringRadius).boundingRect) }
        func label(_ s: String, _ direction: Horizontal, size: Double, bold: Bool = true, gap: Double) {
            guard let at = SkyDrawing.point(view, direction) else { return }
            let text = Text(s).font(.system(size: size, weight: bold ? .bold : .regular)).foregroundColor(.white)
            let area = context.resolve(text).measure(in: CGSize(width: 400, height: 100))
            guard room.take(CGRect(x: at.x - area.width / 2, y: at.y - gap - area.height / 2, width: area.width, height: area.height))
            else { return }
            SkyDrawing.label(&context, view, direction, text, gap: gap)
        }

        // The sky of the time, the horizon, and the terrain of the spot.
        if !cameraOn, let center, let sun = try? sunPosition(t, observer: shot.spot) {
            let height = 2 * atan(view.camera.height / 2 / view.camera.fy) * 180 / .pi
            context.fill(
                Path(CGRect(x: 0, y: 0, width: view.camera.width, height: view.camera.height)),
                with: .linearGradient(
                    liveSky(center: center, heightDeg: height, sun: sun), startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: view.camera.height)))
        }
        if let line = try? horizonLine(view) {
            context.stroke(SkyDrawing.path(line), with: .color(.white.opacity(terrain.isEmpty ? 0.7 : 0.3)))
        }
        if !cameraOn { SkyDrawing.fillTerrain(&context, view, lines: terrain, color: Self.ground) }
        for line in terrain {
            guard let parts = try? projectLine(view, line) else { continue }
            context.stroke(SkyDrawing.path(parts), with: .color(Self.crest.opacity(0.85)), lineWidth: 1.5)
        }

        // The path of the subject, with a mark at each full hour.
        if let parts = try? projectLine(view, track.points) {
            context.stroke(
                SkyDrawing.path(parts), with: .color(Shade.cream), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [0.1, 8]))
        }
        for tick in track.ticks {
            if let at = SkyDrawing.point(view, tick.direction) { context.fill(circle(at, 3), with: .color(Shade.cream)) }
        }

        // The subject at the time of the strip: the disc at its true size, at least a dot.
        if let at = SkyDrawing.point(view, body) {
            let color: Color =
                shot.subject == .sun ? Color(red: 1, green: 0.878, blue: 0.541) : shot.subject == .moon ? Shade.cream : .white
            let radius = max(6, view.camera.fx * Self.discRadiusDeg * .pi / 180)
            context.fill(circle(at, radius * 2.2), with: .color(color.opacity(0.25)))
            context.fill(circle(at, radius), with: .color(color))
            // Below the subject, because the countdown is above it, and below the ring.
            let below = max(radius * 2.2 + 10, mark.map { hypot($0.x - at.x, $0.y - at.y) < 40 ? $0.y - at.y + Self.ringRadius + 12 : 0 } ?? 0)
            label(Subject.of(shot.subject).name, body, size: 13, gap: -below)
        }

        // The place of the shot: a ring, with a line to the countdown or with the name of the landmark.
        if let mark {
            context.stroke(circle(mark, Self.ringRadius), with: .color(.white), lineWidth: 2.5)
            if bubble != nil {
                var line = Path()
                line.move(to: CGPoint(x: mark.x, y: mark.y - Self.ringRadius))
                line.addLine(to: CGPoint(x: mark.x, y: mark.y - Self.ringLine))
                context.stroke(line, with: .color(.white), lineWidth: 1.5)
            } else if let target = shot.target {
                label(target.name, target.direction, size: 13, gap: Self.ringRadius + 14)
            }
        }
        for (azimuth, name) in [(0.0, "N"), (90, "E"), (180, "S"), (270, "W")] {
            label(name, Horizontal(azimuthDeg: azimuth, altitudeDeg: 0), size: 14, gap: 12)
        }
        for tick in track.ticks { label(tick.label, tick.direction, size: 11, bold: false, gap: 12) }

        if let center, let (edge, direction) = SkyDrawing.edgeIndicator(view, from: center, to: body) {
            SkyDrawing.drawArrow(&context, at: edge, direction: direction, color: Shade.apricot)
        }
    }
}
