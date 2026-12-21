import Almucantar
import SwiftUI

// The frame that the sky views share: the place (top left), the compass and the settings (top right), and the
// dock at the bottom with the time as a strip. The rules are in `design/2026-12-20-implementation.md`. Nothing of
// it changes its size or its place alone: a part that can be away keeps its space.

/// The colors of the frame.
enum SkyColors {
    static let glass = Color(red: 0x11 / 255, green: 0x1a / 255, blue: 0x2b / 255)
    /// A row of a list on the color of the glass.
    static let row = Color(red: 0x1f / 255, green: 0x2a / 255, blue: 0x3f / 255)
    static let yellow = Color(red: 1, green: 0xc8 / 255, blue: 0x3d / 255)
    static let onYellow = Color(red: 0x2b / 255, green: 0x1d / 255, blue: 0)
}

extension EnvironmentValues {
    /// The color of the glass, for an app with its own one (alidade).
    @Entry var glassColor = SkyColors.glass
}

private struct SkyGlass: ViewModifier {
    let cornerRadius: CGFloat
    let opacity: Double
    @Environment(\.glassColor) private var color

    func body(content: Content) -> some SwiftUI.View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content.foregroundStyle(.white)
            .background {
                shape.fill(color.opacity(opacity))
                    .overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 1))
            }
            .environment(\.colorScheme, .dark)
    }
}

extension SwiftUI.View {
    /// The dark glass of the frame, over the sky or the camera image.
    func skyGlass(cornerRadius: CGFloat = 22, opacity: Double = 0.85) -> some SwiftUI.View {
        modifier(SkyGlass(cornerRadius: cornerRadius, opacity: opacity))
    }
}

/// Decides whose a drag is, at its start: a sideways one changes a strip or a dial, a vertical one belongs to the
/// dock or to the page.
struct DragAxis: Equatable {
    private var start: CGPoint?
    private var sideways = false

    mutating func isSideways(start: CGPoint, translation: CGSize) -> Bool {
        if self.start != start {
            self.start = start
            sideways = abs(translation.width) > abs(translation.height)
        }
        return sideways
    }
}

extension EnvironmentValues {
    /// Opens (true) or closes the dock around a control, for a vertical pull that starts on the control.
    @Entry var pullDock: @MainActor (Bool) -> Void = { _ in }
}

/// A control that changes with a sideways drag, or with a tap when the finger goes up.
private struct SidewaysDrag: ViewModifier {
    /// The finger: where it is, and how far it moved. It is nil at the end of a drag.
    let onDrag: (DragGesture.Value?) -> Void
    let onTap: (CGPoint) -> Void
    /// True while a sideways drag goes on, also when the system ends it.
    let onActive: (Bool) -> Void
    @Environment(\.pullDock) private var pullDock
    @State private var axis = DragAxis()
    /// The axis of the running drag. The system resets it when the drag ends or is cancelled.
    @GestureState private var sideways: Bool?

    func body(content: Content) -> some SwiftUI.View {
        content
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { onTap($0) }
            // Simultaneous, so a page still scrolls with a vertical pull.
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .updating($sideways) { drag, state, _ in
                        if state == nil { state = abs(drag.translation.width) > abs(drag.translation.height) }
                    }
                    .onChanged { drag in
                        if axis.isSideways(start: drag.startLocation, translation: drag.translation) { onDrag(drag) }
                    }
                    .onEnded { drag in
                        if axis.isSideways(start: drag.startLocation, translation: drag.translation) {
                            onDrag(nil)
                        } else {
                            pullDock(drag.translation.height < 0)
                        }
                    }
            )
            .onChange(of: sideways == true) { onActive(sideways == true) }
    }
}

extension SwiftUI.View {
    func sidewaysDrag(
        _ onDrag: @escaping (DragGesture.Value?) -> Void, onTap: @escaping (CGPoint) -> Void, onActive: @escaping (Bool) -> Void = { _ in }
    ) -> some SwiftUI.View {
        modifier(SidewaysDrag(onDrag: onDrag, onTap: onTap, onActive: onActive))
    }

    /// The color of a sheet with a list: the one of the app, not the grey of the system.
    func skyList() -> some SwiftUI.View {
        scrollContentBackground(.hidden).background(SkyColors.glass.ignoresSafeArea())
            .toolbarBackground(SkyColors.glass, for: .navigationBar)
    }

    /// The color of the rows of such a list.
    func skyRows() -> some SwiftUI.View { listRowBackground(SkyColors.row) }
}

/// A round button with a symbol. It is at least 44 points wide.
struct RoundButton: SwiftUI.View {
    let symbol: String
    let label: String
    var selected = false
    var selectedColor = Color.white
    let action: () -> Void

