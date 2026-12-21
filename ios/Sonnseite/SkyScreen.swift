import Combine
import Almucantar
import SwiftUI
import simd

/// The data of one local day: the path, the parts above the horizon, the hours, and the solstice
/// paths, calculated once per day and place.
struct SkyDay {
    let start: Double
    let end: Double
    let path: [Horizontal]
    let daySegments: [[Horizontal]]
    let hours: [(direction: Horizontal, label: String)]
    let summary: String
    /// The sunrise and the sunset, for the labels of the strip.
    let crossings: [Crossing]
    /// The height of the sun at equal steps of the day, from 0 to 1 (the highest sun of the year at the place).
    let curve: [Double]
    let guides: [[Horizontal]]
    /// The time zone of the place: the day and all its times are in this zone.
    let timeZone: TimeZone

    init(observer: Observer, date: Date, calendar: Calendar) {
        timeZone = calendar.timeZone
        (start, end) = PlaceTime.day(of: date, calendar: calendar)
        let day = Date(timeIntervalSince1970: start)
        let points = (try? sunPath(observer: observer, startUtc: start, endUtc: end)) ?? []
        path = points.map(\.position)
        daySegments = Self.segments(points)
        // The hour on 24 hours, as on Android: in a 12-hour locale, "07" would also mean 7 PM.
        hours =
            points
            .filter { ($0.unixUtc - day.timeIntervalSince1970).truncatingRemainder(dividingBy: 3600) == 0 }
            .filter { $0.position.altitudeDeg > -6 }
            .map {
                ($0.position, String(format: "%02d", calendar.component(.hour, from: Date(timeIntervalSince1970: $0.unixUtc))))
            }
        let events = try? sunEvents(observer: observer, startUtc: start, endUtc: end)
        summary =
            switch events?.kind {
            case .polarDay: "Polar day"
            case .polarNight: "Polar night"
            default:
                (events?.crossings ?? []).map {
                    ($0.rising ? "Sunrise " : "Sunset ") + PlaceTime.time($0.unixUtc, calendar.timeZone)
                }.joined(separator: " · ")
            }
        crossings = events?.crossings ?? []
        let highest = max(20, min(90, 113.4 - abs(observer.latitudeDeg)))
        let (first, last) = (start, end)
        curve = (0...96).map { i in
            let t = first + (last - first) * Double(i) / 96
            return ((try? sunPosition(t, observer: observer))?.altitudeDeg ?? -90) / highest
        }
        let year = calendar.component(.year, from: date)
        guides = [6, 12].flatMap { month -> [[Horizontal]] in
            let solstice = calendar.date(from: DateComponents(year: year, month: month, day: 21))!
            let s = solstice.timeIntervalSince1970
            return Self.segments((try? sunPath(observer: observer, startUtc: s, endUtc: s + 86400)) ?? [])
        }
    }

    static func segments(_ points: [PathPoint]) -> [[Horizontal]] {
        var result: [[Horizontal]] = []
        var current: [Horizontal] = []
        for p in points {
            if p.position.altitudeDeg >= 0 {
                current.append(p.position)
            } else if !current.isEmpty {
                result.append(current)
                current = []
            }
        }
        if current.count > 1 { result.append(current) }
        return result
    }
}

/// Keeps the last SkyDay, because the body runs for each frame of the motion sensor.
@MainActor
final class SkyDayCache {
    private var key: (Observer, Date, TimeZone)?
    private var day: SkyDay?

    func day(observer: Observer, date: Date, calendar: Calendar) -> SkyDay {
        let start = calendar.startOfDay(for: date)
        if let key, let day, key.0 == observer, key.1 == start, key.2 == calendar.timeZone { return day }
        let day = SkyDay(observer: observer, date: start, calendar: calendar)
        (key, self.day) = ((observer, start, calendar.timeZone), day)
        return day
    }
}

/// The length of the days around today, for the strip of the year.
struct YearBand {
    let start: Double
    let end: Double
    /// The part of each day with the sun over the horizon, from 0 to 1, once per week.
    let lengths: [Double]
    /// The first day of every third month.
    let marks: [TimeStrip.Mark]

    static let halfDays = 183

    init(observer: Observer, now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        let first = calendar.date(byAdding: .day, value: -Self.halfDays, to: today)!
        start = first.timeIntervalSince1970
        end = calendar.date(byAdding: .day, value: Self.halfDays, to: today)!.timeIntervalSince1970
        lengths = stride(from: 0, through: 2 * Self.halfDays, by: 6).map { day in
            let (a, b) = PlaceTime.day(of: calendar.date(byAdding: .day, value: day, to: first)!, calendar: calendar)
            guard let events = try? sunEvents(observer: observer, startUtc: a, endUtc: b) else { return 0.5 }
            switch events.kind {
            case .polarDay: return 1
            case .polarNight: return 0
            default:
                let rise = events.crossings.first(where: \.rising)?.unixUtc ?? a
                let set = events.crossings.last(where: { !$0.rising })?.unixUtc ?? b
                return max(0, set - rise) / (b - a)
            }
        }
        marks = TimeStrip.monthMarks(from: first, to: Date(timeIntervalSince1970: end), calendar: calendar)
    }
}

/// Keeps the last YearBand.
@MainActor
final class YearBandCache {
    private var key: (Observer, Date, TimeZone)?
    private var band: YearBand?

