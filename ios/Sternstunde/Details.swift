import Almucantar
import SwiftUI

/// How a galaxy, a nebula, or a star cluster looks: a soft round glow without a border. The same numbers as in the web
/// app and the Android app.
enum DeepLook {
    static let color = RGB(r: 200, g: 215, b: 255).color
    static let opacity = 0.35

    /// The radius on the screen in points: half of the width on the sky. `focal` is the focal length in points.
    static func radius(sizeDeg: Double, focal: Double) -> Double { min(60, max(7, focal * tan(sizeDeg / 2 * .pi / 180))) }
}

/// The top of the dock: the name, what it is, and when. The lines keep their height, also when they are empty. The
/// cross lets the thing go.
struct DockHead: SwiftUI.View {
    /// Three lines.
    let lines: [String]
    let onLetGo: (() -> Void)?

    var body: some SwiftUI.View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                SlotText(text: lines[0], font: .title2.weight(.bold), minScale: 0.7).accessibilityAddTraits(.isHeader)
                SlotText(text: lines[1], minScale: 0.8).foregroundStyle(.white.opacity(0.8))
                SlotText(text: lines[2], minScale: 0.8).foregroundStyle(.white.opacity(0.8))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("focus")
            if let onLetGo { RoundButton(symbol: "xmark", label: "Let it go", action: onLetGo) }
        }
    }
}

/// The shown time with the way back to now, and the buttons. With a very large text size, the buttons are below the time.
struct DockTime<Buttons: SwiftUI.View>: SwiftUI.View {
    let text: String
    let isNow: Bool
    let accent: Color
    let onNow: () -> Void
    @ViewBuilder let buttons: Buttons
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some SwiftUI.View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                time
                HStack(spacing: 10) {
                    now
                    Spacer(minLength: 0)
                    buttons
                }
            }
        } else {
            HStack(spacing: 7) {
                time
                now
                buttons
            }
        }
    }

    private var time: some SwiftUI.View {
        SlotText(text: text, font: .subheadline.weight(.semibold), minScale: 0.6).accessibilityIdentifier("shown-time")
    }

    private var now: some SwiftUI.View { NowButton(shown: !isNow, fill: accent, ink: SkyColors.glass, action: onNow) }
}

/// The details of a thing in the open dock. Each row is there for each thing, so nothing jumps when the thing changes.
/// Only the facts have a different number of rows, and they are folded at first.
struct ThingDetails: SwiftUI.View {
    struct Row {
        let name: String
        let value: String
        /// A second line, or nil for a row that never has one.
        var detail: String?
    }

    let rows: [Row]
    let about: String
    let facts: [Fact]
    let onBest: (() -> Void)?
    @AppStorage(StarSettings.facts) private var factsOpen = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var nameWidth = 80.0
    @ScaledMetric(relativeTo: .subheadline) private var factWidth = 118.0

    /// A very large text gets a second line in place of an ellipsis.
    private var lines: Int { typeSize.isAccessibilitySize ? 2 : 1 }

    var body: some SwiftUI.View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows, id: \.name) { row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(row.name).lineLimit(1).foregroundStyle(.white.opacity(0.65)).frame(width: nameWidth, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        SlotText(text: row.value, lines: lines, minScale: 0.8)
                        if let detail = row.detail {
                            SlotText(text: detail, font: .footnote, lines: lines, minScale: 0.7).foregroundStyle(.white.opacity(0.65))
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .modifier(Line())
            }
            aboutRow.modifier(Line())
            if factsOpen {
                ForEach(facts, id: \.label) { fact in
                    // A very large text has no space for two columns.
                    let layout =
                        typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                    layout {
                        Text(fact.label).foregroundStyle(.white.opacity(0.65))
                            .frame(width: typeSize.isAccessibilitySize ? nil : factWidth, alignment: .leading)
                        Text(fact.text).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .padding(.leading, 12)
                    .modifier(Line())
                }
            }
            Button("Go to its best time") { onBest?() }
                .buttonStyle(WideButtonStyle(fill: nil))
                .opacity(onBest == nil ? 0.4 : 1)
                .disabled(onBest == nil)
                .padding(.vertical, 10)
        }
        .font(.subheadline)
    }

    /// The row that folds the facts out. A constellation has none, so its row is off.
    private var aboutRow: some SwiftUI.View {
        Button {
            withAnimation(.snappy) { factsOpen.toggle() }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    SlotText(text: about, font: .subheadline.weight(.semibold))
                    SlotText(text: StarWords.distance(facts), font: .footnote).foregroundStyle(.white.opacity(0.65))
                }
                Image(systemName: "chevron.down").font(.footnote.weight(.bold)).rotationEffect(.degrees(factsOpen && !facts.isEmpty ? 180 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(facts.isEmpty ? 0.4 : 1)
        .disabled(facts.isEmpty)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(facts.isEmpty ? "" : factsOpen ? "Open" : "Closed")
        .accessibilityIdentifier("about")
    }

    /// The space and the thin line of a row.
    private struct Line: ViewModifier {
        func body(content: Content) -> some SwiftUI.View {
            content.padding(.vertical, 8).overlay(alignment: .bottom) { Color.white.opacity(0.14).frame(height: 1) }
        }
    }
}
