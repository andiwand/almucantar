import Almucantar
import MapKit
import SwiftUI

// The screens of alidade on the map: the sheets of the landmark and the place, the line of the spots, the
// map of a shot, and the path of an eclipse on the Earth.

extension Observer {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitudeDeg, longitude: longitudeDeg) }
}

extension MapCameraPosition {
    /// The map around a place, `widthM` wide.
    static func at(_ place: Observer, widthM: Double) -> MapCameraPosition {
        .region(MKCoordinateRegion(center: place.coordinate, latitudinalMeters: widthM, longitudinalMeters: widthM))
    }
}

/// The map with the search of places at the top and a card at the bottom. `onTap` gets the place and the
/// meters for each point of the screen.
struct MapPage<Marks: MapContent, Card: SwiftUI.View>: SwiftUI.View {
    @Environment(Model.self) private var model
    @Binding var position: MapCameraPosition
    var globe = false
    var onTap: (Observer, Double) -> Void = { _, _ in }
    @MapContentBuilder let marks: Marks
    @ViewBuilder let card: Card
    @State private var search = ""

    var body: some SwiftUI.View {
        MapReader { proxy in
            Map(position: $position) { marks }
                .mapStyle(.standard(elevation: globe ? .realistic : .flat))
                .mapControls {
                    MapCompass()
                    MapScaleView()
                }
                .onTapGesture { p in
                    guard let a = proxy.convert(p, from: .local),
                        let b = proxy.convert(CGPoint(x: p.x, y: p.y + 10), from: .local)
                    else { return }
                    let at = Observer(latitudeDeg: a.latitude, longitudeDeg: a.longitude)
                    onTap(at, Geo.distanceM(from: at, to: Observer(latitudeDeg: b.latitude, longitudeDeg: b.longitude)) / 10)
                }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 10) { card }
                .printed(padding: 16)
                .frame(maxWidth: 560)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
        }
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search a place")
        .searchSuggestions {
            ForEach(model.baseMap?.search(search, limit: 6) ?? [], id: \.observer.latitudeDeg) { p in
                Button("\(p.name)  \(p.country)") {
                    position = .at(p.observer, widthM: 20_000)
                    search = ""
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}

/// A line on the map. MapKit stops the app for a line without points, so such a line is left out.
struct MapLine: MapContent {
    let points: [Observer]
    let color: Color
    var style = StrokeStyle(lineWidth: 3)
    var contour = MapPolyline.ContourStyle.straight

    var body: some MapContent {
        if points.count > 1 {
            MapPolyline(coordinates: points.map(\.coordinate), contourStyle: contour).stroke(color, style: style)
        }
    }
}

/// The pin of the landmark.
struct LandmarkMark: MapContent {
    let at: Observer
    var body: some MapContent {
        Marker("Landmark", systemImage: "mountain.2.fill", coordinate: at.coordinate).tint(Shade.apricot)
    }
}

/// The dot of the spot.
struct SpotMark: MapContent {
    let at: Observer
    var body: some MapContent {
        Annotation("Your spot", coordinate: at.coordinate) {
            Circle().fill(Shade.night).stroke(.white, lineWidth: 3).frame(width: 16, height: 16)
        }
    }
}

/// The map of the word for the landmark.
struct LandmarkScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var position = MapCameraPosition.automatic

    var body: some SwiftUI.View {
        @Bindable var model = model
        let l = model.landmark
        // At a large zoom the radius is small, so the user can tap a tower in a valley.
        MapPage(position: $position, onTap: { at, m in Task { await model.setLandmark(at, radiusM: min(300, 14 * m)) } }) {
            if let l { LandmarkMark(at: l.observer) }
        } card: {
            Title(l.map { $0.label ?? ($0.name.isEmpty ? "Your landmark" : "Near \($0.name)") } ?? "Tap the landmark", .title2)
            if let l {
                Muted((l.groundM.map { String(format: "%.0f m high. ", $0) } ?? "The height is not loaded yet. ") + place(l.observer), .footnote)
                TextField(
                    "Its name, for example Großglockner",
                    text: Binding(get: { l.label ?? "" }, set: { model.landmark?.label = $0.isEmpty ? nil : $0 })
                )
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)
                Stepper("A building on it: \(model.extraM) m", value: $model.extraM, in: 0...900, step: 10)
                    .font(.subheadline).foregroundStyle(Shade.ink)
            } else {
                Muted("A summit, a tower, a church. A tap snaps to the highest point nearby.")
            }
            Button("Done") {
                model.chooseLandmark()
                model.sheet = nil
            }
            .buttonStyle(.widePrimary)
            .disabled(l == nil)
        }
        .onAppear {
            if let at = l?.observer ?? model.spot?.observer {
                position = .at(at, widthM: 20_000)
            } else {
                position = .at(model.probablePlace, widthM: 150_000)
            }
        }
    }
}

/// The map of the word for the place.
struct SpotScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var position = MapCameraPosition.automatic
    @State private var failed = false
    @State private var device = DeviceLocation()

