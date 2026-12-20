import Almucantar
import SwiftUI
import UniformTypeIdentifiers

// The shot: the photo from the spot in first person fills the screen. The dock has a dial for the lens, a strip
// for the light, and one main button that follows the plan. A drag turns the view, a pinch zooms it, and a
// double tap aims it again.

/// A photo. Without a frame, it is dark.
struct PhotoCanvas: SwiftUI.View {
    let frame: PhotoFrame?
    /// The height of the center of the photo, from 0 (the top) to 1. A panel can cover the lower part.
    var center = 0.5

    var body: some SwiftUI.View {
        Canvas { context, size in
            if let frame {
                // The rectangle around the center covers the whole canvas.
                let half = max(center, 1 - center) * size.height
                let r = CGRect(x: 0, y: center * size.height - half, width: size.width, height: 2 * half)
                PhotoPainter(r: r, f: frame).draw(&context)
             }
        }
        .background(Shade.night)
        .clipped()
    }
}

/// The last frame of a photo. The sky changes with the time and the lens; a pan changes only the view, so
/// a drag calculates no sky.
@MainActor
private final class FrameCache {
    private struct Key: Equatable {
        let t: Double
        let focalMm: Int
        let sky: Bool
        let timeZone: TimeZone
    }
    private var key: Key?
    private var frame: PhotoFrame?

    func frame(_ shot: Shot, _ horizon: Horizon, at t: Double, focalMm: Int, pan: Pan, timeZone: TimeZone, sky: Sky?)
        -> PhotoFrame?
    {
        let new = Key(t: t, focalMm: focalMm, sky: sky != nil, timeZone: timeZone)
        if new != key {
            key = new
            frame = try? shot.frame(horizon, at: t, focalMm: focalMm, timeZone: timeZone, sky: sky)
        }
        frame?.view = shot.view(focalMm: focalMm, pan: pan)
        return frame
    }
}

/// The light over the time of a shot, for its strip: the day, the sunset, the blue hour, and the night.
enum LightStrip {
    private static let colors: [(sunDeg: Double, color: RGB)] = [
        (-18, RGB(r: 18, g: 14, b: 42)), (-12, RGB(r: 36, g: 28, b: 74)), (-7, RGB(r: 86, g: 60, b: 112)),
        (-3, RGB(r: 190, g: 108, b: 118)), (1, RGB(r: 240, g: 176, b: 130)), (8, RGB(r: 190, g: 205, b: 222)),
        (25, RGB(r: 140, g: 184, b: 226)),
    ]

    static func color(_ sunDeg: Double) -> RGB {
        guard let i = colors.firstIndex(where: { sunDeg < $0.sunDeg }) else { return colors.last!.color }
        if i == 0 { return colors[0].color }
        let (a, b) = (colors[i - 1], colors[i])
        let t = (sunDeg - a.sunDeg) / (b.sunDeg - a.sunDeg)
        return RGB(
            r: a.color.r + (b.color.r - a.color.r) * t, g: a.color.g + (b.color.g - a.color.g) * t,
            b: a.color.b + (b.color.b - a.color.b) * t)
    }

    static func stops(_ shot: Shot) -> [Gradient.Stop] {
        (0...16).map { i in
            let part = Double(i) / 16
            let t = shot.pathStartUtc + part * (shot.pathEndUtc - shot.pathStartUtc)
            return Gradient.Stop(color: color(Light(t, at: shot.spot).sunDeg).color, location: part)
        }
    }
}

/// The time of a shot and its light as a strip. A small flag is at the time of the shot.
struct ShotStrip: SwiftUI.View {
    let shot: Shot
    let timeZone: TimeZone
    @Binding var minute: Double
    @State private var stops: [Gradient.Stop] = []

    var body: some SwiftUI.View {
        let t = shot.pathStartUtc + minute * 60
        // An eclipse can be short: the strip has at least one minute.
        let end = max(shot.pathStartUtc + 60, shot.pathEndUtc)
        TimeStrip(
            start: shot.pathStartUtc, end: end, time: t, look: .light(stops),
            marks: [shot.pathStartUtc, end].map { TimeStrip.Mark(time: $0, text: PlaceTime.time($0, timeZone)) },
            flag: shot.unixUtc, label: "The time", value: PlaceTime.time(t, timeZone), largeStep: 600, largeStepName: "step of 10 minutes"
        ) { minute = (($0 - shot.pathStartUtc) / 60).rounded() }
        .onAppear { stops = LightStrip.stops(shot) }
    }
}

