import Almucantar
import Foundation

// The terrain of alidade: the horizon of a spot in bands of distance for the first-person photo, the
// skyline and its peaks, the ground at a place, the summit near a tap, and the grids for the line of
// spots and the line of sight. The grids come from the shared cache of the elevation tiles: the full
// level near the spot, the coarse level far away. The Android app has the same bands (Horizon.kt).

/// The height of the eye of the photographer above the ground.
let eyeHeightM = 1.6

/// The horizon of a spot.
struct Horizon: Sendable {
    let observer: Observer
    /// The ground at the spot, from the full grid; 0 at sea or without data.
    let groundM: Double
    /// The terrain in layers, from near to far.
    let bands: [HorizonProfile]
    /// The highest terrain of all bands, and its distance: the profile for the core.
    let skyline: HorizonProfile
    /// False if a tile was not available (offline), so the next try can find more.
    let complete: Bool

    /// The bands, from near to far: the minimum and the maximum distance in meters.
    static let bandsM: [(min: Double, max: Double)] = [(250, 2_500), (2_500, 9_000), (9_000, 30_000), (30_000, 90_000)]
    /// The step of the azimuth of the bands. 0.2° is about 6 samples across a lens of 600 mm.
    static let stepDeg = 0.2
    /// The full grids are used for the terrain nearer than this; the coarse grids farther away.
    static let fineRadiusM = 10_000.0

    /// The value of a profile at an azimuth, with a linear interpolation; NaN without data.
    static func altitude(_ profile: HorizonProfile, _ azimuthDeg: Double) -> Double {
        let n = profile.altitudeDeg.count
        if n == 0 { return .nan }
        let position = wrap360(azimuthDeg) / profile.azimuthStepDeg
        let i = Int(position)
        let a = profile.altitudeDeg[i % n]
        return a + (position - Double(i)) * (profile.altitudeDeg[(i + 1) % n] - a)
    }

    /// The skyline of the bands: for each azimuth the highest altitude, and its distance.
    static func combine(_ bands: [HorizonProfile], observerElevationM: Double) -> HorizonProfile {
        var altitude = [Double](repeating: .nan, count: bands[0].altitudeDeg.count)
        var distance = altitude
        for band in bands {
            for (i, a) in band.altitudeDeg.enumerated() where a.isFinite && !(altitude[i] >= a) {
                altitude[i] = a
                distance[i] = band.distanceM[i]
            }
        }
        return HorizonProfile(
            azimuthStepDeg: bands[0].azimuthStepDeg, altitudeDeg: altitude, distanceM: distance,
            observerElevationM: observerElevationM)
    }

    /// A prominent peak on the skyline of a spot.
    struct Peak: Sendable {
        let azimuthDeg, altitudeDeg, distanceM: Double
        /// How far the peak stands out of the skyline next to it.
        let prominenceDeg: Double
    }

    /// The peaks of a skyline: the azimuths whose altitude is the highest within `windowDeg` on both
    /// sides, and that stand out of the lowest point on each side by at least `minProminenceDeg`. A peak
    /// nearer than `minDistanceM` is a hill next to the spot, not a landmark. The most prominent first.
    static func peaks(
        _ skyline: HorizonProfile, windowDeg: Double = 5, minProminenceDeg: Double = 0.6, minDistanceM: Double = 1_500,
        count: Int = 10
    ) -> [Peak] {
        let a = skyline.altitudeDeg
        let n = a.count
        let w = max(1, Int((windowDeg / skyline.azimuthStepDeg).rounded()))
        var peaks: [Peak] = []
        next: for i in 0..<n {
            let h = a[i]
            guard h.isFinite, skyline.distanceM[i] >= minDistanceM else { continue }
            var (lowLeft, lowRight) = (h, h)
            for k in 1...w {
                let left = a[((i - k) % n + n) % n]
                let right = a[(i + k) % n]
                // A plateau counts once: the first sample of equal values wins.
                if left >= h || right > h { continue next }
                if left.isFinite { lowLeft = min(lowLeft, left) }
                if right.isFinite { lowRight = min(lowRight, right) }
            }
            let prominence = h - max(lowLeft, lowRight)
            if prominence < minProminenceDeg { continue }
            peaks.append(
                Peak(
                    azimuthDeg: Double(i) * skyline.azimuthStepDeg, altitudeDeg: h, distanceM: skyline.distanceM[i],
                    prominenceDeg: prominence))
        }
        return Array(peaks.sorted { $0.prominenceDeg > $1.prominenceDeg }.prefix(count))
    }