    var body: some SwiftUI.View {
        let s = model.spot
        MapPage(position: $position, onTap: { at, _ in choose(at) }) {
            if model.what == .subject, let l = model.landmark { LandmarkMark(at: l.observer) }
            if let s { SpotMark(at: s.observer) }
        } card: {
            HStack {
                Title(s.map { $0.name.isEmpty ? "Your spot" : $0.name } ?? "Where do you stand?", .title2)
                Spacer()
                if let s { FavoriteButton(active: model.isFavorite(s), what: "place") { model.toggleFavorite(s) } }
            }
            if !model.favoritePlaces.isEmpty {
                ChipRow {
                    ForEach(model.favoritePlaces, id: \.key) { p in
                        Chip(text: p.name.isEmpty ? "A place" : p.name, active: p.key == s?.key) {
                            choose(p.observer, name: p.name)
                            position = .at(p.observer, widthM: 10_000)
                        }
                    }
                }
            }
            Muted(
                s.map { p in (p.groundM.map { String(format: "%.0f m high. ", $0) } ?? "The height is not loaded yet. ") + place(p.observer) }
                    ?? "Tap the map, or use your location.", .footnote)
            if failed { Text("No location. Tap the map.").font(.callout).foregroundStyle(Shade.apricot) }
            ViewThatFits(in: .horizontal) {
                HStack { otherPlaces }
                VStack { otherPlaces }
            }
            Button("Done") { model.sheet = nil }.buttonStyle(.widePrimary).disabled(s == nil)
        }
        .onAppear {
            if let at = s?.observer ?? (model.what == .subject ? model.landmark?.observer : nil) {
                position = .at(at, widthM: 10_000)
            } else {
                position = .at(model.probablePlace, widthM: 150_000)
            }
        }
    }

    private func choose(_ at: Observer, name: String? = nil) {
        failed = false
        model.setSpot(at, name: name)
    }

    @ViewBuilder
    private var otherPlaces: some SwiftUI.View {
        Button("Where I am", systemImage: "location") {
            Task {
                let found = await device.find()
                failed = found == nil
                if let here = found {
                    position = .at(here.observer, widthM: 10_000)
                    model.setSpot(here.observer, here: true)
                }
            }
        }
        .buttonStyle(.wide)
        if model.what == .subject {
            Button("Wherever it works", systemImage: "point.topleft.down.to.point.bottomright.curvepath") {
                model.chooseWherever()
                model.sheet = nil
            }
            .buttonStyle(.wide)
        }
    }
}

/// The line of the spots at a moment: where the subject is behind the landmark.
struct SpotsScreen: SwiftUI.View {
    private struct Spots: Sendable {
        var line: AlignmentLine?
        /// For each spot of the line: true if the terrain leaves the view free.
        var clear: [Bool] = []
    }

    private nonisolated static let lineDistanceM = 30_000.0

    @Environment(Model.self) private var model
    let moment: Double
    @State private var position = MapCameraPosition.automatic
    @State private var shiftMin = 0.0
    @State private var grids: [ElevationGrid]?
    @State private var spots: Spots?
    @State private var selected: Int?

