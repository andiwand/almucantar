import Almucantar
import SwiftUI

// The screens of alidade that are pages: the start, the subject, the choices, and the lists of dates,
// moments, shots, and eclipses. The screens on the map are in MapScreens.swift, the shot in
// ShotScreen.swift.

/// A page that scrolls. In the demo mode, it tells the UI test when it is `ready`.
struct Page<Content: SwiftUI.View>: SwiftUI.View {
    var ready = true
    @ViewBuilder let content: Content

    var body: some SwiftUI.View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(18)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
        }
        .background(Shade.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Shade.paper, for: .navigationBar)
        .overlay { ReadyMark(ready: ready) }
    }
}

/// The sign for the UI test of the store screenshots, a moment after the data is there: the small
/// photos are drawn after their list.
struct ReadyMark: SwiftUI.View {
    let ready: Bool
    @State private var shown = false

    var body: some SwiftUI.View {
        if ScreenshotMode.scene != nil {
            Color.white.opacity(shown ? 0.01 : 0)
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityLabel("Ready")
                .accessibilityIdentifier(shown ? ScreenshotMode.readyIdentifier : "")
                .task(id: ready) {
                    guard ready, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
                    shown = true
                }
        }
    }
}

/// A small picture of a subject, like the label on a box of film. Nil is an eclipse.
struct SubjectArt: SwiftUI.View {
    let id: SubjectId?
    var side = 44.0

    var body: some SwiftUI.View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: size.width / 40, y: size.width / 40)
            func disc(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
            func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ width: Double, _ color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: x1, y: y1))
                path.addLine(to: CGPoint(x: x2, y: y2))
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            switch id {
            case nil:
                disc(0, 0, 15, .white.opacity(0.25))
                disc(0, 0, 10, Shade.print)
                disc(2.5, -1, 10, Shade.night)
            case .moon:
                disc(0, 0, 11, Shade.cream)
                disc(-4, -3, 2.5, Color(red: 0.914, green: 0.863, blue: 0.753))
                disc(3, 3, 3, Color(red: 0.914, green: 0.863, blue: 0.753))
            case .milkyWay:
                line(-16, 10, 16, -12, 7, Color(red: 0.906, green: 0.863, blue: 0.949).opacity(0.45))
                for (x, y, r) in [(-10.0, 6.0, 1.2), (-2, 0, 1.6), (5, -4, 1), (11, -9, 1.3), (-6, -6, 0.9), (8, 5, 0.9)] {
                    disc(x, y, r, Shade.cream)
                }
            case .sun:
                let color = Color(red: 1, green: 0.851, blue: 0.627)
                disc(0, 0, 8, color)
                for k in 0..<8 {
                    let a = Double(k) * .pi / 4
                    line(12 * cos(a), 12 * sin(a), 16 * cos(a), 16 * sin(a), 2, color)
                }
            case .saturn:
                let color = Color(red: 0.965, green: 0.863, blue: 0.69)
                disc(0, 0, 7, color)
                context.rotate(by: .degrees(-18))
                context.stroke(Path(ellipseIn: CGRect(x: -15, y: -4.5, width: 30, height: 9)), with: .color(color), lineWidth: 1.6)
            case .venus, .jupiter, .mars:
                let color =
                    id == .mars ? Color(red: 1, green: 0.667, blue: 0.471) : id == .venus ? Shade.print : Shade.cream
                disc(0, 0, 12, color.opacity(0.18))
                disc(0, 0, 6, color)
            }
        }
        .frame(width: side, height: side)
        .background(Shade.night, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}

/// A big choice: a way through the app.
struct Choice<Art: SwiftUI.View>: SwiftUI.View {
    let letter, label, title, text: String
    let to: Screen
    @ViewBuilder let art: Art

    var body: some SwiftUI.View {
        NavigationLink(value: to) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Step(letter, label)
                        Title(title, .title2)
                    }
                    Spacer()
                    art
                }
                Muted(text)
            }
            .multilineTextAlignment(.leading)
            .printed()
        }
        .buttonStyle(.plain)
    }
}