    /// Calculates the horizon of a spot. It downloads the missing tiles first, so it can take some
    /// seconds. `onProgress` gets the number of bands that are ready.
    static func compute(_ observer: Observer, onProgress: @Sendable (Int) -> Void = { _ in }) async -> Horizon {
        let fine = await Grids.shared.around(observer, radiusM: fineRadiusM, fine: true)
        let coarse = await Grids.shared.around(observer, radiusM: bandsM.last!.max + 1_000, fine: false)
        var bands: [HorizonProfile] = []
        var groundM: Double?
        for (b, band) in bandsM.enumerated() {
            onProgress(b)
            // The near band has the ground at the spot; the other bands use the same eye.
            let options = HorizonOptions(
                azimuthStepDeg: stepDeg, maxDistanceM: band.max, useGridElevation: groundM == nil,
                observerElevationM: groundM ?? 0, minDistanceM: band.min)
            let tiles = band.max <= fineRadiusM ? fine.grids : coarse.grids
            if let profile = try? horizonProfile(observer: observer, tiles: tiles, options: options) {
                if b == 0 && profile.altitudeDeg.contains(where: \.isFinite) { groundM = profile.observerElevationM }
                bands.append(profile)
            } else {
                // No tile has data here (the sea, or offline): an empty band.
                let empty = [Double](repeating: .nan, count: Int((360 / stepDeg).rounded()))
                bands.append(
                    HorizonProfile(
                        azimuthStepDeg: stepDeg, altitudeDeg: empty, distanceM: empty, observerElevationM: groundM ?? 0))
            }
        }
        onProgress(bandsM.count)
        return Horizon(
            observer: observer, groundM: groundM ?? 0, bands: bands, skyline: combine(bands, observerElevationM: groundM ?? 0),
            complete: !fine.missing && !coarse.missing)
    }

    /// True if the subject is over the terrain at a time.
    func shows(_ subject: SubjectId, at unixUtc: Double) -> Bool {
        guard let d = try? bodyPosition(Subject.of(subject).body, unixUtc: unixUtc, observer: observer) else { return false }
        let ground = Self.altitude(skyline, d.azimuthDeg)
        return d.altitudeDeg > (ground.isFinite ? ground : 0)
    }
}

/// The ground before a landmark that is the landmark itself, for lineOfSight(): the DEM smooths a
/// summit, so its flanks just below the top can hide the top. 8 % of the distance, 300 m to 1.5 km.
func targetMarginM(_ distanceM: Double) -> Double { min(1_500, max(300, 0.08 * distanceM)) }