    func band(observer: Observer, now: Date, calendar: Calendar) -> YearBand {
        let today = calendar.startOfDay(for: now)
        if let key, let band, key.0 == observer, key.1 == today, key.2 == calendar.timeZone { return band }
        let band = YearBand(observer: observer, now: now, calendar: calendar)
        (key, self.band) = ((observer, today, calendar.timeZone), band)
        return band
    }
}

/// The old alignment with a tap, which the settings still have.
enum AlignTarget {
    case sun, moon
}

/// The sun in the camera image (see `SunTrack`), in the points of the screen.
struct DetectedSun {
    var blob: ViewBlob
    var aligned: Bool
}

/// The sky view: the path of the sun with the hours, the horizon, the solstice paths, the moon, and the time
/// when the sun is above the mark in the middle. The frame is the one of all sky views: the place (top left),
/// the compass and the settings (top right), the bar with the time at the mark, and the dock with the day as a strip.
/// Without motion sensors (the simulator), drag to look around.
struct SkyScreen: SwiftUI.View {
    @StateObject private var motion = MotionTracker()
    @StateObject private var location = LocationProvider(loadsStoredPlace: !SkyScreen.demo)
    // The demo mode has no terrain cache, so it never downloads a tile. The terrain and the kept
    // places use the same cache, because both write its index.
    @StateObject private var terrain = TerrainHorizon(cache: SkyScreen.demo ? nil : DemCache.shared)
    @StateObject private var kept = KeptPlaces(cache: SkyScreen.demo ? nil : DemCache.shared)
    @AppStorage(Settings.terrainHorizon) private var terrainOn = true
    @AppStorage(SunSettings.guides) private var guidesOn = true
    @State private var terrainDayCache = TerrainDayCache()
    // The demo mode of the store screenshots sets the time, the dock, and the drawn sky.
    @State private var now = ScreenshotMode.scene?.date ?? Date()
    @State private var chosen = ChosenTime()
    @State private var yearOpen = ScreenshotMode.scene?.showTime ?? false
    @State private var cameraOn = ScreenshotMode.scene != nil
    @State private var cameraDenied = false
    @State private var camera: Almucantar.Camera?
    @State private var liningUp = false
    @State private var showPlace = false
    @State private var showSettings = false
    @State private var showMap = false
    @State private var yearMark: YearMark?
    /// The old alignment with a tap, from the settings.
    @State private var aligning: AlignTarget?
    @State private var sunTrack: SunTrack?
    @State private var dayCache = SkyDayCache()
    @State private var yearCache = YearBandCache()
    @State private var message: String?
    @State private var dragAzimuth = 180.0
    @State private var dragPitch = 20.0
    @State private var dragStart: (azimuth: Double, pitch: Double)?
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize

    /// A mark in the sky for the sheet of the year.
    private struct YearMark: Identifiable {
        let direction: Horizontal
        var id: String { "\(direction.azimuthDeg):\(direction.altitudeDeg)" }
    }

    /// A fixed scene in place of the sensors and the place.
    private static let demo = ScreenshotMode.scene != nil || LineUpDemo.current != nil
    /// The calendar in the time zone of the place. All days and times of the screen use it.
    private var calendar: Calendar { PlaceTime.calendar(location.timeZone) }
    @State private var timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private static let maxMarkAltitude = 75.0
    /// The angular error of a tap on the sun or the moon (both have a diameter of 0.5°).
    private static let bodyTapSigmaDeg = 0.5
    /// A tap more than this far from the altitude of the body is not the body.
    private static let bodyTapMaxAltitudeErrorDeg = 5.0
    /// A message goes away after this time, so it does not cover the sky.
    private static let messageSeconds = 8.0

    private var hasSensors: Bool { motion.available && motion.deviceToFrame != nil }
    private var rough: Bool { hasSensors && motion.rough }
    private var compact: Bool { heightClass == .compact }

    /// What one frame shows.
    private struct Frame {
        let view: Almucantar.View
        let time: Double
        let day: SkyDay
        let terrainDay: TerrainDay?
        let sun: Horizontal?
        /// The direction of the mark in the middle, or nil if it is too high for an azimuth.
        let mark: Horizontal?
        let center: Horizontal?
        let crossing: AzimuthCrossing?
        let minutesPerDeg: Double?
    }

    private func frame(_ size: CGSize) -> Frame {
        let observer = location.observer
        let day = dayCache.day(observer: observer, date: chosen.date(now: now, calendar: calendar), calendar: calendar)
        let time = chosen.time(now: now, calendar: calendar)
        let view = makeView(size: size)
        let center = try? unproject(view, ScreenPoint(x: view.camera.cx, y: view.camera.cy))
        let mark = center.flatMap { abs($0.altitudeDeg) <= Self.maxMarkAltitude ? $0 : nil }
        let crossing = mark.flatMap {
            (try? findAzimuthTimes(observer: observer, azimuthDeg: $0.azimuthDeg, startUtc: day.start, endUtc: day.end))?.first
        }
        return Frame(
            view: view, time: time, day: day, terrainDay: terrainDayCache.day(day, observer: observer, terrain: terrain),
            sun: try? sunPosition(time, observer: observer), mark: mark, center: center, crossing: crossing,
            minutesPerDeg: SunSpeed.minutesPerDeg(unixUtc: time, observer: observer))
    }