    var body: some SwiftUI.View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(selected ? SkyColors.glass : .white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(selected ? selectedColor : .white.opacity(0.14)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

enum SkyFrame {
    /// The width of the dock in landscape, at the left side: it leaves the ring in the middle free. `width` is the one of
    /// the screen without the safe areas.
    static func dockWidth(_ width: Double) -> Double { min(360, width / 2 - 44) }
}

/// A text in a slot of a fixed height: the text can change, be empty, or be too long, and nothing moves. A larger
/// text size gives a higher slot.
struct SlotText: SwiftUI.View {
    let text: String
    var font = Font.subheadline
    var lines = 1
    /// How small the text can get before it ends with an ellipsis.
    var minScale = 1.0

    var body: some SwiftUI.View {
        Text(" ").font(font).lineLimit(lines, reservesSpace: true).hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                Text(text).font(font).monospacedDigit().lineLimit(lines).minimumScaleFactor(minScale).multilineTextAlignment(.leading)
            }
    }
}

/// The way back to the time now. It keeps its space while the app shows the time now.
struct NowButton: SwiftUI.View {
    let shown: Bool
    let fill: Color
    let ink: Color
    let action: () -> Void

    var body: some SwiftUI.View {
        Button("Now", action: action)
            .font(.subheadline.weight(.bold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
            .buttonStyle(.plain)
            .opacity(shown ? 1 : 0)
            .disabled(!shown)
            .accessibilityHidden(!shown)
    }
}

/// The settings, at the top right border.
struct SettingsButton: SwiftUI.View {
    let action: () -> Void

    var body: some SwiftUI.View {
        Button(action: action) {
            Image(systemName: "gearshape").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).skyGlass()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settings")
    }
}

/// The wide button of a panel: filled with a color, or quiet.
struct WideButtonStyle: ButtonStyle {
    var fill: Color? = SkyColors.yellow
    var ink = SkyColors.onYellow

    func makeBody(configuration: Configuration) -> some SwiftUI.View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(fill == nil ? .white : ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Capsule().fill(fill ?? .white.opacity(0.14)))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// The place, top left. It opens the place sheet.
struct PlaceChip: SwiftUI.View {
    let name: String
    let action: () -> Void

    var body: some SwiftUI.View {
        Button(action: action) {
            Label(name, systemImage: "mappin.and.ellipse")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .skyGlass()
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityLabel("Place: \(name)")
        .accessibilityHint("Opens the place")
    }
}

/// The compass, at the left of the settings. It is quiet when the user can trust the sky. If not, it is yellow, its ring is
/// broken, its needle leans, and it says "Line up" with the error.
struct CompassButton: SwiftUI.View {
    let rough: Bool
    /// The error, for example "±47 min".
    let error: String
    let action: () -> Void

    var body: some SwiftUI.View {
        Button(action: action) {
            if rough {
                HStack(spacing: 8) {
                    CompassSymbol(rough: true, color: SkyColors.onYellow)
                    Text("Line up · \(error)").font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(SkyColors.onYellow)
                .padding(.leading, 10)
                .padding(.trailing, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(SkyColors.yellow))
            } else {
                CompassSymbol(rough: false, color: .white).frame(width: 44, height: 44).skyGlass()
            }
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityLabel(rough ? "Line up the compass" : "Compass")
        .accessibilityValue(rough ? "It is rough, \(error)" : "It is good, \(error)")
        .accessibilityHint("Lines up the sky with a thing that you see")
        .accessibilityIdentifier("compass")
    }
}

/// The compass as a small drawing: a closed ring with an upright needle, or a broken ring with a needle
/// that leans.
struct CompassSymbol: SwiftUI.View {
    let rough: Bool
    let color: Color

    var body: some SwiftUI.View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            context.stroke(
                Path(ellipseIn: CGRect(x: c.x - 11, y: c.y - 11, width: 22, height: 22)), with: .color(color),
                style: StrokeStyle(lineWidth: 1.9, dash: rough ? [4.6, 4] : []))
            context.translateBy(x: c.x, y: c.y)
            context.rotate(by: .degrees(rough ? 38 : 0))
            for (tip, opacity) in [(-8.5, 1.0), (8.5, 0.45)] {
                var half = Path()
                half.addLines([CGPoint(x: 0, y: tip), CGPoint(x: 3.6, y: 0), CGPoint(x: -3.6, y: 0)])
                half.closeSubpath()
                context.fill(half, with: .color(color.opacity(opacity)))
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }
}

/// The handle on the top edge of the dock. A tap, or a pull up or down, changes `open`.
struct DockHandle: SwiftUI.View {
    @Binding var open: Bool
    let label: String

    var body: some SwiftUI.View {
        Capsule().fill(.white.opacity(0.35)).frame(width: 36, height: 4)
            .frame(maxWidth: .infinity)
            .frame(height: 22)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { open.toggle() } }
            .highPriorityGesture(
                DragGesture(minimumDistance: 8).onEnded { value in
                    withAnimation(.snappy) { open = value.translation.height < 0 }
                }
            )
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(open ? "Open" : "Closed")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open.toggle() }
    }
}

/// A part of time as a strip: the user drags it to choose a time. The shape shows the height of a thing,
/// the length of the days, or the light of the sky. It is an adjustable control for VoiceOver and takes the
/// arrow keys, with Shift for the large step.
struct TimeStrip: SwiftUI.View {
    enum Look {
        /// A hill above the horizon line: the height of a thing.
        case hill(Color)
        /// A band with a changing width: the length of the days.
        case band(Color)
        /// The colors of the sky from the start to the end.
        case light([Gradient.Stop])
    }

    struct Mark {
        let time: Double
        let text: String
    }

    let start: Double
    let end: Double
    let time: Double
    /// Values at equal steps from the start to the end, from 0 (the horizon) to 1. Less than 0 is below it.
    var curve: [Double] = []
    let look: Look
    var marks: [Mark] = []
    /// A moment with a small flag on the strip, for example the one of a shot.
    var flag: Double?
    /// True if the line of the time ends at the hill, and not at the top of the strip.
    var handleToCurve = false
    let label: String
    let value: String
    var step = 60.0
    var largeStep = 3600.0
    var largeStepName = "hour"
    /// True while the finger drags the strip.
    var onDragging: (Bool) -> Void = { _ in }
    let onChange: (Double) -> Void

    @ScaledMetric(relativeTo: .caption) private var textHeight = 16.0
    @Environment(\.verticalSizeClass) private var heightClass
    private static let inset = 8.0
    private static let maxTextHeight = 22.0

    private var shapeHeight: Double { heightClass == .compact ? 34 : 46 }

    var body: some SwiftUI.View {
        GeometryReader { geometry in
            let width = geometry.size.width - 2 * Self.inset
            let go = { (x: Double) in move(to: start + min(1, max(0, (x - Self.inset) / max(1, width))) * (end - start)) }
            Canvas { context, size in draw(&context, size) }
                .sidewaysDrag { if let x = $0?.location.x { go(x) } } onTap: { go($0.x) } onActive: { onDragging($0) }
        }
        // The labels keep their space on a day without one.
        .frame(height: shapeHeight + 12 + min(Self.maxTextHeight, textHeight) + 4)
        // The labels stay readable, but they must not push each other away.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .focusable()
        .onKeyPress(keys: [.leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
            let size = press.modifiers.contains(.shift) ? largeStep : step
            move(to: time + (press.key == .leftArrow ? -size : size))
            return .handled
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in move(to: time + (direction == .increment ? step : -step)) }
        .accessibilityAction(named: "One \(largeStepName) later") { move(to: time + largeStep) }
        .accessibilityAction(named: "One \(largeStepName) earlier") { move(to: time - largeStep) }
    }

    private func move(to t: Double) { onChange(min(end, max(start, t))) }

    private func x(_ t: Double, _ size: CGSize) -> Double {
        Self.inset + min(1, max(0, (t - start) / max(1, end - start))) * (size.width - 2 * Self.inset)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let top = 6.0
        let base = top + shapeHeight
        let at = x(time, size)
        let left = Self.inset
        let right = size.width - Self.inset
        func outline(_ point: (Double) -> Double) -> [CGPoint] {
            curve.enumerated().map { i, v in
                CGPoint(x: left + Double(i) / Double(max(1, curve.count - 1)) * (right - left), y: point(v))
            }
        }
        switch look {
        case .hill(let color):
            let hill = outline { base - min(1, max(0, $0)) * (shapeHeight - 4) }
            var path = Path()
            path.addLines([CGPoint(x: left, y: base)] + hill + [CGPoint(x: right, y: base)])
            path.closeSubpath()
            context.fill(path, with: .color(color.opacity(0.3)))
            var past = context
            past.clip(to: Path(CGRect(x: 0, y: 0, width: at, height: base)))
            past.fill(path, with: .color(color))
            var horizon = Path()
            horizon.addLines([CGPoint(x: left, y: base), CGPoint(x: right, y: base)])
            context.stroke(horizon, with: .color(.white.opacity(0.45)), lineWidth: 1)
        case .band(let color):
            let middle = top + shapeHeight / 2
            let half = { (v: Double) in max(0.08, min(1, v)) * shapeHeight / 2 }
            var path = Path()
            path.addLines(outline { middle - half($0) } + outline { middle + half($0) }.reversed())
            path.closeSubpath()
            context.fill(path, with: .color(color.opacity(0.6)))
        case .light(let stops):
            let bar = Path(roundedRect: CGRect(x: left, y: base - 26, width: right - left, height: 26), cornerRadius: 13)
            context.fill(
                bar,
                with: .linearGradient(
                    Gradient(stops: stops), startPoint: CGPoint(x: left, y: 0), endPoint: CGPoint(x: right, y: 0)))
            context.stroke(bar, with: .color(.white.opacity(0.3)), lineWidth: 1)
        }
        if let flag, flag >= start, flag <= end {
            let f = x(flag, size)
            context.fill(
                Path(roundedRect: CGRect(x: f - 1.5, y: top, width: 3, height: 10), cornerRadius: 1.5), with: .color(.white))
        }
        // The labels: they stay on the strip, and a label on top of another one is left out.
        var used: [ClosedRange<Double>] = []
        for mark in marks {
            let text = context.resolve(Text(mark.text).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.75)))
            let w = text.measure(in: size).width
            let center = min(size.width - w / 2, max(w / 2, x(mark.time, size)))
            let box = (center - w / 2 - 4)...(center + w / 2 + 4)
            if used.contains(where: { $0.overlaps(box) }) { continue }
            used.append(box)
            context.draw(text, at: CGPoint(x: center, y: base + 8 + min(Self.maxTextHeight, textHeight) / 2))
        }
        // The time: a line with a knob. Over a hill, the line ends at the hill (the height of the sun), with a short
        // line also below the horizon.
        var lineTop = top - 4
        if handleToCurve, case .hill = look, curve.count > 1 {
            let f = min(1, max(0, (time - start) / max(1, end - start))) * Double(curve.count - 1)
            let i = min(curve.count - 2, Int(f))
            let v = curve[i] + (curve[i + 1] - curve[i]) * (f - Double(i))
            lineTop = max(lineTop, min(base - 12, base - min(1, max(0, v)) * (shapeHeight - 4)))
        }
        var line = Path()
        line.addLines([CGPoint(x: at, y: lineTop), CGPoint(x: at, y: base + 2)])
        context.stroke(line, with: .color(.white), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        context.fill(Path(ellipseIn: CGRect(x: at - 6, y: base - 4, width: 12, height: 12)), with: .color(.white))
    }
}

extension TimeStrip {
    /// The first day of every third month, as the labels of a strip of the year.
    static func monthMarks(from start: Date, to end: Date, calendar: Calendar) -> [Mark] {
        var marks: [Mark] = []
        var month = calendar.dateInterval(of: .month, for: start)!.end
        while month < end {
            if (calendar.component(.month, from: month) - 1) % 3 == 0 {
                marks.append(
                    Mark(
                        time: month.timeIntervalSince1970,
                        text: month.formatted(Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated))))
            }
            month = calendar.date(byAdding: .month, value: 1, to: month)!
        }
        return marks
    }
}

/// The first start: one question, over the sky. It asks for the permission only after the tap.
struct FirstStart: SwiftUI.View {
    @ObservedObject var location: LocationProvider
    let reason: String
    var fill = SkyColors.yellow
    var ink = SkyColors.onYellow
    let onChoose: () -> Void

    var body: some SwiftUI.View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: 460)
        .skyGlass(cornerRadius: 34, opacity: 0.94)
        .padding(12)
    }

    private var content: some SwiftUI.View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where are you?").font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text("\(reason) Your location stays on this phone.").foregroundStyle(.white.opacity(0.85))
            if let notice = location.notice { Text(notice).font(.callout).foregroundStyle(SkyColors.yellow) }
            Button {
                location.useDeviceLocation()
            } label: {
                if location.asking { ProgressView().tint(ink) } else { Text("Use my location") }
            }
            .buttonStyle(WideButtonStyle(fill: fill, ink: ink))
            .disabled(location.asking)
            Button("Choose a place", action: onChoose)
                .font(.body.weight(.semibold))
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(22)
    }
}

/// A link to the settings of the app, after the user said no to a permission.
struct OpenSettings: SwiftUI.View {
    let title: String

    var body: some SwiftUI.View {
        Link(title, destination: URL(string: UIApplication.openSettingsURLString)!)
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 16).frame(minHeight: 44)
            .skyGlass()
    }
}

extension EnvironmentValues {
    /// The red light is on. A screen that a red one opens needs its own cover.
    @Entry var redLight = false
}

private struct NestedRedLight: ViewModifier {
    @Environment(\.redLight) private var on
    func body(content: Content) -> some SwiftUI.View { content.redLight(on) }
}

extension SwiftUI.View {
    /// The red light: everything turns red, so the eyes stay adapted to the dark.
    func redLight(_ on: Bool) -> some SwiftUI.View {
        overlay {
            if on {
                Color(red: 1, green: 0.125, blue: 0.063).blendMode(.multiply).ignoresSafeArea().allowsHitTesting(false)
            }
        }
        .environment(\.redLight, on)
    }

    /// The red light of the screen that opened this one.
    func nestedRedLight() -> some SwiftUI.View { modifier(NestedRedLight()) }
}
