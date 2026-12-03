import SwiftUI

// The look of alidade, the same as its website, its PWA, and its Android app: a warm paper, serif titles
// like a photo book, the numbers of a camera in a monospace face, cards like prints with the corners of
// a viewfinder, and the steps with the numbers of a film. The colors come from the logo. The controls are the
// ones of iOS.

enum Shade {
    static let paper = Color(red: 0.953, green: 0.925, blue: 0.882)
    static let print = Color(red: 1, green: 0.98, blue: 0.949)
    static let ink = Color(red: 0.165, green: 0.122, blue: 0.239)
    static let inkSoft = Color(red: 0.365, green: 0.318, blue: 0.439)
    static let muted = Color(red: 0.43, green: 0.376, blue: 0.45)
    static let rose = Color(red: 0.541, green: 0.29, blue: 0.333)
    static let apricot = Color(red: 0.91, green: 0.584, blue: 0.369)
    static let cream = Color(red: 1, green: 0.953, blue: 0.839)
    static let night = Color(red: 0.114, green: 0.078, blue: 0.149)
    static let good = Color(red: 0.247, green: 0.478, blue: 0.333)
    static let line = ink.opacity(0.12)
}

/// The head of a card: the number of the frame and the title, like the edge of a film.
struct Step: View {
    let number, label: String
    init(_ number: String, _ label: String) {
        self.number = number
        self.label = label
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(number)
                .foregroundStyle(Shade.cream)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Shade.rose)
            Text(label.uppercased()).kerning(1.4).foregroundStyle(Shade.rose).lineLimit(1)
        }
        .font(.system(.caption2, design: .monospaced, weight: .semibold))
    }
}

struct Title: View {
    let text: String
    var style = Font.TextStyle.title
    init(_ text: String, _ style: Font.TextStyle = .title) {
        self.text = text
        self.style = style
    }

    var body: some View {
        Text(text).font(.system(style, design: .serif)).foregroundStyle(Shade.ink).fixedSize(horizontal: false, vertical: true)
    }
}

struct Muted: View {
    let text: String
    var style = Font.TextStyle.subheadline
    init(_ text: String, _ style: Font.TextStyle = .subheadline) {
        self.text = text
        self.style = style
    }

    var body: some View {
        Text(text).font(.system(style)).foregroundStyle(Shade.muted).fixedSize(horizontal: false, vertical: true)
    }
}

/// The corners of a viewfinder.
struct FinderCorners: Shape {
    var arm = 12.0
    var inset = 8.0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        var path = Path()
        for (x, y, dx, dy) in [
            (r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1, 1), (r.minX, r.maxY, 1, -1), (r.maxX, r.maxY, -1, -1),
        ] {
            path.move(to: CGPoint(x: x + dx * arm, y: y))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x, y: y + dy * arm))
        }
        return path
    }
}

extension View {
    /// A card like a print: the light paper, a thin edge, and the corners of a viewfinder.
    func printed(padding: Double = 18, selected: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Shade.print, in: shape)
            // In a small card, the corners would cross the text.
            .overlay(FinderCorners().stroke(Shade.ink.opacity(padding < 12 ? 0 : 0.4), lineWidth: 1.5).allowsHitTesting(false))
            .overlay(shape.strokeBorder(selected ? Shade.apricot : Shade.line, lineWidth: selected ? 2 : 1))
            .contentShape(shape)
    }
}

/// The main action of a page, or another one, across the width.
struct WideButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 28)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .foregroundStyle(primary ? Shade.cream : Shade.ink)
            .background(primary ? Shade.ink : .clear, in: Capsule())
            .overlay(Capsule().strokeBorder(Shade.ink.opacity(primary ? 0 : 0.35)))
            .contentShape(Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

extension ButtonStyle where Self == WideButtonStyle {
    static var wide: WideButtonStyle { WideButtonStyle() }
    static var widePrimary: WideButtonStyle { WideButtonStyle(primary: true) }
}

/// A chip of a choice: a lens, a subject in a filter, a number of days.
struct Chip: View {
    let text: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(active ? Shade.cream : Shade.ink)
                .background(active ? Shade.ink : Shade.print, in: Capsule())
                .overlay(Capsule().strokeBorder(Shade.line))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// The chips of a choice in a row that scrolls sideways.
struct ChipRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { content } }
            .scrollClipDisabled()
    }
}

/// The star that keeps a place or a shot in the favorites of the start page.
struct FavoriteButton: View {
    let active: Bool
    let what: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: active ? "star.fill" : "star")
                .font(.title3)
                .foregroundStyle(active ? Shade.apricot : Shade.ink)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(active ? "Remove the \(what) from the favorites" : "Keep the \(what) in the favorites")
    }
}

/// The rows of data under a photo, like the EXIF data of a camera.
struct Exif: View {
    let rows: [DataRow]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(row.label.uppercased())
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(Shade.muted)
                        .frame(width: 104, alignment: .leading)
                    Text(row.value)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(Shade.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) { Shade.line.frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A line with a small spinner: the work in progress, like a print in the developer.
struct Developing: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().tint(Shade.rose)
            Muted(text)
        }
        .padding(.vertical, 8)
    }
}
