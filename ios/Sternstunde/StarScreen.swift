import Almucantar
import Combine
import SwiftUI

/// The sky view of sternstunde: the stars, the constellations, the planets, the moon, and the Milky Way in the
/// direction of the phone, over the terrain of the place. With the camera, the same overlay lies on the camera
/// image. The object in the ring has its name in the dock, and the strip is its height over the night. A pull on
/// the dock shows where it is, when it is the best, its facts, and the year. A tap or Find names another object, and an
/// arrow leads to it. The compass starts the alignment, and the gear opens the settings. The path of the sun, the moon, or a planet is always
/// there. Without motion sensors (the simulator), drag to look around.
struct StarScreen: SwiftUI.View {
    let stars: StarData
    private let index: ConstellationIndex

    init(stars: StarData) {
        self.stars = stars
        index = ConstellationIndex(stars)
    }

    @StateObject private var motion = MotionTracker()
    @StateObject private var location = LocationProvider(loadsStoredPlace: !StarScreen.demo)
    // The demo mode has no terrain cache, so it never downloads a tile. The terrain and the kept
    // places use the same cache, because both write its index.
    @StateObject private var terrain = TerrainHorizon(cache: StarScreen.demo ? nil : DemCache.shared)
    @StateObject private var kept = KeptPlaces(cache: StarScreen.demo ? nil : DemCache.shared)
    @AppStorage(Settings.terrainHorizon) private var terrainOn = true
    @AppStorage(StarSettings.lines) private var linesOn = true
    @AppStorage(StarSettings.red) private var red = false
    @AppStorage(StarSettings.redOffered) private var redOffered = false
    // The demo mode of the store screenshots sets the time, the selected object, and the red light.
    @State private var now = ScreenshotMode.scene?.date ?? Date()
    @State private var chosen = ChosenTime()
    @State private var cardOpen = ScreenshotMode.scene?.selected != nil
    @State private var showPlace = false
    @State private var showSettings = false
    @State private var showMap = false
    @State private var showFind = false
    @State private var liningUp = false
    @State private var cameraOn = false
    @State private var cameraDenied = false
    @State private var camera: Almucantar.Camera?
    /// The old alignment with a tap, from the settings.
    @State private var aligning = false
    /// The object that a tap or Find chose. It stays until the cross or a tap on the empty sky.
    @State private var pinned: Target?
    @State private var ring = RingHold()
    /// The finger drags a strip.
    @State private var dragging = false
    @State private var riseSets = Latest<RiseSetKey, RiseSet?>()
    @State private var curves = Latest<CurveKey, NightCurve?>()
    @State private var years = Latest<YearKey, YearCurve>()
    @State private var path: BodyPath?
    @State private var message: String?
    // The zoom of the sky view: a pinch changes it, a double tap resets it. The camera view has the
    // field of view of the lens, so the zoom does not change it.
    @State private var zoom = 1.0
    @State private var zoomStart: Double?
    /// A pinch happened during the current touch, so its end is not a tap.
    @State private var pinched = false
    @State private var dragAzimuth = 180.0
    @State private var dragPitch = 30.0
    @State private var dragStart: (azimuth: Double, pitch: Double)?
    @State private var lastTap: (time: Date, at: CGPoint)?
    @State private var skyCache = SkyCache()
    /// The alignment shows the sky of now, and this screen the one of the chosen time. A cache has only one sky.
    @State private var lineUpCache = SkyCache()
    @State private var hits = HitList()
    @State private var nights = NightCache()
    @Environment(\.verticalSizeClass) private var heightClass

    private static let demo = ScreenshotMode.scene != nil || LineUpDemo.current != nil
    private static let violet = Color(red: 0.612, green: 0.737, blue: 1)
    /// The sky is fully dark: the app offers the red light one time.
    private static let darkSunDeg = -18.0

    /// The points of the Milky Way. They do not change, so the app makes them once.
    private static let milkyWay = MilkyWay.create()
    /// The horizontal field of view of the sky view without the camera, in portrait and landscape.
    private static let fovPortraitDeg = 70.0
    private static let fovLandscapeDeg = 100.0
    /// The field of view of a pinch in the sky view.
    private static let minFovDeg = 10.0
    private static let maxFovDeg = 120.0
    /// The error of a tap on a star in the camera image, in degrees.
    private static let starTapSigmaDeg = 0.3

    /// The calendar in the time zone of the place. All days and times of the screen use it.
    private var calendar: Calendar { PlaceTime.calendar(location.timeZone) }
    @State private var timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    /// The ring looks at the objects of the last frame 10 times per second.
    @State private var ringTimer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    /// The object that the dock shows.
    private var focus: Target? { pinned ?? ring.shown }
    private var hasSensors: Bool { motion.available && motion.deviceToFrame != nil }
    private var compact: Bool { heightClass == .compact }
    private var firstStart: Bool { !location.hasPlace && !Self.demo }
    private var redOn: Bool { ScreenshotMode.scene?.red ?? red }

