import Almucantar
import SwiftUI

/// The answer for the whole year at one mark: when the sun is above it. It is the season of a balcony, a bed
/// of tomatoes, or a solar panel.
struct YearAtMark: Sendable {
    /// The altitude of the sun in the direction of the mark, for days at equal steps from 1 January, or nil
    /// if the sun does not cross the direction on that day.
    let altitudes: [Double?]
    let mark: Horizontal
    /// The times in the next 12 months when the sun is exactly at the mark.
    let dates: [Double]
    let timeZone: TimeZone

    static let stepDays = 3
    private static let compass = [
        "north", "north-northeast", "northeast", "east-northeast", "east", "east-southeast", "southeast", "south-southeast", "south",
        "south-southwest", "southwest", "west-southwest", "west", "west-northwest", "northwest", "north-northwest",
    ]

    static func compute(observer: Observer, mark: Horizontal, now: Double, timeZone: TimeZone) -> YearAtMark {
        let calendar = PlaceTime.calendar(timeZone)
        let year = calendar.component(.year, from: Date(timeIntervalSince1970: now))
        let first = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        let altitudes = stride(from: 0, through: 365, by: stepDays).map { day -> Double? in
            let (start, end) = PlaceTime.day(of: calendar.date(byAdding: .day, value: day, to: first)!, calendar: calendar)
            return (try? findAzimuthTimes(observer: observer, azimuthDeg: mark.azimuthDeg, startUtc: start, endUtc: end))?
                .map(\.sun.altitudeDeg).max()
        }
        // The dates are the ones of this mark, so the search is here and not in the screen.
        let today = calendar.startOfDay(for: Date(timeIntervalSince1970: now)).timeIntervalSince1970
        let dates =
            mark.altitudeDeg < 0
            ? [] : (try? findDates(observer: observer, direction: mark, startUtc: today, endUtc: today + 365 * 86400)) ?? []
        return YearAtMark(altitudes: altitudes, mark: mark, dates: dates.map(\.unixUtc).sorted(), timeZone: timeZone)
    }

    /// "Looking west-southwest, 20° up".
    var direction: String {
        "Looking \(Self.compass[Int((mark.azimuthDeg / 22.5).rounded()) % 16]), "
            + String(format: mark.altitudeDeg < 0 ? "%.0f° down" : "%.0f° up", abs(mark.altitudeDeg))
    }

    private var calendar: Calendar { PlaceTime.calendar(timeZone) }

    /// The place of a time in its year, from 0 to 1.
    func part(_ unixUtc: Double) -> Double {
        Double(calendar.ordinality(of: .day, in: .year, for: Date(timeIntervalSince1970: unixUtc)) ?? 1) / 365
    }

    private func day(_ unixUtc: Double) -> String {
        Date(timeIntervalSince1970: unixUtc).formatted(Date.FormatStyle(timeZone: timeZone).day().month(.wide))
    }

    /// The season in words.
    var answer: String {
        let known = altitudes.compactMap { $0 }
        let above = known.filter { $0 > mark.altitudeDeg }.count
        let ordered = dates.sorted { part($0) < part($1) }
        guard ordered.count >= 2, let a = ordered.first, let b = ordered.last, part(b) - part(a) > 0.01 else {
            if known.isEmpty { return "The sun never comes to this direction." }
            if above == 0 { return "The sun never gets this high in this direction." }
            return above == altitudes.count ? "The sun is above your mark on every day of the year." : "The sun is above your mark on some days."
        }
        // The middle between the two dates says if the season is between them or around the new year.
        let middle = altitudes[min(altitudes.count - 1, Int((part(a) + part(b)) / 2 * 365) / Self.stepDays)]
        let inside = (middle ?? -90) > mark.altitudeDeg
        return "The sun is above your mark from \(day(inside ? a : b)) to \(day(inside ? b : a))."
    }

    /// The button of a date, with the time when the sun is exactly at the mark.
    func buttonTitle(_ date: Double) -> String { "Show \(day(date)), \(PlaceTime.time(date, timeZone))" }
}

/// The sheet behind the bubble: the year as a hill with the height of the mark.
struct YearSheet: SwiftUI.View {
    let observer: Observer
    let mark: Horizontal
    let now: Double
    let timeZone: TimeZone
    let onShow: (Double) -> Void
    @State private var year: YearAtMark?
    @Environment(\.dismiss) private var dismiss

    var body: some SwiftUI.View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("The sun at your mark").font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                if let year {
                    Text(year.direction).foregroundStyle(.secondary)
                    Canvas { context, size in draw(&context, size, year) }
                        .frame(height: 220)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .accessibilityHidden(true)
                    Text(year.answer)
                    if !year.dates.isEmpty {
                        Text("Exactly at your mark").font(.headline).padding(.top, 4)
                    }
                    ForEach(year.dates, id: \.self) { date in
                        Button(year.buttonTitle(date)) {
                            onShow(date)
                            dismiss()
                        }
                        .buttonStyle(WideButtonStyle(fill: date == year.dates.first ? SkyColors.yellow : nil))
                        .accessibilityHint("Shows the sky at this time")
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 220)
                }
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .background(SkyColors.glass)
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            let (observer, mark, now, timeZone) = (observer, mark, now, timeZone)
            year = await Task.detached {
                YearAtMark.compute(observer: observer, mark: mark, now: now, timeZone: timeZone)
            }.value
        }
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, _ year: YearAtMark) {
        let base = size.height - 24
        let top = max(year.mark.altitudeDeg, year.altitudes.compactMap { $0 }.max() ?? 0, 10) * 1.12
        let y = { (altitude: Double) in base - max(0, altitude) / top * (base - 8) }
        let x = { (part: Double) in part * size.width }
        let points = year.altitudes.enumerated().map { i, a in
            CGPoint(x: x(Double(i) / Double(year.altitudes.count - 1)), y: y(a ?? 0))
        }
        var hill = Path()
        hill.addLines([CGPoint(x: 0, y: base)] + points + [CGPoint(x: size.width, y: base)])
        hill.closeSubpath()
        context.fill(hill, with: .color(SkyColors.yellow.opacity(0.28)))
        let line = y(year.mark.altitudeDeg)
        var above = context
        above.clip(to: Path(CGRect(x: 0, y: 0, width: size.width, height: line)))
        above.fill(hill, with: .color(SkyColors.yellow))
        var mark = Path()
        mark.addLines([CGPoint(x: 0, y: line), CGPoint(x: size.width, y: line)])
        context.stroke(mark, with: .color(.white), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [0.1, 6]))
        for date in year.dates {
            let at = CGPoint(x: x(year.part(date)), y: line)
            context.fill(Path(ellipseIn: CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12)), with: .color(.white))
        }
        for (i, month) in ["Jan", "Apr", "Jul", "Oct"].enumerated() {
            context.draw(
                Text(month).font(.caption).foregroundStyle(.white.opacity(0.75)), at: CGPoint(x: x(Double(i) / 4), y: base + 14),
                anchor: .leading)
        }
    }
}
