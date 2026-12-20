import SwiftUI

/// The keys of the settings of sonnseite in UserDefaults. The terrain uses the shared key.
enum SunSettings {
    /// The paths of the longest and the shortest day. On by default.
    static let guides = "solsticePaths"
}

/// The page behind the place sheet: the old alignment with a tap, the privacy policy, and the sources.
struct SettingsView: SwiftUI.View {
    /// The bodies that a tap can use now. Empty without motion sensors or at night.
    let tapTargets: [AlignTarget]
    let onTapAlign: (AlignTarget) -> Void

    /// The attribution that the license of the elevation data requires.
    static let terrainAttribution = "Terrain: " + DemCache.defaultSource.attribution

    var body: some SwiftUI.View {
        Form {
            Section {
                Button("Line up with a tap on the sun") { onTapAlign(.sun) }.disabled(!tapTargets.contains(.sun))
                Button("Line up with a tap on the moon") { onTapAlign(.moon) }.disabled(!tapTargets.contains(.moon))
            } header: {
                Text("Camera lens")
            } footer: {
                Text(
                    "iOS corrects the lens of the camera, so there is nothing to set. If the compass button gives a wrong "
                        + "result, line up with a tap. It works while the sun or the moon is up.")
            }
            .skyRows()
            Section {
                PrivacyLink()
            }
            .skyRows()
            Section {
                Text(Self.terrainAttribution).font(.footnote)
                Text("Map: Natural Earth (public domain), naturalearthdata.com").font(.footnote)
            } header: {
                Text("Sources")
            } footer: {
                Text("The app downloads the elevation data around your place (a few MB) and keeps it for offline use.")
            }
            .skyRows()
        }
        .skyList()
        .navigationTitle("Camera lens, privacy, sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}
