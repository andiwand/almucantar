import AVFoundation
import Almucantar
import Combine
import SwiftUI

/// The alignment: aim, hold still, done. The app names one target, the user puts it in the ring and holds
/// the phone still. The view covers the whole screen and always shows the real sky of now, so the time and
/// the camera of the screen below it stay as they are. The rules are in
/// `design/2026-12-20-implementation.md`.
struct LineUpView: SwiftUI.View {
    @ObservedObject var motion: MotionTracker
    @ObservedObject var location: LocationProvider
    @ObservedObject var terrain: TerrainHorizon
    /// The bright stars and planets at a time, for the night.
    let brightObjects: (Double) -> [BrightObject]
    /// What the app draws over the camera image, for example the path of the sun.
    var drawSky: (inout GraphicsContext, Almucantar.View, Double) -> Void = { _, _, _ in }
    /// What the app draws, for the result: "The sky was 11° off".
    var drawn = "sky"
    /// The minutes that one degree of the heading is worth, for the result, or nil for degrees.
    var minutesPerDeg: Double?
    let onClose: () -> Void

    @State private var hold = AimHold()
    @State private var target: LineUpTarget?
    @State private var scene = LineUpTargets.Scene()
    @State private var camera: Almucantar.Camera?
    @State private var cameraAllowed = true
    @State private var track: SunTrack?
    @State private var entry = AimEntry()
    /// The user took the lock back, and did nothing after it.
    @State private var undone = false
    /// How far the user dragged the drawn ridge, and the heading when the drag started to count.
    @State private var ridgeDeg = 0.0
    @State private var ridgeStart: Double?
    @State private var ridgeBase: Double?
    @State private var landmark: Observer?
    /// The chosen landmark was too near for the accuracy of the place.
    @State private var refused = false
    @State private var picking = false
    @State private var result: LineUpText.Result?
    @State private var locks = 0

    /// The frames of the hold: 30 per second are enough for the mean, also if the sensors are faster. It is a state,
    /// because the screen below makes this view again for each motion of the phone, and a new timer would never fire.
    @State private var frames = Timer.publish(every: 1 / 30.0, on: .main, in: .common).autoconnect()
    private static let yellow = SkyColors.yellow
    private static let blue = Color(red: 0.498, green: 0.847, blue: 1)

    private var locked: Bool { result != nil }
    private var hasPlace: Bool { location.hasPlace || LineUpDemo.current != nil }

    private func time() -> Double { LineUpDemo.current?.unixUtc ?? Date().timeIntervalSince1970 }

