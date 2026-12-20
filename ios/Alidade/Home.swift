import Almucantar
import SwiftUI

// The start page of alidade: one sentence, and its results. "The moon behind Großglockner from where I am."
// Each underlined word opens a sheet. The results follow at once: the dates, the shots of a place, the moments
// for "wherever it works", or the next eclipses. They are one large photo, then rows.

struct HomeScreen: SwiftUI.View {
    @Environment(Model.self) private var model

    /// The first start: the app asks for the place before anything else.
    private var needsPlace: Bool { model.spot == nil && !(model.what == .subject && model.wherever) }

    var body: some SwiftUI.View {
        @Bindable var model = model
        Page {
            if needsPlace {
                WhereAreYou()
            } else {
                Sentence()
                results
                credits
            }
        }
        .toolbar {
            Button("Kept shots and places", systemImage: "bookmark") { model.path.append(.kept) }
        }
        .sheet(item: $model.sheet) { word in
            switch word {
            case .what: SubjectSheet()
            case .landmark: BehindSheet()
            case .place: NavigationStack { SpotScreen() }
            case .days: DaysSheet()
            }
        }
    }

    @ViewBuilder
    private var results: some SwiftUI.View {
        switch model.what {
        case .eclipse: EclipseResults()
        case .everything: PlaceResults(subject: nil)
        case .subject:
            if model.overHorizon {
                PlaceResults(subject: model.subject)
            } else if model.landmark == nil {
                Muted("Pick a summit, a tower, or a church. The dates come at once.")
                Button("Pick a landmark") { model.sheet = .landmark }.buttonStyle(.widePrimary)
            } else if model.wherever {
                MomentResults()
            } else {
                DateResults()
            }
        }
    }

    private var credits: some SwiftUI.View {
        DisclosureGroup("Privacy and sources") {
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
}

/// The first start: one question. The app asks for the permission only after the tap.
private struct WhereAreYou: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var device = DeviceLocation()
    @State private var asking = false
    @State private var hint: String?

    var body: some SwiftUI.View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                ForEach([SubjectId.moon, .milkyWay, .sun, .saturn], id: \.self) { SubjectArt(id: $0, side: 60) }
            }
            .padding(.top, 60)
            Title("Where are you?", .largeTitle).accessibilityAddTraits(.isHeader)
            Muted(
                "Alidade shows what rises over the mountains of your place, and when. Your location stays on this phone.", .body)
            if let hint { Text(hint).font(.callout).foregroundStyle(Shade.apricot) }
            Button {
                asking = true
                Task {
                    if let here = await device.find() {
                        model.setSpot(here.observer, here: true)
                    } else {
                        hint = "There is no location. Choose a place instead."
                    }
                    asking = false
                }
            } label: {
                if asking { ProgressView().tint(Shade.night) } else { Text("Use my location") }
            }
            .buttonStyle(.widePrimary)
            .disabled(asking)
            Button("Choose a place") { model.sheet = .place }.buttonStyle(.wide)
        }
    }
}

/// The sentence. The underlined words are links, so VoiceOver reads the sentence and opens each word.
struct Sentence: SwiftUI.View {
    @Environment(Model.self) private var model

    var body: some SwiftUI.View {
        Text(text)
            .font(.system(.largeTitle, design: .serif))
            .foregroundStyle(Shade.ink)
            .lineSpacing(6)
            .tint(Shade.apricot)
            .fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .environment(
                \.openURL,
                OpenURLAction { url in
                    model.sheet = Word(rawValue: url.lastPathComponent)
                    return .handled
                }
            )
            .accessibilityIdentifier("sentence")
            .accessibilityAction(named: "Change what") { model.sheet = .what }
            .accessibilityAction(named: "Change the place") { model.sheet = .place }
            .padding(.bottom, 4)
    }

    private var text: AttributedString {
        let place = model.wherever && model.what == .subject
            ? "wherever it works" : model.spotIsHere && model.followsPhone ? "where I am" : model.spot.map { $0.name.isEmpty ? "my spot" : $0.name } ?? "a place"
        let from = plain(" from ") + word(place, .place)
        if model.what == .eclipse { return plain("The next ") + word("eclipses", .what) + from + plain(".") }
        var text = AttributedString()
        if model.what == .everything {
            text = word("Everything", .what)
        } else {
            let name = theSubject(model.subject)
            text = name.hasPrefix("the ") ? plain("The ") + word(String(name.dropFirst(4)), .what) : word(name, .what)
        }
        if model.overHorizon {
            text += plain(" over ") + word("the horizon", .landmark) + from + plain(" in ") + word(daysText, .days)
        } else {
            text += plain(" behind ") + word(model.landmarkName, .landmark) + from
        }
        return text + plain(".")
    }