/// The dial for the focal length: the scale moves under a fixed mark. It snaps to the usual lenses.
struct LensDial: SwiftUI.View {
    @Binding var focal: Int
    @State private var start: Int?

    static let range = 24.0...600.0
    /// The points for a factor of e.
    private static let scale = 190.0

    var body: some SwiftUI.View {
        GeometryReader { geometry in
            Canvas { context, size in draw(&context, size) }
                .sidewaysDrag { value in
                    guard let value else { return start = nil }
                    let from = start ?? focal
                    start = from
                    focal = Self.snap(Double(from) * exp(-value.translation.width / Self.scale))
                } onTap: { at in
                    // A tap on the left or the right side goes to the next lens.
                    step(up: Self.isUp(x: at.x, width: geometry.size.width))
                }
        }
        .frame(height: 52)
        .sensoryFeedback(.selection, trigger: Shot.lenses.contains(focal) ? focal : 0)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .focusable()
        .onKeyPress(.leftArrow) {
            step(up: false)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            step(up: true)
            return .handled
        }
        .accessibilityElement()
        .accessibilityLabel("Focal length")
        .accessibilityValue("\(focal) millimeters")
        .accessibilityAdjustableAction { step(up: $0 == .increment) }
    }

    /// A focal length in the range; near a usual lens, it is that lens.
    static func snap(_ mm: Double) -> Int {
        let value = min(range.upperBound, max(range.lowerBound, mm))
        return Shot.lenses.first { abs(log(value / Double($0))) < 0.04 } ?? Int(value.rounded())
    }

    /// True if a tap is on the right side of the mark in the middle.
    static func isUp(x: Double, width: Double) -> Bool { x > width / 2 }

    static func next(_ focal: Int, up: Bool) -> Int {
        (up ? Shot.lenses.first { $0 > focal } : Shot.lenses.last { $0 < focal }) ?? focal
    }

    private func step(up: Bool) { focal = Self.next(focal, up: up) }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let middle = size.width / 2
        func x(_ mm: Double) -> Double { middle + log(mm / Double(focal)) * Self.scale }
        var ticks = Path()
        var mm = Self.range.lowerBound
        while mm <= Self.range.upperBound * 1.001 {
            let at = x(mm)
            if (0...size.width).contains(at) {
                ticks.move(to: CGPoint(x: at, y: 10))
                ticks.addLine(to: CGPoint(x: at, y: 18))
            }
            mm *= pow(600.0 / 24, 1.0 / 60)
        }
        context.stroke(ticks, with: .color(.white.opacity(0.45)), lineWidth: 1)
        context.fill(Path(roundedRect: CGRect(x: middle - 1.5, y: 4, width: 3, height: 16), cornerRadius: 1.5), with: .color(Shade.apricot))
        let current = context.resolve(Text("\(focal) mm").font(.headline).foregroundStyle(.white))
        let half = current.measure(in: size).width / 2
        context.draw(current, at: CGPoint(x: middle, y: 36))
        for lens in Shot.lenses where lens != focal {
            let text = context.resolve(Text("\(lens)").font(.subheadline).foregroundStyle(.white.opacity(0.7)))
            let w = text.measure(in: size).width / 2
            let at = x(Double(lens))
            if at - w < 0 || at + w > size.width || abs(at - middle) < half + w + 8 { continue }
            context.draw(text, at: CGPoint(x: at, y: 36))
        }
    }
}

struct ShotScreen: SwiftUI.View {
    /// The next step of the plan: the one main button.
    enum Step: Equatable {
        case keep, navigate, live

        static func next(kept: Bool, atSpot: Bool) -> Step { !kept ? .keep : atSpot ? .live : .navigate }
    }