    private struct Key: Equatable {
        let shift: Double
        let loaded: Bool
    }

    var body: some SwiftUI.View {
        if let landmark = model.landmark, let target = landmark.site(aboveM: Double(model.extraM)) {
            let at = landmark.observer
            let t = moment + shiftMin.rounded() * 60
            MapPage(position: $position, onTap: { p, m in select(p, within: 28 * m) }) {
                if let line = spots?.line {
                    MapLine(
                        points: line.points.map(\.place), color: Shade.apricot.opacity(0.8),
                        style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    if let toward = line.points.first?.body.azimuthDeg {
                        MapLine(points: [at, destination(at, azimuthDeg: toward, distanceM: 4000)], color: Shade.apricot)
                    }
                    ForEach(Array(line.spots.enumerated()), id: \.offset) { i, p in
                        Annotation("", coordinate: p.place.coordinate) {
                            Circle()
                                .fill(spots?.clear[i] == true ? Shade.apricot : Shade.print)
                                .stroke(i == selected ? Shade.ink : Shade.apricot, lineWidth: i == selected ? 3 : 2)
                                .frame(width: i == selected ? 18 : 12)
                                .allowsHitTesting(false)
                        }
                    }
                }
                LandmarkMark(at: at)
            } card: {
                card(at: at, target: target, t: t)
            }
            .onAppear { position = .at(at, widthM: 25_000) }
            .task {
                if grids == nil { grids = await Grids.shared.around(at, radiusM: Self.lineDistanceM, fine: true).grids }
            }
            .task(id: Key(shift: shiftMin.rounded(), loaded: grids != nil)) {
                // The slider gives many values; only the last one starts a search.
                guard let grids, (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
                let body = Subject.of(model.subject).body
                let found = await inBackground { try Self.find(body, target: target, t: t, grids: grids) }
                guard !Task.isCancelled else { return }
                selected = nil
                spots = found ?? Spots()
            }
        }
    }

    private nonisolated static func find(_ body: Almucantar.Body, target: Site, t: Double, grids: [ElevationGrid]) throws -> Spots {
        let line = try alignmentLine(
            body, target: target, unixUtc: t, tiles: grids,
            options: AlignmentLineOptions(maxDistanceM: lineDistanceM, stepM: 50, eyeHeightM: eyeHeightM))
        let clear = try line.spots.map { p in
            try !grids.isEmpty
                && lineOfSight(
                    from: eye(p), to: target, tiles: grids, options: SightOptions(targetMarginM: targetMarginM(p.distanceM))
                ).visible
        }
        return Spots(line: line, clear: clear)
    }

    private nonisolated static func eye(_ p: LinePoint) -> Site {
        Site(
            latitudeDeg: p.place.latitudeDeg, longitudeDeg: p.place.longitudeDeg, elevationM: p.groundElevationM + eyeHeightM)
    }

    private func select(_ at: Observer, within radiusM: Double) {
        let near = (spots?.line?.spots ?? []).enumerated().map { ($0.offset, Geo.distanceM(from: at, to: $0.element.place)) }
        selected = near.filter { $0.1 < radiusM }.min { $0.1 < $1.1 }?.0
    }

    @ViewBuilder
    private func card(at: Observer, target: Site, t: Double) -> some SwiftUI.View {
        let s = Subject.of(model.subject)
        let zone = model.timeZone(at: at)
        let body = (try? bodyPosition(s.body, unixUtc: t, observer: at)) ?? Horizontal(azimuthDeg: 0, altitudeDeg: 0)
        let clear = spots?.clear.count { $0 } ?? 0
        Title(PlaceFormat.dateTime(t, zone), .title3)
        Slider(value: $shiftMin, in: -120...120) { Text("The time") }
        Exif(rows: [
            DataRow(s.name, "\(deg(body.azimuthDeg, 0)) · \(deg(body.altitudeDeg)) up"),
            DataRow(
                "Spots",
                body.altitudeDeg < -0.5
                    ? "below the horizon"
                    : spots == nil ? "…" : spots?.line == nil ? "none" : "\(clear) clear · \(spots!.clear.count - clear) blocked"),
        ])
        if let selected, let p = spots?.line?.spots[selected] {
            Muted(
                "\(km(p.distanceM)) from the landmark · " + String(format: "%.0f m · ", p.groundElevationM)
                    + (spots?.clear[selected] == true ? "clear view" : "the terrain blocks the view"))
            Button("See the shot") {
                guard let view = try? Search.target(from: Self.eye(p), to: target, name: model.landmarkTitle) else { return }
                model.path.append(
                    .shot(
                        Shot(
                            subject: s.id, unixUtc: t, spot: p.place, target: view, body: p.body,
                            pathStartUtc: t - Search.aroundS, pathEndUtc: t + Search.aroundS)))
            }
            .buttonStyle(.widePrimary)
        } else {
            Muted("The full dots have a clear view of the landmark. Tap one.")
        }
    }
}

struct ShotMapScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    let shot: Shot
    /// The map shows the spot, the landmark, and the line.
    @State private var position = MapCameraPosition.automatic

    var body: some SwiftUI.View {
        let name = Subject.of(shot.subject).name
        let azimuth = shot.body.azimuthDeg
        let end = destination(shot.spot, azimuthDeg: azimuth, distanceM: (shot.target?.distanceM ?? 5000) + 3000)
        MapPage(position: $position) {
            MapLine(points: [shot.spot, end], color: Shade.apricot)
            if let target = shot.target { LandmarkMark(at: target.place) }
            SpotMark(at: shot.spot)
        } card: {
            Title("\(name) at \(PlaceTime.time(shot.unixUtc, model.timeZone(at: shot.spot)))", .title2)
            Muted(
                "The line goes from your spot\(shot.target != nil ? " over the landmark" : "") to the "
                    + "\(shot.subject == .milkyWay ? name : name.lowercased()), at the azimuth \(deg(azimuth)).")
        }
    }
}

/// An eclipse on the globe: the path of the shadow, or where the moon is up. A tap sets the place.
struct EclipseScreen: SwiftUI.View {
    private struct Marks: Sendable {
        /// The center of the shadow and its two edges.
        var center: [Observer] = []
        var edges: [[Observer]] = []
        /// The moon is up inside of this ring.
        var ring: [Observer] = []
        var point: Observer?
    }

