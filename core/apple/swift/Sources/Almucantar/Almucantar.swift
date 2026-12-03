import Foundation
import AlmucantarC

// The functions of the public C++ API. All times are Unix time in seconds (UTC), all angles in
// degrees. An invalid argument throws AlmucantarError with kind invalidArgument.

/// Runs a C function and converts its status to a AlmucantarError.
private func check(_ status: sr_status) throws {
    switch status {
    case SR_OK: return
    case SR_INVALID_ARGUMENT: throw AlmucantarError(kind: .invalidArgument, message: String(cString: sr_last_error()))
    default: throw AlmucantarError(kind: .other, message: String(cString: sr_last_error()))
    }
}

/// Copies a C array that the C API allocated, and frees it.
private func take<C, S>(_ pointer: UnsafeMutablePointer<C>?, _ count: Int, _ convert: (C) -> S) -> [S] {
    defer { sr_free(pointer) }
    guard let pointer, count > 0 else { return [] }
    return (0..<count).map { convert(pointer[$0]) }
}

private func polylines(_ lines: inout sr_polylines) -> [[ScreenPoint]] {
    defer { sr_free_polylines(&lines) }
    var result: [[ScreenPoint]] = []
    var offset = 0
    for i in 0..<lines.line_count {
        let count = lines.counts[i]
        result.append((0..<count).map { ScreenPoint(x: lines.points[offset + $0].x, y: lines.points[offset + $0].y) })
        offset += count
    }
    return result
}

/// The version of the core library.
public func version() -> String { String(cString: sr_version()) }

/// The airless altitude of the center of the sun at the standard sunrise and sunset.
public let sunriseAltitudeDeg = sr_sunrise_altitude_deg()

public func sunPosition(_ unixUtc: Double, observer: Observer, options: SunOptions = SunOptions()) throws -> Horizontal {
    var out = sr_horizontal()
    try check(sr_sun_position(unixUtc, observer.c, options.c, &out))
    return Horizontal(out)
}

public func sunEvents(
    observer: Observer, startUtc: Double, endUtc: Double, options: EventOptions = EventOptions()
) throws -> DayEvents {
    var out = sr_day_events()
    try check(sr_sun_events(observer.c, startUtc, endUtc, options.c, &out))
    guard let kind = DayKind(rawValue: out.kind) else {
        sr_free(out.crossings)
        throw AlmucantarError(kind: .other, message: "unknown day kind \(out.kind)")
    }
    return DayEvents(
        kind: kind,
        crossings: take(out.crossings, out.crossing_count) { Crossing(unixUtc: $0.unix_utc, rising: $0.rising) },
        culminationUtc: out.culmination_utc, culminationAltitudeDeg: out.culmination_altitude_deg)
}

public func sunPath(
    observer: Observer, startUtc: Double, endUtc: Double, options: PathOptions = PathOptions()
) throws -> [PathPoint] {
    var points: UnsafeMutablePointer<sr_path_point>?
    var count = 0
    try check(sr_sun_path(observer.c, startUtc, endUtc, options.c, &points, &count))
    return take(points, count) { PathPoint(unixUtc: $0.unix_utc, position: Horizontal($0.position)) }
}

public func moonPosition(_ unixUtc: Double, observer: Observer, options: MoonOptions = MoonOptions()) throws -> Horizontal {
    var out = sr_horizontal()
    try check(sr_moon_position(unixUtc, observer.c, options.c, &out))
    return Horizontal(out)
}

public func moonIlluminatedFraction(_ unixUtc: Double) throws -> Double {
    var out = 0.0
    try check(sr_moon_illuminated_fraction(unixUtc, &out))
    return out
}

public func magneticDeclinationDeg(observer: Observer, unixUtc: Double) throws -> Double {
    var out = 0.0
    try check(sr_magnetic_declination_deg(observer.c, unixUtc, &out))
    return out
}

public func cameraFromFov(width: Double, height: Double, horizontalFovDeg: Double) throws -> Camera {
    var out = sr_camera()
    try check(sr_camera_from_fov(width, height, horizontalFovDeg, &out))
    return Camera(out)
}

public func project(_ view: View, _ direction: Horizontal) throws -> Projection {
    var out = sr_projection()
    try check(sr_project(view.c, direction.c, &out))
    return Projection(valid: out.valid, point: ScreenPoint(x: out.point.x, y: out.point.y))
}