    private var daysText: String {
        let count = model.days == 1 ? "1 night" : "\(model.days) days"
        guard let start = model.startUtc else { return model.days == 1 ? "the next night" : "the next \(count)" }
        return "\(count) from " + PlaceFormat.shortDate(start, model.timeZone(at: model.spot?.observer))
    }

    private func plain(_ s: String) -> AttributedString { AttributedString(s) }

    private func word(_ s: String, _ word: Word) -> AttributedString {
        var text = AttributedString(s)
        text.link = URL(string: "alidade:/\(word.rawValue)")
        text.foregroundColor = Shade.apricot
        text.underlineStyle = Text.LineStyle(pattern: .dot, color: Shade.apricot)
        return text
    }
}

// MARK: - The sheets of the words

private struct SubjectSheet: SwiftUI.View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some SwiftUI.View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Title("What do you want to catch?").accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                    ForEach(Subject.all.prefix(3), id: \.id) { subject($0) }
                    tile("Eclipse", active: model.what == .eclipse) { SubjectArt(id: nil, side: 56) } choose: { model.choose(.eclipse) }
                    ForEach(Subject.all.dropFirst(3), id: \.id) { subject($0) }
                }
                tile("Everything in the sky", active: model.what == .everything) {
                } choose: {
                    model.choose(.everything)
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Shade.paper)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func subject(_ s: Subject) -> some SwiftUI.View {
        tile(s.name, active: model.what == .subject && model.subject == s.id) {
            SubjectArt(id: s.id, side: 56)
        } choose: {
            model.choose(.subject, s.id)
        }
    }

    private func tile(
        _ name: String, active: Bool, @ViewBuilder picture: () -> some SwiftUI.View, choose: @escaping () -> Void
    ) -> some SwiftUI.View {
        Button {
            choose()
            dismiss()
        } label: {
            VStack(spacing: 8) {
                picture()
                Text(name).font(.headline).foregroundStyle(Shade.ink)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .printed(padding: 14, selected: active)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
    }
}

/// Behind what: over the horizon with all its peaks, or a landmark of the map.
private struct BehindSheet: SwiftUI.View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some SwiftUI.View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Title("Behind what?").accessibilityAddTraits(.isHeader)
                    Button {
                        model.chooseHorizon()
                        dismiss()
                    } label: {
                        row("Over the horizon", "The open sky, and each peak that you see from your place", active: model.overHorizon)
                    }
                    if let landmark = model.landmark {
                        Button {
                            model.chooseLandmark()
                            dismiss()
                        } label: {
                            row(
                                model.landmarkName.prefix(1).uppercased() + model.landmarkName.dropFirst(),
                                landmark.groundM.map { String(format: "%.0f m high", $0 + Double(model.extraM)) },
                                active: !model.overHorizon)
                        }
                    }
                    NavigationLink {
                        LandmarkScreen()
                    } label: {
                        row(model.landmark == nil ? "A summit or a tower" : "Another summit or tower", "Choose it on the map", active: false)
                    }
                }
                .buttonStyle(.plain)
                .padding(20)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Shade.paper)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ title: String, _ detail: String?, active: Bool) -> some SwiftUI.View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Shade.ink)
                if let detail { Muted(detail) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if active { Image(systemName: "checkmark").foregroundStyle(Shade.apricot) }
        }
        .printed(padding: 16, selected: active)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct DaysSheet: SwiftUI.View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var later = false
    @State private var from = Date()
    @State private var days = 14

    var body: some SwiftUI.View {
        let zone = model.timeZone(at: model.spot?.observer)
        NavigationStack {
            Form {
                Section {
                    Picker("When", selection: $later) {
                        Text("From now").tag(false)
                        Text("From a day").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if later {
                        DatePicker("The first day", selection: $from, displayedComponents: .date).environment(\.timeZone, zone)
                    }
                    Picker("For", selection: $days) {
                        ForEach([1, 2, 3, 7, 14, 30], id: \.self) { Text($0 == 1 ? "1 night" : "\($0) days").tag($0) }
                    }
                }
                .listRowBackground(Shade.print)
            }
            .scrollContentBackground(.hidden)
            .background(Shade.paper)
            .navigationTitle("When are you there?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        // From noon of the first day, so its night counts.
                        model.startUtc = later ? PlaceTime.calendar(zone).startOfDay(for: from).timeIntervalSince1970 + 12 * 3600 : nil
                        model.days = days
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            later = model.startUtc != nil
            from = Date(timeIntervalSince1970: model.startUtc ?? model.now)
            days = model.days
        }
    }
}

// MARK: - The results

/// A line for a terrain that is not complete: offline, or with a tile that failed.
private struct TerrainNote: SwiftUI.View {
    let horizon: Horizon?

    var body: some SwiftUI.View {
        if horizon?.complete == false {
            Muted("The terrain is not loaded yet. The dates and the times are right; the mountains can be missing.", .footnote)
        }
    }
}

/// The dates when the subject is behind the landmark, seen from the spot: the next one as a big photo.
private struct DateResults: SwiftUI.View {
    private struct Key: Hashable {
        let subject: SubjectId
        let landmark, spot: Point?
        let extraM: Int
    }

    @Environment(Model.self) private var model
    @State private var shots: [Shot]?
    @State private var reason: String?
    /// Another subject with a date, for an answer without one.
    @State private var other: SubjectId?
    @State private var clear = "checking…"
    @State private var horizon: Horizon?

    var body: some SwiftUI.View {
        let key = Key(subject: model.subject, landmark: model.landmark, spot: model.spot, extraM: model.extraM)
        VStack(alignment: .leading, spacing: 14) {
            if let spot = model.spot, let landmark = model.landmark, let eye = spot.site(aboveM: eyeHeightM),
                let top = landmark.site(aboveM: Double(model.extraM)), let view = try? sight(from: eye, to: top)
            {
                if let shots {
                    if let first = shots.first {
                        HeroPhoto(shot: first, horizon: horizon)
                        if shots.count > 1 {
                            Muted("\(shots.count - 1) more in the next 12 months")
                            ForEach(shots.dropFirst()) { ShotRow(shot: $0, horizon: horizon) }
                        }
                    } else {
                        noMatch(reason)
                    }
                } else {
                    Developing("Searching the next 12 months…")
                }
                TerrainNote(horizon: horizon)
                Muted(
                    "\(km(view.distanceM)) away, " + String(format: "%.0f m high, ", top.elevationM)
                        + "in the direction \(deg(view.direction.azimuthDeg)), \(deg(view.direction.altitudeDeg, 2)) up. The view: \(clear).",
                    .footnote)
            } else {
                Developing("Looking up the heights…")
                Muted("Without a network, the heights of a new landmark and a new spot are not loaded yet.", .footnote)
            }
        }
        .overlay { ReadyMark(ready: shots != nil && horizon != nil && model.sky != nil) }
        .task(id: key) { await search() }
        .task(id: model.spot?.key) {
            horizon = nil
            guard let at = model.spot?.observer else { return }
            let h = await model.horizon(at: at)
            if !Task.isCancelled { horizon = h }
        }
    }

    @ViewBuilder
    private func noMatch(_ reason: String?) -> some SwiftUI.View {
        Title("No date fits", .title2)
        Muted(reason ?? "…")
        if let other {
            Button("Try \(theSubject(other))") { model.subject = other }
            .buttonStyle(.widePrimary)
        }
        Button("Change the landmark") { model.sheet = .landmark }.buttonStyle(.wide)
        Button("Change the place") { model.sheet = .place }.buttonStyle(.wide)
    }

    private func search() async {
        (shots, reason, other, clear) = (nil, nil, nil, "checking…")
        guard let spot = model.spot, let landmark = model.landmark, let eye = spot.site(aboveM: eyeHeightM),
            let top = landmark.site(aboveM: Double(model.extraM)), let view = try? sight(from: eye, to: top)
        else { return }
        let (subject, now, name) = (model.subject, model.now, model.landmarkTitle)
        let found = await inBackground { try Search.dates(subject, eye: eye, landmark: top, name: name, startUtc: now) } ?? []
        if Task.isCancelled { return }
        shots = found
        if found.isEmpty {
            let why = await inBackground {
                try Search.noMatchReason(subject, direction: view.direction, at: spot.observer, startUtc: now)
            }
            if Task.isCancelled { return }
            reason = why
            for id in SubjectId.allCases where id != subject {
                let fits = await inBackground { try !Search.dates(id, eye: eye, landmark: top, name: name, startUtc: now).isEmpty }
                if Task.isCancelled { return }
                if fits == true {
                    other = id
                    break
                }
            }
        }
        let text = await Self.check(eye, top, distanceM: view.distanceM)
        if !Task.isCancelled { clear = text }
    }

    /// Whether the terrain leaves the view to the landmark free.
    private static func check(_ eye: Site, _ top: Site, distanceM: Double) async -> String {
        if distanceM > 40_000 { return "too far to check" }
        let grids = await Grids.shared.along(
            Observer(latitudeDeg: eye.latitudeDeg, longitudeDeg: eye.longitudeDeg),
            Observer(latitudeDeg: top.latitudeDeg, longitudeDeg: top.longitudeDeg))
        if grids.isEmpty { return "the terrain is not loaded yet" }
        let options = SightOptions(targetMarginM: targetMarginM(distanceM))
        guard let line = await inBackground({ try lineOfSight(from: eye, to: top, tiles: grids, options: options) }) else {
            return "the terrain is not loaded yet"
        }
        return line.visible ? "clear" : "blocked \(km(line.blockingDistanceM)) from you"
    }
}

/// The light of a shot in some words, for example "Dusk, full moon".
private func lightText(_ shot: Shot) -> String {
    let light = Light(shot.unixUtc, at: shot.spot).word
    guard shot.subject == .moon, let lit = try? moonIlluminatedFraction(shot.unixUtc) else { return light }
    return "\(light), \(moonWord(lit))"
}

/// The next shot, as a big photo. `named` adds its title, for a list with different subjects and peaks.
private struct HeroPhoto: SwiftUI.View {
    @Environment(Model.self) private var model
    let shot: Shot
    let horizon: Horizon?
    var named = false

    var body: some SwiftUI.View {
        NavigationLink(value: Screen.shot(shot)) {
            ShotPhoto(shot: shot, horizon: horizon)
                .aspectRatio(1.3, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        if named { Text(shot.title).font(.system(.title2, design: .serif)) }
                        Text(PlaceFormat.dateTime(shot.unixUtc, model.timeZone(at: shot.spot))).font(.title3.weight(.bold))
                        Text(lightText(shot)).font(.subheadline)
                    }
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.white)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [.clear, Shade.night.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                }
                .overlay {
                    if horizon == nil { HorizonStatus(at: shot.spot, text: "Reading the horizon…") }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// Another shot: a small photo, the date, and the light.
private struct ShotRow: SwiftUI.View {
    @Environment(Model.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let shot: Shot
    let horizon: Horizon?
    var named = false

    var body: some SwiftUI.View {
        let date = PlaceFormat.dateTime(shot.unixUtc, model.timeZone(at: shot.spot))
        NavigationLink(value: Screen.shot(shot)) {
            HStack(spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    ShotPhoto(shot: shot, horizon: horizon).frame(width: 96, height: 72).clipShape(RoundedRectangle(cornerRadius: 14))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(named ? shot.title : date).font(.headline).foregroundStyle(Shade.ink)
                    if named { Text(date).font(.subheadline).foregroundStyle(Shade.inkSoft) }
                    Text(lightText(shot)).font(.subheadline).foregroundStyle(Shade.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// "Wherever it works": the moments when the subject is low over the horizon. Each opens the line of spots.
private struct MomentResults: SwiftUI.View {
    private struct Key: Hashable {
        let subject: SubjectId
        let at: String?
    }

    @Environment(Model.self) private var model
    @State private var moments: [Search.Moment]?
    @State private var custom = Date()

    var body: some SwiftUI.View {
        let s = Subject.of(model.subject)
        let at = model.landmark?.observer ?? model.probablePlace
        let zone = model.timeZone(at: at)
        VStack(alignment: .leading, spacing: 12) {
            Muted(
                "The next times when it is low over the horizon"
                    + (s.id == .moon ? ", near the full moon." : s.maxSunDeg != nil ? ", in a dark sky." : ".")
                    + " Tap one to see where you must stand.")
            if let moments {
                if moments.isEmpty { Muted("No good moment in the next months.") }
                ForEach(moments, id: \.self) { m in
                    NavigationLink(value: Screen.spots(moment: m.unixUtc)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(PlaceFormat.dateTime(m.unixUtc, zone)).font(.headline).foregroundStyle(Shade.ink)
                                Muted(
                                    (m.rising ? "After the rise, " : "Before the set, ")
                                        + (m.fraction.map(moonWord) ?? Light(m.unixUtc, at: at).word.lowercased()))
                            }
                            .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "map").foregroundStyle(Shade.apricot)
                        }
                        .printed(padding: 14)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Developing("Searching the next months…")
            }
            VStack(alignment: .leading, spacing: 10) {
                DatePicker("Another time", selection: $custom).environment(\.timeZone, zone).foregroundStyle(Shade.ink)
                Button("Show the spots") { model.path.append(.spots(moment: custom.timeIntervalSince1970)) }.buttonStyle(.wide)
            }
            .printed(padding: 14)
        }
        .task(id: Key(subject: s.id, at: model.landmark?.key)) {
            moments = nil
            let now = model.now
            let found = await inBackground { try Search.moments(s.id, at: at, startUtc: now) } ?? []
            if !Task.isCancelled { moments = found }
        }
    }
}

/// Over the horizon: the sky of the place, and the shots behind its peaks, for one subject or for all (nil).
private struct PlaceResults: SwiftUI.View {
    let subject: SubjectId?

    private struct Found: Sendable {
        let sky, behind: [Shot]
        let peaks: Int
    }
    private struct Key: Hashable {
        let spot: String?
        let startUtc: Double?
        let days: Int
    }

    @Environment(Model.self) private var model
    @State private var horizon: Horizon?
    @State private var found: Found?

    var body: some SwiftUI.View {
        VStack(alignment: .leading, spacing: 14) {
            if let spot = model.spot {
                if let horizon, let found {
                    results(found, horizon)
                    TerrainNote(horizon: horizon)
                    HStack {
                        Muted(String(format: "%.0f m high, %d peaks on the horizon.", horizon.groundM, found.peaks), .footnote)
                        Spacer()
                        FavoriteButton(active: model.isFavorite(spot), what: "place") { model.toggleFavorite(spot) }
                    }
                } else if horizon == nil {
                    HorizonStatus(at: spot.observer, text: "Reading the horizon of the place…")
                } else {
                    Developing("Searching the shots…")
                }
            }
        }
        .overlay { ReadyMark(ready: found != nil && model.sky != nil) }
        .task(id: Key(spot: model.spot?.key, startUtc: model.startUtc, days: model.days)) {
            (horizon, found) = (nil, nil)
            guard let at = model.spot?.observer else { return }
            let (start, days) = (model.startUtc ?? model.now, model.days)
            let h = await model.horizon(at: at)
            if Task.isCancelled { return }
            horizon = h
            let end = start + Double(days) * Search.daysS
            let shots = await inBackground {
                let targets = Search.peakTargets(h)
                return Found(
                    sky: try Search.skyFromPlace(h, startUtc: start, endUtc: end),
                    behind: try Search.shotsFromPlace(h, targets: targets, startUtc: start, endUtc: end), peaks: targets.count)
            }
            if !Task.isCancelled { found = shots ?? Found(sky: [], behind: [], peaks: 0) }
        }
    }

    @ViewBuilder
    private func results(_ found: Found, _ horizon: Horizon) -> some SwiftUI.View {
        let all = found.sky.filter { subject == nil || $0.subject == subject }
        // With all subjects, the sky has the first night of each subject; the others are a tap away.
        let sky = subject != nil ? all : Subject.all.compactMap { s in all.first { $0.subject == s.id } }
        let behind = found.behind.filter { subject == nil || $0.subject == subject }
        let shots = (sky + behind).sorted { $0.unixUtc < $1.unixUtc }
        if let first = shots.first {
            HeroPhoto(shot: first, horizon: horizon, named: true)
            LazyVStack(spacing: 14) {
                ForEach(shots.dropFirst()) { shot in
                    let more = subject == nil && shot.target == nil ? all.count { $0.subject == shot.subject } - 1 : 0
                    HStack {
                        ShotRow(shot: shot, horizon: horizon, named: true)
                        if more > 0 {
                            Button("+\(more)") { model.choose(.subject, shot.subject) }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Shade.apricot)
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("\(more) more \(more == 1 ? "night" : "nights") of \(theSubject(shot.subject))")
                        }
                    }
                }
            }
        } else {
            Title("Nothing in these days", .title2)
            Button("Change the days") { model.sheet = .days }.buttonStyle(.widePrimary)
        }
    }
}

/// The next eclipses, and what the place sees of them. Each opens the map of the Earth.
private struct EclipseResults: SwiftUI.View {
    @Environment(Model.self) private var model
    @State private var events: [Eclipse]?
    /// What the place sees of each eclipse, once it is known.
    @State private var locals: [Eclipse: LocalEclipse?] = [:]

    var body: some SwiftUI.View {
        let at = model.spot?.observer
        let zone = model.timeZone(at: at)
        VStack(alignment: .leading, spacing: 12) {
            if let events {
                ForEach(events, id: \.self) { e in
                    let (text, good) = here(e, at: at)
                    NavigationLink(value: Screen.eclipse(e)) {
                        HStack(spacing: 14) {
                            SubjectArt(id: e.solar ? nil : .moon, side: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(PlaceFormat.date(e.peakUtc, zone)).font(.headline).foregroundStyle(Shade.ink)
                                Text(e.name()).font(.subheadline).foregroundStyle(Shade.inkSoft)
                                Text(text).font(.subheadline).foregroundStyle(good ? Shade.good : Shade.muted)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .printed(padding: 12)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Developing("Searching the next eclipses…")
            }
        }
        .overlay { ReadyMark(ready: !locals.isEmpty) }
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
        let what = e.solar ? "\(percent(local.coverage)) of the sun" : local.kind.name
        let peak = local.peak.altitudeDeg
        return (peak > 0 ? "\(what), \(deg(peak, 0)) up at the peak" : "\(what), the peak is below the horizon", true)
    }
}

// MARK: - What the user keeps

struct KeptScreen: SwiftUI.View {
    @Environment(Model.self) private var model

    var body: some SwiftUI.View {
        Page {
            Title("Kept").accessibilityAddTraits(.isHeader)
            if model.favoriteShots.isEmpty && model.favoritePlaces.isEmpty {
                Muted("Nothing yet. \"Keep this shot\" puts a shot here, and the bookmark of a place puts the place here.")
            }
            if !model.favoriteShots.isEmpty {
                Title("Shots", .title3)
                ForEach(model.favoriteShots) { shot in
                    let zone = model.timeZone(at: shot.spot)
                    row(
                        shot.eclipse?.event.solar == true ? nil : shot.subject, shot.title, PlaceFormat.dateTime(shot.unixUtc, zone),
                        what: "shot"
                    ) {
                        model.path.append(.shot(shot))
                    } remove: {
                        model.toggleFavorite(shot)
                    }
                }
            }
            if !model.favoritePlaces.isEmpty {
                Title("Places", .title3)
                ForEach(model.favoritePlaces, id: \.key) { p in
                    row(
                        .milkyWay, p.label ?? (p.name.isEmpty ? "A place" : p.name),
                        place(p.observer) + (p.groundM.map { String(format: " · %.0f m", $0) } ?? ""), what: "place"
                    ) {
                        (model.spot, model.spotIsHere, model.wherever) = (p, false, false)
                        model.path = []
                    } remove: {
                        model.toggleFavorite(p)
                    }
                }
            }
        }
    }

    private func row(
        _ art: SubjectId?, _ title: String, _ detail: String, what: String, open: @escaping () -> Void, remove: @escaping () -> Void
    ) -> some SwiftUI.View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    SubjectArt(id: art, side: 40)
                    VStack(alignment: .leading) {
                        Text(title).font(.headline).foregroundStyle(Shade.ink)
                        Text(detail).font(.subheadline).foregroundStyle(Shade.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            FavoriteButton(active: true, what: what, action: remove)
        }
        .buttonStyle(.plain)
        .printed(padding: 10)
    }
}