    @Environment(Model.self) private var model
    let event: Eclipse
    @State private var position = MapCameraPosition.automatic
    @State private var marks = Marks()
    @State private var local: LocalEclipse?
    @State private var horizon: Horizon?

    var body: some SwiftUI.View {
        let at = model.spot?.observer
        MapPage(position: $position, globe: true, onTap: { p, _ in model.setSpot(p) }) {
            MapLine(points: marks.center, color: .white, contour: .geodesic)
            ForEach(Array(marks.edges.enumerated()), id: \.offset) { _, edge in
                MapLine(points: edge, color: Shade.apricot, style: StrokeStyle(lineWidth: 1.5), contour: .geodesic)
            }
            MapLine(
                points: marks.ring, color: Shade.apricot, style: StrokeStyle(lineWidth: 2, dash: [8, 6]), contour: .geodesic)
            if let point = marks.point {
                Annotation("The peak", coordinate: point.coordinate) {
                    Circle().fill(Shade.apricot).stroke(.white, lineWidth: 2).frame(width: 12)
                }
            }
            if let at { SpotMark(at: at) }
        } card: {
            card(at: at)
        }
        .task {
            guard marks.point == nil else { return }
            let event = event
            marks = await inBackground { try Self.marks(event) } ?? Marks()
            let center = marks.point ?? at ?? model.probablePlace
            position = .camera(MapCamera(centerCoordinate: center.coordinate, distance: 25_000_000))
        }
        .task(id: model.spot?.key) {
            (local, horizon) = (nil, nil)
            guard let at else { return }
            let event = event
            let found = await inBackground { try Search.localEclipse(event, at: at) } ?? nil
            guard !Task.isCancelled else { return }
            local = found
            guard found?.visible == true else { return }
            let h = await model.horizon(at: at)
            if !Task.isCancelled { horizon = h }
        }
    }