public func unproject(_ view: View, _ point: ScreenPoint) throws -> Horizontal {
    var out = sr_horizontal()
    try check(sr_unproject(view.c, point.c, &out))
    return Horizontal(out)
}

public func projectLine(_ view: View, _ line: [Horizontal]) throws -> [[ScreenPoint]] {
    var out = sr_polylines()
    let c = line.map(\.c)
    try c.withUnsafeBufferPointer { try check(sr_project_line(view.c, $0.baseAddress, $0.count, &out)) }
    return polylines(&out)
}

public func projectPath(_ view: View, _ path: [PathPoint]) throws -> [[ScreenPoint]] {
    try projectLine(view, path.map(\.position))
}

public func horizonLine(_ view: View) throws -> [[ScreenPoint]] {
    var out = sr_polylines()
    try check(sr_horizon_line(view.c, &out))
    return polylines(&out)
}

public func findTime(
    observer: Observer, direction: Horizontal, startUtc: Double, endUtc: Double, options: SearchOptions = SearchOptions()
) throws -> TimeMatch {
    var out = sr_time_match()
    try check(sr_find_time(observer.c, direction.c, startUtc, endUtc, options.c, &out))
    return TimeMatch(unixUtc: out.unix_utc, separationDeg: out.separation_deg, sun: Horizontal(out.sun))
}

public func findDates(
    observer: Observer, direction: Horizontal, startUtc: Double, endUtc: Double, options: SearchOptions = SearchOptions()
) throws -> [TimeMatch] {
    var matches: UnsafeMutablePointer<sr_time_match>?
    var count = 0
    try check(sr_find_dates(observer.c, direction.c, startUtc, endUtc, options.c, &matches, &count))
    return take(matches, count) { TimeMatch(unixUtc: $0.unix_utc, separationDeg: $0.separation_deg, sun: Horizontal($0.sun)) }
}

public func findAzimuthTimes(
    observer: Observer, azimuthDeg: Double, startUtc: Double, endUtc: Double, options: SearchOptions = SearchOptions()
) throws -> [AzimuthCrossing] {
    var crossings: UnsafeMutablePointer<sr_azimuth_crossing>?
    var count = 0
    try check(sr_find_azimuth_times(observer.c, azimuthDeg, startUtc, endUtc, options.c, &crossings, &count))
    return take(crossings, count) { AzimuthCrossing(unixUtc: $0.unix_utc, sun: Horizontal($0.sun)) }
}

/// Projects many directions in one call, for example all stars of a catalogue. The result has the
/// order of `directions`.
public func projectPoints(_ view: View, _ directions: [Horizontal]) throws -> [Projection] {
    var out: UnsafeMutablePointer<sr_projection>?
    let c = directions.map(\.c)
    try c.withUnsafeBufferPointer { try check(sr_project_points(view.c, $0.baseAddress, $0.count, &out)) }
    return take(out, directions.count) { Projection(valid: $0.valid, point: ScreenPoint(x: $0.point.x, y: $0.point.y)) }
}

/// The variance of a heading that is not known at all, in square degrees.
public let unknownHeadingVarianceDeg2 = sr_unknown_heading_variance_deg2()

/// The default growth of the variance in headingPredict(), in square degrees per second.
public let defaultHeadingDriftDeg2PerS = sr_default_heading_drift_deg2_per_s()

public func headingPredict(
    _ estimate: HeadingEstimate, dtS: Double, driftDeg2PerS: Double = defaultHeadingDriftDeg2PerS
) throws -> HeadingEstimate {
    var out = sr_heading_estimate()
    try check(sr_heading_predict(estimate.c, dtS, driftDeg2PerS, &out))
    return HeadingEstimate(out)
}

public func headingUpdate(_ estimate: HeadingEstimate, _ measurement: HeadingMeasurement) throws -> HeadingEstimate {
    var out = sr_heading_estimate()
    try check(sr_heading_update(estimate.c, measurement.c, &out))
    return HeadingEstimate(out)
}