    var body: some SwiftUI.View {
        GeometryReader { geometry in
            // The canvas and the camera ignore the safe area, so the view uses the full screen.
            let insets = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom)
            let frame = frame(size)
            ZStack {
                sky(frame)
                if firstStart {
                    VStack {
                        Spacer()
                        FirstStart(location: location, reason: "The sun takes a different path in every place.") { showMap = true }
                    }
                } else if let aligning {
                    tapPanels(aligning)
                } else {
                    panels(frame, dockWidth: compact ? SkyFrame.dockWidth(geometry.size.width) : 520)
                }
                readyMark
            }
            .fullScreenCover(isPresented: $liningUp) {
                LineUpView(
                    motion: motion, location: location, terrain: terrain,
                    brightObjects: { BrightObject.planets(unixUtc: $0, observer: location.observer) },
                    drawSky: drawLineUpPath, drawn: "path",
                    minutesPerDeg: SunSpeed.minutesPerDeg(
                        unixUtc: LineUpDemo.current?.unixUtc ?? now.timeIntervalSince1970, observer: location.observer)
                ) { liningUp = false }
            }
            .sheet(isPresented: $showPlace) {
                PlaceSheet(
                    location: location, terrain: terrain, kept: kept,
                    facts: [frame.day.summary, frame.terrainDay?.summary ?? ""].filter { !$0.isEmpty })
            }
            .sheet(isPresented: $showSettings) { settings }
        }
        // The keyboard of a sheet must not move the dock behind it.
        .ignoresSafeArea(.keyboard)
        .onAppear(perform: start)
        .onReceive(timer) { if !Self.demo { now = $0 } }
        .onChange(of: location.observer) {
            motion.observer = location.observer
            updateTerrain()
        }
        .onChange(of: location.hasPlace) { updateTerrain() }
        .onChange(of: terrainOn) { updateTerrain() }
        .onChange(of: location.notice) {
            if let notice = location.notice, !firstStart { message = notice }
        }
        .onChange(of: detecting) { if !detecting { sunTrack = nil } }
        .task(id: message) {
            guard message != nil else { return }
            try? await Task.sleep(nanoseconds: UInt64(Self.messageSeconds * 1e9))
            if !Task.isCancelled { message = nil }
        }
        .sheet(item: $yearMark) { mark in
            YearSheet(
                observer: location.observer, mark: mark.direction, now: now.timeIntervalSince1970, timeZone: location.timeZone,
                onShow: select)
        }
        .fullScreenCover(isPresented: $showMap) { PlacePanel(location: location, kept: kept) }
    }

    private var firstStart: Bool { !location.hasPlace && !Self.demo }

    private func start() {
        if let scene = ScreenshotMode.scene {
            motion.startDemo(
                deviceToFrame: SkyOrientation.upright(azimuthDeg: scene.azimuthDeg, pitchDeg: scene.pitchDeg),
                headingSigmaDeg: scene.headingSigmaDeg)
            location.startDemo(timeZone: ScreenshotScene.timeZone)
        } else if let demo = LineUpDemo.current {
            location.startDemo(timeZone: ScreenshotScene.timeZone)
            now = Date(timeIntervalSince1970: demo.unixUtc)
            demo.start(
                motion, observer: location.observer, bright: BrightObject.planets(unixUtc: demo.unixUtc, observer: location.observer))
            if demo.name == "ridge" { terrain.show(LineUpDemo.profile) }
            liningUp = true
        } else {
            motion.start()
            location.start()
        }
        // The provider can load the last place in its init, and onChange does not see that first
        // value. The heading filter needs the place for the declination.
        motion.observer = location.observer
        updateTerrain()
    }

    /// Shows a time of the sky.
    private func select(_ unixUtc: Double) { chosen = ChosenTime(unixUtc, calendar: calendar) }

    // MARK: - The frame

    private func sky(_ frame: Frame) -> some SwiftUI.View {
        let moon = (try? moonIlluminatedFraction(frame.time)).flatMap { fraction in
            fraction >= 0.02
                ? (try? moonPosition(frame.time, observer: location.observer)).map { MoonAt(direction: $0, fraction: fraction) } : nil
        }
        let detected = detectedSun(view: frame.view)
        return ZStack {
            Color(red: 0.043, green: 0.102, blue: 0.188).ignoresSafeArea()
            if cameraOn && !liningUp {
                if ScreenshotMode.scene != nil {
                    DemoSky(view: frame.view, sun: frame.sun).ignoresSafeArea()
                } else {
                    CameraView(detectSun: detecting, onBlobs: { follow($0, view: frame.view) }) { camera = $0 }.ignoresSafeArea()
                }
            }
            Canvas { context, canvasSize in
                if !cameraOn { SunLook.drawSkyView(&context, view: frame.view, sun: frame.sun, size: canvasSize) }
                draw(
                    &context, view: frame.view, day: frame.day, terrainDay: frame.terrainDay, sun: frame.sun, moon: moon,
                    center: frame.center, crossing: frame.crossing)
                if let detected { drawDetected(&context, detected) }
            }
            // The gesture comes before `ignoresSafeArea`, so a tap has the coordinates of the drawing.
            // After it, the location of a tap is off by the safe area.
            .gesture(dragGesture(view: frame.view, detected: detected))
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }

    /// The controls. The bar and the dock have their own layer, so a message never moves them.
    private func panels(_ frame: Frame, dockWidth: Double) -> some SwiftUI.View {
        ZStack(alignment: .top) {
            VStack(spacing: 8) {
                bar(frame)
                dock(frame)
            }
            .frame(maxWidth: dockWidth)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: compact ? .bottomLeading : .bottom)
            // The open dock ends below the buttons.
            .padding(.top, 52)
            VStack(alignment: compact ? .trailing : .center, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    PlaceChip(name: location.shortName) { showPlace = true }
                    Spacer(minLength: 4)
                    if hasSensors {
                        CompassButton(
                            rough: motion.rough, error: CompassTrust.text(sigmaDeg: motion.sigmaDeg, minutesPerDeg: frame.minutesPerDeg)
                        ) {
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
                }
                .frame(maxWidth: compact ? 270 : 520)
            }
        }
        .padding(12)
    }

    private func note(_ text: String) -> some SwiftUI.View {
        Text(text).font(.callout).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 10).skyGlass()
    }

    /// The panel of the old alignment with a tap: the hint and "Cancel".
    private func tapPanels(_ target: AlignTarget) -> some SwiftUI.View {
        VStack(spacing: 8) {
            note(target == .sun ? "Tap the sun in the camera image. Look at the screen, not at the sun." : "Tap the moon in the camera image.")
            if let message { note(message) }
            Spacer()
            Button("Cancel") { aligning = nil }.buttonStyle(WideButtonStyle(fill: SkyColors.glass, ink: .white)).frame(maxWidth: 320)
        }
        .padding(12)
    }

    // MARK: - The bar

    /// The time at the mark, above the dock. It opens the answer for the whole year.
    private func bar(_ frame: Frame) -> some SwiftUI.View {
        let terrainDeg = terrainOn ? frame.mark.map { horizonAt(terrain.profile, azimuthDeg: $0.azimuthDeg) } : nil
        let text = MarkText(
            frame.crossing, mark: frame.mark, timeZone: location.timeZone, roughMinutes: roughMinutes(frame), terrainDeg: terrainDeg)
        return Button {
            if let mark = frame.mark { yearMark = YearMark(direction: mark) }
        } label: {
            HStack(spacing: 12) {
                MarkSymbol()
                VStack(alignment: .leading, spacing: 0) {
                    SlotText(text: text.title, font: .headline.weight(.bold))
                    SlotText(text: text.detail, font: .footnote.weight(.medium), minScale: 0.6).foregroundStyle(.white.opacity(0.85))
                }
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.white.opacity(0.7))
                    .opacity(frame.mark == nil ? 0 : 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .skyGlass(cornerRadius: 22)
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        // Not disabled, because that also makes it pale: the bar looks the same while the phone turns.
        .allowsHitTesting(frame.mark != nil)
        .dynamicTypeSize(...largestText)
        .accessibilityElement(children: .combine)
        .accessibilityHint(frame.mark == nil ? "" : "Shows the answer for the whole year")
        .accessibilityRemoveTraits(frame.mark == nil ? .isButton : [])
        .accessibilityIdentifier("bar")
    }

    /// In landscape, a larger text would leave no room for the dock.
    private var largestText: DynamicTypeSize { compact ? .xxLarge : .accessibility2 }

    private func roughMinutes(_ frame: Frame) -> Double? {
        guard rough else { return nil }
        // The sun speed when the sun is at the mark counts, not the one at the shown time.
        let at = frame.crossing.map { SunSpeed.minutesPerDeg(unixUtc: $0.unixUtc, observer: location.observer, anyAltitude: true) ?? 4 }
        return motion.sigmaDeg * (at ?? 4)
    }

    // MARK: - The dock

    private func dock(_ frame: Frame) -> some SwiftUI.View {
        let zone = location.timeZone
        let date = Date(timeIntervalSince1970: frame.time).formatted(
            Date.FormatStyle(timeZone: zone).weekday(.abbreviated).day().month(.abbreviated))
        return VStack(spacing: 2) {
            DockHandle(open: $yearOpen, label: "The year")
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    SlotText(text: PlaceTime.time(frame.time, zone), font: .title.weight(.bold), minScale: 0.5)
                    // A very large text has no space for "Now".
                    SlotText(text: chosen.isNow && !typeSize.isAccessibilitySize ? "Now · \(date)" : date, minScale: 0.7).foregroundStyle(.white.opacity(0.8))
                }
                NowButton(shown: !chosen.isNow, fill: SkyColors.yellow, ink: SkyColors.onYellow) {
                    withAnimation { chosen = ChosenTime() }
                }
                CameraButton(on: $cameraOn, denied: $cameraDenied)
            }
            TimeStrip(
                start: frame.day.start, end: frame.day.end - 60, time: frame.time, curve: frame.day.curve, look: .hill(SkyColors.yellow),
                marks: sunMarks(frame), handleToCurve: true, label: "Time of day", value: PlaceTime.time(frame.time, zone), onChange: select)
            if yearOpen {
                // In landscape, the year can be higher than the screen. Its height is always the same, so the choice is too.
                ViewThatFits(in: .vertical) {
                    year(frame, date)
                    ScrollView { year(frame, date) }.environment(\.pullDock) { _ in }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .skyGlass(cornerRadius: 30)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dock")
        .environment(\.pullDock) { open in withAnimation(.snappy) { yearOpen = open } }
        .dynamicTypeSize(...largestText)
    }

    /// The open part of the dock: the year, the sunrise and the sunset, and the times over the terrain.
    private func year(_ frame: Frame, _ date: String) -> some SwiftUI.View {
        let band = yearCache.band(observer: location.observer, now: now, calendar: calendar)
        return VStack(alignment: .leading, spacing: 2) {
            TimeStrip(
                start: band.start, end: band.end, time: frame.time, curve: band.lengths, look: .band(SkyColors.yellow), marks: band.marks,
                label: "Day of the year", value: date, step: 86400, largeStep: 30 * 86400, largeStepName: "month", onChange: selectDay)
            SunLine(text: frame.day.summary)
            // It has its space as soon as the terrain is on, because the terrain can arrive later.
            if terrainOn && !Self.demo { SunLine(text: frame.terrainDay?.summary ?? (terrain.status == .missing ? "The mountains are not loaded yet" : "…")) }
        }
    }

    /// The sunrise and the sunset: over the mountains if the terrain is there.
    private func sunMarks(_ frame: Frame) -> [TimeStrip.Mark] {
        (frame.terrainDay?.crossings ?? frame.day.crossings.map(\.unixUtc)).map {
            TimeStrip.Mark(time: $0, text: PlaceTime.time($0, location.timeZone))
        }
    }

    /// Another day at the same time of the day.
    private func selectDay(_ unixUtc: Double) {
        chosen.selectDay(unixUtc, now: now, calendar: calendar, limitDays: YearBand.halfDays)
    }

    private var settings: some SwiftUI.View {
        SettingsView(tapTargets: hasSensors ? tapTargets : []) { target in
            showSettings = false
            message = nil
            chosen = ChosenTime()
            Task {
                await CameraButton.turnOn($cameraOn, denied: $cameraDenied)
                if cameraOn { aligning = target }
            }
        }
    }

    /// The bodies that a tap can use now.
    private var tapTargets: [AlignTarget] {
        let t = now.timeIntervalSince1970
        let sunUp = ((try? sunPosition(t, observer: location.observer))?.altitudeDeg ?? -1) > 0
        let moonUp = ((try? moonPosition(t, observer: location.observer))?.altitudeDeg ?? -1) > 0
        let moonBright = ((try? moonIlluminatedFraction(t)) ?? 0) >= LineUpTargets.minMoonFraction
        return (sunUp ? [.sun] : []) + (moonUp && moonBright ? [.moon] : [])
    }

    @ViewBuilder private var readyMark: some SwiftUI.View {
        if ScreenshotMode.scene != nil && motion.deviceToFrame != nil {
            Rectangle()
                .fill(Color.white.opacity(0.01))
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel("Ready")
                .accessibilityIdentifier(ScreenshotMode.readyIdentifier)
        }
    }

    // MARK: - The view

    /// The demo mode shows no terrain. The most probable place (no location) gets no terrain, so the app waits
    /// for a place before it downloads tiles: the device location, a manual place, or the last place.
    private func updateTerrain() {
        if Self.demo || terrainOn && !location.hasPlace { return }
        terrain.update(observer: location.observer, enabled: terrainOn)
    }

    private func makeView(size: CGSize) -> Almucantar.View {
        var fov = size.width < size.height ? 60.0 : 90.0
        if ScreenshotMode.scene != nil {
            // 65° across the shorter side of the screen, as on Android.
            // Explicit Double values: the mix of CGFloat, Double, and literals in one expression
            // is too slow for the type checker of the CI compiler.
            let half: Double = 32.5 * Double.pi / 180
            let aspect = Double(size.width) / Double(size.height)
            let wideFov: Double = 2 * atan(tan(half) * aspect) * 180 / Double.pi
            fov = size.width <= size.height ? 65 : wideFov
        }
        let virtualCamera =
            (try? cameraFromFov(width: size.width, height: size.height, horizontalFovDeg: fov)) ?? Almucantar.Camera()
        if motion.available, let q = motion.deviceToFrame {
            return Almucantar.View(
                // The scenes of the demo mode are for a device in portrait.
                deviceToEnu: q, screenRotation: ScreenshotMode.scene != nil ? .rotation0 : SkyOrientation.screenRotation(),
                headingOffsetDeg: motion.shownOffsetDeg,
                camera: cameraOn ? (camera ?? virtualCamera) : virtualCamera)
        }
        return Almucantar.View(deviceToEnu: SkyOrientation.upright(azimuthDeg: dragAzimuth, pitchDeg: dragPitch), camera: virtualCamera)
    }

    /// The old alignment with a tap looks for the sun in the camera image.
    private var detecting: Bool { cameraOn && aligning == .sun }

    /// The bright regions of a camera frame move the track of the sun. The search does not use the heading, because it
    /// can be wrong: it starts at the middle of the view and takes a region at the height of the sun. The track has the
    /// directions of the orientation frame, so the view has no heading offset here.
    private func follow(_ blobs: [ViewBlob], view: Almucantar.View) {
        guard detecting, let sun = try? sunPosition(now.timeIntervalSince1970, observer: location.observer) else {
            sunTrack = nil
            return
        }
        var frameView = view
        frameView.headingOffsetDeg = 0
        guard let center = try? unproject(frameView, ScreenPoint(x: view.camera.cx, y: view.camera.cy)) else { return }
        let candidates = blobs.compactMap { blob -> SunCandidate? in
            guard let direction = try? unproject(frameView, ScreenPoint(x: blob.center.x, y: blob.center.y)),
                let edge = try? unproject(frameView, ScreenPoint(x: blob.center.x + blob.radius, y: blob.center.y)),
                abs(direction.altitudeDeg - sun.altitudeDeg) <= Self.bodyTapMaxAltitudeErrorDeg
            else { return nil }
            return SunCandidate(direction: direction, radiusDeg: Geo.angleBetweenDeg(direction, edge))
        }
        sunTrack = SunTrack.next(
            sunTrack, candidates: candidates, sun: center, maxSeparationDeg: 90, timeS: ProcessInfo.processInfo.systemUptime)
    }

    /// The tracked sun in the points of the screen, or nil.
    private func detectedSun(view: Almucantar.View) -> DetectedSun? {
        guard let track = sunTrack, track.shown, detecting else { return nil }
        let azimuth = (track.direction.azimuthDeg + view.headingOffsetDeg + 720).truncatingRemainder(dividingBy: 360)
        let direction = Horizontal(azimuthDeg: azimuth, altitudeDeg: track.direction.altitudeDeg)
        guard let at = SkyDrawing.point(view, direction) else { return nil }
        let radius = view.camera.fx * tan(track.radiusDeg * .pi / 180)
        let sun = try? sunPosition(now.timeIntervalSince1970, observer: location.observer)
        let aligned = sun.map { Geo.angleBetweenDeg($0, direction) <= SunTrack.alignedDeg } ?? false
        return DetectedSun(blob: ViewBlob(center: at, radius: radius), aligned: aligned)
    }

    private func dragGesture(view: Almucantar.View, detected: DetectedSun?) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !motion.available || motion.deviceToFrame == nil else { return }
                if dragStart == nil { dragStart = (dragAzimuth, dragPitch) }
                guard let start = dragStart else { return }
                dragAzimuth = (start.azimuth - value.translation.width * 0.15 + 360).truncatingRemainder(dividingBy: 360)
                dragPitch = min(80, max(-80, start.pitch + value.translation.height * 0.15))
            }
            .onEnded { value in
                dragStart = nil
                guard abs(value.translation.width) < 10, abs(value.translation.height) < 10 else { return }
                tap(view: view, at: value.location, detected: detected)
            }
    }

    private func tap(view: Almucantar.View, at point: CGPoint, detected: DetectedSun?) {
        let now = Date().timeIntervalSince1970
        let observer = location.observer
        if let detected, hypot(point.x - detected.blob.center.x, point.y - detected.blob.center.y) < detected.blob.radius + 48,
            let sun = try? sunPosition(now, observer: observer)
        {
            message = alignWithBody(view: view, at: detected.blob.center, body: sun, name: "sun")
            aligning = nil
        } else if aligning == .sun, let sun = try? sunPosition(now, observer: observer) {
            message = alignWithBody(view: view, at: point, body: sun, name: "sun")
            aligning = nil
        } else if aligning == .moon, let moon = try? moonPosition(now, observer: observer) {
            message = alignWithBody(view: view, at: point, body: moon, name: "moon")
            aligning = nil
        }
    }

    /// Calibrates the heading with a tap on the sun or the moon. Returns the message for the user.
    private func alignWithBody(view: Almucantar.View, at point: CGPoint, body: Horizontal, name: String) -> String {
        let screen = ScreenPoint(x: point.x, y: point.y)
        guard let tapped = try? unproject(view, screen) else { return "That point is not on the sky." }
        let altitudeError = abs(tapped.altitudeDeg - body.altitudeDeg)
        if altitudeError > Self.bodyTapMaxAltitudeErrorDeg {
            return String(format: "That is %.0f° too high or too low for the %@. Tap the %@ itself.", altitudeError, name, name)
        }
        return apply(
            try? headingFromDirection(view, point: screen, trueAzimuthDeg: body.azimuthDeg, sigmaDeg: Self.bodyTapSigmaDeg),
            name: name)
    }

    private func apply(_ measurement: HeadingMeasurement?, name: String) -> String {
        guard let measurement else { return "The alignment failed." }
        let change = (measurement.offsetDeg - motion.estimate.offsetDeg + 540).truncatingRemainder(dividingBy: 360) - 180
        motion.apply(measurement)
        return String(
            format: "Aligned with the %@: turned by %.1f°, now exact to ±%.1f°.", name, abs(change),
            sqrt(motion.estimate.varianceDeg2))
    }

    // MARK: - Drawing

    /// A label of sonnseite: bold, upright relative to the horizon. It is white with a dark shadow,
    /// or dark with a light halo on a bright sky.
    private func label(
        _ context: inout GraphicsContext, _ view: Almucantar.View, _ direction: Horizontal, _ text: String, gap: Double,
        bright: Bool
    ) {
        SkyDrawing.label(
            &context, view, direction,
            Text(text).font(.system(size: 14, weight: .bold)).foregroundColor(bright ? SunLook.ink : .white), gap: gap,
            shadow: bright ? SunLook.halo : .black)
    }

    private func draw(
        _ context: inout GraphicsContext, view: Almucantar.View, day: SkyDay, terrainDay: TerrainDay?, sun: Horizontal?,
        moon: MoonAt?, center: Horizontal?, crossing: AzimuthCrossing?
    ) {
        let yellow = Color(red: 1, green: 0.784, blue: 0.239)
        let blue = Color(red: 0.498, green: 0.847, blue: 1)
        let green = Color(red: 0.6, green: 0.86, blue: 0.56)
        // In the sky view, the sky is bright by day, so the labels and the helpers are dark. On the
        // camera image, they are light.
        let bright = !cameraOn && (sun?.altitudeDeg ?? -90) > -4
        let helper = bright ? SunLook.helper : blue
        let ink = bright ? SunLook.ink : Color.white
        let hasTerrain = !terrain.lines.isEmpty
        if hasTerrain && !cameraOn { SkyDrawing.fillTerrain(&context, view, lines: terrain.lines, color: green.opacity(0.12)) }
        if let horizon = try? horizonLine(view) {
            // The 0° horizon stays, but the terrain line is the one that the user sees.
            context.stroke(SkyDrawing.path(horizon), with: .color(.white.opacity(hasTerrain ? 0.3 : 0.8)), lineWidth: hasTerrain ? 1 : 1.5)
        }
        for line in terrain.lines {
            if let lines = try? projectLine(view, line) {
                context.stroke(SkyDrawing.path(lines), with: .color(green), lineWidth: 2)
            }
        }
        for (az, name) in [(0.0, "N"), (90.0, "E"), (180.0, "S"), (270.0, "W")] {
            label(&context, view, Horizontal(azimuthDeg: az, altitudeDeg: 0), name, gap: 14, bright: bright)
        }
        for guide in guidesOn ? day.guides : [] {
            if let lines = try? projectLine(view, guide) {
                context.stroke(SkyDrawing.path(lines), with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
        }
        if let lines = try? projectLine(view, day.path) {
            context.stroke(SkyDrawing.path(lines), with: .color(yellow.opacity(0.5)), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
        }
        // With a rough compass, the path is a soft band with the width of the error.
        if rough {
            let sigma = min(45, motion.sigmaDeg)
            for step in -6...6 {
                let shift = sigma * Double(step) / 6
                for segment in day.daySegments {
                    let moved = segment.map { Horizontal(azimuthDeg: $0.azimuthDeg + shift, altitudeDeg: $0.altitudeDeg) }
                    guard let lines = try? projectLine(view, moved) else { continue }
                    let width = max(8, view.camera.fx * tan(sigma / 4 * .pi / 180))
                    context.stroke(SkyDrawing.path(lines), with: .color(yellow.opacity(0.085)), lineWidth: width)
                }
            }
        }
        for segment in rough ? [] : terrainDay?.visible ?? day.daySegments {
            guard let lines = try? projectLine(view, segment) else { continue }
            // A dark edge, so the path is easy to see on a bright sky.
            context.stroke(SkyDrawing.path(lines), with: .color(SunLook.hex(0xb45f06, 0.35)), lineWidth: 6)
            context.stroke(SkyDrawing.path(lines), with: .color(yellow.opacity(0.25)), lineWidth: 12)
            context.stroke(SkyDrawing.path(lines), with: .color(yellow), lineWidth: 3.5)
        }
        // The parts of the path behind the terrain: dimmer and dashed.
        for segment in terrainDay?.hidden ?? [] {
            guard let lines = try? projectLine(view, segment) else { continue }
            context.stroke(SkyDrawing.path(lines), with: .color(yellow.opacity(0.6)), style: StrokeStyle(lineWidth: 2.5, dash: [5, 5]))
        }
        for hour in rough ? [] : day.hours {
            guard let p = SkyDrawing.point(view, hour.direction) else { continue }
            context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(yellow))
            label(&context, view, hour.direction, hour.label, gap: 12, bright: bright)
        }
        if let crossing, let center {
            let end = crossing.sun.altitudeDeg
            let steps = max(2, Int(abs(end).rounded(.up)))
            let vertical = (0...steps).map { Horizontal(azimuthDeg: center.azimuthDeg, altitudeDeg: end * Double($0) / Double(steps)) }
            if let lines = try? projectLine(view, vertical) {
                context.stroke(SkyDrawing.path(lines), with: .color(helper), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            }
            if let p = SkyDrawing.point(view, crossing.sun) {
                context.stroke(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(helper), lineWidth: 2.5)
            }
        }
        // The moon with its phase. The faint disc shows the dark part.
        if let moon, let p = SkyDrawing.point(view, moon.direction) {
            SkyDrawing.drawMoon(&context, view, moon, sun: sun, at: p, radius: 11)
            label(&context, view, moon.direction, "moon", gap: 20, bright: bright)
        }
        // The sun, or an arrow at the border of the screen that points to it.
        let sunColor = Color(red: 1, green: 0.878, blue: 0.541)
        if let sun, let center, let (at, direction) = SkyDrawing.edgeIndicator(view, from: center, to: sun) {
            SkyDrawing.drawArrow(&context, at: at, direction: direction, color: sunColor)
            let dot = CGPoint(x: at.x - direction.x * 26, y: at.y - direction.y * 26)
            context.fill(Path(ellipseIn: CGRect(x: dot.x - 6, y: dot.y - 6, width: 12, height: 12)), with: .color(sunColor))
        } else if let sun, let p = SkyDrawing.point(view, sun) {
            // A light disc with a soft yellow glow.
            var glow = context
            glow.addFilter(.shadow(color: SunLook.hex(0xffbe3c, 0.95), radius: 13))
            glow.fill(Path(ellipseIn: CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)), with: .color(SunLook.hex(0xfff4d2)))
        }
        let c = CGPoint(x: view.camera.cx, y: view.camera.cy)
        context.stroke(Path(ellipseIn: CGRect(x: c.x - 20, y: c.y - 20, width: 40, height: 40)), with: .color(ink), lineWidth: 2)
        context.fill(Path(ellipseIn: CGRect(x: c.x - 2.5, y: c.y - 2.5, width: 5, height: 5)), with: .color(ink))
    }

    /// A box around the detected sun, with a hint to tap it.
    private func drawDetected(_ context: inout GraphicsContext, _ sun: DetectedSun) {
        let color = sun.aligned ? Color(red: 0.647, green: 0.839, blue: 0.655) : Color(red: 1, green: 0.878, blue: 0.51)
        let r = sun.blob.radius + 14
        let c = sun.blob.center
        context.stroke(
            Path(roundedRect: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), cornerRadius: 8),
            with: .color(color), lineWidth: 2.5)
        context.draw(
            Text("Tap the sun").font(.system(size: 13, weight: .bold)).foregroundColor(.white),
            at: CGPoint(x: c.x, y: c.y - r - 10))
    }

    /// The path of the sun over the camera image of the alignment, today and now.
    private func drawLineUpPath(_ context: inout GraphicsContext, _ view: Almucantar.View, _ unixUtc: Double) {
        let today = dayCache.day(observer: location.observer, date: Date(timeIntervalSince1970: unixUtc), calendar: calendar)
        for segment in today.daySegments {
            guard let lines = try? projectLine(view, segment) else { continue }
            context.stroke(SkyDrawing.path(lines), with: .color(SunLook.hex(0xb45f06, 0.35)), lineWidth: 6)
            context.stroke(SkyDrawing.path(lines), with: .color(SkyColors.yellow), lineWidth: 3)
        }
        for hour in today.hours {
            guard let p = SkyDrawing.point(view, hour.direction) else { continue }
            context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(SkyColors.yellow))
            label(&context, view, hour.direction, hour.label, gap: 14, bright: false)
        }
    }
}