    var body: some SwiftUI.View {
        GeometryReader { geometry in
            // The canvas and the camera ignore the safe area, so the view uses the full screen.
            let insets = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom)
            let time = chosen.time(now: now, calendar: calendar)
            // The sky changes slowly: the stars move 0.004° in a second, so it is calculated once per
            // second (a few milliseconds), and each frame only projects it.
            let sky = skyCache.sky(data: stars, milkyWay: Self.milkyWay, unixUtc: time, observer: location.observer)
            let view = makeView(size: size)
            let profile = terrainOn ? terrain.profile : nil
            let pathTarget = focus.flatMap { $0.hasPath ? $0 : nil }
            let night = nights.night(time, observer: location.observer, timeZone: location.timeZone)

            ZStack {
                Color(red: 0.02, green: 0.035, blue: 0.086).ignoresSafeArea()
                if cameraOn && !liningUp {
                    CameraView { camera = $0 }.ignoresSafeArea()
                }
                if let sky {
                    Canvas { context, _ in
                        draw(
                            &context, view: view, sky: sky, profile: profile, terrainLines: terrainOn ? terrain.lines : [],
                            path: path.flatMap { pathTarget != nil && $0.target == pathTarget ? $0 : nil })
                    }
                    // The gestures come before `ignoresSafeArea`, so a tap has the coordinates of the
                    // drawing. After it, the location of a tap is off by the safe area.
                    .gesture(dragGesture(view: view, size: size))
                    .simultaneousGesture(zoomGesture(size: size))
                    .ignoresSafeArea()
                }

                if firstStart {
                    VStack {
                        Spacer()
                        FirstStart(location: location, reason: "Every place has its own sky.", fill: Self.violet, ink: SkyColors.glass) {
                            showMap = true
                        }
                    }
                } else if aligning {
                    tapPanels(sky)
                } else if let sky {
                    panels(sky, night: night, profile: profile, size: geometry.size)
                }

                if ScreenshotMode.scene != nil, sky != nil {
                    Rectangle()
                        .fill(Color.white.opacity(0.01))
                        .frame(width: 1, height: 1)
                        .accessibilityElement()
                        .accessibilityLabel("Ready")
                        .accessibilityIdentifier(ScreenshotMode.readyIdentifier)
                }
            }
            .redLight(redOn)
            .onAppear {
                if let scene = ScreenshotMode.scene {
                    motion.startDemo(
                        deviceToFrame: SkyOrientation.upright(azimuthDeg: scene.azimuthDeg, pitchDeg: scene.pitchDeg),
                        headingSigmaDeg: 0.5)
                    location.startDemo(timeZone: ScreenshotScene.timeZone)
                    pinned = scene.target(stars)
                } else if let demo = LineUpDemo.current {
                    location.startDemo(timeZone: ScreenshotScene.timeZone)
                    now = Date(timeIntervalSince1970: demo.unixUtc)
                    demo.start(motion, observer: location.observer, bright: bright(demo.unixUtc))
                    if demo.name == "ridge" { terrain.show(LineUpDemo.profile) }
                    liningUp = true
                } else {
                    motion.start()
                    location.start()
                }
                // The provider can load the last place in its init, and onChange does not see
                // that first value. The heading filter needs the place for the declination.
                motion.observer = location.observer
                updateTerrain()
            }
            .onReceive(timer) { if !Self.demo { now = $0 } }
            .onReceive(ringTimer) { _ in lookAtRing() }
            .task(id: message) {
                guard message != nil, (try? await Task.sleep(for: .seconds(8))) != nil else { return }
                message = nil
            }
            .onChange(of: location.observer) {
                motion.observer = location.observer
                updateTerrain()
            }
            .onChange(of: location.hasPlace) { updateTerrain() }
            .onChange(of: terrainOn) { updateTerrain() }
            .onChange(of: location.notice) {
                if let notice = location.notice, !firstStart { message = notice }
            }
            .sheet(isPresented: $showPlace) { placeSheet(sky, night: night).redLight(redOn) }
            .sheet(isPresented: $showSettings) { settings(sky).redLight(redOn) }
            .fullScreenCover(isPresented: $showMap) { PlacePanel(location: location, kept: kept).redLight(redOn) }
            .sheet(isPresented: $showFind) {
                if let sky {
                    FindPanel(stars: stars, sky: sky, night: night, profile: profile, timeZone: location.timeZone) {
                        pinned = $0
                        showFind = false
                    }
                    .redLight(redOn)
                }
            }
            .fullScreenCover(isPresented: $liningUp) {
                LineUpView(motion: motion, location: location, terrain: terrain, brightObjects: bright, drawSky: drawLineUpSky) {
                    liningUp = false
                }
                .redLight(redOn)
            }
            // The path of the selected body takes some milliseconds: calculate it in the background,
            // again for a new target, a new place, a new terrain, a new time zone, or after 10 minutes
            // of the selected time.
            .task(id: PathKey(
                    target: pathTarget, latitudeDeg: location.observer.latitudeDeg, longitudeDeg: location.observer.longitudeDeg,
                    step: Int((time / Target.pathStepS).rounded(.down)), terrain: profile == nil ? -1 : terrain.revision,
                    timeZone: location.timeZone.identifier)) {
                await updatePath(target: pathTarget, time: time, profile: profile)
            }
        }
        // The keyboard of Find must not move the dock behind the sheet.
        .ignoresSafeArea(.keyboard)
    }

    /// The demo mode shows no terrain. The most probable place (no location) gets no terrain, so the app waits
    /// for a place before it downloads tiles: the device location, a manual place, or the last place.
    private func updateTerrain() {
        if Self.demo || terrainOn && !location.hasPlace { return }
        terrain.update(observer: location.observer, enabled: terrainOn)
    }

    /// What the ring has in the last frame.
    private var picked: Target? {
        RingPicker.pick(hits.hits.filter { RingPicker.takes($0.target, stars) }, current: ring.target, radiusDeg: hits.ringDeg)
    }

    private func lookAtRing() {
        guard !liningUp, !aligning else { return }
        updateRing(dragging: dragging)
    }

    private func updateRing(dragging: Bool) {
        var next = ring
        next.update(
            timeS: ProcessInfo.processInfo.systemUptime, picked: picked, open: cardOpen, otherTime: !chosen.isNow, dragging: dragging)
        // A write makes the view again, so it needs a change.
        if next != ring { ring = next }
    }

    /// The cross, or a tap on the empty sky.
    private func letGo() {
        pinned = nil
        ring.letGo(picked: picked)
    }

    private struct CurveKey: Equatable {
        let target: Target
        let night: Night
        let observer: Observer
        let terrain: Int
    }

    private func curve(_ target: Target, night: Night, profile: HorizonProfile?) -> NightCurve? {
        curves.value(CurveKey(target: target, night: night, observer: location.observer, terrain: revision(profile))) {
            try? NightCurve.compute(target, night: night, data: stars, observer: location.observer, profile: profile)
        }
    }

    private struct YearKey: Equatable {
        let target: Target?
        let day: Date
        let tenMinutes: Int
        let observer: Observer
        let timeZone: TimeZone
    }

    /// The strip of the year, for the open dock.
    private func year(_ time: Double) -> YearCurve {
        let clock = calendar.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: time))
        let tenMinutes = (clock.hour! * 60 + clock.minute!) / 10
        let key = YearKey(
            target: focus, day: calendar.startOfDay(for: now), tenMinutes: tenMinutes, observer: location.observer, timeZone: location.timeZone)
        return years.value(key) {
            YearCurve.compute(
                focus, now: now.timeIntervalSince1970, minuteOfDay: Double(tenMinutes * 10), data: stars, observer: location.observer,
                timeZone: location.timeZone)
        }
    }

    private struct RiseSetKey: Equatable {
        let target: Target
        let observer: Observer
        let step: Int
        let terrain: Int
    }

    /// The next rise and set after the start of the 10 minutes. A longer step gives a time that is already past, if a
    /// peak hides the object for a short time.
    private func riseSet(_ target: Target, _ time: Double, profile: HorizonProfile?) -> RiseSet? {
        let step = Int((time / 600).rounded(.down))
        return riseSets.value(RiseSetKey(target: target, observer: location.observer, step: step, terrain: revision(profile))) {
            try? target.riseAndSet(stars, unixUtc: Double(step) * 600, observer: location.observer, profile: profile)
        }
    }

    private func revision(_ profile: HorizonProfile?) -> Int { profile == nil ? -1 : terrain.revision }

    /// The bright objects for the alignment: the stars with a name, and the planets.
    private func bright(_ unixUtc: Double) -> [BrightObject] {
        guard let sky = SkyAt.compute(data: stars, milkyWay: Self.milkyWay, unixUtc: unixUtc, observer: location.observer) else { return [] }
        var list = sky.planets.map { BrightObject(name: $0.name, direction: $0.direction, mag: $0.mag) }
        for i in 0..<stars.count {
            if stars.mag[i] > LineUpTargets.maxMag { break }
            list.append(BrightObject(name: stars.names[i] ?? "a star", direction: sky.stars[i], mag: stars.mag[i]))
        }
        return list
    }

    private struct PathKey: Hashable {
        let target: Target?
        let latitudeDeg: Double
        let longitudeDeg: Double
        let step: Int
        let terrain: Int
        let timeZone: String
    }

    /// Calculates the path of `target` for the 10-minute step of `time`. The screen keeps the old
    /// path until the new one is ready, but it draws a path only for the current target.
    private func updatePath(target: Target?, time: Double, profile: HorizonProfile?) async {
        guard let target else { return }
        let at = (time / Target.pathStepS).rounded(.down) * Target.pathStepS
        let (data, observer, timeZone) = (stars, location.observer, location.timeZone)
        let result = await Task.detached {
            try? target.path(data, unixUtc: at, observer: observer, profile: profile, timeZone: timeZone)
        }.value
        if !Task.isCancelled, let result { path = result }
    }

    // MARK: - The view and the gestures

    private func baseFov(_ size: CGSize) -> Double {
        size.width < size.height ? Self.fovPortraitDeg : Self.fovLandscapeDeg
    }

    private func makeView(size: CGSize) -> Almucantar.View {
        let fov = min(Self.maxFovDeg, max(Self.minFovDeg, baseFov(size) / zoom))
        let virtualCamera =
            (try? cameraFromFov(width: size.width, height: size.height, horizontalFovDeg: fov)) ?? Almucantar.Camera()
        if motion.available, let q = motion.deviceToFrame {
            return Almucantar.View(
                // The scenes of the demo mode are for a device in portrait.
                deviceToEnu: q, screenRotation: ScreenshotMode.scene != nil ? .rotation0 : SkyOrientation.screenRotation(),
                headingOffsetDeg: motion.shownOffsetDeg,
                camera: cameraOn ? (camera ?? virtualCamera) : virtualCamera)
        }
        return Almucantar.View(
            deviceToEnu: SkyOrientation.upright(azimuthDeg: dragAzimuth, pitchDeg: dragPitch), camera: virtualCamera)
    }

    private func dragGesture(view: Almucantar.View, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !motion.available || motion.deviceToFrame == nil, zoomStart == nil else { return }
                if dragStart == nil { dragStart = (dragAzimuth, dragPitch) }
                guard let start = dragStart else { return }
                // The sky follows the finger: one point is the angle of one point of the view.
                let degreesPerPoint = min(Self.maxFovDeg, max(Self.minFovDeg, baseFov(size) / zoom)) / max(1, size.width)
                dragAzimuth = (start.azimuth - value.translation.width * degreesPerPoint + 360).truncatingRemainder(dividingBy: 360)
                dragPitch = min(85, max(-85, start.pitch + value.translation.height * degreesPerPoint))
            }
            .onEnded { value in
                dragStart = nil
                defer { pinched = false }
                guard !pinched, abs(value.translation.width) < 10, abs(value.translation.height) < 10 else { return }
                tap(view: view, at: value.location)
            }
    }

    private func zoomGesture(size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                pinched = true
                guard !cameraOn else { return }
                if zoomStart == nil { zoomStart = zoom }
                let base = baseFov(size)
                zoom = min(base / Self.minFovDeg, max(base / Self.maxFovDeg, (zoomStart ?? 1) * value.magnification))
            }
            .onEnded { _ in zoomStart = nil }
    }

    private func tap(view: Almucantar.View, at point: CGPoint) {
        let time = Date()
        // A second tap near the first one in a short time is a double tap: it resets the zoom.
        if let last = lastTap, time.timeIntervalSince(last.time) < 0.3, hypot(point.x - last.at.x, point.y - last.at.y) < 40 {
            zoom = 1
            lastTap = nil
            return
        }
        lastTap = (time, point)
        if aligning {
            // The view must have the camera model of the lens, not the one of the sky view.
            if cameraOn && camera == nil {
                message = "The camera is not ready yet. Tap again in a moment."
                return
            }
            aligning = false
            message = align(view: view, at: point)
        } else {
            if let hit = hits.nearest(point, radius: 32) { pinned = hit.target } else { letGo() }
        }
    }

    /// The prompt of the alignment: the selected object, or any bright object.
    private func alignPrompt(_ sky: SkyAt?) -> String {
        if let sky, let target = Align.selected(pinned, sky)?.target {
            return "Point at \(target.name(stars)) and tap it in the image."
        }
        return "Point at a bright star, a planet, or the moon, and tap it."
    }

    /// Aligns the heading with the object that the user tapped in the camera image. The drawn
    /// objects are off by the error of the heading, so `Align.pick` finds the object from the
    /// direction of the tap, not from the drawn objects near it. A selected object comes first.
    /// Returns the message for the user.
    private func align(view: Almucantar.View, at point: CGPoint) -> String {
        let screenPoint = ScreenPoint(x: point.x, y: point.y)
        // The sky now: the alignment sets the time to now, but the sky of the frame can be up to one
        // second old.
        guard
            let sky = SkyAt.compute(
                data: stars, milkyWay: Self.milkyWay, unixUtc: Date().timeIntervalSince1970, observer: location.observer),
            let tap = try? unproject(view, screenPoint)
        else { return "No alignment: the direction gives no heading." }
        let pick = Align.pick(
            tap: tap, headingSigmaDeg: sqrt(motion.estimate.varianceDeg2), candidates: Align.candidates(sky, stars),
            selected: Align.selected(pinned, sky))
        switch pick {
        case .notFound:
            return "Tap a bright star, a planet, or the moon."
        case .selectedElsewhere(let target, let altitudeDeg):
            return String(
                format: "%@ is at %.0f° altitude, not at the tap. Tap the empty sky first to align with another object.",
                target.name(stars), altitudeDeg)
        case .found(let target, let truth):
            guard
                let measurement = try? headingFromDirection(
                    view, point: screenPoint, trueAzimuthDeg: truth.azimuthDeg, sigmaDeg: Self.starTapSigmaDeg)
            else { return "No alignment: the direction gives no heading." }
            motion.apply(measurement)
            pinned = target
            return String(
                format: "Heading aligned with %@ (now ±%.1f°).", target.name(stars), sqrt(motion.estimate.varianceDeg2))
        }
    }

    // MARK: - Drawing

    private static let constellationColor = Color(red: 0.498, green: 0.667, blue: 1)
    private static let selectionColor = Color(red: 0.498, green: 0.847, blue: 1)

    /// The color of the sky without the camera, from the altitude of the sun.
    static func skyColor(_ sunAltitudeDeg: Double) -> RGB {
        let stops: [(Double, RGB)] = [
            (-18, RGB(r: 5, g: 9, b: 22)),
            (-12, RGB(r: 10, g: 18, b: 42)),
            (-6, RGB(r: 24, g: 40, b: 82)),
            (0, RGB(r: 44, g: 74, b: 130)),
            (10, RGB(r: 52, g: 104, b: 170)),
        ]
        let a = min(10, max(-18, sunAltitudeDeg))
        for i in 1..<stops.count where a <= stops[i].0 {
            let (a0, c0) = stops[i - 1]
            let (a1, c1) = stops[i]
            let t = (a - a0) / (a1 - a0)
            return RGB(r: c0.r + (c1.r - c0.r) * t, g: c0.g + (c1.g - c0.g) * t, b: c0.b + (c1.b - c0.b) * t)
        }
        return stops.last!.1
    }

    private func disc(_ at: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func label(
        _ context: inout GraphicsContext, _ view: Almucantar.View, _ direction: Horizontal, _ text: String, size: CGFloat,
        weight: Font.Weight = .regular, color: Color, gap: Double, italic: Bool = false
    ) {
        var font = Font.system(size: size, weight: weight)
        if italic { font = font.italic() }
        SkyDrawing.label(&context, view, direction, Text(text).font(font).foregroundColor(color), gap: gap)
    }

    /// Draws the sky: the Milky Way, the constellation lines, the stars, the names, the path of the
    /// selected body, the planets, the moon, the sun, the horizon, the terrain, and the selection.
    /// Objects below the horizon or behind the terrain are dim, so the user can still find them. Each
    /// drawn object goes into `hits`.
    private func draw(
        _ context: inout GraphicsContext, view: Almucantar.View, sky: SkyAt, profile: HorizonProfile?, terrainLines: [[Horizontal]],
        path: BodyPath?
    ) {
        let bounds = CGRect(x: 0, y: 0, width: view.camera.width, height: view.camera.height)
        if !cameraOn { context.fill(Path(bounds), with: .color(Self.skyColor(sky.sun.altitudeDeg).color)) }
        let limit = StarLook.limitingMagnitude(sky.sun.altitudeDeg)
        let hidden = { (d: Horizontal) in d.altitudeDeg < horizonAt(profile, azimuthDeg: d.azimuthDeg) }
        let middle = CGPoint(x: view.camera.cx, y: view.camera.cy)
        let center = try? unproject(view, ScreenPoint(x: middle.x, y: middle.y))
        var found: [Hit] = []
        func add(_ target: Target, _ d: Horizontal, at: CGPoint, mag: Double) {
            let off = center.map { Geo.angleBetweenDeg($0, d) } ?? .infinity
            found.append(Hit(target: target, at: at, mag: mag, hidden: hidden(d), offDeg: off))
        }
        let milkyWay = Self.milkyWay

        // The Milky Way: soft clouds and fine grains, added on top of each other, only in a dark sky.
        // The air near the horizon dims it.
        let milky = min(1, max(0, (limit - 3.5) / 2.5))
        if milky > 0.01, let points = try? projectPoints(view, sky.dust) {
            // A cloud is about 2.8° across, so its size follows the zoom of the view.
            let radius = view.camera.fx * 1.4 * .pi / 180
            var clouds = context
            clouds.blendMode = .plusLighter
            let cloudColor = Color(red: 0.84, green: 0.863, blue: 1)
            var grains = Path()
            for i in points.indices where points[i].valid {
                let altitude = sky.dust[i].altitudeDeg
                if altitude < 0 { continue }
                let alpha = milky * milkyWay.weight[i] * min(1, altitude / 14)
                let at = CGPoint(x: points[i].point.x, y: points[i].point.y)
                if milkyWay.cloud[i] {
                    clouds.fill(disc(at, radius), with: .color(cloudColor.opacity(0.05 * alpha)))
                } else if alpha > 0.15 {
                    grains.addPath(disc(at, 0.6))
                }
            }
            context.fill(grains, with: .color(Color(red: 0.88, green: 0.9, blue: 1).opacity(0.4)))
        }

        guard let points = try? projectPoints(view, sky.stars) else { return }
        func screen(_ i: Int) -> CGPoint? {
            points[i].valid ? CGPoint(x: points[i].point.x, y: points[i].point.y) : nil
        }
        // The galaxies, the nebulae, and the star clusters, behind the stars.
        for (i, object) in stars.objects.enumerated() where object.mag <= limit {
            let d = sky.objects[i]
            guard let at = SkyDrawing.point(view, d) else { continue }
            let alpha = min(1, max(0, 0.35 + (limit - object.mag) / 1.5)) * (hidden(d) ? 0.22 : 1)
            let radius = DeepLook.radius(sizeDeg: object.size, focal: view.camera.fx)
            context.fill(
                disc(at, radius),
                with: .radialGradient(
                    Gradient(colors: [DeepLook.color.opacity(DeepLook.opacity * alpha), DeepLook.color.opacity(0)]), center: at,
                    startRadius: 0, endRadius: radius))
            add(.object(i), d, at: at, mag: object.mag)
        }

        // The constellation lines between projected stars. A segment needs both ends in front of
        // the camera.
        if linesOn && limit > 1 {
            // The constellation of the object in the ring is bright, and the others step back.
            let own = focusConstellation
            var path = Path()
            var bright = Path()
            for (n, c) in stars.constellations.enumerated() {
                for line in c.lines {
                    for k in 1..<max(1, line.count) {
                        guard let a = screen(line[k - 1]), let b = screen(line[k]) else { continue }
                        if n == own {
                            bright.move(to: a)
                            bright.addLine(to: b)
                        } else {
                            path.move(to: a)
                            path.addLine(to: b)
                        }
                    }
                }
            }
            context.stroke(path, with: .color(Self.constellationColor.opacity(own == nil ? 0.38 : 0.28)), lineWidth: 1)
            context.stroke(bright, with: .color(Self.constellationColor.opacity(0.95)), lineWidth: 1.6)
        }

        // The stars, the faintest first. The stars of the same look go into one path, because one
        // fill for each of 5000 stars is slow.
        var count = 0
        while count < stars.count && stars.mag[count] <= limit { count += 1 }
        var groups: [Int: (path: Path, halo: Path, color: RGB, alpha: Double)] = [:]
        for i in (0..<count).reversed() {
            guard let at = screen(i) else { continue }
            let mag = stars.mag[i]
            let fade = min(1, max(0, 0.35 + (limit - mag) / 1.5))
            let alpha = hidden(sky.stars[i]) ? 0.22 * fade : fade
            // 11 steps of the brightness (0 to 1) and 13 steps of the color (B-V from -0.4 to 2).
            let alphaStep = Int((alpha * 10).rounded())
            let colorStep = Int(((min(2, max(-0.4, stars.bv[i])) + 0.4) / 0.2).rounded())
            let key = alphaStep * 16 + colorStep
            var group = groups[key] ?? (Path(), Path(), StarLook.color(Double(colorStep) * 0.2 - 0.4), Double(alphaStep) / 10)
            let r = StarLook.radius(mag)
            group.path.addPath(disc(at, r))
            if mag < 1.5 { group.halo.addPath(disc(at, r * 2.6)) }
            groups[key] = group
            add(.star(i), sky.stars[i], at: at, mag: mag)
        }
        for group in groups.values {
            context.fill(group.halo, with: .color(group.color.color.opacity(0.18 * group.alpha)))
            context.fill(group.path, with: .color(group.color.color.opacity(group.alpha)))
        }

        // The names of the brightest stars, and of the constellations.
        let starName = Color(red: 0.863, green: 0.894, blue: 1)
        for i in 0..<count {
            if stars.mag[i] > min(limit - 1, 1.6) { break }
            guard let name = stars.names[i], screen(i) != nil else { continue }
            let d = sky.stars[i]
            label(&context, view, d, name, size: 12, color: starName.opacity(hidden(d) ? 0.3 : 0.85), gap: 8)
        }
        for (i, object) in stars.objects.enumerated() {
            let shown = focus == .object(i)
            guard object.mag <= limit, shown || object.mag < 4.5 && object.mag <= limit - 1 else { continue }
            let d = sky.objects[i]
            // Below the glow, because the name of a star near it is above the star.
            label(&context, view, d, object.name, size: 12, color: starName.opacity(hidden(d) ? 0.3 : 0.85), gap: shown ? -36 : -16)
        }
        if linesOn && limit > 1 {
            for (i, c) in stars.constellations.enumerated() {
                let d = sky.labels[i]
                guard let at = SkyDrawing.point(view, d) else { continue }
                label(&context, view, d, c.name, size: 12, color: Self.constellationColor.opacity(0.75), gap: 0, italic: true)
                add(.constellation(i), d, at: at, mag: 7)
            }
        }
        if milky > 0.3, let at = SkyDrawing.point(view, sky.galacticCenter) {
            label(
                &context, view, sky.galacticCenter, "Milky Way center", size: 12,
                color: Color(red: 0.784, green: 0.824, blue: 0.941).opacity(0.6), gap: 6)
            add(.galacticCenter, sky.galacticCenter, at: at, mag: 6.5)
        }

        // The path of the selected body, under the bodies.
        if let path { drawBodyPath(&context, view, path, color: Self.pathColor(path.target, sky)) }

        // The planets that the eye sees now.
        for planet in sky.planets {
            if planet.mag > limit + 0.5 { continue }
            guard let at = SkyDrawing.point(view, planet.direction) else { continue }
            context.fill(
                disc(at, StarLook.radius(planet.mag) + 1),
                with: .color(planet.color.color.opacity(hidden(planet.direction) ? 0.3 : 1)))
            label(
                &context, view, planet.direction, planet.name, size: 13, weight: .bold,
                color: Color(red: 1, green: 0.863, blue: 0.627), gap: 9)
            add(.planet(planet.planet), planet.direction, at: at, mag: planet.mag)
        }

        // The moon with its phase, and the sun.
        if sky.moon.fraction >= 0.01, let at = SkyDrawing.point(view, sky.moon.direction) {
            SkyDrawing.drawMoon(&context, view, sky.moon, sun: sky.sun, at: at, radius: 11)
            label(&context, view, sky.moon.direction, "Moon", size: 12, color: .white, gap: 16)
            add(.moon, sky.moon.direction, at: at, mag: -12)
        }
        if let at = SkyDrawing.point(view, sky.sun) {
            context.fill(disc(at, 13), with: .color(Color(red: 1, green: 0.878, blue: 0.541)))
            label(&context, view, sky.sun, "Sun", size: 12, color: .white, gap: 18)
            add(.sun, sky.sun, at: at, mag: -26)
        }

        // The horizon, the terrain, and the cardinal points.
        if let horizon = try? horizonLine(view) {
            context.stroke(SkyDrawing.path(horizon), with: .color(.white.opacity(profile != nil ? 0.3 : 0.7)), lineWidth: 1)
        }
        if profile != nil {
            if !cameraOn {
                SkyDrawing.fillTerrain(
                    &context, view, lines: terrainLines, color: Color(red: 0.055, green: 0.086, blue: 0.078).opacity(0.72))
            }
            for line in terrainLines {
                if let lines = try? projectLine(view, line) {
                    context.stroke(
                        SkyDrawing.path(lines), with: .color(Color(red: 0.667, green: 0.824, blue: 0.627).opacity(0.85)),
                        lineWidth: 1.5)
                }
            }
        }
        for (az, name) in [(0.0, "N"), (90.0, "E"), (180.0, "S"), (270.0, "W")] {
            label(&context, view, Horizontal(azimuthDeg: az, altitudeDeg: 0), name, size: 14, weight: .bold, color: .white, gap: 12)
        }

        // The ring: it goes to the object that it names. An arrow at the border leads to a chosen object.
        var ringAt: CGPoint?
        if let focus, !aligning {
            let d = focus.direction(sky)
            if let center, let (at, direction) = SkyDrawing.edgeIndicator(view, from: center, to: d)
            {
                SkyDrawing.drawArrow(&context, at: at, direction: direction, color: Self.selectionColor)
            } else {
                ringAt = SkyDrawing.point(view, d)
            }
        }
        if !aligning {
            context.stroke(
                disc(ringAt ?? middle, 24), with: .color(ringAt != nil ? Self.selectionColor : .white.opacity(0.55)),
                lineWidth: ringAt != nil ? 2 : 1.5)
        }
        hits.hits = found
        let c = view.camera
        hits.ringDeg = RingPicker.radiusDeg(
            fovDeg: 2 * min(atan(c.width / 2 / c.fx), atan(c.height / 2 / c.fy)) * 180 / .pi)
    }

    /// The color of the path of a body: the color of the planet, of the moon, or of the sun.
    private static func pathColor(_ target: Target, _ sky: SkyAt) -> Color {
        switch target {
        case .planet(let p): sky.planets.first { $0.planet == p }!.color.color
        case .sun: Color(red: 1, green: 0.878, blue: 0.541)  // #FFE08A
        default: Color(red: 0.878, green: 0.902, blue: 0.941)  // #E0E6F0
        }
    }

    /// The path of a body: a line over the horizon or the terrain, a faint dashed line below it, and
    /// a dot with the hour at each full hour. Only the hours over the horizon have a label.
    private func drawBodyPath(_ context: inout GraphicsContext, _ view: Almucantar.View, _ path: BodyPath, color: Color) {
        for line in path.hidden {
            if let lines = try? projectLine(view, line) {
                context.stroke(
                    SkyDrawing.path(lines), with: .color(color.opacity(0.3)),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 4]))
            }
        }
        for line in path.visible {
            if let lines = try? projectLine(view, line) {
                context.stroke(SkyDrawing.path(lines), with: .color(color.opacity(0.8)), lineWidth: 2)
            }
        }
        for hour in path.hours {
            guard let at = SkyDrawing.point(view, hour.direction) else { continue }
            if hour.hidden {
                context.fill(disc(at, 2), with: .color(color.opacity(0.3)))
            } else {
                context.fill(disc(at, 3), with: .color(color))
                label(&context, view, hour.direction, hour.label, size: 11, color: color.opacity(0.9), gap: 7)
            }
        }
    }

    private var focusConstellation: Int? {
        switch focus {
        case .star(let i): index.constellation(of: i, stars)
        case .constellation(let i): i
        case .object(let i): stars.constellations.firstIndex { $0.id == stars.objects[i].con }
        default: nil
        }
    }

    /// The bright stars and the constellation lines over the camera image of the alignment.
    private func drawLineUpSky(_ context: inout GraphicsContext, _ view: Almucantar.View, _ unixUtc: Double) {
        guard let sky = lineUpCache.sky(data: stars, milkyWay: Self.milkyWay, unixUtc: unixUtc, observer: location.observer),
            sky.sun.altitudeDeg < LineUpTargets.starMaxSunAltitudeDeg, let points = try? projectPoints(view, sky.stars)
        else { return }
        var lines = Path()
        for line in stars.constellations.flatMap(\.lines) {
            for (a, b) in zip(line, line.dropFirst()) where points[a].valid && points[b].valid {
                lines.move(to: CGPoint(x: points[a].point.x, y: points[a].point.y))
                lines.addLine(to: CGPoint(x: points[b].point.x, y: points[b].point.y))
            }
        }
        context.stroke(lines, with: .color(Self.constellationColor.opacity(0.45)), lineWidth: 1)
        for i in 0..<stars.count where stars.mag[i] <= 3 && points[i].valid {
            context.stroke(
                disc(CGPoint(x: points[i].point.x, y: points[i].point.y), StarLook.radius(stars.mag[i]) + 1),
                with: .color(Self.selectionColor.opacity(0.7)), lineWidth: 1)
        }
    }

    // MARK: - The frame

    /// The controls. The dock has its own layer, so a message or the offer of the red light never moves it.
    private func panels(_ sky: SkyAt, night: Night, profile: HorizonProfile?, size: CGSize) -> some SwiftUI.View {
        ZStack(alignment: .top) {
            dock(sky, night: night, profile: profile, size: size)
                .frame(maxWidth: compact ? SkyFrame.dockWidth(size.width) : 520)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: compact ? .bottomLeading : .bottom)
                // The open dock ends below the buttons.
                .padding(.top, 52)
            VStack(alignment: compact ? .trailing : .center, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    PlaceChip(name: location.shortName) { showPlace = true }
                    Spacer(minLength: 4)
                    if hasSensors {
                        CompassButton(rough: motion.rough, error: CompassTrust.text(sigmaDeg: motion.sigmaDeg, minutesPerDeg: nil)) {
                            message = nil
                            liningUp = true
                        }
                        .layoutPriority(1)
                    }
                    SettingsButton { showSettings = true }
                }
                Group {
                    if let message { note(message) }
                    CameraDenied(shown: $cameraDenied)
                    if !Self.demo && !red && !redOffered && sky.sun.altitudeDeg < Self.darkSunDeg { redOffer }
                }
                .frame(maxWidth: compact ? 270 : 520)
            }
        }
        .padding(12)
    }

    private func note(_ text: String) -> some SwiftUI.View {
        Text(text).font(.callout).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 10).skyGlass()
    }

    /// The red light, offered one time when the sky is fully dark.
    private var redOffer: some SwiftUI.View {
        HStack(spacing: 10) {
            Text("It is fully dark. Red light keeps your night eyes.").font(.subheadline)
            Spacer(minLength: 0)
            Button("Red light") { (red, redOffered) = (true, true) }
                .font(.subheadline.weight(.bold)).foregroundStyle(Color(red: 1, green: 0.45, blue: 0.4)).frame(minHeight: 44)
            RoundButton(symbol: "xmark", label: "No red light") { redOffered = true }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .skyGlass(cornerRadius: 24)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The panel of the old alignment with a tap: the hint and "Cancel".
    private func tapPanels(_ sky: SkyAt?) -> some SwiftUI.View {
        VStack(spacing: 8) {
            note(alignPrompt(sky))
            if let message { note(message) }
            Spacer()
            Button("Cancel") { aligning = false }.buttonStyle(WideButtonStyle(fill: SkyColors.glass, ink: .white)).frame(maxWidth: 320)
        }
        .padding(12)
    }

    // MARK: - The dock

    private func dock(_ sky: SkyAt, night: Night, profile: HorizonProfile?, size: CGSize) -> some SwiftUI.View {
        let shown = focus.flatMap { curve($0, night: night, profile: profile) }
        let time = PlaceTime.dayAndTime(sky.unixUtc, location.timeZone)
        return VStack(alignment: .leading, spacing: 2) {
            DockHandle(open: $cardOpen, label: "More about it, and the date")
            DockHead(lines: headLines(sky, profile: profile), onLetGo: pinned != nil || ring.followed != nil ? letGo : nil)
            DockTime(text: time, isNow: chosen.isNow, accent: Self.violet) {
                withAnimation { chosen = ChosenTime() }
            } buttons: {
                RoundButton(symbol: "magnifyingglass", label: "Find") { showFind = true }
                CameraButton(on: $cameraOn, denied: $cameraDenied)
            }
            TimeStrip(
                start: night.start, end: night.end, time: sky.unixUtc, curve: shown?.parts ?? [], look: .hill(Self.violet),
                marks: marks(night), label: "Time of the night", value: time, onDragging: { dragging = $0 }, onChange: select)
            if cardOpen {
                // The height depends only on the screen, so another thing changes only what is in it.
                ScrollView { more(sky, night: night, profile: profile, shown: shown, time: time) }
                    .frame(maxHeight: min(340, max(150, 0.28 * size.height)))
                    .environment(\.pullDock) { _ in }
                    .accessibilityIdentifier("details")
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .skyGlass(cornerRadius: 30)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dock")
        .environment(\.pullDock) { open in withAnimation(.snappy) { cardOpen = open } }
        .dynamicTypeSize(...(compact ? DynamicTypeSize.xLarge : .accessibility2))
    }

    /// The name, what it is, and when.
    private func headLines(_ sky: SkyAt, profile: HorizonProfile?) -> [String] {
        guard let focus else { return StarWords.nothing(sky) }
        let times = riseSet(focus, sky.unixUtc, profile: profile)
        return [
            StarWords.title(focus, stars, index), StarWords.kind(focus, stars, index, sky),
            times.map { StarWords.until($0, up: isUp(focus, sky, profile), location.timeZone) } ?? "…",
        ]
    }

    /// The part of the open dock that scrolls: the details of the thing, and the year.
    private func more(_ sky: SkyAt, night: Night, profile: HorizonProfile?, shown: NightCurve?, time: String) -> some SwiftUI.View {
        let year = year(sky.unixUtc)
        return VStack(alignment: .leading, spacing: 0) {
            if let focus {
                details(focus, sky: sky, profile: profile, shown: shown)
            } else {
                Text("Put a star in the ring, or tap one.").font(.subheadline).foregroundStyle(.white.opacity(0.8)).padding(.vertical, 12)
            }
            TimeStrip(
                start: year.start, end: year.end, time: sky.unixUtc, curve: year.parts, look: .hill(Self.violet), marks: year.marks,
                label: "Day of the year", value: time, step: 86400, largeStep: 30 * 86400, largeStepName: "month",
                onDragging: { dragging = $0 }, onChange: selectDay)
        }
    }

    private func isUp(_ target: Target, _ sky: SkyAt, _ profile: HorizonProfile?) -> Bool {
        let d = target.direction(sky)
        return d.altitudeDeg > horizonAt(profile, azimuthDeg: d.azimuthDeg)
    }

    private func marks(_ night: Night) -> [TimeStrip.Mark] {
        [(night.dusk, "dusk"), (night.midnight, "midnight"), (night.dawn, "dawn")].compactMap { time, text in
            time.map { TimeStrip.Mark(time: $0, text: text) }
        }
    }

    /// Where the object is, when it is the best, until when, and the facts.
    private func details(_ target: Target, sky: SkyAt, profile: HorizonProfile?, shown: NightCurve?) -> some SwiftUI.View {
        let d = target.direction(sky)
        let up = isUp(target, sky, profile)
        let zone = location.timeZone
        let best = shown?.best
        let times = riseSet(target, sky.unixUtc, profile: profile)
        let year = calendar.component(.year, from: Date(timeIntervalSince1970: sky.unixUtc))
        return ThingDetails(
            rows: [
                .init(
                    name: "Where", value: StarWords.place(d, up: up),
                    detail: String(format: "%.0f° high, azimuth %.0f°", d.altitudeDeg, d.azimuthDeg)),
                .init(
                    name: "Best",
                    value: best.map { "Around \(PlaceTime.time($0.unixUtc, zone)), " + String(format: "%.0f° high", $0.altitudeDeg) }
                        ?? "Not in this night"),
                // The line about the mountains keeps its space while the terrain loads.
                .init(
                    name: "Until", value: times.map { StarWords.untilAnswer($0, up: up, zone) } ?? "…",
                    detail: !terrainOn || Self.demo ? nil : profile == nil ? "" : "Over the mountains of this place"),
                .init(name: "Brightness", value: brightness(target, sky) ?? "–"),
            ],
            about: StarWords.about(target, stars), facts: target.facts(stars, year: year),
            onBest: best.map { best in { select(best.unixUtc) } })
    }

    private func brightness(_ target: Target, _ sky: SkyAt) -> String? {
        switch target {
        case .star(let i): String(format: "Magnitude %.1f", stars.mag[i])
        case .object(let i): String(format: "Magnitude %.1f", stars.objects[i].mag)
        case .planet(let p): sky.planets.first { $0.planet == p }.map { String(format: "Magnitude %.1f", $0.mag) }
        default: nil
        }
    }

    /// Another day at the same time of the day.
    private func selectDay(_ unixUtc: Double) {
        // Before the change, so the dock stays with the thing that is in the ring now.
        updateRing(dragging: true)
        chosen.selectDay(unixUtc, now: now, calendar: calendar, limitDays: YearCurve.halfDays)
    }

    /// Shows a time of the sky.
    private func select(_ unixUtc: Double) {
        updateRing(dragging: true)
        chosen = ChosenTime(unixUtc, calendar: calendar)
    }

    // MARK: - The sheets

    private func placeSheet(_ sky: SkyAt?, night: Night) -> some SwiftUI.View {
        let zone = location.timeZone
        let times = [night.dusk.map { "Dusk " + PlaceTime.time($0, zone) }, night.dawn.map { "dawn " + PlaceTime.time($0, zone) }]
        let facts = [times.compactMap { $0 }.joined(separator: " · "), sky.map(StarWords.moon) ?? ""].filter { !$0.isEmpty }
        return PlaceSheet(location: location, terrain: terrain, kept: kept, facts: facts, accent: Self.violet)
    }

    private func settings(_ sky: SkyAt?) -> some SwiftUI.View {
        SettingsView(
            starAttribution: stars.attribution,
            canTap: hasSensors, accent: Self.violet
        ) {
            showSettings = false
            message = nil
            // The alignment needs the sky of now, because the user points at the real sky.
            chosen = ChosenTime()
            Task {
                await CameraButton.turnOn($cameraOn, denied: $cameraDenied)
                aligning = cameraOn
            }
        }
    }
}