public func headingFromMagnetometer(
    deviceToFrame: Quaternion, fieldUt: Vector3, observer: Observer, unixUtc: Double,
    options: MagnetometerOptions = MagnetometerOptions()
) throws -> HeadingMeasurement {
    var out = sr_heading_measurement()
    try check(
        sr_heading_from_magnetometer(
            deviceToFrame.c, sr_vector3(x: fieldUt.x, y: fieldUt.y, z: fieldUt.z), observer.c, unixUtc,
            sr_magnetometer_options(sensor_sigma_deg: options.sensorSigmaDeg), &out))
    return HeadingMeasurement(out)
}

public func headingFromDirection(_ view: View, point: ScreenPoint, trueAzimuthDeg: Double, sigmaDeg: Double) throws
    -> HeadingMeasurement
{
    var out = sr_heading_measurement()
    try check(sr_heading_from_direction(view.c, point.c, trueAzimuthDeg, sigmaDeg, &out))
    return HeadingMeasurement(out)
}

/// A heading filter with an unknown offset. `biasUt` is the first guess of the hard-iron bias (0
/// for a field that the OS calibrated), and `biasSigmaUt` is its error.
public func headingFilterStart(
    biasUt: Vector3, biasSigmaUt: Double, options: HeadingFilterOptions = HeadingFilterOptions()
) throws -> HeadingFilter {
    var out = sr_heading_filter()
    try check(
        sr_heading_filter_start(sr_vector3(x: biasUt.x, y: biasUt.y, z: biasUt.z), biasSigmaUt, options.c, &out))
    return HeadingFilter(out)
}

/// Moves the filter forward by `dtS`: the variances grow, and the disturbance decays.
public func headingFilterPredict(
    _ filter: HeadingFilter, dtS: Double, options: HeadingFilterOptions = HeadingFilterOptions()
) throws -> HeadingFilter {
    try checkCovariance(filter)
    var input = filter.c
    var out = sr_heading_filter()
    try check(sr_heading_filter_predict(&input, dtS, options.c, &out))
    return HeadingFilter(out)
}

/// Combines the filter with a measurement of the offset, for example a sun tap.
public func headingFilterUpdate(_ filter: HeadingFilter, _ measurement: HeadingMeasurement) throws -> HeadingFilter {
    try checkCovariance(filter)
    var input = filter.c
    var out = sr_heading_filter()
    try check(sr_heading_filter_update(&input, measurement.c, &out))
    return HeadingFilter(out)
}

/// Combines the filter with one magnetometer sample (`fieldUt` in the device frame, in µT, with or
/// without the hard-iron bias). Give the filter about one sample per second.
public func headingFilterUpdateMagnetometer(
    _ filter: HeadingFilter, deviceToFrame: Quaternion, fieldUt: Vector3, observer: Observer, unixUtc: Double,
    options: HeadingFilterOptions = HeadingFilterOptions()
) throws -> HeadingFilter {
    try checkCovariance(filter)
    var input = filter.c
    var out = sr_heading_filter()
    try check(
        sr_heading_filter_update_magnetometer(
            &input, deviceToFrame.c, sr_vector3(x: fieldUt.x, y: fieldUt.y, z: fieldUt.z), observer.c, unixUtc,
            options.c, &out))
    return HeadingFilter(out)
}

private func checkCovariance(_ filter: HeadingFilter) throws {
    if filter.covariance.count != headingFilterSize * headingFilterSize {
        throw AlmucantarError(kind: .invalidArgument, message: "covariance has the wrong length")
    }
}

// MARK: - The terrain horizon

/// Returns the number of bytes from the start of a GeoTIFF file that `readElevationGeotiff` needs
/// for `level`, from the first part of the file in `header` (for an HTTP Range request). For a
/// Copernicus GLO-90 tile, 16 KB of header are enough, and level 2 needs about 300 KB. Returns 0
/// if `header` is too short to tell.
public func elevationGeotiffPrefixSize(_ header: Data, level: Int) throws -> Int {
    guard let level = Int32(exactly: level) else {
        throw AlmucantarError(kind: .invalidArgument, message: "level is not a valid value")
    }
    var out: UInt32 = 0
    try header.withUnsafeBytes { bytes in
        try check(
            sr_elevation_geotiff_prefix_size(
                bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, level, &out))
    }
    return Int(out)
}