/// The speed of the sun along the horizon, which says what an error of the heading means in time.
enum SunSpeed {
    /// The minutes that one degree of azimuth is worth, or nil if the sun is below the horizon.
    static func minutesPerDeg(unixUtc: Double, observer: Observer, anyAltitude: Bool = false) -> Double? {
        guard let a = try? sunPosition(unixUtc - 300, observer: observer), let b = try? sunPosition(unixUtc + 300, observer: observer),
            anyAltitude || (a.altitudeDeg + b.altitudeDeg) / 2 > 0
        else { return nil }
        let turn = abs(AimHold.wrap180(b.azimuthDeg - a.azimuthDeg))
        return turn > 0.01 ? 10 / turn : nil
    }
}

/// The mark in the middle of the sky as a symbol: the ring with the point.
private struct MarkSymbol: SwiftUI.View {
    var body: some SwiftUI.View {
        Circle().strokeBorder(.white, lineWidth: 2).frame(width: 26, height: 26)
            .overlay { Circle().fill(.white).frame(width: 5, height: 5) }
            .accessibilityHidden(true)
    }
}

/// A line of the open dock: the times of the sun. A very large text has two lines.
private struct SunLine: SwiftUI.View {
    let text: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some SwiftUI.View {
        SlotText(text: text, font: .footnote, lines: typeSize.isAccessibilitySize ? 2 : 1, minScale: 0.8)
            .foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 8)
    }
}

