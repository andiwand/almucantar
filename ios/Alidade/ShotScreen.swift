import Almucantar
import SwiftUI
import UniformTypeIdentifiers

// The shot: the photo from the spot in first person, with a time slider, the lenses, the data of the
// shot, and the way to the spot. A drag turns the view, a pinch zooms it, and a double tap aims it again.

/// A photo. Without a frame, it is dark.
struct PhotoCanvas: SwiftUI.View {
    let frame: PhotoFrame?

    var body: some SwiftUI.View {
        Canvas { context, size in
            if let frame { PhotoPainter(r: CGRect(origin: .zero, size: size), f: frame).draw(&context) }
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

struct ShotScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @Environment(\.openURL) private var openURL
    let shot: Shot
    @State private var focal: Int
    @State private var minute: Double
    @State private var pan = Pan()
    @State private var panStart: Pan?
    @State private var zoomStart: Double?
    @State private var horizon: Horizon?
    @State private var cache = FrameCache()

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
            let wide = g.size.width > g.size.height
            // The photo stays in view while the data below it scrolls.
            let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                photo(frame)
                    .frame(
                        width: wide ? g.size.width * 0.55 : nil,
                        height: wide ? nil : min(g.size.width / 0.9, g.size.height * 0.56))
                ScrollView { controls(frame, zone).padding(18) }
            }
        }
        .background(Shade.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Shade.paper, for: .navigationBar)
        .toolbar {
            if let frame {
                let card = ShotCard(kind: kind, title: shot.title, frame: frame, rows: rows(zone))
                ShareLink(
                    item: card, subject: Text(shot.title),
                    message: Text("\(shot.title)\n\(PlaceFormat.dateTime(t, zone))\n\(mapURL.absoluteString)"),
                    preview: SharePreview(shot.title))
            }
            Button(
                model.isFavorite(shot) ? "Remove the shot from the favorites" : "Keep the shot in the favorites",
                systemImage: model.isFavorite(shot) ? "star.fill" : "star"
            ) { model.toggleFavorite(shot) }
        }
        .overlay { ReadyMark(ready: horizon != nil && model.sky != nil) }
        .task { horizon = await model.horizon(at: shot.spot) }
    }

    private var mapURL: URL {
        let at = String(format: "%.5f,%.5f", shot.spot.latitudeDeg, shot.spot.longitudeDeg)
        return URL(string: "https://maps.apple.com/?daddr=\(at)")!
    }

    private func rows(_ zone: TimeZone) -> [DataRow] {
        shot.rows(at: t, focalMm: focal, timeZone: zone, groundM: horizon?.groundM)
    }

    private func photo(_ frame: PhotoFrame?) -> some SwiftUI.View {
        GeometryReader { g in
            PhotoCanvas(frame: frame)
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
                .overlay {
                    if horizon == nil {
                        HorizonStatus(at: shot.spot, text: "Developing the shot…")
                            .padding(.horizontal, 12)
                            .background(Shade.print, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
        }
    }

    private func controls(_ frame: PhotoFrame?, _ zone: TimeZone) -> some SwiftUI.View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Slider(value: $minute, in: 0...max(1, ((shot.pathEndUtc - shot.pathStartUtc) / 60).rounded())) {
                    Text("The time")
                }
                Text(PlaceTime.time(t, zone)).font(.system(.body, design: .monospaced)).foregroundStyle(Shade.ink)
            }
            ChipRow {
                ForEach(Shot.lenses, id: \.self) { mm in
                    Chip(text: "\(mm) mm", active: mm == focal) {
                        // A new lens aims the view again: the pan of another lens can turn the subject out
                        // of a narrow view.
                        focal = mm
                        pan = Pan()
                    }
                }
            }
            Step("◉", kind)
            Title(shot.title)
            Button("Live view", systemImage: "camera.viewfinder") { model.path.append(.live(shot, unixUtc: t)) }
                .buttonStyle(.widePrimary)
            HStack {
                Button("Navigate", systemImage: "arrow.triangle.turn.up.right.diamond") { openURL(mapURL) }
                Button("On the map", systemImage: "map") { model.path.append(.shotMap(shot)) }
            }
            .buttonStyle(.wide)
            Exif(rows: rows(zone))
            Muted("Drag the photo to look around, pinch to zoom, and double tap to aim again.", .footnote)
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
                Step("◉", card.kind)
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
        .environment(\.colorScheme, .light)
    }
}