/// Reads one image of a GeoTIFF of heights, for example a tile of Copernicus GLO-90. `level` 0 is
/// the full image, and 1, 2, ... are the overviews (each has half the size of the one before).
/// The grid keeps the heights of the C API, so the only copy is the one out of C++.
public func readElevationGeotiff(_ data: Data, level: Int = 0) throws -> ElevationGrid {
    guard let level = Int32(exactly: level) else {
        throw AlmucantarError(kind: .invalidArgument, message: "level is not a valid value")
    }
    var out = sr_elevation_grid()
    try data.withUnsafeBytes { bytes in
        try check(
            sr_read_elevation_geotiff(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, level, &out))
    }
    let heights = ElevationHeights(
        takingCBuffer: out.heights_m, count: Int(max(out.rows, 0)) * Int(max(out.columns, 0)))
    return ElevationGrid(
        northLatitudeDeg: out.north_latitude_deg, westLongitudeDeg: out.west_longitude_deg,
        latitudeStepDeg: out.latitude_step_deg, longitudeStepDeg: out.longitude_step_deg, rows: Int(out.rows),
        columns: Int(out.columns), heightsM: heights)
}

/// Returns the tiles of 1° by 1° that a horizon profile with `maxDistanceM` needs, the nearest first.
public func elevationTiles(observer: Observer, maxDistanceM: Double) throws -> [ElevationTile] {
    var tiles: UnsafeMutablePointer<sr_elevation_tile>?
    var count = 0
    try check(sr_elevation_tiles(observer.c, maxDistanceM, &tiles, &count))
    return take(tiles, count) {
        ElevationTile(latitudeDeg: Int($0.latitude_deg), longitudeDeg: Int($0.longitude_deg), distanceM: $0.distance_m)
    }
}

/// Gives the C view of the grids to `body`. The C API only reads the heights.
private func withCGrids(
    _ tiles: [ElevationGrid], _ body: (UnsafeBufferPointer<sr_elevation_grid>) throws -> Void
) throws {
    var grids: [sr_elevation_grid] = []
    grids.reserveCapacity(tiles.count)
    for tile in tiles {
        guard let rows = Int32(exactly: tile.rows), let columns = Int32(exactly: tile.columns) else {
            throw AlmucantarError(kind: .invalidArgument, message: "rows or columns is not a valid value")
        }
        if tile.rows > 0, tile.columns > 0, tile.heightsM.count != tile.rows * tile.columns {
            throw AlmucantarError(kind: .invalidArgument, message: "heights_m does not have rows * columns values")
        }
        grids.append(
            sr_elevation_grid(
                north_latitude_deg: tile.northLatitudeDeg, west_longitude_deg: tile.westLongitudeDeg,
                latitude_step_deg: tile.latitudeStepDeg, longitude_step_deg: tile.longitudeStepDeg, rows: rows,
                columns: columns, heights_m: tile.heightsM.pointer))
    }
    try withExtendedLifetime(tiles) { try grids.withUnsafeBufferPointer(body) }
}

/// Calculates the terrain horizon of `observer` from the grids in `tiles`. The C API only reads
/// the heights; C++ copies them one time per call.
public func horizonProfile(
    observer: Observer, tiles: [ElevationGrid], options: HorizonOptions = HorizonOptions()
) throws -> HorizonProfile {
    var out = sr_horizon_profile()
    try withCGrids(tiles) {
        try check(sr_calculate_horizon_profile(observer.c, $0.baseAddress, $0.count, options.c, &out))
    }
    defer { sr_free_horizon_profile(&out) }
    let count = out.count
    return HorizonProfile(
        azimuthStepDeg: out.azimuth_step_deg,
        altitudeDeg: out.altitude_deg.map { Array(UnsafeBufferPointer(start: $0, count: count)) } ?? [],
        distanceM: out.distance_m.map { Array(UnsafeBufferPointer(start: $0, count: count)) } ?? [],
        observerElevationM: out.observer_elevation_m)
}