    var body: some SwiftUI.View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom)
            let view = makeView(size)
            ZStack {
                Color(red: 0.04, green: 0.06, blue: 0.12).ignoresSafeArea()
                if cameraAllowed && LineUpDemo.current == nil {
                    CameraView(detectSun: target == .sun || target == .moon, onBlobs: { follow($0, view: view) }) { camera = $0 }
                        .ignoresSafeArea()
                }
                Canvas { context, canvasSize in
                    if let demo = LineUpDemo.current { demo.draw(&context, view: measuring(view), size: canvasSize) }
                    draw(&context, view: shown(view))
                }
                .gesture(ridgeDrag(view: view))
                .ignoresSafeArea()
                .accessibilityHidden(true)
                panels
            }
            .onReceive(frames) { _ in step(view: view) }
        }
        .task { await prepare() }
        .sensoryFeedback(.success, trigger: locks)
        .onChange(of: message.title) { AccessibilityNotification.Announcement(message.title).post() }
        .fullScreenCover(isPresented: $picking) {
            MapPicker(observer: location.observer) { picked in
                // A cancel goes back to the alignment.
                picking = false
                if let picked { pick(picked) }
            }
            .nestedRedLight()
        }
    }

    // MARK: - The texts and the buttons

    private var message: LineUpText.Message {
        if !hasPlace { return LineUpText.noPlace(notice: location.notice) }
        if let result { return LineUpText.locked(result, drawn: drawn, minutesPerDeg: minutesPerDeg) }
        if target == .landmark, landmark == nil { return LineUpText.noLandmark(refused: refused) }
        return LineUpText.message(
            target: target, state: hold.state, undone: undone || entry.mustLeave,
            place: truth.map { LineUpTargets.heightAndSide($0) })
    }

    private var panels: some SwiftUI.View {
        VStack(spacing: 10) {
            if !locked {
                HStack {
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).skyGlass()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                .overlay(alignment: .center) { if compact { card.padding(.horizontal, 60) } }
            } else if compact {
                card
            }
            if !compact { card }
            if !cameraAllowed && !locked {
                OpenSettings(title: "Allow the camera in Settings")
            }
            if !hasPlace && location.denied { OpenSettings(title: "Allow the location in Settings") }
            Spacer(minLength: 0)
            buttons
        }
        .padding(12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    @Environment(\.verticalSizeClass) private var heightClass
    private var compact: Bool { heightClass == .compact }

    private var card: some SwiftUI.View {
        VStack(spacing: 4) {
            Text(message.title).font(.headline)
            if !message.detail.isEmpty { Text(message.detail).font(.subheadline).foregroundStyle(.white.opacity(0.85)) }
            if let warning = message.warning { Text(warning).font(.subheadline).foregroundStyle(.white.opacity(0.85)) }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 420)
        .skyGlass(cornerRadius: 24, opacity: 0.9)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lineup-message")
    }

    private var buttons: some SwiftUI.View {
        let layout = compact ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
        return Group {
            if locked {
                HStack(spacing: 10) {
                    Button("Undo", action: undo).buttonStyle(WideButtonStyle(fill: SkyColors.glass, ink: .white))
                    Button("Done", action: close).buttonStyle(WideButtonStyle())
                }
            } else if !hasPlace {
                Button {
                    location.useDeviceLocation()
                } label: {
                    if location.asking { ProgressView().tint(SkyColors.onYellow) } else { Text("Use my location") }
                }
                .buttonStyle(WideButtonStyle())
                .disabled(location.asking)
            } else if let target {
                layout {
                    if target == .ridge {
                        Button("Lock it", action: lockRidge).buttonStyle(WideButtonStyle())
                    } else if truth != nil, entry.asksForTap {
                        Button("It's in the ring") {
                            undone = false
                            entry.userTapped()
                        }
                        .buttonStyle(WideButtonStyle())
                    }
                    if target == .landmark {
                        Button(landmark == nil ? "Choose it on the map" : "Choose another one") { picking = true }
                            .buttonStyle(landmark == nil ? WideButtonStyle() : Self.quiet)
                    }
                    if LineUpTargets.available(scene).count > 1 {
                        Button(target == .landmark && landmark == nil ? "Try something else" : "I can't see \(target.name)", action: skip)
                            .buttonStyle(Self.quiet)
                    }
                }
            }
        }
        .frame(maxWidth: compact ? 560 : 380)
    }

    private static let quiet = WideButtonStyle(fill: SkyColors.glass, ink: .white)

    // MARK: - The target

    private func prepare() async {
        if LineUpDemo.current == nil { cameraAllowed = await AVCaptureDevice.requestAccess(for: .video) }
        while !Task.isCancelled {
            look()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Looks at the sky of now. The target stays while it is available.
    private func look() {
        let t = time()
        let observer = location.observer
        scene = LineUpTargets.Scene(
            sun: try? sunPosition(t, observer: observer), moon: try? moonPosition(t, observer: observer),
            moonFraction: (try? moonIlluminatedFraction(t)) ?? 0, bright: brightObjects(t),
            terrainDeg: terrain.profile?.altitudeDeg ?? [], hasPlace: hasPlace,
            accuracyM: location.accuracyM, camera: cameraAllowed)
        guard !locked else { return }
        // A new place can be too rough for the landmark.
        if let landmark { pick(landmark) }
        let list = LineUpTargets.available(scene)
        if let target, list.contains(target) || hold.progress > 0 { return }
        choose(LineUpDemo.current?.target(list) ?? list.first)
    }

    private func skip() {
        guard let target else { return }
        choose(LineUpTargets.next(after: target, in: LineUpTargets.available(scene)))
    }

    private func choose(_ next: LineUpTarget?) {
        target = next
        restart()
        if next == .landmark, let demo = LineUpDemo.current { landmark = demo.landmark(from: location.observer) }
        if LineUpDemo.current?.tapped == true { entry.userTapped() }
    }

    /// Starts a new attempt with the same target.
    private func restart(undone: Bool = false) {
        hold = AimHold()
        entry = AimEntry(target, undone: undone)
        self.undone = undone
        track = nil
        ridgeDeg = 0
        ridgeBase = nil
    }

    /// Takes a landmark, or refuses it if its direction is not good enough.
    private func pick(_ picked: Observer) {
        let error = LineUpTargets.landmarkErrorDeg(picked, from: location.observer, accuracyM: location.accuracyM)
        refused = error > LineUpTargets.maxPlaceErrorDeg
        let next = refused ? nil : picked
        if next == landmark { return }
        landmark = next
        if target == .landmark { restart() }
    }

    /// The true direction of the target now.
    private var truth: Horizontal? {
        switch target {
        case .sun: scene.sun
        case .moon: scene.moon
        case .bright(let name): scene.bright.first { $0.name == name }?.direction
        case .landmark:
            landmark.map { Horizontal(azimuthDeg: Geo.bearingDeg(from: location.observer, to: $0), altitudeDeg: 0) }
        case .ridge, nil: nil
        }
    }

    // MARK: - The hold

    private func makeView(_ size: CGSize) -> Almucantar.View {
        let virtual =
            (try? cameraFromFov(
                width: size.width, height: size.height, horizontalFovDeg: size.width < size.height ? 60 : 90)) ?? Almucantar.Camera()
        return Almucantar.View(
            deviceToEnu: motion.deviceToFrame ?? SkyOrientation.upright(azimuthDeg: 0, pitchDeg: 0),
            screenRotation: LineUpDemo.current != nil ? .rotation0 : SkyOrientation.screenRotation(),
            headingOffsetDeg: motion.shownOffsetDeg, camera: cameraAllowed ? (camera ?? virtual) : virtual)
    }

    /// The view in the orientation frame, for all that the app measures.
    private func measuring(_ view: Almucantar.View) -> Almucantar.View {
        var frame = view
        frame.headingOffsetDeg = 0
        return frame
    }

    /// The view that the sky is drawn with: with the drag of the ridge.
    private func shown(_ view: Almucantar.View) -> Almucantar.View {
        guard target == .ridge, !locked, let ridgeBase else { return view }
        var dragged = view
        dragged.headingOffsetDeg = ridgeBase - ridgeDeg
        return dragged
    }

    /// The bright regions of a camera frame near the ring. The search does not use the heading, because the
    /// heading is wrong: that is the reason for the alignment.
    private func follow(_ blobs: [ViewBlob], view: Almucantar.View) {
        let frame = measuring(view)
        guard let center = try? unproject(frame, ScreenPoint(x: view.camera.cx, y: view.camera.cy)) else { return }
        let candidates = blobs.compactMap { blob -> SunCandidate? in
            guard let direction = try? unproject(frame, ScreenPoint(x: blob.center.x, y: blob.center.y)),
                let edge = try? unproject(frame, ScreenPoint(x: blob.center.x + blob.radius, y: blob.center.y))
            else { return nil }
            return SunCandidate(direction: direction, radiusDeg: Geo.angleBetweenDeg(direction, edge))
        }
        track = SunTrack.next(
            track, candidates: candidates, sun: center, maxSeparationDeg: AimHold.ringDeg * 1.5,
            timeS: ProcessInfo.processInfo.systemUptime)
    }

    private func observation(view: Almucantar.View, timeS: Double) -> AimHold.Observation? {
        guard let target, target != .ridge, let truth,
            let center = try? unproject(measuring(view), ScreenPoint(x: view.camera.cx, y: view.camera.cy))
        else { return nil }
        var detected: Horizontal?
        if let demo = LineUpDemo.current {
            detected = demo.detection(truth: truth, progress: hold.progress)
        } else if target == .sun || target == .moon, let track, track.shown, timeS - track.lastSeenS < 0.2 {
            detected = track.direction
        }
        let error = target == .landmark
            ? landmark.map { LineUpTargets.landmarkErrorDeg($0, from: location.observer, accuracyM: location.accuracyM) } : nil
        return entry.observation(timeS: timeS, truth: truth, center: center, detected: detected, extraErrorDeg: error ?? 0)
    }

    private func step(view: Almucantar.View) {
        if ridgeBase == nil, target == .ridge { ridgeBase = motion.shownOffsetDeg }
        guard !locked, target != .ridge else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let wasLeaving = entry.mustLeave
        let seen = observation(view: view, timeS: now)
        if wasLeaving && !entry.mustLeave { undone = false }
        if LineUpDemo.current?.frozen(hold) == true { return }
        hold.step(timeS: now, observation: seen)
        entry.after(progress: hold.progress, timeS: now)
        if let result = hold.result { lock(result.measurement) }
    }

    private func lock(_ measurement: HeadingMeasurement) {
        result = motion.sigmaDeg >= 90 ? .first : .turned(abs(AimHold.wrap180(measurement.offsetDeg - motion.estimate.offsetDeg)))
        motion.lock(measurement)
        locks += 1
    }

    private func lockRidge() {
        guard let ridgeBase else { return }
        let error = LineUpTargets.ridgeErrorDeg(accuracyM: location.accuracyM)
        lock(HeadingMeasurement(offsetDeg: ridgeBase - ridgeDeg, varianceDeg2: error * error))
    }

    private func undo() {
        motion.undoLock()
        result = nil
        restart(undone: true)
    }

    private func close() {
        motion.keepLock()
        onClose()
    }

    /// The drawn ridge follows the finger.
    private func ridgeDrag(view: Almucantar.View) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard target == .ridge, !locked else { return }
                undone = false
                if ridgeStart == nil { ridgeStart = ridgeDeg }
                let degPerPoint = atan(1 / view.camera.fx) * 180 / .pi
                ridgeDeg = (ridgeStart ?? 0) + value.translation.width * degPerPoint
            }
            .onEnded { _ in ridgeStart = nil }
    }

    // MARK: - Drawing

    private func draw(_ context: inout GraphicsContext, view: Almucantar.View) {
        let center = CGPoint(x: view.camera.cx, y: view.camera.cy)
        if target == .ridge {
            for line in terrain.lines {
                guard let lines = try? projectLine(view, line) else { continue }
                context.stroke(SkyDrawing.path(lines), with: .color(.black.opacity(0.35)), lineWidth: 6)
                context.stroke(SkyDrawing.path(lines), with: .color(Self.yellow), lineWidth: 3)
            }
            return
        }
        drawSky(&context, view, time())
        // Where the app thinks that the target is. With the lock, it comes to the real one.
        if let truth, target != .landmark {
            if let at = SkyDrawing.point(view, truth), CGRect(x: 0, y: 0, width: view.camera.width, height: view.camera.height).contains(at) {
                context.stroke(Path(ellipseIn: CGRect(x: at.x - 9, y: at.y - 9, width: 18, height: 18)), with: .color(Self.blue), lineWidth: 2)
                if case .bright(let name) = target {
                    var label = context
                    label.addFilter(.shadow(color: .black, radius: 2))
                    label.draw(
                        Text(name).font(.footnote.weight(.semibold)).foregroundStyle(Self.blue), at: CGPoint(x: at.x + 14, y: at.y),
                        anchor: .leading)
                }
            } else if let from = try? unproject(view, ScreenPoint(x: center.x, y: center.y)),
                let (at, direction) = SkyDrawing.edgeIndicator(view, from: from, to: truth)
            {
                SkyDrawing.drawArrow(&context, at: at, direction: direction, color: Self.blue)
            }
        }
        // The ring, with the progress of the hold.
        let radius = max(38, view.camera.fx * tan(AimHold.ringDeg * .pi / 180) + 8)
        let ring = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
        context.stroke(Path(ellipseIn: ring), with: .color(.black.opacity(0.3)), lineWidth: 6)
        context.stroke(Path(ellipseIn: ring), with: .color(.white), lineWidth: 3)
        if hold.progress > 0 || locked {
            var arc = Path()
            arc.addArc(
                center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * (locked ? 1 : hold.progress)),
                clockwise: false)
            context.stroke(arc, with: .color(Self.yellow), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        }
        if locked {
            let at = CGPoint(x: center.x + radius * 0.8, y: center.y - radius * 0.8)
            context.fill(Path(ellipseIn: CGRect(x: at.x - 14, y: at.y - 14, width: 28, height: 28)), with: .color(Self.yellow))
            context.draw(Text(Image(systemName: "checkmark")).font(.system(size: 14, weight: .bold)).foregroundStyle(SkyColors.onYellow), at: at)
        } else if entry.tap.active || entry.asksForTap {
            context.fill(Path(ellipseIn: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)), with: .color(.white))
        }
    }
}

