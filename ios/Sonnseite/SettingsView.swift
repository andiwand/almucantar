import SwiftUI

/// The keys of the settings of sonnseite in UserDefaults. The terrain uses the shared key.
enum SunSettings {
    /// The paths of the longest and the shortest day. On by default.
    static let guides = "solsticePaths"
}

/// The settings of sonnseite: the view, the old alignment with a tap, the privacy policy, and the sources.
struct SettingsView: SwiftUI.View {
    /// The bodies that a tap can use now. Empty without motion sensors or at night.
    let tapTargets: [AlignTarget]
    let onTapAlign: (AlignTarget) -> Void
    @AppStorage(SunSettings.guides) private var guidesOn = true

    var body: some SwiftUI.View {
        SettingsSheet(
            lensNote: "If the compass button gives a wrong result, line up with a tap. It works while the sun or the moon is up.",
            // The license of the elevation data requires its attribution.
            sources: ["Terrain: " + DemCache.defaultSource.attribution, "Map: Natural Earth (public domain), naturalearthdata.com"]
        ) {
            EmptyView()
        } switches: {
            Toggle("Longest and shortest day", isOn: $guidesOn)
        } lens: {
            Button("Line up with a tap on the sun") { onTapAlign(.sun) }.disabled(!tapTargets.contains(.sun))
            Button("Line up with a tap on the moon") { onTapAlign(.moon) }.disabled(!tapTargets.contains(.moon))
        }
    }
}