/// Gives the C view of a profile to `body`. The C API only reads the arrays.
private func withCProfile<R>(_ profile: HorizonProfile, _ body: (UnsafePointer<sr_horizon_profile>) throws -> R) throws -> R {
    if profile.altitudeDeg.count != profile.distanceM.count {
        throw AlmucantarError(kind: .invalidArgument, message: "altitude_deg and distance_m have different lengths")
    }
    return try profile.altitudeDeg.withUnsafeBufferPointer { altitude in
        try profile.distanceM.withUnsafeBufferPointer { distance in
            var c = sr_horizon_profile(
                azimuth_step_deg: profile.azimuthStepDeg, altitude_deg: UnsafeMutablePointer(mutating: altitude.baseAddress),
                distance_m: UnsafeMutablePointer(mutating: distance.baseAddress), count: altitude.count,
                observer_elevation_m: profile.observerElevationM)
            return try body(&c)
        }
    }
}

/// Returns the altitude of the terrain horizon at `azimuthDeg`, with a linear interpolation. NaN if
/// a neighbor has no data. Each call converts the profile, so call it once per point, not per frame.
public func terrainAltitudeDeg(_ profile: HorizonProfile, azimuthDeg: Double) throws -> Double {
    var out = 0.0
    try withCProfile(profile) { try check(sr_terrain_altitude_deg($0, azimuthDeg, &out)) }
    return out
}

/// Finds the times between `startUtc` and `endUtc` when the body of `options`
/// crosses the terrain horizon: the visible rise and set, and the times when a peak hides the body.
public func terrainEvents(
    observer: Observer, profile: HorizonProfile, startUtc: Double, endUtc: Double,
    options: TerrainEventOptions = TerrainEventOptions()
) throws -> TerrainEvents {
    var out = sr_terrain_events()
    try withCProfile(profile) { try check(sr_find_terrain_events(observer.c, $0, startUtc, endUtc, options.c, &out)) }
    guard let kind = DayKind(rawValue: out.kind) else {
        sr_free(out.crossings)
        throw AlmucantarError(kind: .other, message: "unknown day kind \(out.kind)")
    }
    return TerrainEvents(
        kind: kind,
        crossings: take(out.crossings, out.crossing_count) { Crossing(unixUtc: $0.unix_utc, rising: $0.rising) })
}

// MARK: - The planets, the Milky Way, and the stars

/// Returns the apparent topocentric position of the center of `planet`.
public func planetPosition(
    _ planet: Planet, unixUtc: Double, observer: Observer, options: SkyOptions = SkyOptions()
) throws -> Horizontal {
    var out = sr_horizontal()
    try check(sr_planet_position(planet.rawValue, unixUtc, observer.c, options.c, &out))
    return Horizontal(out)
}

/// Returns the visual magnitude of `planet`, seen from the center of the Earth. Smaller is brighter.
public func planetMagnitude(_ planet: Planet, unixUtc: Double) throws -> Double {
    var out = 0.0
    try check(sr_planet_magnitude(planet.rawValue, unixUtc, &out))
    return out
}

/// Returns the position of a direction of the galactic system, for example the galactic center.
public func galacticPosition(
    longitudeDeg: Double, latitudeDeg: Double, unixUtc: Double, observer: Observer, options: SkyOptions = SkyOptions()
) throws -> Horizontal {
    var out = sr_horizontal()
    try check(sr_galactic_position(longitudeDeg, latitudeDeg, unixUtc, observer.c, options.c, &out))
    return Horizontal(out)
}

/// Returns the center line of the Milky Way: the point i is at the galactic longitude i * `stepDeg`.
public func galacticPlane(
    unixUtc: Double, observer: Observer, stepDeg: Double = 1, options: SkyOptions = SkyOptions()
) throws -> [Horizontal] {
    var out: UnsafeMutablePointer<sr_horizontal>?
    var count = 0
    try check(sr_galactic_plane(unixUtc, observer.c, stepDeg, options.c, &out, &count))
    return take(out, count) { Horizontal($0) }
}