/// The texts of the alignment, without the view, so the tests can read them. The table with the texts is in
/// `design/2026-12-20-implementation.md`; all platforms have the same ones.
enum LineUpText {
    struct Message: Equatable {
        var title: String
        var detail = ""
        /// The message with the sun always has the warning, also if the second line is another one.
        var warning: String?
    }

    static let sunWarning = "Look at the screen, not at the sun"

    /// What a lock did.
    enum Result: Equatable {
        /// It was the first heading.
        case first
        /// The heading was this much off, in degrees.
        case turned(Double)
    }

    static func noPlace(notice: String?) -> Message {
        Message(title: "Where are you?", detail: notice ?? "The sky is different in every place")
    }

    static func noLandmark(refused: Bool) -> Message {
        refused
            ? Message(title: "Pick something farther away", detail: "This one is too near for a good direction")
            : Message(title: "Pick something you can see", detail: "A tower or a summit, some kilometers away")
    }

    /// `drawn` is what the app draws: "path" or "sky".
    static func locked(_ result: Result, drawn: String, minutesPerDeg: Double?) -> Message {
        guard case .turned(let deg) = result else { return Message(title: "Locked", detail: "The app knows the direction now") }
        if deg < 1 { return Message(title: "Locked", detail: "It was right already") }
        let minutes = minutesPerDeg.map { deg * $0 } ?? .infinity
        return Message(
            title: "Locked",
            detail: String(format: "The \(drawn) was %.0f° off", deg)
                + (minutes <= 90 ? String(format: ", about %.0f minutes", minutes) : ""))
    }

