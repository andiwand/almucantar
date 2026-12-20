import SwiftUI

/// The keys of the settings of sternstunde in UserDefaults. The terrain uses the shared key.
enum StarSettings {
    /// The lines and the names of the constellations. On by default.
    static let lines = "constellationLines"
    /// The red light, so the eyes stay adapted to the dark. Off by default.
    static let red = "redLight"
    /// The app offered the red light in a dark night. It does so only one time.
    static let redOffered = "redLightOffered"
}

/// The page behind the place sheet: the old alignment with a tap, the privacy policy, and the sources.
struct SettingsView: SwiftUI.View {
    let starAttribution: String
    /// The phone has motion sensors, so an alignment makes sense.
    let canTap: Bool
    let onTapAlign: () -> Void

    var body: some SwiftUI.View {
        Form {
            Section {
                Button("Line up with a tap on a star", action: onTapAlign).disabled(!canTap)
            } header: {
                Text("Camera lens")
            } footer: {
                Text(
                    "iOS corrects the lens of the camera, so there is nothing to set. If the compass button gives a wrong "
                        + "result, line up with a tap: on a bright star, a planet, or the moon.")
            }
            .skyRows()
            Section {
                PrivacyLink()
            }
            .skyRows()
            Section {
                Text(starAttribution).font(.footnote)
                Text("Terrain: " + DemCache.defaultSource.attribution).font(.footnote)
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