/// Returns the apparent positions of all stars of `catalog`, in its order. One call per second for
/// all stars is enough; a frame projects the result with projectPoints().
public func starPositions(
    _ catalog: StarCatalog, unixUtc: Double, observer: Observer, options: SkyOptions = SkyOptions()
) throws -> [Horizontal] {
    // The C API reads count values of each column, so the lengths must match before the call.
    let count = catalog.raDeg.count
    if catalog.decDeg.count != count {
        throw AlmucantarError(kind: .invalidArgument, message: "dec_deg does not have the length of ra_deg")
    }
    let moves = !catalog.pmRaArcsecPerYear.isEmpty || !catalog.pmDecArcsecPerYear.isEmpty
    if moves && catalog.pmRaArcsecPerYear.count != count {
        throw AlmucantarError(kind: .invalidArgument, message: "pm_ra_arcsec_per_year does not have the length of ra_deg")
    }
    if moves && catalog.pmDecArcsecPerYear.count != count {
        throw AlmucantarError(kind: .invalidArgument, message: "pm_dec_arcsec_per_year does not have the length of ra_deg")
    }
    var out: UnsafeMutablePointer<sr_horizontal>?
    var outCount = 0
    try catalog.raDeg.withUnsafeBufferPointer { ra in
        try catalog.decDeg.withUnsafeBufferPointer { dec in
            try catalog.pmRaArcsecPerYear.withUnsafeBufferPointer { pmRa in
                try catalog.pmDecArcsecPerYear.withUnsafeBufferPointer { pmDec in
                    var c = sr_star_catalog(
                        ra_deg: ra.baseAddress, dec_deg: dec.baseAddress,
                        pm_ra_arcsec_per_year: moves ? pmRa.baseAddress : nil,
                        pm_dec_arcsec_per_year: moves ? pmDec.baseAddress : nil, count: count)
                    try check(sr_star_positions(&c, unixUtc, observer.c, options.c, &out, &outCount))
                }
            }
        }
    }
    return take(out, outCount) { Horizontal($0) }
}

// MARK: - The photo planner

/// Returns the apparent topocentric position of `body`.
public func bodyPosition(
    _ body: Body, unixUtc: Double, observer: Observer, options: BodyOptions = BodyOptions()
) throws -> Horizontal {
    var out = sr_horizontal()
    try check(sr_body_position(body.rawValue, unixUtc, observer.c, options.c, &out))
    return Horizontal(out)
}

/// Returns the direction in which `from` sees `to`, with the curvature of the Earth and the
/// terrestrial refraction, and the distance on the ground.
public func sight(from: Site, to: Site, options: SightOptions = SightOptions()) throws -> Sight {
    var out = sr_sight()
    try check(sr_calculate_sight(from.c, to.c, options.c, &out))
    return Sight(direction: Horizontal(out.direction), distanceM: out.distance_m)
}

/// "I stand here": finds the times when `body` is nearest to `direction`, for example the
/// direction of a landmark from sight(), in time order.
public func findAlignments(
    _ body: Body, observer: Observer, direction: Horizontal, startUtc: Double, endUtc: Double,
    options: AlignmentOptions = AlignmentOptions()
) throws -> [Alignment] {
    var out: UnsafeMutablePointer<sr_alignment>?
    var count = 0
    try check(sr_find_alignments(body.rawValue, observer.c, direction.c, startUtc, endUtc, options.c, &out, &count))
    return take(out, count) {
        Alignment(unixUtc: $0.unix_utc, separationDeg: $0.separation_deg, body: Horizontal($0.body))
    }
}

/// "Where must I stand?": the places from which `body` is behind `target` at `unixUtc`. Without
/// `tiles`, the line has no spots.
public func alignmentLine(
    _ body: Body, target: Site, unixUtc: Double, tiles: [ElevationGrid] = [],
    options: AlignmentLineOptions = AlignmentLineOptions()
) throws -> AlignmentLine {
    var out = sr_alignment_line()
    try withCGrids(tiles) {
        try check(
            sr_calculate_alignment_line(body.rawValue, target.c, unixUtc, $0.baseAddress, $0.count, options.c, &out))
    }
    defer { sr_free_alignment_line(&out) }
    return AlignmentLine(
        points: UnsafeBufferPointer(start: out.points, count: out.point_count).map { LinePoint($0) },
        spots: UnsafeBufferPointer(start: out.spots, count: out.spot_count).map { LinePoint($0) })
}

/// Checks whether the eye at `from` sees `to` over the terrain of `tiles`.
public func lineOfSight(
    from: Site, to: Site, tiles: [ElevationGrid], options: SightOptions = SightOptions()
) throws -> LineOfSight {
    var out = sr_line_of_sight()
    try withCGrids(tiles) {
        try check(sr_check_line_of_sight(from.c, to.c, $0.baseAddress, $0.count, options.c, &out))
    }
    return LineOfSight(
        visible: out.visible, clearanceDeg: out.clearance_deg, blockingDistanceM: out.blocking_distance_m,
        blocking: Observer(out.blocking))
}