    static func message(target: LineUpTarget?, state: AimHold.State, undone: Bool, place: String?) -> Message {
        guard let target else { return Message(title: "Looking for a target", detail: "One moment") }
        let back = "The old heading is back"
        if target == .ridge {
            let drag = "Drag the line onto the ridge"
            return undone ? Message(title: back, detail: drag) : Message(title: drag)
        }
        var message = text(target, state, place)
        if undone {
            message = Message(title: back, detail: target == .sun || target == .moon ? "Turn away and aim again" : "Aim again")
        }
        if target == .sun, message.detail != sunWarning { message.warning = sunWarning }
        return message
    }

    private static func text(_ target: LineUpTarget, _ state: AimHold.State, _ place: String?) -> Message {
        let name = target.name
        switch state {
        case .holding, .locked: return Message(title: "Hold still", detail: target == .sun ? sunWarning : "")
        case .moving: return Message(title: "Hold a little stiller", detail: "Keep \(name) in the ring")
        case .lost:
            return Message(
                title: name.prefix(1).uppercased() + name.dropFirst() + " went away", detail: "Hold on, it continues when \(name) is back")
        case .wrongHeight: return Message(title: "That isn't \(name)", detail: "It is too high or too low")
        case .searching:
            let detail = target == .sun ? sunWarning : target == .landmark ? "The one that you marked on the map" : place ?? ""
            return Message(title: "Put \(name) in the ring", detail: detail)
        }
    }
}
