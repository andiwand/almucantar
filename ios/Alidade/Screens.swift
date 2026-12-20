import Almucantar
import SwiftUI

// The parts of the pages of alidade: the page, the small pictures of the subjects, and the photos of a list.

/// A page that scrolls.
struct Page<Content: SwiftUI.View>: SwiftUI.View {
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
                disc(0, 0, 10, Shade.cream)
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
                    id == .mars ? Color(red: 1, green: 0.667, blue: 0.471) : Shade.cream
                disc(0, 0, 12, color.opacity(0.18))
                disc(0, 0, 6, color)
            }
        }
        .frame(width: side, height: side)
        .background(Shade.night, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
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

/// The small photo of a shot, once the horizon is there. Before, it is dark.
struct ShotPhoto: SwiftUI.View {
    @Environment(Model.self) private var model
    let shot: Shot
    let horizon: Horizon?
    @State private var frame: PhotoFrame?

    private struct Key: Equatable {
        let shot: Shot
        let horizon, sky: Bool
    }

    var body: some SwiftUI.View {
        PhotoCanvas(frame: frame)
            // A list has many photos, so their frames are calculated in the background.
            .task(id: Key(shot: shot, horizon: horizon != nil, sky: model.sky != nil)) {
                guard let horizon else { return }
                let (shot, sky, zone) = (shot, model.sky, model.timeZone(at: shot.spot))
                let made = await inBackground {
                    try shot.frame(
                        horizon, at: shot.unixUtc, focalMm: shot.target != nil ? 200 : 35, thumb: true, timeZone: zone, sky: sky)
                }
                if !Task.isCancelled { frame = made }
            }
            .accessibilityHidden(true)
    }
}