extension Choice where Art == EmptyView {
    init(letter: String, label: String, title: String, text: String, to: Screen) {
        self.init(letter: letter, label: label, title: title, text: text, to: to) {}
    }
}

struct HomeScreen: SwiftUI.View {
    @Environment(Model.self) private var model

    var body: some SwiftUI.View {
        Page {
            Text("Plan the shot.").font(.system(size: 40, design: .serif)).foregroundStyle(Shade.ink)
            Muted(
                "The full moon behind a summit, the Milky Way over a ridge, the sun in the gap of the mountains. "
                    + "Start from what you want in the frame, or from where you are.")
            Choice(
                letter: "A", label: "From where I am", title: "I am here, or I will be",
                text: "Alidade reads the real horizon of the place: when the moon, the Milky Way, the sun, and the planets "
                    + "rise over it, and which peaks they pass.", to: .spot(.place)
            ) { SubjectArt(id: .milkyWay) }
            Choice(
                letter: "B", label: "Behind a landmark", title: "I have a landmark",
                text: "Pick the subject and the peak or the tower. Alidade finds when the subject is behind it, and where to "
                    + "stand.", to: .subject
            ) { SubjectArt(id: .moon) }
            Choice(
                letter: "C", label: "An eclipse", title: "The next eclipses",
                text: "The solar and the lunar eclipses: the path of the shadow on the map of the Earth, and how much your "
                    + "place sees of them, over the real horizon.", to: .eclipses
            ) { SubjectArt(id: nil) }
            favorites
            DisclosureGroup("Credits and privacy") {
                VStack(alignment: .leading, spacing: 8) {
                    Muted(model.sky?.stars.attribution ?? "", .footnote)
                    Muted("Terrain: " + DemCache.defaultSource.attribution, .footnote)
                    Muted("Places: Natural Earth (public domain), naturalearthdata.com", .footnote)
                    PrivacyLink()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.footnote)
            .padding(.vertical, 8)
        }
        .navigationTitle("Alidade")
    }

    @ViewBuilder
    private var favorites: some SwiftUI.View {
        if model.favoriteShots.isEmpty && model.favoritePlaces.isEmpty {
            Muted("Tap the star of a shot or of a place to keep it here.", .footnote)
        }
        if !model.favoriteShots.isEmpty {
            Title("Your shots", .title3)
            ForEach(model.favoriteShots) { shot in
                let zone = model.timeZone(at: shot.spot)
                row(shot.eclipse?.event.solar == true ? nil : shot.subject, shot.title, PlaceFormat.dateTime(shot.unixUtc, zone)) {
                    model.path = [.shot(shot)]
                } remove: {
                    model.toggleFavorite(shot)
                }
            }
        }
        if !model.favoritePlaces.isEmpty {
            Title("Your places", .title3)
            ForEach(model.favoritePlaces, id: \.key) { p in
                row(
                    .milkyWay, p.name.isEmpty ? "A place" : "Near \(p.name)",
                    place(p.observer) + (p.groundM.map { String(format: " · %.0f m", $0) } ?? "")
                ) {
                    model.spot = p
                    model.path = [.spot(.place), .when]
                } remove: {
                    model.toggleFavorite(p)
                }
            }
        }
    }

    private func row(
        _ art: SubjectId?, _ title: String, _ detail: String, open: @escaping () -> Void, remove: @escaping () -> Void
    ) -> some SwiftUI.View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    SubjectArt(id: art, side: 40)
                    VStack(alignment: .leading) {
                        Text(title).font(.system(.headline, design: .serif, weight: .regular))
                        Text(detail).font(.system(.caption, design: .monospaced)).foregroundStyle(Shade.inkSoft)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            FavoriteButton(active: true, what: "favorite", action: remove)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Shade.ink)
        .printed(padding: 10)
    }
}

struct SubjectScreen: SwiftUI.View {
    @Environment(Model.self) private var model

