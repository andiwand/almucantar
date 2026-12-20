import Almucantar
import SwiftUI

/// Find: what is up now, the highest first, with a small shape of its height over the night. The search has the
/// stars with a name, the planets, the moon, the sun, the constellations, the galaxies, nebulae, and star clusters, and the
/// center of the Milky Way.
struct FindPanel: SwiftUI.View {
    let stars: StarData
    let sky: SkyAt
    let night: Night
    let profile: HorizonProfile?
    let timeZone: TimeZone
    let onPick: (Target) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var curves: [Target: NightCurve] = [:]

    /// The faintest star of the list of what is up.
    private static let maxListMag = 1.6
    /// The galaxy, the nebula, and the star cluster that the list also has, because they are the best known ones.
    private static let listedObjects: Set = ["M45", "M31", "M42"]

    private struct Entry: Identifiable {
        let name: String
        let kind: String
        let target: Target
        /// Another name for the search, for example "M31".
        var number = ""
        var id: Target { target }
    }

    private static func all(_ stars: StarData) -> [Entry] {
        planetStyles.map { Entry(name: $0.name, kind: "Planet", target: .planet($0.planet)) }
            + [
                Entry(name: "Moon", kind: "Moon", target: .moon),
                Entry(name: "Sun", kind: "Star", target: .sun),
                Entry(name: "Milky Way center", kind: "Milky Way", target: .galacticCenter),
            ]
            + stars.constellations.enumerated().map { Entry(name: $1.name, kind: "Constellation", target: .constellation($0)) }
            + stars.objects.enumerated().map { Entry(name: $1.name, kind: "\($1.kind) · \($1.id)", target: .object($0), number: $1.id) }
            + stars.names.sorted { $0.key < $1.key }.map {
                Entry(name: $0.value, kind: String(format: "Star · %.1f", stars.mag[$0.key]), target: .star($0.key))
            }
    }

    /// Without accents and in lower case, so "alnilam" finds "Alnilam".
    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }

    /// The number of an object without its spaces, so "ngc869" and "M 31" find it.
    static func foldNumber(_ text: String) -> String { fold(text).replacingOccurrences(of: " ", with: "") }

    /// The things whose name starts with the query, then the ones whose name contains it.
    static func search(_ query: String, _ stars: StarData) -> [Target] { entries(query, stars).map(\.target) }

    private static func entries(_ query: String, _ stars: StarData) -> [Entry] {
        let q = fold(query.trimmingCharacters(in: .whitespaces))
        let number = foldNumber(query)
        if q.isEmpty { return [] }
        var starts: [Entry] = []
        var contains: [Entry] = []
        for entry in all(stars) {
            let name = fold(entry.name)
            if name.hasPrefix(q) || foldNumber(entry.number).hasPrefix(number) { starts.append(entry) } else if name.contains(q) { contains.append(entry) }
        }
        return Array((starts + contains).prefix(20))
    }

    /// The bright things over the visible horizon, the highest first.
    static func up(_ sky: SkyAt, _ stars: StarData, profile: HorizonProfile?) -> [Target] {
        var list: [Target] = planetStyles.map { .planet($0.planet) }
        if sky.moon.fraction >= 0.02 { list.append(.moon) }
        if sky.sun.altitudeDeg < -12 { list.append(.galacticCenter) } else if sky.sun.altitudeDeg > 0 { list.append(.sun) }
        for i in 0..<stars.count {
            if stars.mag[i] > maxListMag { break }
            if stars.names[i] != nil { list.append(.star(i)) }
        }
        for (i, object) in stars.objects.enumerated() where object.mag <= maxListMag || listedObjects.contains(object.id) {
            list.append(.object(i))
        }
        return list.map { ($0, $0.direction(sky)) }
            .filter { $0.1.altitudeDeg > max(0, horizonAt(profile, azimuthDeg: $0.1.azimuthDeg)) }
            .sorted { $0.1.altitudeDeg > $1.1.altitudeDeg }.map(\.0)
    }

    var body: some SwiftUI.View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    let list = Self.up(sky, stars, profile: profile)
                    Section {
                        ForEach(list, id: \.self) { row($0) }.skyRows()
                    } header: {
                        Text("Up now").font(.title3.weight(.bold)).foregroundStyle(.white).textCase(nil)
                    } footer: {
                        Text(
                            "The line is the time that you look at. Each shape shows the height from "
                                + "\(PlaceTime.time(night.start, timeZone)) to \(PlaceTime.time(night.end, timeZone)).")
                    }
                } else {
                    let found = Self.entries(query, stars)
                    if found.isEmpty { Text("Nothing has this name").foregroundStyle(Color.white.opacity(0.65)).skyRows() }
                    ForEach(found) { entry in
                        Button {
                            onPick(entry.target)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name).foregroundStyle(.white)
                                    Text(place(entry.target)).font(.subheadline).foregroundStyle(Color.white.opacity(0.65))
                                }
                                Spacer()
                                Text(entry.kind).font(.footnote).foregroundStyle(Color.white.opacity(0.65))
                            }
                        }
                    }
                    .skyRows()
                }
            }
            .skyList()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Star, planet, galaxy, or M31")
            .navigationTitle("Find")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            let (data, night, observer, profile) = (stars, night, sky.observer, profile)
            let list = Self.up(sky, stars, profile: profile)
            curves = await Task.detached {
                var curves: [Target: NightCurve] = [:]
                for target in list {
                    curves[target] = try? NightCurve.compute(
                        target, night: night, data: data, observer: observer, profile: profile, steps: 48)
                }
                return curves
            }.value
        }
    }

    private func place(_ target: Target) -> String {
        let d = target.direction(sky)
        return StarWords.row(target, stars, sky, up: d.altitudeDeg > max(0, horizonAt(profile, azimuthDeg: d.azimuthDeg)))
    }

    private func row(_ target: Target) -> some SwiftUI.View {
        let color = Self.color(target, stars)
        return Button {
            onPick(target)
        } label: {
            HStack(alignment: .top, spacing: 14) {
                Circle().fill(color).frame(width: 12, height: 12).padding(.top, 6)
                    .shadow(color: color.opacity(0.9), radius: 7)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(target.name(stars)).font(.headline).foregroundStyle(.white)
                    Text(place(target)).font(.subheadline).foregroundStyle(Color.white.opacity(0.65))
                    Canvas { context, size in
                        if let curve = curves[target] { draw(&context, size, curve, color) }
                    }
                    .frame(height: 30)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    static func color(_ target: Target, _ stars: StarData) -> Color {
        switch target {
        case .star(let i): StarLook.color(stars.bv[i]).color
        case .planet(let p): planetStyles.first { $0.planet == p }!.color.color
        case .sun: Color(red: 1, green: 0.878, blue: 0.541)
        case .object: DeepLook.color
        case .moon, .constellation, .galacticCenter: Color(red: 0.878, green: 0.902, blue: 0.941)
        }
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, _ curve: NightCurve, _ color: Color) {
        let base = size.height - 1
        var hill = Path()
        hill.addLines(
            [CGPoint(x: 0, y: base)]
                + curve.parts.enumerated().map { i, v in
                    CGPoint(
                        x: Double(i) / Double(max(1, curve.parts.count - 1)) * size.width, y: base - min(1, max(0, v)) * (base - 2))
                } + [CGPoint(x: size.width, y: base)])
        context.fill(hill, with: .color(color.opacity(0.4)))
        let x = (sky.unixUtc - night.start) / (night.end - night.start) * size.width
        context.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(.white))
    }
}
