import SwiftUI

/// The keys of the settings of sternstunde in UserDefaults. The terrain uses the shared key.
enum StarSettings {
    /// The lines and the names of the constellations. On by default.
    static let lines = "constellationLines"
    /// The red light, so the eyes stay adapted to the dark. Off by default.
    static let red = "redLight"
    /// The app offered the red light in a dark night. It does so only one time.
    static let redOffered = "redLightOffered"
    /// The facts of a thing are folded out. Off at first.
    static let facts = "factsOpen"
}

/// The settings of sternstunde: the red light, the view, the old alignment with a tap, the privacy policy, and the
/// sources.
struct SettingsView: SwiftUI.View {
    let starAttribution: String
    /// The phone has motion sensors, so an alignment makes sense.
    let canTap: Bool
    let accent: Color
    let onTapAlign: () -> Void
    @AppStorage(StarSettings.lines) private var linesOn = true
    @AppStorage(StarSettings.red) private var red = false

    var body: some SwiftUI.View {
        SettingsSheet(
            lensNote: "If the compass button gives a wrong result, line up with a tap: on a bright star, a planet, or the moon.",
            sources: [
                starAttribution, "Terrain: " + DemCache.defaultSource.attribution,
                "Map: Natural Earth (public domain), naturalearthdata.com",
            ],
            accent: accent
        ) {
            Section { redSwitch }
        } switches: {
            Toggle("Constellation lines", isOn: $linesOn)
        } lens: {
            Button("Line up with a tap on a star", action: onTapAlign).disabled(!canTap)
        }
    }

    private var redSwitch: some SwiftUI.View {
        Toggle(isOn: $red) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Red light")
                Text("Keeps your eyes used to the dark").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