    var body: some SwiftUI.View {
        Page {
            Step("01", "The subject")
            Title("What do you want in the frame?")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(Subject.all, id: \.id) { s in
                    let active = s.id == model.subject
                    Button { model.subject = s.id } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            SubjectArt(id: s.id)
                            Text(s.name)
                                .font(.system(.headline, design: .serif, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? Shade.rose : Shade.ink)
                            Text(s.note).font(.caption).foregroundStyle(Shade.muted).lineLimit(2, reservesSpace: true)
                        }
                        .multilineTextAlignment(.leading)
                        .printed(padding: 12, selected: active)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            Button("Next: the landmark") { model.path.append(.landmark) }.buttonStyle(.widePrimary)
        }
    }
}

struct FromScreen: SwiftUI.View {
    @Environment(Model.self) private var model

    var body: some SwiftUI.View {
        let name = model.landmark?.name ?? ""
        Page {
            Step("03", "From where")
            Title(
                "\(Subject.of(model.subject).name) behind \(name.isEmpty ? "your landmark" : "the landmark near \(name)"). "
                    + "From where?")
            Choice(
                letter: "A", label: "I know my spot", title: "I stand here",
                text: "Tap your spot or use your location. Alidade lists the dates of the next 12 months, as photos.",
                to: .spot(.dates))
            Choice(
                letter: "B", label: "Find me a spot", title: "Where must I stand?",
                text: "Pick a moment, for example the next rise of the full moon. Alidade draws the line of places and the "
                    + "spots with a clear view.", to: .moments)
        }
    }
}

/// The status of the calculation of a horizon: the bands that are ready.
struct HorizonStatus: SwiftUI.View {
    @Environment(Model.self) private var model
    let at: Observer
    let text: String

    var body: some SwiftUI.View {
        let done = model.progress(at: at)
        Developing(done < Horizon.bandsM.count ? "\(text) \(done + 1) of \(Horizon.bandsM.count)" : text)
    }
}

struct DatesScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var shots: [Shot]?
    @State private var reason: String?
    @State private var clear = "checking…"
    @State private var horizon: Horizon?

    var body: some SwiftUI.View {
        if let spot = model.spot, let landmark = model.landmark, let eye = spot.site(aboveM: eyeHeightM),
            let top = landmark.site(aboveM: Double(model.extraM)), let view = try? sight(from: eye, to: top)
        {
            Page(ready: shots != nil && horizon != nil && model.sky != nil) {
                Step("04", "The dates")
                Title("\(Subject.of(model.subject).name) behind the landmark, from your spot")
                Exif(rows: [
                    DataRow("Landmark", km(view.distanceM) + String(format: " · %.0f m", top.elevationM)),
                    DataRow("Direction", "\(deg(view.direction.azimuthDeg)) · \(deg(view.direction.altitudeDeg, 2)) up"),
                    DataRow("The view", clear),
                    DataRow("Search", "the next 12 months"),
                ])
                if let shots, let horizon {
                    if shots.isEmpty {
                        Muted(reason ?? "…")
                    } else {
                        Muted("\(shots.count) \(shots.count == 1 ? "date" : "dates"). Tap a photo for the shot.")
                        ContactSheet(shots: shots, horizon: horizon)
                    }
                } else if shots == nil {
                    Developing("Searching the next 12 months…")
                } else {
                    HorizonStatus(at: spot.observer, text: "Reading the horizon of your spot…")
                }
            }
            .task {
                guard shots == nil else { return }
                let (subject, now) = (model.subject, model.now)
                let name = landmark.name.isEmpty ? "Your landmark" : "Landmark near \(landmark.name)"
                let found =
                    await inBackground { try Search.dates(subject, eye: eye, landmark: top, name: name, startUtc: now) } ?? []
                if found.isEmpty {
                    reason = await inBackground {
                        try Search.noMatchReason(subject, direction: view.direction, at: spot.observer, startUtc: now)
                    }
                }
                shots = found
            }
            .task { horizon = await model.horizon(at: spot.observer) }
            .task { clear = await Self.check(eye, top, distanceM: view.distanceM) }
        }
    }