    @Environment(Model.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    let shot: Shot
    @State private var focal: Int
    @State private var minute: Double
    @State private var pan = Pan()
    @State private var panStart: Pan?
    @State private var zoomStart: Double?
    @State private var horizon: Horizon?
    @State private var cache = FrameCache()
    @State private var details = false
    @State private var device = DeviceLocation()
    /// Where the phone is, if the user allowed the location before.
    @State private var here: Here?

    /// The middle of the photo, over the dock.
    private static let photoCenter = 0.36

    init(shot: Shot) {
        self.shot = shot
        _focal = State(initialValue: shot.defaultLensMm)
        _minute = State(initialValue: ((shot.unixUtc - shot.pathStartUtc) / 60).rounded())
    }

    private var t: Double { shot.pathStartUtc + minute.rounded() * 60 }
    private var kind: String { shot.eclipse != nil ? "The eclipse" : shot.target != nil ? "The shot" : "The sky" }

    var body: some SwiftUI.View {
        let zone = model.timeZone(at: shot.spot)
        let frame = horizon.flatMap {
            cache.frame(shot, $0, at: t, focalMm: focal, pan: pan, timeZone: zone, sky: model.sky)
        }
        GeometryReader { g in
            if g.size.width > g.size.height {
                // In landscape, the photo and the dock are next to each other.
                HStack(spacing: 0) {
                    photo(frame, center: 0.5).ignoresSafeArea()
                    ScrollView { VStack(spacing: 10) { heading; dock(zone) }.padding(12) }.frame(width: 372)
                }
            } else {
                ZStack(alignment: .bottom) {
                    photo(frame, center: Self.photoCenter).ignoresSafeArea()
                    VStack(spacing: 14) {
                        if !details { heading }
                        dock(zone)
                    }
                    .frame(maxWidth: 560)
                    .padding(12)
                }
            }
        }
        .background(Shade.night)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar { menu(frame, zone) }
        .overlay { ReadyMark(ready: horizon != nil && model.sky != nil) }
        .onChange(of: focal) { pan = Pan() }
        .task { horizon = await model.horizon(at: shot.spot) }
        // The user goes to the spot between two looks, so the app looks again when it comes back to the front.
        .task(id: scenePhase) {
            if scenePhase == .active, let found = await device.findIfAllowed() { here = found }
        }
    }

    /// The route to the spot.
    private var routeURL: URL {
        URL(string: String(format: "https://maps.apple.com/?daddr=%.5f,%.5f", shot.spot.latitudeDeg, shot.spot.longitudeDeg))!
    }

    private func rows(_ zone: TimeZone) -> [DataRow] {
        shot.rows(at: t, focalMm: focal, timeZone: zone, groundM: horizon?.groundM)
    }

    /// The three dots: all other things to do with a shot.
    private func menu(_ frame: PhotoFrame?, _ zone: TimeZone) -> some SwiftUI.View {
        Menu("More", systemImage: "ellipsis") {
            if let frame {
                let card = ShotCard(kind: kind, title: shot.title, frame: frame, rows: rows(zone))
                ShareLink(
                    item: card, subject: Text(shot.title),
                    message: Text("\(shot.title)\n\(PlaceFormat.dateTime(t, zone))\n\(Self.sharedLink(shot.spot))"),
                    preview: SharePreview(shot.title)
                ) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            Button("On the map", systemImage: "map") { model.path.append(.shotMap(shot)) }
            Button("Details", systemImage: "info.circle") { withAnimation(.snappy) { details = true } }
            if model.isFavorite(shot) {
                Button("Don't keep this shot", systemImage: "bookmark.slash") { model.toggleFavorite(shot) }
            }
        }
    }

    /// The spot for another person, who can have any phone.
    static func sharedLink(_ spot: Observer) -> String {
        let (lat, lon) = (String(format: "%.5f", spot.latitudeDeg), String(format: "%.5f", spot.longitudeDeg))
        return "https://www.openstreetmap.org/?mlat=\(lat)&mlon=\(lon)#map=15/\(lat)/\(lon)"
    }

    private func photo(_ frame: PhotoFrame?, center: Double) -> some SwiftUI.View {
        GeometryReader { g in
            PhotoCanvas(frame: frame.map(Self.withoutNumbers), center: center)
                .accessibilityElement()
                .accessibilityLabel("The photo of the shot")
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            let start = panStart ?? pan
                            panStart = start
                            let degrees = Shot.spanDeg(focalMm: focal, thumb: false, pan: pan) / g.size.width
                            pan.azimuthDeg = start.azimuthDeg - value.translation.width * degrees
                            pan.altitudeDeg = start.altitudeDeg + value.translation.height * degrees
                        }
                        .onEnded { _ in panStart = nil }
                )
                .simultaneousGesture(
                    MagnifyGesture()
                        .onChanged { value in
                            let start = zoomStart ?? pan.zoom
                            zoomStart = start
                            pan.zoom = min(4, max(0.25, start * value.magnification))
                        }
                        .onEnded { _ in zoomStart = nil }
                )
                .onTapGesture(count: 2) { pan = Pan() }
                .overlay(alignment: .top) {
                    if horizon == nil {
                        HorizonStatus(at: shot.spot, text: "Developing the shot…")
                            .padding(.horizontal, 14)
                            .background(Shade.print, in: Capsule())
                            .padding(.top, g.size.height * center)
                    } else if horizon?.complete == false {
                        Muted("The terrain is not loaded yet.", .footnote)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Shade.print, in: Capsule())
                            .padding(.top, 110)
                    }
                }
        }
    }

    /// The numbers in the corners of the photo are for the card; on the screen, the details have them.
    private static func withoutNumbers(_ frame: PhotoFrame) -> PhotoFrame {
        var frame = frame
        frame.hud = nil
        return frame
    }

    private var heading: some SwiftUI.View {
        VStack(spacing: 2) {
            Text(shot.title).font(.system(.title2, design: .serif)).accessibilityAddTraits(.isHeader)
            if let target = shot.target {
                Text((target.elevationM.map { String(format: "%.0f m, ", $0) } ?? "") + "\(km(target.distanceM)) away").font(.subheadline)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.7), radius: 6)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func dock(_ zone: TimeZone) -> some SwiftUI.View {
        VStack(spacing: 6) {
            DockHandle(open: $details, label: "The numbers of the shot")
            if details {
                ScrollView { Exif(rows: rows(zone)) }.frame(maxHeight: 190)
                // The live view is the main button only at the spot.
                if step != .live { Button("Live view", systemImage: "camera.viewfinder", action: live).buttonStyle(.wide) }
            }
            LensDial(focal: $focal)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(PlaceTime.time(t, zone)).font(.title2.weight(.bold)).monospacedDigit()
                Text("\(PlaceFormat.shortDate(t, zone)), \(Light(t, at: shot.spot).word.lowercased())")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
                Spacer(minLength: 0)
            }
            ShotStrip(shot: shot, timeZone: zone, minute: $minute)
            mainButton
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
        .skyGlass(cornerRadius: 30)
        .environment(\.pullDock) { open in withAnimation(.snappy) { details = open } }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var step: Step { Step.next(kept: model.isFavorite(shot), atSpot: here?.isAt(shot.spot) ?? false) }

    private func live() { model.path.append(.live(shot, unixUtc: t)) }

    @ViewBuilder
    private var mainButton: some SwiftUI.View {
        switch step {
        case .keep:
            Button("Keep this shot", systemImage: "bookmark") { model.toggleFavorite(shot) }.buttonStyle(.widePrimary)
        case .navigate:
            Button("Navigate", systemImage: "arrow.triangle.turn.up.right.diamond") { openURL(routeURL) }
                .buttonStyle(.widePrimary)
        case .live:
            Button("Live view", systemImage: "camera.viewfinder", action: live).buttonStyle(.widePrimary)
        }
    }
}

/// The card that the user shares: the photo, the title, and the data. The app draws it when the share
/// sheet needs it.
struct ShotCard: Transferable, Sendable {
    let kind, title: String
    let frame: PhotoFrame
    let rows: [DataRow]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }
            .suggestedFileName("alidade-shot.png")
    }

    @MainActor
    func png() throws -> Data {
        let renderer = ImageRenderer(content: ShotCardView(card: self))
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
}

private struct ShotCardView: SwiftUI.View {
    let card: ShotCard

    var body: some SwiftUI.View {
        VStack(alignment: .leading, spacing: 14) {
            PhotoCanvas(frame: card.frame).frame(width: 400, height: 444)
            VStack(alignment: .leading, spacing: 12) {
                Text(card.kind.uppercased()).kerning(1.4).font(.system(.caption2, design: .monospaced)).foregroundStyle(Shade.apricot)
                Title(card.title)
                Exif(rows: card.rows)
                HStack {
                    Text("ALIDADE").kerning(2).fontWeight(.bold).foregroundStyle(Shade.ink)
                    Spacer()
                    Text("The photo planner").foregroundStyle(Shade.muted)
                }
                .font(.system(.footnote, design: .monospaced))
                .padding(.vertical, 8)
            }
            .padding(.horizontal, 20)
        }
        .frame(width: 400)
        .background(Shade.paper)
        .environment(\.colorScheme, .dark)
    }
}