    private nonisolated static func marks(_ e: Eclipse) throws -> Marks {
        if let peak = e.peakPlace {
            let path = try eclipseCentralLine(peakUtc: e.peakUtc, stepS: 60)
            var edges: [[Observer]] = [[], []]
            for (i, p) in path.enumerated() where path.count > 1 {
                let a = path[max(0, i - 1)].place
                let b = path[min(path.count - 1, i + 1)].place
                let along = Geo.bearingDeg(from: a, to: b)
                for (side, turn) in [90.0, -90].enumerated() {
                    edges[side].append(
                        destination(p.place, azimuthDeg: along + turn, distanceM: abs(p.umbraRadiusKm) * 1000))
                }
            }
            return Marks(center: path.map(\.place), edges: edges, point: peak)
        }
        guard !e.solar else { return Marks() }
        // The point under the moon: go toward the moon by its distance from the zenith. The parallax
        // makes the first step a little wrong, so go again.
        var under = Observer(latitudeDeg: 0, longitudeDeg: 0)
        for _ in 0..<4 {
            let moon = try moonPosition(e.peakUtc, observer: under, options: MoonOptions(refraction: false))
            under = destination(
                under, azimuthDeg: moon.azimuthDeg, distanceM: (90 - moon.altitudeDeg) * .pi / 180 * 6_371_008.8)
        }
        let center = under
        return Marks(
            ring: (0...72).map { destination(center, azimuthDeg: Double($0) * 5, distanceM: .pi / 2 * 6_371_008.8) },
            point: center)
    }

    @ViewBuilder
    private func card(at: Observer?) -> some SwiftUI.View {
        let zone = model.timeZone(at: at)
        let subject: SubjectId = event.solar ? .sun : .moon
        Title(event.name(), .title2)
        Muted(PlaceFormat.date(event.peakUtc, zone))
        Muted(
            !event.solar
                ? "The moon is up inside the dashed line at the peak."
                : event.peakPlace == nil
                    ? "No place sees the sun fully covered."
                    : "The eclipse is \(event.kind.name.lowercased()) between the thin lines; the dark line is the center of the "
                        + "shadow.", .footnote)
        if let at, let local {
            Exif(rows: [
                DataRow("Here", local.kind.name + (event.solar ? " · \(percent(local.coverage))" : "")),
                DataRow("Peak", "\(PlaceTime.time(local.peak.unixUtc, zone)) · \(deg(local.peak.altitudeDeg)) up"),
                DataRow("Terrain", terrain(local, subject)),
            ])
            Button("See the shot") {
                guard let best = local.peak.altitudeDeg > 0 ? local.peak : local.phases.first(where: { $0.altitudeDeg > 0 }),
                    let body = try? bodyPosition(Subject.of(subject).body, unixUtc: best.unixUtc, observer: at)
                else { return }
                model.path.append(
                    .shot(
                        Shot(
                            subject: subject, unixUtc: best.unixUtc, spot: at, body: body,
                            pathStartUtc: local.phases.first!.unixUtc, pathEndUtc: local.phases.last!.unixUtc,
                            eclipse: EclipseHere(event: event, local: local))))
            }
            .buttonStyle(.widePrimary)
            .disabled(!local.visible)
        } else {
            Muted(at == nil ? "Tap the map to choose your place." : "Your place sees no part of this eclipse.")
        }
    }

    private func terrain(_ local: LocalEclipse, _ subject: SubjectId) -> String {
        if !local.visible { return "below the horizon" }
        guard let horizon else { return "checking…" }
        let free = local.phases.count { horizon.shows(subject, at: $0.unixUtc) }
        return free == 0
            ? "behind the terrain" : free == local.phases.count ? "all phases over it" : "\(free) of \(local.phases.count) phases over it"
    }
}