    /// Whether the terrain leaves the view to the landmark free.
    private static func check(_ eye: Site, _ top: Site, distanceM: Double) async -> String {
        if distanceM > 40_000 { return "too far to check" }
        let grids = await Grids.shared.along(
            Observer(latitudeDeg: eye.latitudeDeg, longitudeDeg: eye.longitudeDeg),
            Observer(latitudeDeg: top.latitudeDeg, longitudeDeg: top.longitudeDeg))
        if grids.isEmpty { return "no terrain data" }
        let options = SightOptions(targetMarginM: targetMarginM(distanceM))
        guard let line = await inBackground({ try lineOfSight(from: eye, to: top, tiles: grids, options: options) }) else {
            return "no terrain data"
        }
        return line.visible ? "clear" : "blocked \(km(line.blockingDistanceM)) from you"
    }
}

struct MomentsScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var moments: [Search.Moment]?
    @State private var custom = Date()

    var body: some SwiftUI.View {
        let s = Subject.of(model.subject)
        let at = model.landmark?.observer ?? model.probablePlace
        let zone = model.timeZone(at: at)
        Page {
            Step("03", "The moment")
            Title("When should the \(s.id == .milkyWay ? s.name : s.name.lowercased()) be behind the landmark?")
            Muted(
                "The next times when it is low over the horizon, so a landmark can stand in front of it"
                    + (s.id == .moon ? ", near the full moon." : s.maxSunDeg != nil ? ", in a dark sky." : "."))
            if let moments {
                if moments.isEmpty { Muted("No good moment in the next months.") }
                ForEach(moments, id: \.self) { m in
                    NavigationLink(value: Screen.spots(moment: m.unixUtc)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Title(PlaceFormat.date(m.unixUtc, zone), .headline)
                            Text("\(PlaceTime.time(m.unixUtc, zone)) · \(m.rising ? "after the rise" : "before the set")")
                                .font(.system(.footnote, design: .monospaced)).foregroundStyle(Shade.inkSoft)
                            Muted(m.fraction.map { "\(percent($0)) lit" } ?? Light(m.unixUtc, at: at).label, .footnote)
                        }
                        .printed(padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Developing("Searching the next months…")
            }
            VStack(alignment: .leading, spacing: 10) {
                Step("…", "Or another time")
                DatePicker("The time", selection: $custom).labelsHidden().environment(\.timeZone, zone)
                Button("Show the spots") { model.path.append(.spots(moment: custom.timeIntervalSince1970)) }.buttonStyle(.wide)
            }
            .printed(padding: 14)
        }
        .task {
            guard moments == nil else { return }
            let now = model.now
            moments = await inBackground { try Search.moments(s.id, at: at, startUtc: now) } ?? []
        }
    }
}

struct WhenScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var from = Date()
    @State private var days = 3

    var body: some SwiftUI.View {
        let zone = model.timeZone(at: model.spot?.observer)
        Page {
            Step("02", "The days")
            Title("When are you there?")
            Choice(
                letter: "A", label: "I am here", title: "Now", text: "The next 14 days, from today.",
                to: .place(startUtc: nil, days: 14))
            VStack(alignment: .leading, spacing: 12) {
                Step("B", "I will be here")
                Title("On these days", .title2)
                DatePicker("From", selection: $from, displayedComponents: .date).environment(\.timeZone, zone)
                Picker("For", selection: $days) {
                    ForEach([1, 2, 3, 7, 14, 30], id: \.self) { Text($0 == 1 ? "1 night" : "\($0) days").tag($0) }
                }
                .pickerStyle(.menu)
                Button("Find the shots") {
                    // From noon of the first day, so its night counts.
                    let noon = PlaceTime.calendar(zone).startOfDay(for: from).timeIntervalSince1970 + 12 * 3600
                    model.path.append(.place(startUtc: noon, days: days))
                }
                .buttonStyle(.widePrimary)
            }
            .foregroundStyle(Shade.ink)
            .printed()
        }
    }
}

/// The shots of "From where I am": the sky of the place, and the shots behind its peaks.
struct PlaceScreen: SwiftUI.View {
    private struct Found: Sendable {
        let sky, behind: [Shot]
        let peaks: Int
    }

    @Environment(Model.self) private var model
    let startUtc: Double?
    let days: Int
    @State private var horizon: Horizon?
    @State private var found: Found?
    /// All subjects, or one.
    @State private var filter: SubjectId?