/// Finds the windows when the sky is dark for `options`, in time order. The altitudes of the moon
/// and the galactic center are over the terrain of `profile`; nil is the horizon of 0°.
public func darkWindows(
    observer: Observer, startUtc: Double, endUtc: Double, options: DarkOptions = DarkOptions(),
    profile: HorizonProfile? = nil
) throws -> [TimeWindow] {
    var out: UnsafeMutablePointer<sr_time_window>?
    var count = 0
    if let profile {
        try withCProfile(profile) {
            try check(sr_dark_windows(observer.c, startUtc, endUtc, options.c, $0, &out, &count))
        }
    } else {
        try check(sr_dark_windows(observer.c, startUtc, endUtc, options.c, nil, &out, &count))
    }
    return take(out, count) { TimeWindow(startUtc: $0.start_utc, endUtc: $0.end_utc) }
}

// MARK: - The eclipses

/// Returns the lunar eclipses with the peak in the interval (at most 100 years), in time order.
public func lunarEclipses(startUtc: Double, endUtc: Double) throws -> [LunarEclipse] {
    var out: UnsafeMutablePointer<sr_lunar_eclipse>?
    var count = 0
    try check(sr_lunar_eclipses(startUtc, endUtc, &out, &count))
    return take(out, count) {
        LunarEclipse(
            kind: EclipseKind(rawValue: $0.kind)!, peakUtc: $0.peak_utc, obscuration: $0.obscuration,
            penumbralBeginUtc: $0.penumbral_begin_utc, partialBeginUtc: $0.partial_begin_utc,
            totalBeginUtc: $0.total_begin_utc, totalEndUtc: $0.total_end_utc, partialEndUtc: $0.partial_end_utc,
            penumbralEndUtc: $0.penumbral_end_utc)
    }
}

/// Returns the solar eclipses with the peak in the interval (at most 100 years), in time order.
public func solarEclipses(startUtc: Double, endUtc: Double) throws -> [SolarEclipse] {
    var out: UnsafeMutablePointer<sr_solar_eclipse>?
    var count = 0
    try check(sr_solar_eclipses(startUtc, endUtc, &out, &count))
    return take(out, count) {
        SolarEclipse(
            kind: EclipseKind(rawValue: $0.kind)!, peakUtc: $0.peak_utc, peakPlace: Observer($0.peak_place),
            obscuration: $0.obscuration)
    }
}

/// Returns the solar eclipses that `observer` can see if the sun is up, in time order. Check
/// `peakSunAltitudeDeg`, because the list also has the eclipses at night.
public func localSolarEclipses(observer: Observer, startUtc: Double, endUtc: Double) throws -> [LocalSolarEclipse] {
    var out: UnsafeMutablePointer<sr_local_solar_eclipse>?
    var count = 0
    try check(sr_local_solar_eclipses(observer.c, startUtc, endUtc, &out, &count))
    return take(out, count) {
        LocalSolarEclipse(
            kind: EclipseKind(rawValue: $0.kind)!, obscuration: $0.obscuration, partialBeginUtc: $0.partial_begin_utc,
            totalBeginUtc: $0.total_begin_utc, peakUtc: $0.peak_utc, totalEndUtc: $0.total_end_utc,
            partialEndUtc: $0.partial_end_utc, peakSunAltitudeDeg: $0.peak_sun_altitude_deg)
    }
}

/// Returns the central line of the solar eclipse with the peak at `peakUtc`, every `stepS` seconds.
/// A partial eclipse has an empty line.
public func eclipseCentralLine(peakUtc: Double, stepS: Double = 60) throws -> [ShadowPoint] {
    var out: UnsafeMutablePointer<sr_shadow_point>?
    var count = 0
    try check(sr_eclipse_central_line(peakUtc, stepS, &out, &count))
    return take(out, count) {
        ShadowPoint(unixUtc: $0.unix_utc, place: Observer($0.place), umbraRadiusKm: $0.umbra_radius_km)
    }
}