/// The elevation grids of the app in memory. A full grid has up to 1200 × 1200 heights (about 6 MB),
/// so it keeps only the ones that were used last.
actor Grids {
    static let shared = Grids(cache: DemCache.shared)
    private static let maxBytes = 160 * 1024 * 1024

    private let cache: DemCache?
    private var grids: [String: ElevationGrid] = [:]
    /// The names in the order of their last use.
    private var used: [String] = []
    private var sea: Set<String> = []

    init(cache: DemCache?) { self.cache = cache }

    /// The grid of a tile, full or coarse, and whether the tile was not available (offline). A tile in
    /// the sea has no grid and is not missing.
    func grid(_ tile: ElevationTile, fine: Bool) async -> (grid: ElevationGrid?, missing: Bool) {
        guard let cache else { return (nil, true) }
        let name = DemCache.name(tile)
        let key = fine ? name : "\(name).coarse"
        if let grid = grids[key] {
            touch(key)
            return (grid, false)
        }
        if sea.contains(name) { return (nil, false) }
        let result =
            fine
            ? await cache.tile(tile, level: cache.source.fullLevel, keep: [name]) : await cache.coarseTile(tile, keep: [name])
        switch result {
        case .grid(let grid):
            grids[key] = grid
            touch(key)
            trim()
            return (grid, false)
        case .sea:
            sea.insert(name)
            return (nil, false)
        case .unavailable: return (nil, true)
        }
    }

    private func touch(_ key: String) {
        used.removeAll { $0 == key }
        used.append(key)
    }

    private func trim() {
        var bytes = grids.values.reduce(0) { $0 + $1.heightsM.count * 4 }
        while bytes > Self.maxBytes, used.count > 1 {
            bytes -= (grids.removeValue(forKey: used.removeFirst())?.heightsM.count ?? 0) * 4
        }
    }

    private func grids(_ tiles: [ElevationTile], fine: Bool) async -> (grids: [ElevationGrid], missing: Bool) {
        // A few downloads at the same time; the order of the tiles stays.
        var found = [ElevationGrid?](repeating: nil, count: tiles.count)
        var missing = false
        await withTaskGroup(of: (Int, ElevationGrid?, Bool).self) { group in
            func add(_ i: Int) {
                guard i < tiles.count else { return }
                group.addTask {
                    let result = await self.grid(tiles[i], fine: fine)
                    return (i, result.grid, result.missing)
                }
            }
            for i in 0..<TerrainHorizon.parallelDownloads { add(i) }
            var next = TerrainHorizon.parallelDownloads
            for await (i, grid, lost) in group {
                found[i] = grid
                missing = missing || lost
                add(next)
                next += 1
            }
        }
        return (found.compactMap { $0 }, missing)
    }

    /// The grids of the tiles within `radiusM` of `center`.
    func around(_ center: Observer, radiusM: Double, fine: Bool) async -> (grids: [ElevationGrid], missing: Bool) {
        await grids((try? elevationTiles(observer: center, maxDistanceM: radiusM)) ?? [], fine: fine)
    }

    /// The full grids for a line of sight from `a` to `b`: the tiles within `marginM` of the line.
    func along(_ a: Observer, _ b: Observer, marginM: Double = 2_000) async -> [ElevationGrid] {
        let length = Geo.distanceM(from: a, to: b)
        let steps = max(1, Int(length / 20_000))
        let dLon = wrap180(b.longitudeDeg - a.longitudeDeg)
        var tiles: [ElevationTile] = []
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let p = Observer(
                latitudeDeg: a.latitudeDeg + t * (b.latitudeDeg - a.latitudeDeg), longitudeDeg: wrap180(a.longitudeDeg + t * dLon))
            for tile in (try? elevationTiles(observer: p, maxDistanceM: marginM + length / Double(steps))) ?? []
            where !tiles.contains(where: { DemCache.name($0) == DemCache.name(tile) }) {
                tiles.append(tile)
            }
        }
        return await grids(tiles, fine: true).grids
    }

    private func own(_ at: Observer) async -> (grid: ElevationGrid?, missing: Bool) {
        await grid(
            ElevationTile(latitudeDeg: Int(at.latitudeDeg.rounded(.down)), longitudeDeg: Int(at.longitudeDeg.rounded(.down))),
            fine: true)
    }

    /// The ground at a place from the full grid: 0 at sea, nil offline.
    func ground(_ at: Observer) async -> Double? {
        let result = await own(at)
        guard let grid = result.grid else { return result.missing ? nil : 0 }
        return Self.ground(grid, at) ?? 0
    }

    /// The height of a grid at a place, with a bilinear interpolation; nil outside or without data.
    static func ground(_ g: ElevationGrid, _ at: Observer) -> Double? {
        let r = (g.northLatitudeDeg - at.latitudeDeg) / g.latitudeStepDeg
        let c = (at.longitudeDeg - g.westLongitudeDeg) / g.longitudeStepDeg
        guard g.rows > 1, g.columns > 1 else { return nil }
        // The samples are in the centers of their cells, so the edge of a tile is half a cell outside.
        guard r > -1, c > -1, r < Double(g.rows), c < Double(g.columns) else { return nil }
        let r0 = min(max(0, Int(r)), g.rows - 2)
        let c0 = min(max(0, Int(c)), g.columns - 2)
        let tr = min(1, max(0, r - Double(r0)))
        let tc = min(1, max(0, c - Double(c0)))
        func h(_ row: Int, _ column: Int) -> Double { Double(g.heightsM[row * g.columns + column]) }
        let v =
            (1 - tr) * ((1 - tc) * h(r0, c0) + tc * h(r0, c0 + 1)) + tr * ((1 - tc) * h(r0 + 1, c0) + tc * h(r0 + 1, c0 + 1))
        return v.isFinite ? v : nil
    }

    /// The highest point of the full grid within `radiusM` of `at`, or nil offline or at sea.
    func summit(near at: Observer, radiusM: Double) async -> Observer? {
        await own(at).grid.flatMap { Self.summit($0, near: at, radiusM: radiusM) }
    }

    static func summit(_ g: ElevationGrid, near at: Observer, radiusM: Double) -> Observer? {
        let metersPerRow = g.latitudeStepDeg * 111_195
        let metersPerColumn = g.longitudeStepDeg * 111_195 * cos(at.latitudeDeg * .pi / 180)
        let r0 = Int(((g.northLatitudeDeg - at.latitudeDeg) / g.latitudeStepDeg).rounded())
        let c0 = Int(((at.longitudeDeg - g.westLongitudeDeg) / g.longitudeStepDeg).rounded())
        let dr = max(1, Int((radiusM / metersPerRow).rounded()))
        let dc = max(1, Int((radiusM / metersPerColumn).rounded()))
        var best: (height: Float, row: Int, column: Int)?
        for r in 0..<g.rows where abs(r - r0) <= dr {
            for c in 0..<g.columns where abs(c - c0) <= dc {
                let distance = hypot(Double(r - r0) * metersPerRow, Double(c - c0) * metersPerColumn)
                let h = g.heightsM[r * g.columns + c]
                if distance <= radiusM, h > best?.height ?? -.infinity { best = (h, r, c) }
            }
        }
        return best.map {
            Observer(
                latitudeDeg: g.northLatitudeDeg - Double($0.row) * g.latitudeStepDeg,
                longitudeDeg: g.westLongitudeDeg + Double($0.column) * g.longitudeStepDeg)
        }
    }
}