    var body: some SwiftUI.View {
        if let spot = model.spot {
            let start = startUtc ?? model.now
            let zone = model.timeZone(at: spot.observer)
            Page {
                Step("03", "The shots")
                HStack {
                    Title("From \(spot.name.isEmpty ? "your place" : "near \(spot.name)")")
                    Spacer()
                    FavoriteButton(active: model.isFavorite(spot), what: "place") { model.toggleFavorite(spot) }
                }
                Exif(rows: [
                    DataRow("Days", "\(PlaceFormat.date(start, zone)) + \(days)"),
                    DataRow("Ground", String(format: "%.0f m", horizon?.groundM ?? spot.groundM ?? 0)),
                    DataRow("Peaks", found.map { "\($0.peaks)" } ?? "…"),
                ])
                ChipRow {
                    Chip(text: "All", active: filter == nil) { filter = nil }
                    ForEach(Subject.all, id: \.id) { s in Chip(text: s.name, active: filter == s.id) { filter = s.id } }
                }
                if let horizon, let found {
                    results(found, horizon)
                } else if horizon == nil {
                    HorizonStatus(at: spot.observer, text: "Reading the horizon of the place…")
                } else {
                    Developing("Searching the shots…")
                }
            }
            .task {
                guard found == nil else { return }
                let h = await model.horizon(at: spot.observer)
                horizon = h
                let end = start + Double(days) * Search.daysS
                found = await inBackground {
                    let targets = Search.peakTargets(h)
                    return Found(
                        sky: try Search.skyFromPlace(h, startUtc: start, endUtc: end),
                        behind: try Search.shotsFromPlace(h, targets: targets, startUtc: start, endUtc: end), peaks: targets.count)
                }
            }
        }
    }

    @ViewBuilder
    private func results(_ found: Found, _ horizon: Horizon) -> some SwiftUI.View {
        let all = found.sky.filter { filter == nil || $0.subject == filter }
        // With all subjects, the sky has the first night of each subject; the others are a tap away.
        let sky = filter != nil ? all : Subject.all.compactMap { s in all.first { $0.subject == s.id } }
        let behind = found.behind.filter { filter == nil || $0.subject == filter }
        Muted("\(all.count + behind.count) shots. Tap a photo.")
        Title("The sky from here", .title2)
        Muted("Each subject over the real horizon, in a sky that is dark enough for it.", .footnote)
        if sky.isEmpty { Muted("Nothing over the horizon in these days.") }
        ContactSheet(shots: sky, horizon: horizon) { shot in
            let more = all.count { $0.subject == shot.subject } - 1
            if filter == nil && more > 0 {
                Button("+ \(more) more \(more == 1 ? "night" : "nights")") { filter = shot.subject }
                    .font(.footnote).frame(minHeight: 32)
            }
        }
        Title("Behind a peak", .title2)
        Muted("The subjects that pass a summit of your horizon.", .footnote)
        if behind.isEmpty { Muted("No subject passes a peak of this horizon in these days.") }
        ContactSheet(shots: behind, horizon: horizon)
    }
}

/// The contact sheet: a small photo for each shot. A tap opens the shot. `more` is below a photo.
struct ContactSheet<More: SwiftUI.View>: SwiftUI.View {
    let shots: [Shot]
    let horizon: Horizon
    @ViewBuilder let more: (Shot) -> More

    var body: some SwiftUI.View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10, alignment: .top)], spacing: 10) {
            ForEach(shots) { shot in
                VStack(spacing: 4) {
                    NavigationLink(value: Screen.shot(shot)) { Thumbnail(shot: shot, horizon: horizon).printed(padding: 6) }
                        .buttonStyle(.plain)
                    more(shot)
                }
            }
        }
    }
}

extension ContactSheet where More == EmptyView {
    init(shots: [Shot], horizon: Horizon) {
        self.init(shots: shots, horizon: horizon) { _ in }
    }
}

private struct Thumbnail: SwiftUI.View {
    @Environment(Model.self) private var model
    let shot: Shot
    let horizon: Horizon
    @State private var frame: PhotoFrame?