/// The text of the bar.
struct MarkText: Equatable {
    let title: String
    let detail: String

    /// With a rough compass, the time is rounded to 5 minutes, and `roughMinutes` is its error. `terrainDeg` is the
    /// height of the mountains in the direction of the mark.
    init(_ crossing: AzimuthCrossing?, mark: Horizontal?, timeZone: TimeZone, roughMinutes: Double?, terrainDeg: Double? = nil) {
        guard let mark else {
            (title, detail) = ("Aim at the sky", "to see when the sun gets there")
            return
        }
        guard let crossing else {
            (title, detail) = ("No sun here", "on this day")
            return
        }
        title =
            roughMinutes == nil
            ? PlaceTime.time(crossing.unixUtc, timeZone) : "about " + PlaceTime.time((crossing.unixUtc / 300).rounded() * 300, timeZone)
        let over = crossing.sun.altitudeDeg - mark.altitudeDeg
        // A sun that nobody sees comes before the error of its time.
        if crossing.sun.altitudeDeg < 0 {
            detail = "sun below the horizon"
        } else if crossing.sun.altitudeDeg < terrainDeg ?? 0 {
            detail = "sun behind the mountains"
        } else if let roughMinutes {
            detail = roughMinutes <= 90 ? String(format: "%.0f min either way", roughMinutes) : "the compass is too rough"
        } else {
            detail = abs(over) <= 0.5 ? "sun at your mark" : over > 0 ? "sun above your mark" : "sun below your mark"
        }
    }
}