    var body: some SwiftUI.View {
        let zone = model.timeZone(at: shot.spot)
        let what = shot.target?.name ?? (shot.riseUtc != nil ? "rises over the terrain" : "over the horizon")
        let subject =
            shot.subject == .moon
            ? "Moon \(percent((try? moonIlluminatedFraction(shot.unixUtc)) ?? 0))" : Subject.of(shot.subject).name
        VStack(alignment: .leading, spacing: 2) {
            PhotoCanvas(frame: frame).aspectRatio(1.5, contentMode: .fit).padding(.bottom, 4)
            Group {
                Text(PlaceFormat.date(shot.unixUtc, zone)).font(.system(.subheadline, design: .serif)).foregroundStyle(Shade.ink)
                Text("\(PlaceTime.time(shot.unixUtc, zone)) · \(what)")
                    .font(.system(.caption2, design: .monospaced)).foregroundStyle(Shade.inkSoft)
                Text("\(subject) · \(Light(shot.unixUtc, at: shot.spot).label)").font(.caption2).foregroundStyle(Shade.muted)
            }
            .lineLimit(1)
            .padding(.horizontal, 4)
        }
        .accessibilityElement(children: .combine)
        // A sheet has many photos, so their frames are calculated in the background.
        .task(id: model.sky != nil) {
            let (shot, horizon, sky) = (shot, horizon, model.sky)
            frame = await inBackground {
                try shot.frame(
                    horizon, at: shot.unixUtc, focalMm: shot.target != nil ? 200 : 35, thumb: true, timeZone: zone, sky: sky)
            }
        }
    }
}

struct EclipsesScreen: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var events: [Eclipse]?
    /// What the place sees of each eclipse, once it is known.
    @State private var locals: [Eclipse: LocalEclipse?] = [:]

    var body: some SwiftUI.View {
        let at = model.spot?.observer
        let zone = model.timeZone(at: at)
        Page(ready: !locals.isEmpty) {
            Step("01", "The eclipses")
            Title("The next eclipses")
            HStack {
                Muted("Seen from")
                Text(model.spot.map { $0.name.isEmpty ? "your place" : "near \($0.name)" } ?? "no place yet")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Shade.ink).lineLimit(1)
                Spacer()
                Button(at == nil ? "Pick your place" : "Change") { model.path.append(.spot(.eclipse)) }
            }
            if let events {
                ForEach(events, id: \.self) { e in
                    let (text, good) = here(e, at: at)
                    NavigationLink(value: Screen.eclipse(e)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Title(PlaceFormat.date(e.peakUtc, zone), .headline)
                                Text(e.name()).font(.system(.footnote, design: .monospaced)).foregroundStyle(Shade.inkSoft)
                                Text(text).font(.footnote).foregroundStyle(good ? Shade.good : Shade.muted)
                            }
                            Spacer()
                            SubjectArt(id: e.solar ? nil : .moon, side: 36)
                        }
                        .printed(padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Developing("Searching the next eclipses…")
            }
        }
        .task(id: model.spot?.key) {
            let now = model.now
            if events == nil { events = await inBackground { try Search.upcomingEclipses(now) } ?? [] }
            locals = [:]
            guard let at, let events else { return }
            let found = await inBackground {
                var found: [Eclipse: LocalEclipse?] = [:]
                for e in events { found.updateValue(try Search.localEclipse(e, at: at), forKey: e) }
                return found
            }
            if !Task.isCancelled { locals = found ?? [:] }
        }
    }

    private func here(_ e: Eclipse, at: Observer?) -> (String, Bool) {
        if at == nil { return ("Pick a place to see more", false) }
        guard let known = locals[e] else { return ("…", false) }
        guard let local = known else { return ("Not visible here", false) }
        if !local.visible { return (e.solar ? "The sun is down here" : "The moon is down here", false) }
        let what = e.solar ? "\(percent(local.coverage)) of the sun" : local.kind.name.lowercased()
        let peak = local.peak.altitudeDeg
        return (peak > 0 ? "\(what) · \(deg(peak, 0)) up at the peak" : "\(what) · the peak is below the horizon", true)
    }
}
